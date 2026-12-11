from pathlib import Path

from fastapi import APIRouter, BackgroundTasks, Depends, File, Form, UploadFile
from sqlalchemy import desc, select
from sqlalchemy.orm import Session

from app.config import settings
from app.db import SessionLocal, get_db
from app.deps import get_current_family
from app.errors import ApiError
from app.models.entities import Family, FamilyStory, Favorite, Job, Voice
from app.providers.factory import get_providers
from app.schemas.dto import ChildOut, FamilyStoryOut, FavoriteOut, FavoriteResultOut, JobOut
from app.services.domain import ensure_quota, get_primary_child, log_interaction
from app.services.safety import safety_filter

router = APIRouter(tags=["Family Stories"])

ALLOWED_IMAGE_EXTS = {".jpg", ".jpeg", ".png", ".webp", ".heic"}
MAX_IMAGE_BYTES = 10 * 1024 * 1024
ALLOWED_AUDIO_EXTS = {".wav", ".m4a", ".mp3", ".aac", ".caf"}
MAX_AUDIO_BYTES = 5 * 1024 * 1024


def _run_family_story_job(
    job_id: str,
    family_id: str,
    topic: str,
    voice_id: str,
    voice_role: str,
    child_name: str,
    photo_url: str,
    voice_note_url: str | None,
) -> None:
    db = SessionLocal()
    try:
        job = db.get(Job, job_id)
        if job is None:
            return
        job.status = "running"
        db.commit()

        providers = get_providers()
        gen = providers.llm.generate_family_story(
            topic=topic, child_name=child_name, voice_role=voice_role
        )
        illustration_url = providers.image.stylize_illustration(photo_url, topic)

        fs = FamilyStory(
            family_id=family_id,
            title=gen.title,
            summary=gen.summary,
            content=gen.content,
            voice_id=voice_id,
            photo_url=photo_url,
            illustration_url=illustration_url,
            voice_note_url=voice_note_url,
        )
        db.add(fs)
        db.flush()

        job.status = "succeeded"
        job.result_id = fs.id
        log_interaction(
            db,
            family_id,
            log_type="familyStory",
            detail=f"生成家庭绘本《{fs.title}》并同步至儿童端",
            mood="亲子记忆",
        )
        db.commit()
    except Exception as exc:  # pragma: no cover
        db.rollback()
        job = db.get(Job, job_id)
        if job:
            job.status = "failed"
            job.error = str(exc)
            db.commit()
    finally:
        db.close()


@router.get("/family-stories", response_model=list[FamilyStoryOut], summary="获取家庭绘本书架")
def list_family_stories(
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> list[FamilyStoryOut]:
    rows = list(
        db.scalars(
            select(FamilyStory)
            .where(FamilyStory.family_id == family.id)
            .order_by(desc(FamilyStory.created_at))
        )
    )
    return [FamilyStoryOut.model_validate(r) for r in rows]


@router.post("/family-stories", response_model=JobOut, status_code=202, summary="照片+原声生成家庭绘本")
async def create_family_story(
    background_tasks: BackgroundTasks,
    topic: str = Form(...),
    voice_id: str = Form(..., alias="voiceId"),
    photo: UploadFile = File(...),
    voice_note: UploadFile | None = File(default=None, alias="voiceNote"),
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> JobOut:
    ensure_quota(db, family)
    controls = family.controls
    topic_check = safety_filter.check(topic, enabled=controls.filter_scary)
    if not topic_check.safe:
        raise ApiError(400, "unsafe_topic", "故事主题包含不适宜儿童的词汇，请换一个温暖的主题。")

    voice = db.scalar(
        select(Voice).where(Voice.id == voice_id, Voice.family_id == family.id)
    )
    if voice is None:
        raise ApiError(404, "voice_not_found", "所选讲述声音不存在。")

    photo_bytes = await photo.read()
    photo_ext = Path(photo.filename or "photo.jpg").suffix.lower() or ".jpg"
    if photo_ext not in ALLOWED_IMAGE_EXTS:
        raise ApiError(400, "invalid_image_format", "仅支持 jpg/png/webp/heic 格式照片。")
    if len(photo_bytes) == 0 or len(photo_bytes) > MAX_IMAGE_BYTES:
        raise ApiError(400, "invalid_image_size", "照片大小须在 1B 到 10MB 之间。")

    job = Job(family_id=family.id, kind="familyStory", status="queued")
    db.add(job)
    db.flush()

    story_dir = settings.media_path / "family_stories" / job.id
    story_dir.mkdir(parents=True, exist_ok=True)
    photo_file = story_dir / f"photo{photo_ext}"
    photo_file.write_bytes(photo_bytes)
    photo_url = f"/api/v1/media/family_stories/{job.id}/photo{photo_ext}"

    voice_note_url: str | None = None
    if voice_note is not None:
        vn_bytes = await voice_note.read()
        if len(vn_bytes) > 0:
            vn_ext = Path(voice_note.filename or "note.m4a").suffix.lower() or ".m4a"
            if vn_ext not in ALLOWED_AUDIO_EXTS:
                raise ApiError(400, "invalid_audio_format", "原声开场白仅支持 wav/m4a/mp3 音频。")
            if len(vn_bytes) > MAX_AUDIO_BYTES:
                raise ApiError(400, "audio_too_large", "原声开场白不能超过 5MB。")
            (story_dir / f"voice_note{vn_ext}").write_bytes(vn_bytes)
            voice_note_url = f"/api/v1/media/family_stories/{job.id}/voice_note{vn_ext}"

    child = get_primary_child(db, family)
    db.commit()
    db.refresh(job)

    background_tasks.add_task(
        _run_family_story_job,
        job.id,
        family.id,
        topic,
        voice.id,
        voice.role,
        child.name,
        photo_url,
        voice_note_url,
    )
    return JobOut.model_validate(job)


@router.post("/family-stories/{story_id}/favorite", response_model=FavoriteResultOut, summary="收藏家庭绘本")
def favorite_family_story(
    story_id: str,
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> FavoriteResultOut:
    fs = db.scalar(
        select(FamilyStory).where(FamilyStory.id == story_id, FamilyStory.family_id == family.id)
    )
    if fs is None:
        raise ApiError(404, "family_story_not_found", "未找到对应家庭绘本。")
    child = get_primary_child(db, family)
    existing = db.scalar(
        select(Favorite).where(
            Favorite.family_id == family.id,
            Favorite.kind == "familyStory",
            Favorite.ref_id == fs.id,
        )
    )
    if existing is not None:
        return FavoriteResultOut(
            favorite=FavoriteOut.model_validate(existing),
            child=ChildOut.model_validate(child),
        )

    voice = db.scalar(select(Voice).where(Voice.id == fs.voice_id))
    fav = Favorite(
        family_id=family.id,
        kind="familyStory",
        ref_id=fs.id,
        title=fs.title,
        voice_name=voice.name if voice else "家庭声音",
    )
    db.add(fav)
    child.stars_count += 1
    db.commit()
    db.refresh(fav)
    db.refresh(child)
    return FavoriteResultOut(
        favorite=FavoriteOut.model_validate(fav),
        child=ChildOut.model_validate(child),
    )

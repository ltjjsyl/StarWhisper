import json
import random
import shutil
from datetime import UTC, datetime, timedelta
from pathlib import Path

from fastapi import APIRouter, BackgroundTasks, Depends, File, Form, Response, UploadFile
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.config import settings
from app.db import SessionLocal, get_db
from app.deps import get_current_family
from app.errors import ApiError
from app.models.entities import ConsentPhrase, Family, Job, Voice, utcnow
from app.providers.base import VoiceCloneRequest
from app.providers.factory import get_providers
from app.providers.registry import get_voice_adapter
from app.schemas.dto import (
    ConsentPhraseOut,
    JobOut,
    SynthesizeIn,
    SynthesizeOut,
    VoiceOut,
    VoicePatchIn,
)
from app.services.domain import ROLE_EMOJI, get_primary_child, log_interaction

router = APIRouter(tags=["Voices & Jobs"])

ALLOWED_AUDIO_EXTS = {".wav", ".m4a", ".mp3", ".aac", ".caf", ".ogg"}
MAX_AUDIO_BYTES = 5 * 1024 * 1024
ALLOWED_ROLES = {"妈妈", "爸爸", "爷爷", "奶奶", "外公", "外婆", "其他"}
DEFAULT_GUIDED_SENTENCES = [
    "宝贝晚安，月亮已经挂在树梢上啦。",
    "不管爸爸妈妈在哪里，声音都会陪着你。",
    "闭上眼睛，我们一起坐上星星小船吧。",
]


def _validate_audio_file(upload: UploadFile, data: bytes, label: str) -> str:
    ext = Path(upload.filename or "audio.wav").suffix.lower() or ".wav"
    if ext not in ALLOWED_AUDIO_EXTS:
        raise ApiError(400, "invalid_audio_format", f"{label} 仅支持 wav/m4a 等音频格式。")
    if len(data) == 0:
        raise ApiError(400, "empty_audio", f"{label} 音频不能为空。")
    if len(data) > MAX_AUDIO_BYTES:
        raise ApiError(400, "audio_too_large", f"{label} 音频不能超过 5MB。")
    return ext


def _run_voice_clone_job(
    job_id: str,
    voice_id: str,
    role: str,
    style: str,
    sample_paths: list[str],
    sample_texts: list[str],
    consent_audio_path: str | None,
) -> None:
    db = SessionLocal()
    try:
        job = db.get(Job, job_id)
        voice = db.get(Voice, voice_id)
        if job is None or voice is None:
            return
        job.status = "running"
        db.commit()

        providers = get_providers()
        result = providers.voice.clone_voice(
            VoiceCloneRequest(
                voice_id=voice.id,
                role=role,
                style=style,
                sample_paths=sample_paths,
                sample_texts=sample_texts,
                consent_audio_path=consent_audio_path,
            )
        )

        voice.provider_name = result.provider_name
        voice.provider_voice_id = result.provider_voice_id
        voice.status = "ready"
        job.status = "succeeded"
        job.result_id = voice.id
        db.commit()
    except Exception as exc:  # pragma: no cover
        db.rollback()
        job = db.get(Job, job_id)
        voice = db.get(Voice, voice_id)
        if job:
            job.status = "failed"
            job.error = str(exc)
        if voice:
            voice.status = "failed"
        db.commit()
    finally:
        db.close()


@router.get("/voices", response_model=list[VoiceOut], summary="获取家庭声音库")
def list_voices(
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> list[VoiceOut]:
    rows = list(
        db.scalars(
            select(Voice).where(Voice.family_id == family.id).order_by(Voice.created_at.asc())
        )
    )
    return [VoiceOut.model_validate(v) for v in rows]


@router.post("/voices/consent-phrase", response_model=ConsentPhraseOut, summary="生成随机声纹授权口令")
def create_consent_phrase(
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> ConsentPhraseOut:
    digits = "".join(str(random.randint(0, 9)) for _ in range(4))
    phrase = f"本人自愿授权晚安星语录制声纹，仅用于家庭内部儿童陪伴，授权码 {digits}。"
    expires_at = utcnow() + timedelta(minutes=10)
    row = ConsentPhrase(family_id=family.id, phrase=phrase, expires_at=expires_at, used=False)
    db.add(row)
    db.commit()
    db.refresh(row)
    return ConsentPhraseOut(phrase_id=row.id, phrase=row.phrase, expires_at=row.expires_at)


@router.post("/voices", response_model=JobOut, status_code=202, summary="提交声纹样本并异步克隆")
async def create_voice(
    background_tasks: BackgroundTasks,
    role: str = Form(...),
    style: str = Form("温柔哄睡"),
    phrase_id: str = Form(..., alias="phraseId"),
    consent_agreed: bool = Form(..., alias="consentAgreed"),
    sample_texts_raw: str | None = Form(default=None, alias="sampleTexts"),
    consent_audio: UploadFile = File(..., alias="consentAudio"),
    samples: list[UploadFile] = File(...),
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> JobOut:
    if role not in ALLOWED_ROLES:
        raise ApiError(400, "invalid_role", f"不支持的家庭角色：{role}")
    if not consent_agreed:
        raise ApiError(400, "consent_required", "请先勾选同意声纹授权协议。")
    if len(samples) != 3:
        raise ApiError(400, "invalid_sample_count", "请录制并上传 3 句引导朗读音频。")

    cp = db.scalar(
        select(ConsentPhrase).where(
            ConsentPhrase.id == phrase_id,
            ConsentPhrase.family_id == family.id,
        )
    )
    if cp is None:
        raise ApiError(400, "invalid_consent_phrase", "授权口令不存在或不属于当前家庭。")
    if cp.used:
        raise ApiError(400, "consent_phrase_used", "该授权口令已被使用，请重新获取。")
    expires_at = cp.expires_at
    if expires_at.tzinfo is None:
        expires_at = expires_at.replace(tzinfo=UTC)
    if expires_at < datetime.now(UTC):
        raise ApiError(400, "consent_phrase_expired", "授权口令已过期，请重新获取。")

    sample_texts = list(DEFAULT_GUIDED_SENTENCES)
    if sample_texts_raw:
        try:
            parsed = json.loads(sample_texts_raw)
            if isinstance(parsed, list) and all(isinstance(x, str) for x in parsed):
                sample_texts = parsed
        except json.JSONDecodeError:
            pass

    consent_bytes = await consent_audio.read()
    consent_ext = _validate_audio_file(consent_audio, consent_bytes, "授权口令录音")

    sample_blobs: list[tuple[bytes, str]] = []
    for idx, sfile in enumerate(samples, start=1):
        data = await sfile.read()
        ext = _validate_audio_file(sfile, data, f"第 {idx} 句样本")
        sample_blobs.append((data, ext))

    child = get_primary_child(db, family)
    voice = Voice(
        family_id=family.id,
        name=f"{role}的声音",
        role=role,
        style=style.strip() or "温柔哄睡",
        emoji=ROLE_EMOJI.get(role, "🎙️"),
        status="processing",
        is_default=False,
        consent_at=utcnow(),
        consent_phrase=cp.phrase,
        sample_text=f"{child.name}，这是{role}专门为你录制的温暖声音礼物哦！",
        provider_name=settings.effective_voice_provider,
    )
    db.add(voice)
    db.flush()

    voice_dir = settings.media_path / "voices" / voice.id
    voice_dir.mkdir(parents=True, exist_ok=True)
    consent_path = voice_dir / f"consent{consent_ext}"
    consent_path.write_bytes(consent_bytes)
    saved_paths: list[str] = []
    for idx, (blob, ext) in enumerate(sample_blobs, start=1):
        p = voice_dir / f"sample_{idx}{ext}"
        p.write_bytes(blob)
        saved_paths.append(str(p))

    voice.sample_dir = str(voice_dir)
    cp.used = True

    job = Job(family_id=family.id, kind="voiceClone", status="queued", result_id=voice.id)
    db.add(job)
    log_interaction(
        db,
        family.id,
        log_type="voice",
        detail=f"授权并提交克隆「{voice.name}」（{voice.style}）",
        mood="家庭共建",
    )
    db.commit()
    db.refresh(job)

    background_tasks.add_task(
        _run_voice_clone_job,
        job.id,
        voice.id,
        voice.role,
        voice.style,
        saved_paths,
        sample_texts,
        str(consent_path),
    )
    return JobOut.model_validate(job)


@router.post(
    "/voices/{voice_id}/synthesize",
    response_model=SynthesizeOut,
    summary="使用指定家庭声音合成语音",
)
def synthesize_with_voice(
    voice_id: str,
    body: SynthesizeIn,
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> SynthesizeOut:
    voice = db.scalar(
        select(Voice).where(Voice.id == voice_id, Voice.family_id == family.id)
    )
    if voice is None:
        raise ApiError(404, "voice_not_found", "未找到对应声音。")
    if voice.status != "ready":
        raise ApiError(409, "voice_not_ready", "该声音仍在克隆中，请稍后再试。")

    adapter = get_voice_adapter(voice.provider_name)
    result = adapter.synthesize(
        text=body.text,
        provider_voice_id=voice.provider_voice_id or voice.id,
        style=body.style or voice.style,
    )
    return SynthesizeOut(
        audio_url=result.audio_url if result else None,
        provider_name=voice.provider_name,
    )


@router.patch("/voices/{voice_id}", response_model=VoiceOut, summary="设为默认讲述声音")
def patch_voice(
    voice_id: str,
    body: VoicePatchIn,
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> VoiceOut:
    voice = db.scalar(
        select(Voice).where(Voice.id == voice_id, Voice.family_id == family.id)
    )
    if voice is None:
        raise ApiError(404, "voice_not_found", "未找到对应声音。")
    if body.is_default:
        others = db.scalars(select(Voice).where(Voice.family_id == family.id))
        for other in others:
            other.is_default = other.id == voice.id
        log_interaction(
            db,
            family.id,
            log_type="voice",
            detail=f"将「{voice.name}」设为默认讲述声音",
            mood="情绪平稳",
        )
    db.commit()
    db.refresh(voice)
    return VoiceOut.model_validate(voice)


@router.delete("/voices/{voice_id}", status_code=204, summary="一键永久销毁声纹")
def delete_voice(
    voice_id: str,
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> Response:
    voice = db.scalar(
        select(Voice).where(Voice.id == voice_id, Voice.family_id == family.id)
    )
    if voice is None:
        raise ApiError(404, "voice_not_found", "未找到对应声音。")

    ready_voices = list(
        db.scalars(
            select(Voice).where(Voice.family_id == family.id, Voice.status == "ready")
        )
    )
    if voice.status == "ready" and len(ready_voices) <= 1:
        raise ApiError(409, "cannot_delete_last_voice", "至少需要保留一个可用的家庭声音。")

    sample_dir = voice.sample_dir
    was_default = voice.is_default
    voice_name = voice.name
    provider_name = voice.provider_name
    provider_voice_id = voice.provider_voice_id

    db.delete(voice)
    db.flush()

    if was_default:
        fallback = db.scalar(
            select(Voice)
            .where(Voice.family_id == family.id, Voice.status == "ready")
            .order_by(Voice.created_at.asc())
            .limit(1)
        )
        if fallback:
            fallback.is_default = True

    log_interaction(
        db,
        family.id,
        log_type="voice",
        detail=f"已永久销毁「{voice_name}」声纹及录音样本",
        mood="隐私安全",
    )
    db.commit()

    if provider_voice_id:
        try:
            get_voice_adapter(provider_name).delete_voice(provider_voice_id)
        except Exception:
            pass

    if sample_dir and Path(sample_dir).exists():
        shutil.rmtree(sample_dir, ignore_errors=True)

    return Response(status_code=204)


@router.get("/jobs/{job_id}", response_model=JobOut, summary="查询异步任务状态")
def get_job(
    job_id: str,
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> JobOut:
    job = db.scalar(select(Job).where(Job.id == job_id, Job.family_id == family.id))
    if job is None:
        raise ApiError(404, "job_not_found", "未找到对应任务。")
    return JobOut.model_validate(job)

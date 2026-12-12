from fastapi import APIRouter, Depends, Query
from sqlalchemy import desc, select
from sqlalchemy.orm import Session

from app.db import get_db
from app.deps import get_current_family
from app.errors import ApiError
from app.models.entities import Family, Favorite, Story, Voice
from app.providers.factory import get_providers
from app.schemas.dto import (
    ChatTurnIn,
    ChatTurnOut,
    ChildOut,
    FavoriteOut,
    FavoriteResultOut,
    StoryGenerateIn,
    StoryOut,
    StoryReviewIn,
)
from app.services.domain import ensure_quota, get_primary_child, log_interaction
from app.services.safety import safety_filter

router = APIRouter(tags=["Stories & Chat"])


def _story_to_out(db: Session, family_id: str, story: Story) -> StoryOut:
    fav = db.scalar(
        select(Favorite).where(
            Favorite.family_id == family_id,
            Favorite.kind == "story",
            Favorite.ref_id == story.id,
        )
    )
    out = StoryOut.model_validate(story)
    out.is_favorite = fav is not None
    return out


@router.post("/stories/generate", response_model=StoryOut, summary="生成专属 AI 故事")
def generate_story(
    body: StoryGenerateIn,
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> StoryOut:
    ensure_quota(db, family)
    child = get_primary_child(db, family)
    voice = db.scalar(
        select(Voice).where(Voice.id == body.voice_id, Voice.family_id == family.id)
    )
    if voice is None:
        raise ApiError(404, "voice_not_found", "所选声音不存在。")

    controls = family.controls
    providers = get_providers()
    gen = providers.llm.generate_story(
        hero=body.hero,
        mood=body.mood,
        age_group=controls.age_group,
        child_name=child.name,
        voice_role=voice.role,
    )
    out_check = safety_filter.check(gen.body, enabled=controls.filter_scary)
    final_body = gen.body if out_check.safe else (out_check.redirect_reply or gen.body)

    from app.providers.registry import get_voice_adapter

    voice_adapter = get_voice_adapter(voice.provider_name)
    synth = voice_adapter.synthesize(
        text=final_body,
        provider_voice_id=voice.provider_voice_id or voice.id,
        style=voice.style,
    )
    audio_url = synth.audio_url if synth else None

    review_status = "pending" if controls.review_new_stories else "approved"
    story = Story(
        family_id=family.id,
        child_id=child.id,
        title=gen.title,
        body=final_body,
        hero=body.hero,
        mood=body.mood,
        voice_id=voice.id,
        age_group=controls.age_group,
        review_status=review_status,
        audio_url=audio_url,
    )
    db.add(story)
    db.flush()

    log_interaction(
        db,
        family.id,
        log_type="story",
        detail=f"用「{voice.name}」生成故事{story.title}"
        + ("（待家长审核）" if review_status == "pending" else ""),
        mood=body.mood,
    )
    db.commit()
    db.refresh(story)
    return _story_to_out(db, family.id, story)


@router.get("/stories", response_model=list[StoryOut], summary="获取 AI 故事列表")
def list_stories(
    review_status: str | None = Query(default=None, alias="reviewStatus"),
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> list[StoryOut]:
    stmt = select(Story).where(Story.family_id == family.id)
    if review_status:
        stmt = stmt.where(Story.review_status == review_status)
    rows = list(db.scalars(stmt.order_by(desc(Story.created_at))))
    return [_story_to_out(db, family.id, s) for s in rows]


@router.post("/stories/{story_id}/review", response_model=StoryOut, summary="家长审核 AI 故事")
def review_story(
    story_id: str,
    body: StoryReviewIn,
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> StoryOut:
    story = db.scalar(
        select(Story).where(Story.id == story_id, Story.family_id == family.id)
    )
    if story is None:
        raise ApiError(404, "story_not_found", "未找到对应故事。")
    story.review_status = "approved" if body.approve else "rejected"
    log_interaction(
        db,
        family.id,
        log_type="control",
        detail=f"家长{'通过' if body.approve else '驳回'}了故事{story.title}",
        mood="内容审核",
    )
    db.commit()
    db.refresh(story)
    return _story_to_out(db, family.id, story)


@router.post("/stories/{story_id}/favorite", response_model=FavoriteResultOut, summary="收藏故事到成长宝盒")
def favorite_story(
    story_id: str,
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> FavoriteResultOut:
    story = db.scalar(
        select(Story).where(Story.id == story_id, Story.family_id == family.id)
    )
    if story is None:
        raise ApiError(404, "story_not_found", "未找到对应故事。")
    child = get_primary_child(db, family)
    existing = db.scalar(
        select(Favorite).where(
            Favorite.family_id == family.id,
            Favorite.kind == "story",
            Favorite.ref_id == story.id,
        )
    )
    if existing is not None:
        return FavoriteResultOut(
            favorite=FavoriteOut.model_validate(existing),
            child=ChildOut.model_validate(child),
        )

    voice = db.scalar(select(Voice).where(Voice.id == story.voice_id))
    fav = Favorite(
        family_id=family.id,
        kind="story",
        ref_id=story.id,
        title=story.title,
        voice_name=voice.name if voice else "家庭声音",
    )
    db.add(fav)
    child.stars_count += 1
    log_interaction(
        db,
        family.id,
        log_type="story",
        detail=f"收藏故事{story.title}到成长宝盒（+1 星星）",
        mood="开心愉悦",
    )
    db.commit()
    db.refresh(fav)
    db.refresh(child)
    return FavoriteResultOut(
        favorite=FavoriteOut.model_validate(fav),
        child=ChildOut.model_validate(child),
    )


@router.post("/chat/turn", response_model=ChatTurnOut, summary="聊聊吧 / 晚安对话单轮交互")
def chat_turn(
    body: ChatTurnIn,
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> ChatTurnOut:
    # Bedtime goodnight context is exempt from daily quota (requirement Q5)
    if body.context == "chat":
        ensure_quota(db, family)

    child = get_primary_child(db, family)
    controls = family.controls
    default_voice = db.scalar(
        select(Voice).where(Voice.family_id == family.id, Voice.is_default.is_(True))
    )
    voice_role = default_voice.role if default_voice else "妈妈"

    in_check = safety_filter.check(body.text, enabled=controls.filter_scary)
    if not in_check.safe:
        reply_text = in_check.redirect_reply or "我们换一个温暖的话题聊吧～"
        log_interaction(
            db,
            family.id,
            log_type="chat" if body.context == "chat" else "bedtime",
            detail=f"内容安全过滤拦截敏感提问（关键词：{in_check.matched}）",
            mood="安全守护",
        )
        db.commit()
        return ChatTurnOut(
            reply=reply_text,
            mood="安全守护",
            safe=False,
            child=ChildOut.model_validate(child),
        )

    providers = get_providers()
    result = providers.llm.chat_reply(
        text=body.text,
        context=body.context,
        child_name=child.name,
        voice_role=voice_role,
    )
    if body.context == "chat":
        child.stars_count += 1

    log_interaction(
        db,
        family.id,
        log_type="chat" if body.context == "chat" else "bedtime",
        detail=f"{'晚安对话' if body.context == 'goodnight' else '提问'}：「{body.text.strip()}」",
        mood=result.mood,
    )
    db.commit()
    db.refresh(child)
    return ChatTurnOut(
        reply=result.reply,
        mood=result.mood,
        safe=True,
        child=ChildOut.model_validate(child),
    )


@router.get("/favorites", response_model=list[FavoriteOut], summary="获取成长宝盒收藏列表")
def list_favorites(
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> list[FavoriteOut]:
    rows = list(
        db.scalars(
            select(Favorite)
            .where(Favorite.family_id == family.id)
            .order_by(desc(Favorite.created_at))
        )
    )
    return [FavoriteOut.model_validate(f) for f in rows]

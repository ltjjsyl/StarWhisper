from datetime import datetime
from zoneinfo import ZoneInfo

from sqlalchemy import desc, select
from sqlalchemy.orm import Session

from app.config import settings
from app.errors import ApiError
from app.models.entities import (
    Child,
    DailyUsage,
    Family,
    FamilyStory,
    Favorite,
    InteractionLog,
    ParentControls,
    Voice,
)
from app.schemas.dto import (
    ChildOut,
    ControlsOut,
    FamilyStoryOut,
    FavoriteOut,
    InteractionLogOut,
    SnapshotOut,
    VoiceOut,
)

ROLE_EMOJI = {
    "妈妈": "👩",
    "爸爸": "👨",
    "爷爷": "👴",
    "奶奶": "👵",
    "外公": "👴",
    "外婆": "👵",
    "其他": "🎙️",
}


def today_local_date() -> str:
    return datetime.now(ZoneInfo(settings.timezone)).strftime("%Y-%m-%d")


def get_used_today(db: Session, family_id: str) -> int:
    row = db.scalar(
        select(DailyUsage).where(
            DailyUsage.family_id == family_id,
            DailyUsage.local_date == today_local_date(),
        )
    )
    return row.used_minutes if row else 0


def add_usage_minutes(db: Session, family_id: str, minutes: int) -> int:
    date_str = today_local_date()
    row = db.scalar(
        select(DailyUsage).where(
            DailyUsage.family_id == family_id,
            DailyUsage.local_date == date_str,
        )
    )
    if row is None:
        row = DailyUsage(family_id=family_id, local_date=date_str, used_minutes=minutes)
        db.add(row)
    else:
        row.used_minutes += minutes
    db.flush()
    return row.used_minutes


def ensure_quota(db: Session, family: Family) -> None:
    controls = family.controls
    if controls is None:
        return
    used = get_used_today(db, family.id)
    if used >= controls.daily_limit_min:
        raise ApiError(
            status_code=429,
            code="daily_limit_reached",
            message="今天的星星要睡觉啦，每日陪伴时长已用完（睡前哄睡不受限制哦）。",
        )


def log_interaction(
    db: Session,
    family_id: str,
    *,
    log_type: str,
    detail: str,
    mood: str = "情绪平稳",
) -> InteractionLog:
    row = InteractionLog(family_id=family_id, type=log_type, detail=detail, mood=mood)
    db.add(row)
    db.flush()
    return row


def bootstrap_family(
    db: Session,
    device_id: str,
    *,
    child_name: str | None = None,
    child_age: int | None = None,
) -> Family:
    family = db.scalar(select(Family).where(Family.device_id == device_id))
    if family is not None:
        return family

    family = Family(device_id=device_id)
    db.add(family)
    db.flush()

    child = Child(
        family_id=family.id,
        name=child_name or "小橙子",
        age=child_age if child_age is not None else 4,
        stars_count=18,
    )
    db.add(child)

    controls = ParentControls(
        family_id=family.id,
        daily_limit_min=45,
        bedtime_start="20:30",
        sleep_lock_time="21:30",
        age_group="4-6",
        eye_protection=True,
        filter_scary=True,
        review_new_stories=False,
        day_theme="moonlit",
    )
    db.add(controls)

    v_mom = Voice(
        family_id=family.id,
        name="妈妈的声音",
        role="妈妈",
        style="温柔哄睡",
        emoji="👩",
        status="ready",
        is_default=True,
        sample_text="宝贝别怕，妈妈的声音一直陪着你慢慢进入梦乡。",
    )
    v_dad = Voice(
        family_id=family.id,
        name="爸爸的声音",
        role="爸爸",
        style="幽默冒险",
        emoji="👨",
        status="ready",
        is_default=False,
        sample_text=f"{child.name}出发咯！今天爸爸带你坐着小火箭去看月亮！",
    )
    v_grandma = Voice(
        family_id=family.id,
        name="奶奶的声音",
        role="奶奶",
        style="暖心童谣",
        emoji="👵",
        status="ready",
        is_default=False,
        sample_text="摇啊摇，摇到外婆桥，乖宝宝闭上眼睛睡大觉。",
    )
    db.add_all([v_mom, v_dad, v_grandma])
    db.flush()

    fs1 = FamilyStory(
        family_id=family.id,
        title="周末去动物园看长颈鹿",
        summary=f"爸爸妈妈带{child.name}认识了爱吃嫩树叶的长颈鹿「小高」。",
        content=(
            f"星期天下午，阳光像蜂蜜一样洒在动物园的小路上。{child.name}穿着最喜欢的黄色背带裤，"
            "拉着爸爸妈妈的手，远远就看见了一位脖子长长的新朋友——长颈鹿小高。"
            "妈妈轻声说：『你看，小高正低着头向你打招呼呢。』"
        ),
        voice_id=v_mom.id,
        photo_url="/api/v1/media/seed/zoo.jpg",
        illustration_url="/api/v1/media/seed/zoo.jpg",
        voice_note_url=None,
    )
    fs2 = FamilyStory(
        family_id=family.id,
        title=f"{child.name}的四岁生日蜡烛",
        summary="吹灭四根小蜡烛的那一刻，许下了想要飞去星星上的愿望。",
        content=(
            f"客厅的灯轻轻关上了，蛋糕上亮起四朵暖暖的小火苗。爸爸抱着{child.name}一起数"
            f"『一、二、三』，{child.name}鼓起圆圆的腮帮子，呼——一下子吹灭了所有蜡烛，"
            "屋子里响起爸爸妈妈温柔的掌声。"
        ),
        voice_id=v_dad.id,
        photo_url="/api/v1/media/seed/moonlit.jpg",
        illustration_url="/api/v1/media/seed/moonlit.jpg",
        voice_note_url=None,
    )
    db.add_all([fs1, fs2])
    db.flush()

    db.add(
        Favorite(
            family_id=family.id,
            kind="familyStory",
            ref_id=fs1.id,
            title=fs1.title,
            voice_name=v_mom.name,
        )
    )
    db.add_all(
        [
            InteractionLog(
                family_id=family.id,
                type="bedtime",
                detail="用「妈妈的声音」收听《月亮邮差的小恐龙》",
                mood="情绪平稳",
            ),
            InteractionLog(
                family_id=family.id,
                type="chat",
                detail="提问：「为什么月亮会跟着我走？」",
                mood="好奇探索",
            ),
            InteractionLog(
                family_id=family.id,
                type="familyStory",
                detail="回听《周末去动物园看长颈鹿》",
                mood="开心愉悦",
            ),
        ]
    )

    db.commit()
    db.refresh(family)
    return family


def get_primary_child(db: Session, family: Family) -> Child:
    child = db.scalar(select(Child).where(Child.family_id == family.id).limit(1))
    if child is None:
        raise ApiError(404, "child_not_found", "未找到孩子档案，请先调用 bootstrap。")
    return child


def build_controls_out(db: Session, family: Family) -> ControlsOut:
    c = family.controls
    return ControlsOut(
        daily_limit_min=c.daily_limit_min,
        used_today_min=get_used_today(db, family.id),
        bedtime_start=c.bedtime_start,
        sleep_lock_time=c.sleep_lock_time,
        age_group=c.age_group,
        eye_protection=c.eye_protection,
        filter_scary=c.filter_scary,
        review_new_stories=c.review_new_stories,
        day_theme=c.day_theme,
    )


def build_snapshot(db: Session, family: Family) -> SnapshotOut:
    child = get_primary_child(db, family)
    voices = list(
        db.scalars(
            select(Voice).where(Voice.family_id == family.id).order_by(Voice.created_at.asc())
        )
    )
    family_stories = list(
        db.scalars(
            select(FamilyStory)
            .where(FamilyStory.family_id == family.id)
            .order_by(desc(FamilyStory.created_at))
        )
    )
    favorites = list(
        db.scalars(
            select(Favorite)
            .where(Favorite.family_id == family.id)
            .order_by(desc(Favorite.created_at))
        )
    )
    logs = list(
        db.scalars(
            select(InteractionLog)
            .where(InteractionLog.family_id == family.id)
            .order_by(desc(InteractionLog.at))
            .limit(50)
        )
    )
    return SnapshotOut(
        child=ChildOut.model_validate(child),
        voices=[VoiceOut.model_validate(v) for v in voices],
        controls=build_controls_out(db, family),
        family_stories=[FamilyStoryOut.model_validate(fs) for fs in family_stories],
        favorites=[FavoriteOut.model_validate(fav) for fav in favorites],
        logs=[InteractionLogOut.model_validate(lg) for lg in logs],
    )

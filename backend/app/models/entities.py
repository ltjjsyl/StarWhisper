import uuid
from datetime import UTC, datetime

from sqlalchemy import Boolean, DateTime, ForeignKey, Integer, String, Text, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db import Base


def gen_id(prefix: str) -> str:
    return f"{prefix}_{uuid.uuid4().hex[:12]}"


def utcnow() -> datetime:
    return datetime.now(UTC)


class Family(Base):
    __tablename__ = "families"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=lambda: gen_id("fam"))
    device_id: Mapped[str] = mapped_column(String(128), unique=True, index=True, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, nullable=False)

    children: Mapped[list["Child"]] = relationship(back_populates="family", cascade="all, delete-orphan")
    voices: Mapped[list["Voice"]] = relationship(back_populates="family", cascade="all, delete-orphan")
    controls: Mapped["ParentControls"] = relationship(
        back_populates="family", uselist=False, cascade="all, delete-orphan"
    )
    stories: Mapped[list["Story"]] = relationship(back_populates="family", cascade="all, delete-orphan")
    family_stories: Mapped[list["FamilyStory"]] = relationship(
        back_populates="family", cascade="all, delete-orphan"
    )
    favorites: Mapped[list["Favorite"]] = relationship(back_populates="family", cascade="all, delete-orphan")
    logs: Mapped[list["InteractionLog"]] = relationship(back_populates="family", cascade="all, delete-orphan")


class Child(Base):
    __tablename__ = "children"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=lambda: gen_id("ch"))
    family_id: Mapped[str] = mapped_column(ForeignKey("families.id", ondelete="CASCADE"), index=True)
    name: Mapped[str] = mapped_column(String(64), default="小橙子", nullable=False)
    age: Mapped[int] = mapped_column(Integer, default=4, nullable=False)
    stars_count: Mapped[int] = mapped_column(Integer, default=18, nullable=False)

    family: Mapped["Family"] = relationship(back_populates="children")


class Voice(Base):
    __tablename__ = "voices"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=lambda: gen_id("v"))
    family_id: Mapped[str] = mapped_column(ForeignKey("families.id", ondelete="CASCADE"), index=True)
    name: Mapped[str] = mapped_column(String(64), nullable=False)
    role: Mapped[str] = mapped_column(String(32), nullable=False)
    style: Mapped[str] = mapped_column(String(32), nullable=False)
    emoji: Mapped[str] = mapped_column(String(16), default="🎙️", nullable=False)
    status: Mapped[str] = mapped_column(String(16), default="ready", nullable=False)
    is_default: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, nullable=False)
    consent_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, nullable=False)
    consent_phrase: Mapped[str | None] = mapped_column(Text, nullable=True)
    sample_text: Mapped[str] = mapped_column(Text, default="", nullable=False)
    sample_dir: Mapped[str | None] = mapped_column(String(512), nullable=True)
    provider_name: Mapped[str] = mapped_column(String(64), default="mock", nullable=False)
    provider_voice_id: Mapped[str | None] = mapped_column(String(256), nullable=True)

    family: Mapped["Family"] = relationship(back_populates="voices")


class ConsentPhrase(Base):
    __tablename__ = "consent_phrases"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=lambda: gen_id("cp"))
    family_id: Mapped[str] = mapped_column(ForeignKey("families.id", ondelete="CASCADE"), index=True)
    phrase: Mapped[str] = mapped_column(Text, nullable=False)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    used: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)


class Story(Base):
    __tablename__ = "stories"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=lambda: gen_id("st"))
    family_id: Mapped[str] = mapped_column(ForeignKey("families.id", ondelete="CASCADE"), index=True)
    child_id: Mapped[str] = mapped_column(ForeignKey("children.id", ondelete="CASCADE"), index=True)
    title: Mapped[str] = mapped_column(String(128), nullable=False)
    body: Mapped[str] = mapped_column(Text, nullable=False)
    hero: Mapped[str] = mapped_column(String(32), nullable=False)
    mood: Mapped[str] = mapped_column(String(32), nullable=False)
    voice_id: Mapped[str] = mapped_column(String(32), nullable=False)
    age_group: Mapped[str] = mapped_column(String(16), nullable=False)
    review_status: Mapped[str] = mapped_column(String(16), default="approved", nullable=False)
    audio_url: Mapped[str | None] = mapped_column(String(512), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, nullable=False)

    family: Mapped["Family"] = relationship(back_populates="stories")


class FamilyStory(Base):
    __tablename__ = "family_stories"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=lambda: gen_id("fs"))
    family_id: Mapped[str] = mapped_column(ForeignKey("families.id", ondelete="CASCADE"), index=True)
    title: Mapped[str] = mapped_column(String(128), nullable=False)
    summary: Mapped[str] = mapped_column(Text, nullable=False)
    content: Mapped[str] = mapped_column(Text, nullable=False)
    voice_id: Mapped[str] = mapped_column(String(32), nullable=False)
    photo_url: Mapped[str] = mapped_column(String(512), nullable=False)
    illustration_url: Mapped[str] = mapped_column(String(512), nullable=False)
    voice_note_url: Mapped[str | None] = mapped_column(String(512), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, nullable=False)

    family: Mapped["Family"] = relationship(back_populates="family_stories")


class ParentControls(Base):
    __tablename__ = "parent_controls"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=lambda: gen_id("ctl"))
    family_id: Mapped[str] = mapped_column(ForeignKey("families.id", ondelete="CASCADE"), unique=True)
    daily_limit_min: Mapped[int] = mapped_column(Integer, default=45, nullable=False)
    bedtime_start: Mapped[str] = mapped_column(String(8), default="20:30", nullable=False)
    sleep_lock_time: Mapped[str] = mapped_column(String(8), default="21:30", nullable=False)
    age_group: Mapped[str] = mapped_column(String(16), default="4-6", nullable=False)
    eye_protection: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    filter_scary: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    review_new_stories: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    day_theme: Mapped[str] = mapped_column(String(16), default="moonlit", nullable=False)

    family: Mapped["Family"] = relationship(back_populates="controls")


class DailyUsage(Base):
    __tablename__ = "daily_usage"
    __table_args__ = (UniqueConstraint("family_id", "local_date", name="uq_family_date"),)

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=lambda: gen_id("use"))
    family_id: Mapped[str] = mapped_column(ForeignKey("families.id", ondelete="CASCADE"), index=True)
    local_date: Mapped[str] = mapped_column(String(16), nullable=False)
    used_minutes: Mapped[int] = mapped_column(Integer, default=0, nullable=False)


class Favorite(Base):
    __tablename__ = "favorites"
    __table_args__ = (UniqueConstraint("family_id", "kind", "ref_id", name="uq_fav_ref"),)

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=lambda: gen_id("fav"))
    family_id: Mapped[str] = mapped_column(ForeignKey("families.id", ondelete="CASCADE"), index=True)
    kind: Mapped[str] = mapped_column(String(32), nullable=False)
    ref_id: Mapped[str] = mapped_column(String(32), nullable=False)
    title: Mapped[str] = mapped_column(String(128), nullable=False)
    voice_name: Mapped[str] = mapped_column(String(64), nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, nullable=False)

    family: Mapped["Family"] = relationship(back_populates="favorites")


class InteractionLog(Base):
    __tablename__ = "interaction_logs"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=lambda: gen_id("log"))
    family_id: Mapped[str] = mapped_column(ForeignKey("families.id", ondelete="CASCADE"), index=True)
    at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, nullable=False)
    type: Mapped[str] = mapped_column(String(32), nullable=False)
    detail: Mapped[str] = mapped_column(Text, nullable=False)
    mood: Mapped[str] = mapped_column(String(32), default="情绪平稳", nullable=False)

    family: Mapped["Family"] = relationship(back_populates="logs")


class Job(Base):
    __tablename__ = "jobs"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=lambda: gen_id("job"))
    family_id: Mapped[str] = mapped_column(ForeignKey("families.id", ondelete="CASCADE"), index=True)
    kind: Mapped[str] = mapped_column(String(32), nullable=False)
    status: Mapped[str] = mapped_column(String(16), default="queued", nullable=False)
    result_id: Mapped[str | None] = mapped_column(String(32), nullable=True)
    error: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, nullable=False)

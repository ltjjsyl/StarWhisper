from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field
from pydantic.alias_generators import to_camel


class CamelModel(BaseModel):
    model_config = ConfigDict(
        alias_generator=to_camel,
        populate_by_name=True,
        from_attributes=True,
    )


AgeGroup = Literal["2-4", "4-6", "6-8"]
ThemeName = Literal["moonlit", "plush", "nordic"]
VoiceRole = Literal["妈妈", "爸爸", "爷爷", "奶奶", "外公", "外婆", "其他"]
VoiceStatus = Literal["processing", "ready", "failed"]
ReviewStatus = Literal["approved", "pending", "rejected"]
JobStatus = Literal["queued", "running", "succeeded", "failed"]
JobKind = Literal["voiceClone", "familyStory"]
LogType = Literal["bedtime", "story", "chat", "familyStory", "voice", "control"]
HeroName = Literal["小恐龙", "小兔子", "宇航员", "小猫咪"]
MoodName = Literal["开心", "想抱抱", "好奇", "困困的"]
FavoriteKind = Literal["story", "familyStory"]
UsageFeature = Literal["story", "chat", "familyStory"]


class ErrorDetail(CamelModel):
    code: str
    message: str


class ErrorResponse(CamelModel):
    error: ErrorDetail


class HealthOut(CamelModel):
    status: str
    provider: str


class BootstrapIn(CamelModel):
    child_name: str | None = Field(default=None, min_length=1, max_length=32)
    child_age: int | None = Field(default=None, ge=2, le=8)


class ChildOut(CamelModel):
    id: str
    name: str
    age: int
    stars_count: int


class ChildPatchIn(CamelModel):
    name: str | None = Field(default=None, min_length=1, max_length=32)
    age: int | None = Field(default=None, ge=2, le=8)


class VoiceOut(CamelModel):
    id: str
    name: str
    role: str
    style: str
    emoji: str
    status: VoiceStatus
    is_default: bool
    created_at: datetime
    consent_at: datetime
    sample_text: str
    provider_name: str = "mock"


class VoicePatchIn(CamelModel):
    is_default: bool


class SynthesizeIn(CamelModel):
    text: str = Field(min_length=1, max_length=2000)
    style: str | None = None


class SynthesizeOut(CamelModel):
    audio_url: str | None = None
    provider_name: str


class ConsentPhraseOut(CamelModel):
    phrase_id: str
    phrase: str
    expires_at: datetime


class StoryGenerateIn(CamelModel):
    hero: HeroName
    mood: MoodName
    voice_id: str


class StoryOut(CamelModel):
    id: str
    title: str
    body: str
    hero: str
    mood: str
    voice_id: str
    age_group: str
    review_status: ReviewStatus
    audio_url: str | None = None
    created_at: datetime
    is_favorite: bool = False


class StoryReviewIn(CamelModel):
    approve: bool


class FamilyStoryOut(CamelModel):
    id: str
    title: str
    summary: str
    content: str
    voice_id: str
    photo_url: str
    illustration_url: str
    voice_note_url: str | None = None
    created_at: datetime


class ControlsOut(CamelModel):
    daily_limit_min: int
    used_today_min: int
    bedtime_start: str
    sleep_lock_time: str
    age_group: AgeGroup
    eye_protection: bool
    filter_scary: bool
    review_new_stories: bool
    day_theme: ThemeName


class ControlsUpdateIn(CamelModel):
    daily_limit_min: int | None = Field(default=None, ge=15, le=120)
    bedtime_start: str | None = Field(default=None, pattern=r"^\d{2}:\d{2}$")
    sleep_lock_time: str | None = Field(default=None, pattern=r"^\d{2}:\d{2}$")
    age_group: AgeGroup | None = None
    eye_protection: bool | None = None
    filter_scary: bool | None = None
    review_new_stories: bool | None = None
    day_theme: ThemeName | None = None


class UsageIn(CamelModel):
    minutes: int = Field(ge=1, le=180)
    feature: UsageFeature


class FavoriteOut(CamelModel):
    id: str
    kind: FavoriteKind
    ref_id: str
    title: str
    voice_name: str
    created_at: datetime


class FavoriteResultOut(CamelModel):
    favorite: FavoriteOut
    child: ChildOut


class ChatTurnIn(CamelModel):
    text: str = Field(min_length=1, max_length=500)
    context: Literal["chat", "goodnight"] = "chat"


class ChatTurnOut(CamelModel):
    reply: str
    mood: str
    safe: bool
    child: ChildOut


class InteractionLogIn(CamelModel):
    type: LogType
    detail: str = Field(min_length=1, max_length=500)
    mood: str = Field(default="情绪平稳", max_length=32)


class InteractionLogOut(CamelModel):
    id: str
    at: datetime
    type: str
    detail: str
    mood: str


class JobOut(CamelModel):
    id: str
    kind: JobKind
    status: JobStatus
    result_id: str | None = None
    error: str | None = None


class SnapshotOut(CamelModel):
    child: ChildOut
    voices: list[VoiceOut]
    controls: ControlsOut
    family_stories: list[FamilyStoryOut]
    favorites: list[FavoriteOut]
    logs: list[InteractionLogOut]

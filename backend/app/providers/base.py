from dataclasses import dataclass, field
from typing import Protocol


@dataclass
class GeneratedStory:
    title: str
    body: str


@dataclass
class ChatReply:
    reply: str
    mood: str


@dataclass
class GeneratedFamilyStory:
    title: str
    summary: str
    content: str


@dataclass
class VoiceCloneRequest:
    voice_id: str
    role: str
    style: str
    sample_paths: list[str]
    sample_texts: list[str] = field(default_factory=list)
    consent_audio_path: str | None = None


@dataclass
class VoiceCloneResult:
    provider_name: str
    provider_voice_id: str
    metadata: dict[str, str] = field(default_factory=dict)


@dataclass
class SynthesizeResult:
    audio_url: str | None
    content_type: str = "audio/wav"


class LLMProvider(Protocol):
    def generate_story(
        self,
        *,
        hero: str,
        mood: str,
        age_group: str,
        child_name: str,
        voice_role: str,
        seed: int | None = None,
    ) -> GeneratedStory: ...

    def chat_reply(
        self,
        *,
        text: str,
        context: str,
        child_name: str,
        voice_role: str,
    ) -> ChatReply: ...

    def generate_family_story(
        self,
        *,
        topic: str,
        child_name: str,
        voice_role: str,
    ) -> GeneratedFamilyStory: ...


class ASRProvider(Protocol):
    def transcribe(self, audio_bytes: bytes, language: str = "zh-CN") -> str: ...


class VoiceAdapter(Protocol):
    """Unified middleware interface for voice cloning + synthesis + deletion.

    Swap between Mock, cloud APIs (Volcengine / CosyVoice / ElevenLabs),
    or self-hosted local inference (Fish Speech / CosyVoice / GPT-SoVITS)
    by implementing this single Protocol and registering it in registry.py.
    """

    name: str

    def clone_voice(self, req: VoiceCloneRequest) -> VoiceCloneResult: ...

    def synthesize(
        self,
        *,
        text: str,
        provider_voice_id: str,
        style: str = "",
    ) -> SynthesizeResult | None: ...

    def delete_voice(self, provider_voice_id: str) -> None: ...


class ImageProvider(Protocol):
    def stylize_illustration(self, photo_url: str, topic: str) -> str: ...

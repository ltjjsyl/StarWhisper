from dataclasses import dataclass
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


class TTSProvider(Protocol):
    def synthesize(self, text: str, voice_id: str) -> str | None: ...


class VoiceCloneProvider(Protocol):
    def clone_voice(self, role: str, style: str, sample_paths: list[str]) -> str: ...


class ImageProvider(Protocol):
    def stylize_illustration(self, photo_url: str, topic: str) -> str: ...

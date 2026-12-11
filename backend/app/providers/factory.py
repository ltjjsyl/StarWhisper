from dataclasses import dataclass

from app.config import settings
from app.providers.base import (
    ASRProvider,
    ImageProvider,
    LLMProvider,
    TTSProvider,
    VoiceCloneProvider,
)
from app.providers.mock.impl import (
    MockASRProvider,
    MockImageProvider,
    MockLLMProvider,
    MockTTSProvider,
    MockVoiceCloneProvider,
)


@dataclass(frozen=True)
class ProviderBundle:
    llm: LLMProvider
    asr: ASRProvider
    tts: TTSProvider
    voice_clone: VoiceCloneProvider
    image: ImageProvider


def get_providers() -> ProviderBundle:
    if settings.ai_provider == "mock":
        return ProviderBundle(
            llm=MockLLMProvider(),
            asr=MockASRProvider(),
            tts=MockTTSProvider(),
            voice_clone=MockVoiceCloneProvider(),
            image=MockImageProvider(),
        )
    raise NotImplementedError(
        f"AI provider '{settings.ai_provider}' is not implemented in Phase 1. "
        "Set AI_PROVIDER=mock, or implement real providers in app/providers/real/."
    )

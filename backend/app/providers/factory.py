from dataclasses import dataclass

from app.config import settings
from app.providers.base import (
    ASRProvider,
    ImageProvider,
    LLMProvider,
    VoiceAdapter,
)
from app.providers.mock.impl import (
    MockASRProvider,
    MockImageProvider,
    MockLLMProvider,
)
from app.providers.registry import get_voice_adapter


@dataclass(frozen=True)
class ProviderBundle:
    llm: LLMProvider
    asr: ASRProvider
    voice: VoiceAdapter
    image: ImageProvider


def get_providers() -> ProviderBundle:
    llm_name = settings.effective_llm_provider
    asr_name = settings.effective_asr_provider
    image_name = settings.effective_image_provider
    voice_name = settings.effective_voice_provider

    if llm_name != "mock":
        raise NotImplementedError(f"LLM provider '{llm_name}' is not implemented yet.")
    if asr_name != "mock":
        raise NotImplementedError(f"ASR provider '{asr_name}' is not implemented yet.")
    if image_name != "mock":
        raise NotImplementedError(f"Image provider '{image_name}' is not implemented yet.")

    return ProviderBundle(
        llm=MockLLMProvider(),
        asr=MockASRProvider(),
        voice=get_voice_adapter(voice_name),
        image=MockImageProvider(),
    )

from collections.abc import Callable

from app.providers.base import VoiceAdapter
from app.providers.mock.impl import MockVoiceAdapter
from app.providers.voice.dashscope import DashScopeVoiceAdapter
from app.providers.voice.local_http import LocalHTTPVoiceAdapter

_VOICE_ADAPTERS: dict[str, Callable[[], VoiceAdapter]] = {
    "mock": MockVoiceAdapter,
    "local_http": LocalHTTPVoiceAdapter,
    "dashscope": DashScopeVoiceAdapter,
    "aliyun": DashScopeVoiceAdapter,
}


def register_voice_adapter(name: str, factory: Callable[[], VoiceAdapter]) -> None:
    """Register a custom cloud or local voice adapter without modifying business logic."""
    _VOICE_ADAPTERS[name] = factory


def get_voice_adapter(name: str) -> VoiceAdapter:
    factory = _VOICE_ADAPTERS.get(name)
    if factory is None:
        available = ", ".join(sorted(_VOICE_ADAPTERS))
        raise NotImplementedError(
            f"Voice adapter '{name}' is not registered. Available adapters: {available}. "
            "Implement VoiceAdapter and register it via register_voice_adapter()."
        )
    return factory()


def list_voice_adapters() -> list[str]:
    return sorted(_VOICE_ADAPTERS)

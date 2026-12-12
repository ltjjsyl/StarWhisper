from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    database_url: str = "sqlite:///./starwhisper.db"
    media_dir: str = "./media"

    # Global fallback provider; each capability can override independently.
    ai_provider: str = "mock"
    llm_provider: str | None = None
    voice_provider: str | None = None
    asr_provider: str | None = None
    image_provider: str | None = None

    # Local self-hosted voice cloning HTTP gateway (e.g. CosyVoice / Fish Speech / GPT-SoVITS)
    local_voice_base_url: str = "http://127.0.0.1:9880"
    local_voice_timeout: float = 30.0

    # Aliyun Model Studio (百炼 / DashScope) Qwen-Audio-TTS & CosyVoice
    dashscope_api_key: str = ""
    dashscope_workspace_id: str = ""
    dashscope_region: str = "cn-beijing"
    dashscope_base_url: str = ""
    dashscope_voice_model: str = "cosyvoice-v3-flash"
    dashscope_voice_prefix: str = "swvoice"
    dashscope_audio_format: str = "mp3"
    dashscope_sample_rate: int = 24000
    dashscope_enable_aigc_tag: bool = True
    dashscope_poll_interval: float = 1.0
    dashscope_poll_timeout: float = 60.0
    dashscope_timeout: float = 30.0

    mock_latency: float = 1.0
    timezone: str = "Asia/Shanghai"

    @property
    def effective_llm_provider(self) -> str:
        return self.llm_provider or self.ai_provider

    @property
    def effective_voice_provider(self) -> str:
        return self.voice_provider or self.ai_provider

    @property
    def effective_asr_provider(self) -> str:
        return self.asr_provider or self.ai_provider

    @property
    def effective_image_provider(self) -> str:
        return self.image_provider or self.ai_provider

    @property
    def media_path(self) -> Path:
        p = Path(self.media_dir)
        p.mkdir(parents=True, exist_ok=True)
        return p


settings = Settings()

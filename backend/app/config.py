from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    database_url: str = "sqlite:///./starwhisper.db"
    media_dir: str = "./media"
    ai_provider: str = "mock"
    mock_latency: float = 1.0
    timezone: str = "Asia/Shanghai"

    @property
    def media_path(self) -> Path:
        p = Path(self.media_dir)
        p.mkdir(parents=True, exist_ok=True)
        return p


settings = Settings()

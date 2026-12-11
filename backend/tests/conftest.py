from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

import app.db as db_module
from app.config import settings
from app.main import create_app


@pytest.fixture()
def client(tmp_path: Path, monkeypatch: pytest.MonkeyPatch):
    db_file = tmp_path / "test.db"
    media_dir = tmp_path / "media"
    media_dir.mkdir()

    monkeypatch.setattr(settings, "database_url", f"sqlite:///{db_file}")
    monkeypatch.setattr(settings, "media_dir", str(media_dir))
    monkeypatch.setattr(settings, "mock_latency", 0.0)

    test_engine = create_engine(
        f"sqlite:///{db_file}", connect_args={"check_same_thread": False}, future=True
    )
    TestSession = sessionmaker(bind=test_engine, autoflush=False, autocommit=False, expire_on_commit=False)

    monkeypatch.setattr(db_module, "engine", test_engine)
    monkeypatch.setattr(db_module, "SessionLocal", TestSession)
    # Also patch SessionLocal imported directly in background task modules
    import app.api.v1.family_stories as fs_mod
    import app.api.v1.voices as voices_mod

    monkeypatch.setattr(voices_mod, "SessionLocal", TestSession)
    monkeypatch.setattr(fs_mod, "SessionLocal", TestSession)

    app = create_app()
    with TestClient(app) as tc:
        yield tc

    test_engine.dispose()

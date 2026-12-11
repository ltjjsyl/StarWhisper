from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api.v1 import controls, family, family_stories, stories, voices
from app.db import init_db
from app.errors import register_exception_handlers


@asynccontextmanager
async def lifespan(_: FastAPI):
    init_db()
    yield


def create_app() -> FastAPI:
    app = FastAPI(
        title="晚安星语 · StarWhisper API",
        version="1.0.0",
        description="iOS 原生 AI 儿童家庭语音陪伴 App 后端服务（第一期 Mock AI Provider）。",
        lifespan=lifespan,
    )
    app.add_middleware(
        CORSMiddleware,
        allow_origins=["*"],
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )
    register_exception_handlers(app)

    prefix = "/api/v1"
    app.include_router(family.router, prefix=prefix)
    app.include_router(voices.router, prefix=prefix)
    app.include_router(stories.router, prefix=prefix)
    app.include_router(family_stories.router, prefix=prefix)
    app.include_router(controls.router, prefix=prefix)
    return app


app = create_app()

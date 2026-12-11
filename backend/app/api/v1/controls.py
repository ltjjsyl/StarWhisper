from pathlib import Path

from fastapi import APIRouter, Depends, Query
from fastapi.responses import FileResponse
from sqlalchemy import desc, select
from sqlalchemy.orm import Session

from app.config import settings
from app.db import get_db
from app.deps import get_current_family
from app.errors import ApiError
from app.models.entities import Family, InteractionLog
from app.schemas.dto import (
    ControlsOut,
    ControlsUpdateIn,
    InteractionLogIn,
    InteractionLogOut,
    UsageIn,
)
from app.services.domain import add_usage_minutes, build_controls_out, log_interaction

router = APIRouter(tags=["Controls & Media"])

SEED_DIR = Path(__file__).resolve().parents[2] / "static" / "seed"


@router.get("/controls", response_model=ControlsOut, summary="获取家长控制配置")
def get_controls(
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> ControlsOut:
    return build_controls_out(db, family)


@router.put("/controls", response_model=ControlsOut, summary="更新家长控制配置")
def update_controls(
    body: ControlsUpdateIn,
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> ControlsOut:
    c = family.controls
    updates = body.model_dump(exclude_none=True)
    for k, v in updates.items():
        setattr(c, k, v)
    if updates:
        log_interaction(
            db,
            family.id,
            log_type="control",
            detail=f"更新家长控制设置：{', '.join(updates.keys())}",
            mood="情绪平稳",
        )
    db.commit()
    db.refresh(c)
    return build_controls_out(db, family)


@router.post("/usage", response_model=ControlsOut, summary="上报非哄睡功能使用时长")
def report_usage(
    body: UsageIn,
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> ControlsOut:
    add_usage_minutes(db, family.id, body.minutes)
    db.commit()
    return build_controls_out(db, family)


@router.get("/logs", response_model=list[InteractionLogOut], summary="查询互动记录")
def list_logs(
    log_type: str | None = Query(default=None, alias="type"),
    limit: int = Query(default=50, ge=1, le=200),
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> list[InteractionLogOut]:
    stmt = select(InteractionLog).where(InteractionLog.family_id == family.id)
    if log_type:
        stmt = stmt.where(InteractionLog.type == log_type)
    rows = list(db.scalars(stmt.order_by(desc(InteractionLog.at)).limit(limit)))
    return [InteractionLogOut.model_validate(r) for r in rows]


@router.post("/logs", response_model=InteractionLogOut, summary="上报客户端互动记录")
def create_log(
    body: InteractionLogIn,
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> InteractionLogOut:
    row = log_interaction(
        db,
        family.id,
        log_type=body.type,
        detail=body.detail,
        mood=body.mood,
    )
    db.commit()
    db.refresh(row)
    return InteractionLogOut.model_validate(row)


@router.get("/media/{file_path:path}", summary="获取媒体静态文件")
def get_media(file_path: str) -> FileResponse:
    if file_path.startswith("seed/"):
        rel = file_path.removeprefix("seed/")
        target = (SEED_DIR / rel).resolve()
        if SEED_DIR.resolve() not in target.parents or not target.is_file():
            raise ApiError(404, "media_not_found", "未找到对应媒体文件。")
        return FileResponse(target)

    base = settings.media_path.resolve()
    target = (base / file_path).resolve()
    if base not in target.parents or not target.is_file():
        raise ApiError(404, "media_not_found", "未找到对应媒体文件。")
    return FileResponse(target)

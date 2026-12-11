from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.config import settings
from app.db import get_db
from app.deps import get_current_family, require_device_id
from app.models.entities import Family
from app.schemas.dto import BootstrapIn, ChildOut, ChildPatchIn, HealthOut, SnapshotOut
from app.services.domain import bootstrap_family, build_snapshot, get_primary_child

router = APIRouter(tags=["Family"])


@router.get("/health", response_model=HealthOut, summary="健康检查")
def health() -> HealthOut:
    return HealthOut(status="ok", provider=settings.ai_provider)


@router.post("/bootstrap", response_model=SnapshotOut, summary="设备初始化与完整快照")
def bootstrap(
    body: BootstrapIn | None = None,
    device_id: str = Depends(require_device_id),
    db: Session = Depends(get_db),
) -> SnapshotOut:
    family = bootstrap_family(
        db,
        device_id,
        child_name=body.child_name if body else None,
        child_age=body.child_age if body else None,
    )
    return build_snapshot(db, family)


@router.patch("/child", response_model=ChildOut, summary="更新孩子信息")
def patch_child(
    body: ChildPatchIn,
    family: Family = Depends(get_current_family),
    db: Session = Depends(get_db),
) -> ChildOut:
    child = get_primary_child(db, family)
    if body.name is not None:
        child.name = body.name.strip()
    if body.age is not None:
        child.age = body.age
    db.commit()
    db.refresh(child)
    return ChildOut.model_validate(child)

from fastapi import Depends, Header
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db import get_db
from app.errors import ApiError
from app.models.entities import Family


def require_device_id(x_device_id: str | None = Header(default=None, alias="X-Device-Id")) -> str:
    if not x_device_id or not x_device_id.strip():
        raise ApiError(401, "missing_device_id", "缺少 X-Device-Id 请求头。")
    return x_device_id.strip()


def get_current_family(
    device_id: str = Depends(require_device_id),
    db: Session = Depends(get_db),
) -> Family:
    family = db.scalar(select(Family).where(Family.device_id == device_id))
    if family is None:
        raise ApiError(404, "family_not_found", "设备尚未初始化，请先调用 POST /api/v1/bootstrap。")
    return family

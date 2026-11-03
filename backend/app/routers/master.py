from typing import Annotated

from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.deps import get_db
from app.models.category import Category
from app.models.location import Location
from app.schemas.master import CategoryResponse, LocationResponse

router = APIRouter(tags=["Master"])


@router.get("/categories", response_model=list[CategoryResponse])
def get_categories(
    db: Annotated[Session, Depends(get_db)],
) -> list[CategoryResponse]:
    stmt = select(Category).order_by(Category.id.asc())
    categories = db.scalars(stmt).all()
    return [CategoryResponse.model_validate(c) for c in categories]


@router.get("/locations", response_model=list[LocationResponse])
def get_locations(
    db: Annotated[Session, Depends(get_db)],
) -> list[LocationResponse]:
    stmt = select(Location).order_by(Location.id.asc())
    locations = db.scalars(stmt).all()
    return [LocationResponse.model_validate(loc) for loc in locations]

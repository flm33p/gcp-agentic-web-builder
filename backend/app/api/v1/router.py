"""Aggregated v1 API router."""

from fastapi import APIRouter

from app.api.v1 import admin, gateways, public

api_v1_router = APIRouter(prefix="/api/v1")
api_v1_router.include_router(gateways.router)
api_v1_router.include_router(admin.router)
api_v1_router.include_router(admin.sync_router)
api_v1_router.include_router(admin.ops_alerts_router)
api_v1_router.include_router(public.router)

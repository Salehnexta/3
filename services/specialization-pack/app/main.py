"""Specialization Pack - Read-only domain configuration service."""

from contextlib import asynccontextmanager
from typing import AsyncGenerator

import structlog
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from prometheus_client import make_asgi_app

from app.api.v1 import health, pack
from app.core.logging_config import setup_logging

setup_logging()
logger = structlog.get_logger()


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncGenerator:
    """Application lifespan manager."""
    logger.info("starting_specialization_pack", version="1.0.0")
    yield
    logger.info("shutting_down_specialization_pack")


app = FastAPI(
    title="NAE Specialization Pack",
    description="Read-only domain configuration service",
    version="1.0.0",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

metrics_app = make_asgi_app()
app.mount("/metrics", metrics_app)

app.include_router(health.router, prefix="/health", tags=["health"])
app.include_router(pack.router, prefix="/api/v1", tags=["pack"])

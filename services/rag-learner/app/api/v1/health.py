"""Health check endpoints for RAG Learner."""

from datetime import datetime
from typing import Dict, Any

from fastapi import APIRouter, status
from pydantic import BaseModel


router = APIRouter()


class HealthResponse(BaseModel):
    """Health response model."""
    status: str
    service: str
    timestamp: datetime


@router.get("/", response_model=HealthResponse, status_code=status.HTTP_200_OK)
async def health_check() -> Dict[str, Any]:
    """Health check endpoint."""
    return {
        "status": "healthy",
        "service": "rag-learner",
        "timestamp": datetime.utcnow(),
    }

"""Knowledge ingestion endpoints."""

from typing import Optional

import structlog
from fastapi import APIRouter, status
from pydantic import BaseModel, Field, HttpUrl

router = APIRouter()
logger = structlog.get_logger()


class IngestRequest(BaseModel):
    """Ingest request model."""
    source: str = Field(..., description="Source identifier (arxiv, web, etc)")
    url: Optional[HttpUrl] = None
    content: Optional[str] = None
    title: str = Field(..., min_length=1)
    domain: str
    specialty: Optional[str] = None


class IngestResponse(BaseModel):
    """Ingest response model."""
    status: str
    doc_id: str
    chunks_created: int


@router.post("/ingest", response_model=IngestResponse, status_code=status.HTTP_202_ACCEPTED)
async def ingest_document(request: IngestRequest) -> IngestResponse:
    """
    Ingest document into knowledge base.

    Args:
        request: Document to ingest

    Returns:
        Ingestion status
    """
    logger.info(
        "ingest_requested",
        source=request.source,
        title=request.title,
        domain=request.domain,
    )

    # TODO: Implement actual ingestion pipeline
    return IngestResponse(
        status="accepted",
        doc_id="placeholder",
        chunks_created=0,
    )

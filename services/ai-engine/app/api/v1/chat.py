"""Chat API endpoints."""

from typing import Optional
from uuid import UUID
import time

import structlog
from fastapi import APIRouter, HTTPException, status, Request
from pydantic import BaseModel, Field, field_validator

from app.core.ai_service import ai_service, AIProcessingError
from app.core.config import settings

router = APIRouter()
logger = structlog.get_logger()

# Simple in-memory rate limiting (TODO: Move to Redis)
_rate_limits: dict = {}


def _check_rate_limit(user_id: str) -> bool:
    """Check if user is within rate limits."""
    current_time = int(time.time())
    window_start = current_time - 60  # 1 minute window

    if user_id not in _rate_limits:
        _rate_limits[user_id] = []

    # Clean old requests
    _rate_limits[user_id] = [
        req_time for req_time in _rate_limits[user_id]
        if req_time > window_start
    ]

    # Check limits
    if len(_rate_limits[user_id]) >= settings.RATE_LIMIT_PER_MINUTE:
        return False

    # Add current request
    _rate_limits[user_id].append(current_time)
    return True


class ChatRequest(BaseModel):
    """Chat request model with validation."""

    message: str = Field(..., min_length=1, max_length=10000, description="User message")
    conversation_id: Optional[UUID] = Field(None, description="Existing conversation ID")
    user_id: UUID = Field(..., description="User identifier")
    stream: bool = Field(default=False, description="Enable streaming response")


class ChatResponse(BaseModel):
    """Chat response model with comprehensive metadata."""

    conversation_id: UUID
    message_id: str  # Changed from UUID to str to handle various ID formats
    response: str
    model_used: str
    provider: str
    tokens_used: int
    cost_usd: float
    processing_time_seconds: float = Field(..., description="Total processing time")
    confidence: float = Field(..., description="Routing confidence score")
    routing_strategy: str = Field(..., description="Model selection strategy used")


@router.post("/chat", response_model=ChatResponse, status_code=status.HTTP_200_OK)
async def create_chat(request: ChatRequest) -> ChatResponse:
    """
    Process chat message and generate AI response.

    Args:
        request: Chat request with message and metadata

    Returns:
        AI-generated response with comprehensive metadata

    Raises:
        HTTPException: If processing fails or rate limit exceeded
    """
    # Check rate limits
    if not _check_rate_limit(str(request.user_id)):
        logger.warning(
            "rate_limit_exceeded",
            user_id=str(request.user_id),
            limit=settings.RATE_LIMIT_PER_MINUTE,
        )
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail=f"Rate limit exceeded. Maximum {settings.RATE_LIMIT_PER_MINUTE} requests per minute.",
        )

    logger.info(
        "chat_request_received",
        user_id=str(request.user_id),
        conversation_id=str(request.conversation_id) if request.conversation_id else None,
        message_length=len(request.message),
        stream=request.stream,
    )

    try:
        # Process chat through AI service
        result = await ai_service.process_chat(
            message=request.message,
            conversation_id=request.conversation_id,
            user_id=request.user_id,
            stream=request.stream,
        )

        # Convert result to response model
        response = ChatResponse(
            conversation_id=result["conversation_id"],
            message_id=result["message_id"],
            response=result["response"],
            model_used=result["model_used"],
            provider=result["provider"],
            tokens_used=result["tokens_used"],
            cost_usd=result["cost_usd"],
            processing_time_seconds=result["processing_time_seconds"],
            confidence=result["confidence"],
            routing_strategy=result["routing_strategy"],
        )

        logger.info(
            "chat_response_generated",
            conversation_id=str(response.conversation_id),
            message_id=response.message_id,
            model_used=response.model_used,
            provider=response.provider,
            tokens_used=response.tokens_used,
            cost_usd=response.cost_usd,
            processing_time_seconds=response.processing_time_seconds,
            confidence=response.confidence,
        )

        return response

    except AIProcessingError as exc:
        logger.error(
            "ai_processing_failed",
            user_id=str(request.user_id),
            conversation_id=str(request.conversation_id) if request.conversation_id else None,
            error=str(exc),
            exc_info=True,
        )
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"AI processing failed: {str(exc)}",
        ) from exc

    except Exception as exc:
        logger.error(
            "chat_processing_unexpected_error",
            user_id=str(request.user_id),
            conversation_id=str(request.conversation_id) if request.conversation_id else None,
            error=str(exc),
            exc_info=True,
        )
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Unexpected error during chat processing",
        ) from exc


@router.get("/conversations/{conversation_id}", status_code=status.HTTP_200_OK)
async def get_conversation(conversation_id: UUID) -> dict:
    """
    Retrieve conversation history.

    Args:
        conversation_id: Conversation identifier

    Returns:
        Conversation history with messages and metadata

    Raises:
        HTTPException: If conversation not found or retrieval fails
    """
    logger.info("conversation_retrieval_requested", conversation_id=str(conversation_id))

    try:
        conversation_data = await ai_service.get_conversation_history(conversation_id)

        logger.info(
            "conversation_retrieved",
            conversation_id=str(conversation_id),
            message_count=conversation_data["message_count"],
        )

        return conversation_data

    except AIProcessingError as exc:
        logger.error(
            "conversation_retrieval_failed",
            conversation_id=str(conversation_id),
            error=str(exc),
        )
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Conversation not found: {str(exc)}",
        ) from exc

    except Exception as exc:
        logger.error(
            "conversation_retrieval_unexpected_error",
            conversation_id=str(conversation_id),
            error=str(exc),
            exc_info=True,
        )
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to retrieve conversation",
        ) from exc

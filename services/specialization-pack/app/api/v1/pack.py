"""Specialization pack endpoints."""

import os
from typing import Dict, Any

import structlog
from fastapi import APIRouter, HTTPException, status
from pydantic import BaseModel

router = APIRouter()
logger = structlog.get_logger()


class PackInfo(BaseModel):
    """Pack information model."""
    name: str
    version: str
    domain: str
    description: str
    prompts_count: int
    policies_count: int


@router.get("/pack", response_model=PackInfo, status_code=status.HTTP_200_OK)
async def get_pack_info() -> PackInfo:
    """
    Get current specialization pack information.

    Returns:
        Pack metadata
    """
    pack_name = os.getenv("PACK_NAME", "vc-advisor")
    pack_version = os.getenv("PACK_VERSION", "1.0.0")

    logger.info("pack_info_requested", pack=pack_name, version=pack_version)

    # TODO: Load actual pack metadata
    return PackInfo(
        name=pack_name,
        version=pack_version,
        domain="venture_capital",
        description="Venture capital and startup analysis specialization",
        prompts_count=15,
        policies_count=8,
    )


@router.get("/pack/prompts/{prompt_id}", status_code=status.HTTP_200_OK)
async def get_prompt(prompt_id: str) -> Dict[str, Any]:
    """Get specific prompt from pack."""
    logger.info("prompt_requested", prompt_id=prompt_id)

    # TODO: Load from pack directory
    return {
        "prompt_id": prompt_id,
        "template": "Placeholder prompt template",
        "variables": [],
    }


@router.get("/pack/policies/{policy_id}", status_code=status.HTTP_200_OK)
async def get_policy(policy_id: str) -> Dict[str, Any]:
    """Get specific policy from pack."""
    logger.info("policy_requested", policy_id=policy_id)

    # TODO: Load from pack directory
    return {
        "policy_id": policy_id,
        "rules": [],
        "constraints": {},
    }


@router.get("/pack/rag-config", status_code=status.HTTP_200_OK)
async def get_rag_config() -> Dict[str, Any]:
    """Get RAG configuration from pack."""
    # TODO: Load from pack directory
    return {
        "chunk_size": 800,
        "chunk_overlap": 150,
        "allowed_sources": ["arxiv", "crunchbase", "news"],
        "embedding_model": "text-embedding-3-small",
        "top_k": 10,
        "similarity_threshold": 0.7,
    }

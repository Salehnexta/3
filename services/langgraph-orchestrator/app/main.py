from fastapi import FastAPI
from datetime import datetime
import structlog
from app.api.v1 import health, workflow

logger = structlog.get_logger()
app = FastAPI(title="LangGraph Orchestrator", version="1.0.0")

app.include_router(health.router, prefix="/api/v1", tags=["health"])
app.include_router(workflow.router, prefix="/api/v1/workflow", tags=["workflow"])

@app.get("/health")
async def health():
    return {"status": "healthy", "service": "orchestrator", "timestamp": datetime.utcnow().isoformat()}

@app.get("/metrics")
async def metrics():
    return {"status": "ok"}

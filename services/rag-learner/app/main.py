from fastapi import FastAPI
from datetime import datetime
import structlog

logger = structlog.get_logger()
app = FastAPI(title="RAG Learner", version="1.0.0")

@app.get("/health")
async def health():
    return {"status": "healthy", "service": "rag-learner", "timestamp": datetime.utcnow().isoformat()}

@app.get("/metrics")
async def metrics():
    return {"status": "ok"}

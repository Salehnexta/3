from fastapi import FastAPI
from datetime import datetime
import structlog

logger = structlog.get_logger()
app = FastAPI(title="Feedback Processor", version="1.0.0")

@app.get("/health")
async def health():
    return {"status": "healthy", "service": "feedback-processor", "timestamp": datetime.utcnow().isoformat()}

@app.post("/api/v1/feedback")
async def submit_feedback(rating: int, text: str = ""):
    return {"status": "received", "rating": rating}

@app.get("/metrics")
async def metrics():
    return {"status": "ok"}

from typing import Optional, Dict, Any
from pydantic import BaseModel
from fastapi import APIRouter

router = APIRouter()

class WorkflowStep(BaseModel):
    step_id: str
    action: str
    input: Dict[str, Any]
    output: Optional[Dict[str, Any]] = None
    status: str = "pending"

@router.post("/execute")
async def execute_workflow(workflow_id: str):
    return {"status": "queued", "workflow_id": workflow_id}

@router.post("/step")
async def execute_step(step: WorkflowStep):
    return {"status": "executed", "step_id": step.step_id}

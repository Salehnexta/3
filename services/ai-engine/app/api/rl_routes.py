"""API routes for RL system."""

from fastapi import APIRouter, HTTPException, BackgroundTasks
from pydantic import BaseModel
from typing import Dict, Any, Optional
import structlog

from app.rl.agent import PPOAgent
from app.rl.trainer import ParallelRLTrainer, CurriculumLearner
from app.rl.online_learner import OnlineLearner
from app.rl.synthetic_data import SyntheticDataGenerator

logger = structlog.get_logger()

router = APIRouter(prefix="/rl", tags=["reinforcement-learning"])

# Global instances
agent = PPOAgent()
online_learner = OnlineLearner(agent)
synthetic_generator = SyntheticDataGenerator()


class TrainingRequest(BaseModel):
    """Training request model."""
    num_workers: int = 10
    episodes_per_worker: int = 1000
    use_curriculum: bool = False


class ChatRequest(BaseModel):
    """Chat request with RL."""
    query: str
    user_id: str
    conversation_id: Optional[str] = None
    exploration_rate: float = 0.1


@router.post("/train")
async def start_training(request: TrainingRequest, background_tasks: BackgroundTasks):
    """Start RL training."""
    
    logger.info("starting_rl_training",
               num_workers=request.num_workers,
               episodes=request.episodes_per_worker * request.num_workers)
    
    if request.use_curriculum:
        # Curriculum learning
        curriculum = CurriculumLearner(agent)
        background_tasks.add_task(curriculum.train_with_curriculum)
        
        return {
            "status": "training_started",
            "mode": "curriculum",
            "estimated_duration_hours": 2
        }
    else:
        # Parallel training
        trainer = ParallelRLTrainer(
            num_workers=request.num_workers,
            episodes_per_worker=request.episodes_per_worker
        )
        background_tasks.add_task(trainer.train_parallel)
        
        return {
            "status": "training_started",
            "mode": "parallel",
            "total_episodes": request.num_workers * request.episodes_per_worker,
            "estimated_duration_hours": 1
        }


@router.post("/generate-data")
async def generate_synthetic_data(
    target_samples: int = 10000,
    background_tasks: BackgroundTasks = None
):
    """Generate synthetic training data."""
    
    logger.info("generating_synthetic_data", target_samples=target_samples)
    
    if background_tasks:
        background_tasks.add_task(
            synthetic_generator.generate_training_data,
            target_samples=target_samples
        )
        
        return {
            "status": "generation_started",
            "target_samples": target_samples,
            "estimated_duration_minutes": 30
        }
    else:
        data = await synthetic_generator.generate_training_data(target_samples)
        
        return {
            "status": "completed",
            "samples_generated": len(data)
        }


@router.post("/chat")
async def chat_with_rl(request: ChatRequest):
    """Process chat request using RL agent."""
    
    logger.info("processing_chat_with_rl",
               user_id=request.user_id,
               query_length=len(request.query))
    
    try:
        # Use online learner
        response = await online_learner.handle_request(
            query=request.query,
            user_profile={
                "user_id": request.user_id,
                "conversation_id": request.conversation_id,
                "expertise": 0.5,  # Would come from user profile
                "budget": 0.1
            },
            exploration_rate=request.exploration_rate
        )
        
        return {
            "status": "success",
            "response": response.get("response"),
            "metadata": response.get("learning_metadata"),
            "model_used": response.get("model_used"),
            "latency": response.get("processing_time_seconds")
        }
        
    except Exception as e:
        logger.error("chat_with_rl_failed", error=str(e), exc_info=True)
        raise HTTPException(status_code=500, detail=str(e))


@router.get("/stats")
async def get_rl_stats():
    """Get RL system statistics."""
    
    stats = online_learner.get_stats()
    
    return {
        "online_learning": stats,
        "agent": {
            "training_steps": agent.training_steps,
            "episode_rewards": agent.episode_rewards[-100:] if agent.episode_rewards else []
        },
        "synthetic_data": {
            "generated_count": synthetic_generator.generated_count
        }
    }


@router.post("/save-checkpoint")
async def save_checkpoint(checkpoint_name: str = "latest"):
    """Save agent checkpoint."""
    
    try:
        path = f"/app/checkpoints/{checkpoint_name}.pt"
        agent.save(path)
        
        return {
            "status": "saved",
            "path": path,
            "training_steps": agent.training_steps
        }
        
    except Exception as e:
        logger.error("checkpoint_save_failed", error=str(e))
        raise HTTPException(status_code=500, detail=str(e))


@router.post("/load-checkpoint")
async def load_checkpoint(checkpoint_name: str = "latest"):
    """Load agent checkpoint."""
    
    try:
        path = f"/app/checkpoints/{checkpoint_name}.pt"
        agent.load(path)
        
        return {
            "status": "loaded",
            "path": path,
            "training_steps": agent.training_steps
        }
        
    except Exception as e:
        logger.error("checkpoint_load_failed", error=str(e))
        raise HTTPException(status_code=500, detail=str(e))


@router.get("/health")
async def rl_health_check():
    """Health check for RL system."""
    
    return {
        "status": "healthy",
        "agent_initialized": agent is not None,
        "online_learner_active": online_learner is not None,
        "requests_processed": online_learner.requests_processed,
        "buffer_size": len(online_learner.replay_buffer)
    }

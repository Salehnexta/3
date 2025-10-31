"""Parallel RL Trainer for fast learning."""

import asyncio
from typing import Dict, Any, List
import numpy as np
import structlog
from concurrent.futures import ProcessPoolExecutor

from app.rl.environment import NAEEnvironment, State, Action
from app.rl.agent import PPOAgent

logger = structlog.get_logger()


class ParallelRLTrainer:
    """Parallel trainer for fast RL learning."""
    
    def __init__(
        self,
        num_workers: int = 10,
        episodes_per_worker: int = 1000,
        max_steps_per_episode: int = 10
    ):
        self.num_workers = num_workers
        self.episodes_per_worker = episodes_per_worker
        self.max_steps_per_episode = max_steps_per_episode
        
        # Shared agent (will be copied to workers)
        self.agent = PPOAgent()
        
        # Training stats
        self.total_episodes = 0
        self.best_reward = float('-inf')
        
        logger.info("parallel_trainer_initialized",
                   num_workers=num_workers,
                   total_episodes=num_workers * episodes_per_worker)
    
    async def train_parallel(self) -> Dict[str, Any]:
        """Train agent using parallel workers."""
        logger.info("starting_parallel_training")
        
        # Create tasks for each worker
        tasks = []
        for worker_id in range(self.num_workers):
            task = self._train_worker(worker_id)
            tasks.append(task)
        
        # Run all workers in parallel
        results = await asyncio.gather(*tasks)
        
        # Aggregate results
        all_trajectories = []
        total_reward = 0
        
        for worker_result in results:
            all_trajectories.extend(worker_result["trajectories"])
            total_reward += worker_result["total_reward"]
        
        # Train agent on all collected trajectories
        logger.info("training_on_collected_trajectories",
                   num_trajectories=len(all_trajectories))
        
        training_metrics = self.agent.train_step(self._format_trajectories(all_trajectories))
        
        self.total_episodes += self.num_workers * self.episodes_per_worker
        avg_reward = total_reward / (self.num_workers * self.episodes_per_worker)
        
        if avg_reward > self.best_reward:
            self.best_reward = avg_reward
            self.agent.save(f"/app/checkpoints/best_agent_{self.total_episodes}.pt")
        
        logger.info("parallel_training_completed",
                   total_episodes=self.total_episodes,
                   avg_reward=avg_reward,
                   best_reward=self.best_reward)
        
        return {
            "total_episodes": self.total_episodes,
            "avg_reward": avg_reward,
            "best_reward": self.best_reward,
            "training_metrics": training_metrics
        }
    
    async def _train_worker(self, worker_id: int) -> Dict[str, Any]:
        """Train single worker."""
        logger.info("worker_started", worker_id=worker_id)
        
        env = NAEEnvironment()
        trajectories = []
        total_reward = 0
        
        for episode in range(self.episodes_per_worker):
            # Reset environment
            state = env.reset(
                query=self._generate_sample_query(),
                user_profile=self._generate_sample_profile()
            )
            
            episode_trajectory = {
                "states": [],
                "actions": [],
                "log_probs": [],
                "rewards": [],
                "next_states": [],
                "dones": []
            }
            
            episode_reward = 0
            
            for step in range(self.max_steps_per_episode):
                # Select action
                action_idx, log_prob = self.agent.select_action(state)
                action = env.index_to_action(action_idx)
                
                # Simulate response and feedback
                response = await self._simulate_response(action, state)
                feedback = await self._simulate_feedback(response)
                
                # Step environment
                next_state, reward, done, info = await env.step(action, response, feedback)
                
                # Store transition
                episode_trajectory["states"].append(state.to_vector())
                episode_trajectory["actions"].append(action_idx)
                episode_trajectory["log_probs"].append(log_prob)
                episode_trajectory["rewards"].append(reward)
                episode_trajectory["next_states"].append(next_state.to_vector())
                episode_trajectory["dones"].append(done)
                
                episode_reward += reward
                state = next_state
                
                if done:
                    break
            
            trajectories.append(episode_trajectory)
            total_reward += episode_reward
            
            if episode % 100 == 0:
                logger.info("worker_progress",
                           worker_id=worker_id,
                           episode=episode,
                           avg_reward=total_reward / (episode + 1))
        
        logger.info("worker_completed",
                   worker_id=worker_id,
                   avg_reward=total_reward / self.episodes_per_worker)
        
        return {
            "worker_id": worker_id,
            "trajectories": trajectories,
            "total_reward": total_reward
        }
    
    def _format_trajectories(self, trajectories: List[Dict]) -> Dict[str, List]:
        """Format trajectories for training."""
        formatted = {
            "states": [],
            "actions": [],
            "log_probs": [],
            "rewards": [],
            "next_states": [],
            "dones": []
        }
        
        for traj in trajectories:
            for key in formatted.keys():
                formatted[key].extend(traj[key])
        
        return formatted
    
    def _generate_sample_query(self) -> str:
        """Generate sample query for training."""
        queries = [
            "What are the key trends in venture capital for 2024?",
            "Explain the difference between Series A and Series B funding",
            "How do I value a pre-revenue startup?",
            "What are the best practices for due diligence?",
            "Compare YC and Techstars accelerator programs"
        ]
        return np.random.choice(queries)
    
    def _generate_sample_profile(self) -> Dict[str, Any]:
        """Generate sample user profile."""
        return {
            "expertise": np.random.uniform(0.3, 0.9),
            "budget": np.random.uniform(0.05, 0.15),
            "history": []
        }
    
    async def _simulate_response(self, action: Action, state: State) -> Dict[str, Any]:
        """Simulate system response (for training)."""
        # Simulate response based on action
        base_latency = {
            "gpt-4": 3.0,
            "claude-3-opus": 2.5,
            "gemini-pro": 2.0,
            "gpt-3.5-turbo": 1.0
        }.get(action.model_selection, 2.0)
        
        base_cost = {
            "gpt-4": 0.03,
            "claude-3-opus": 0.025,
            "gemini-pro": 0.02,
            "gpt-3.5-turbo": 0.002
        }.get(action.model_selection, 0.01)
        
        # Add strategy overhead
        if action.strategy == "deep_research":
            base_latency *= action.max_hops
            base_cost *= action.max_hops
        elif action.strategy == "rag":
            base_latency += 1.0
            base_cost += 0.005
        
        # Quality depends on model and strategy
        quality_score = {
            "gpt-4": 0.9,
            "claude-3-opus": 0.85,
            "gemini-pro": 0.8,
            "gpt-3.5-turbo": 0.7
        }.get(action.model_selection, 0.75)
        
        if action.strategy == "deep_research":
            quality_score += 0.05
        elif action.strategy == "rag":
            quality_score += 0.03
        
        # Add noise
        quality_score += np.random.normal(0, 0.1)
        quality_score = np.clip(quality_score, 0.0, 1.0)
        
        return {
            "latency": base_latency + np.random.normal(0, 0.5),
            "cost": base_cost + np.random.normal(0, 0.005),
            "groundedness": quality_score,
            "coherence": quality_score + np.random.normal(0, 0.05),
            "relevance": quality_score + np.random.normal(0, 0.05),
            "has_valid_citations": action.strategy in ["rag", "deep_research"]
        }
    
    async def _simulate_feedback(self, response: Dict[str, Any]) -> Dict[str, Any]:
        """Simulate user feedback (for training)."""
        # Rating based on quality
        quality = (response["groundedness"] + response["coherence"] + response["relevance"]) / 3
        
        if quality > 0.8:
            rating = np.random.choice([4, 5], p=[0.3, 0.7])
        elif quality > 0.6:
            rating = np.random.choice([3, 4], p=[0.6, 0.4])
        elif quality > 0.4:
            rating = np.random.choice([2, 3], p=[0.7, 0.3])
        else:
            rating = np.random.choice([1, 2], p=[0.8, 0.2])
        
        # Implicit signals
        copied = rating >= 4 and np.random.random() < 0.6
        continued = rating >= 3 and np.random.random() < 0.7
        abandoned = rating <= 2 and np.random.random() < 0.8
        shared = rating == 5 and np.random.random() < 0.3
        
        return {
            "rating": rating,
            "quality_score": quality,
            "copied_response": copied,
            "continued_conversation": continued,
            "abandoned": abandoned,
            "shared_response": shared,
            "conversation_ended": abandoned or (rating >= 4 and np.random.random() < 0.3)
        }


class CurriculumLearner:
    """Curriculum learning for progressive difficulty."""
    
    DIFFICULTY_LEVELS = [
        "simple_qa",
        "rag_queries",
        "complex_analysis",
        "multi_hop",
        "adversarial"
    ]
    
    LEVEL_THRESHOLDS = {
        "simple_qa": 7.0,
        "rag_queries": 6.0,
        "complex_analysis": 5.0,
        "multi_hop": 4.0,
        "adversarial": 3.0
    }
    
    def __init__(self, agent: PPOAgent):
        self.agent = agent
        self.current_level = 0
        
    async def train_with_curriculum(self) -> Dict[str, Any]:
        """Train with curriculum learning."""
        results = {}
        
        for level_idx, level in enumerate(self.DIFFICULTY_LEVELS):
            logger.info("starting_curriculum_level", level=level)
            
            # Train on this level
            level_result = await self._train_level(level)
            results[level] = level_result
            
            # Check if mastered
            if level_result["avg_reward"] >= self.LEVEL_THRESHOLDS[level]:
                logger.info("level_mastered", level=level)
                self.current_level = level_idx + 1
            else:
                logger.warning("level_not_mastered", level=level)
                break
        
        return results
    
    async def _train_level(self, level: str) -> Dict[str, Any]:
        """Train on specific difficulty level."""
        trainer = ParallelRLTrainer(
            num_workers=5,
            episodes_per_worker=400
        )
        
        return await trainer.train_parallel()

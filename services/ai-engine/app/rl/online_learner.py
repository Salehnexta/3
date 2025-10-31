"""Online learning system for production deployment."""

import asyncio
from typing import Dict, Any, Optional
from collections import deque
import numpy as np
import structlog

from app.rl.environment import NAEEnvironment, State, Action
from app.rl.agent import PPOAgent

logger = structlog.get_logger()


class ReplayBuffer:
    """Experience replay buffer."""
    
    def __init__(self, max_size: int = 100000):
        self.buffer = deque(maxlen=max_size)
        self.max_size = max_size
    
    def add(self, state: np.ndarray, action: int, log_prob: float,
            reward: float, next_state: np.ndarray, done: bool):
        """Add experience to buffer."""
        self.buffer.append({
            "state": state,
            "action": action,
            "log_prob": log_prob,
            "reward": reward,
            "next_state": next_state,
            "done": done
        })
    
    def sample(self, batch_size: int) -> Dict[str, list]:
        """Sample batch from buffer."""
        indices = np.random.choice(len(self.buffer), batch_size, replace=False)
        
        batch = {
            "states": [],
            "actions": [],
            "log_probs": [],
            "rewards": [],
            "next_states": [],
            "dones": []
        }
        
        for idx in indices:
            exp = self.buffer[idx]
            batch["states"].append(exp["state"])
            batch["actions"].append(exp["action"])
            batch["log_probs"].append(exp["log_prob"])
            batch["rewards"].append(exp["reward"])
            batch["next_states"].append(exp["next_state"])
            batch["dones"].append(exp["done"])
        
        return batch
    
    def __len__(self) -> int:
        return len(self.buffer)


class OnlineLearner:
    """Online learning system for production."""
    
    def __init__(
        self,
        agent: PPOAgent,
        update_frequency: int = 100,
        batch_size: int = 64,
        buffer_size: int = 100000
    ):
        self.agent = agent
        self.env = NAEEnvironment()
        self.replay_buffer = ReplayBuffer(max_size=buffer_size)
        
        self.update_frequency = update_frequency
        self.batch_size = batch_size
        
        self.requests_processed = 0
        self.updates_performed = 0
        
        # Stats
        self.recent_rewards = deque(maxlen=1000)
        self.recent_latencies = deque(maxlen=1000)
        self.recent_costs = deque(maxlen=1000)
        
        logger.info("online_learner_initialized",
                   update_frequency=update_frequency,
                   batch_size=batch_size)
    
    async def handle_request(
        self,
        query: str,
        user_profile: Dict[str, Any],
        exploration_rate: float = 0.1
    ) -> Dict[str, Any]:
        """Handle request with online learning."""
        
        # Reset environment
        state = self.env.reset(query, user_profile)
        
        # Select action (with exploration)
        if np.random.random() < exploration_rate:
            # Explore: random action
            action_idx = np.random.randint(0, self.env.get_action_space_size())
            log_prob = 0.0
        else:
            # Exploit: use policy
            action_idx, log_prob = self.agent.select_action(state, deterministic=False)
        
        action = self.env.index_to_action(action_idx)
        
        # Execute action (actual system call)
        response = await self._execute_action(action, query, user_profile)
        
        # Collect immediate feedback
        feedback = await self._collect_immediate_feedback(response)
        
        # Step environment
        next_state, reward, done, info = await self.env.step(action, response, feedback)
        
        # Add to replay buffer
        self.replay_buffer.add(
            state=state.to_vector(),
            action=action_idx,
            log_prob=log_prob,
            reward=reward,
            next_state=next_state.to_vector(),
            done=done
        )
        
        # Update stats
        self.requests_processed += 1
        self.recent_rewards.append(reward)
        self.recent_latencies.append(response.get("latency", 0))
        self.recent_costs.append(response.get("cost", 0))
        
        # Periodic update
        if len(self.replay_buffer) >= self.batch_size and \
           self.requests_processed % self.update_frequency == 0:
            await self._perform_update()
        
        # Add learning metadata to response
        response["learning_metadata"] = {
            "action_selected": action.to_dict(),
            "reward": reward,
            "exploration": exploration_rate,
            "buffer_size": len(self.replay_buffer),
            "updates_performed": self.updates_performed
        }
        
        logger.info("request_handled",
                   requests_processed=self.requests_processed,
                   reward=reward,
                   avg_reward=np.mean(self.recent_rewards))
        
        return response
    
    async def _execute_action(
        self,
        action: Action,
        query: str,
        user_profile: Dict[str, Any]
    ) -> Dict[str, Any]:
        """Execute action in actual system."""
        # This would call the actual AI engine with the selected parameters
        # For now, placeholder
        
        from app.core.ai_service import AIService
        
        ai_service = AIService()
        
        # Execute with action parameters
        result = await ai_service.process_chat(
            message=query,
            conversation_id=user_profile.get("conversation_id"),
            user_id=user_profile.get("user_id"),
            stream=False
        )
        
        # Add quality metrics
        result["groundedness"] = await self._evaluate_groundedness(result)
        result["coherence"] = await self._evaluate_coherence(result)
        result["relevance"] = await self._evaluate_relevance(query, result)
        result["has_valid_citations"] = self._check_citations(result)
        
        return result
    
    async def _collect_immediate_feedback(self, response: Dict[str, Any]) -> Dict[str, Any]:
        """Collect immediate feedback (auto-evaluation + user signals)."""
        feedback = {
            "quality_score": (
                response.get("groundedness", 0) +
                response.get("coherence", 0) +
                response.get("relevance", 0)
            ) / 3
        }
        
        # Auto-rating based on quality
        quality = feedback["quality_score"]
        if quality > 0.8:
            feedback["rating"] = 4
        elif quality > 0.6:
            feedback["rating"] = 3
        elif quality > 0.4:
            feedback["rating"] = 2
        else:
            feedback["rating"] = 1
        
        # Implicit signals (would come from frontend)
        feedback["copied_response"] = False
        feedback["continued_conversation"] = False
        feedback["abandoned"] = False
        feedback["shared_response"] = False
        feedback["conversation_ended"] = False
        
        return feedback
    
    async def _perform_update(self):
        """Perform learning update."""
        logger.info("performing_online_update",
                   buffer_size=len(self.replay_buffer))
        
        # Sample batch
        batch = self.replay_buffer.sample(self.batch_size)
        
        # Train agent
        metrics = self.agent.train_step(batch)
        
        self.updates_performed += 1
        
        # Save checkpoint periodically
        if self.updates_performed % 10 == 0:
            self.agent.save(f"/app/checkpoints/online_agent_{self.updates_performed}.pt")
        
        logger.info("online_update_completed",
                   updates_performed=self.updates_performed,
                   **metrics)
    
    async def _evaluate_groundedness(self, response: Dict[str, Any]) -> float:
        """Evaluate if response is grounded in sources."""
        # Placeholder - would use actual evaluation model
        return np.random.uniform(0.6, 0.95)
    
    async def _evaluate_coherence(self, response: Dict[str, Any]) -> float:
        """Evaluate response coherence."""
        # Placeholder - would use actual evaluation model
        return np.random.uniform(0.7, 0.95)
    
    async def _evaluate_relevance(self, query: str, response: Dict[str, Any]) -> float:
        """Evaluate response relevance to query."""
        # Placeholder - would use actual evaluation model
        return np.random.uniform(0.65, 0.95)
    
    def _check_citations(self, response: Dict[str, Any]) -> bool:
        """Check if response has valid citations."""
        # Placeholder
        return True
    
    def get_stats(self) -> Dict[str, Any]:
        """Get learning statistics."""
        return {
            "requests_processed": self.requests_processed,
            "updates_performed": self.updates_performed,
            "buffer_size": len(self.replay_buffer),
            "avg_reward": np.mean(self.recent_rewards) if self.recent_rewards else 0,
            "avg_latency": np.mean(self.recent_latencies) if self.recent_latencies else 0,
            "avg_cost": np.mean(self.recent_costs) if self.recent_costs else 0
        }


class ThompsonSamplingExplorer:
    """Thompson Sampling for intelligent exploration."""
    
    def __init__(self, num_actions: int):
        # Beta distribution parameters for each action
        self.alpha = np.ones(num_actions)
        self.beta = np.ones(num_actions)
        self.num_actions = num_actions
    
    def select_action(self) -> int:
        """Select action using Thompson Sampling."""
        # Sample from each Beta distribution
        samples = np.random.beta(self.alpha, self.beta)
        
        # Select action with highest sample
        return int(np.argmax(samples))
    
    def update(self, action: int, reward: float):
        """Update distribution after observing reward."""
        if reward > 0:
            # Success
            self.alpha[action] += 1
        else:
            # Failure
            self.beta[action] += 1
    
    def get_stats(self) -> Dict[str, Any]:
        """Get exploration statistics."""
        means = self.alpha / (self.alpha + self.beta)
        
        return {
            "action_means": means.tolist(),
            "best_action": int(np.argmax(means)),
            "best_action_mean": float(np.max(means))
        }

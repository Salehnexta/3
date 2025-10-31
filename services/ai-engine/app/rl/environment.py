"""RL Environment for NAE-2 system."""

from typing import Dict, Any, List, Tuple, Optional
import numpy as np
from dataclasses import dataclass
import structlog

logger = structlog.get_logger()


@dataclass
class State:
    """Environment state representation."""
    query_embedding: np.ndarray  # 1536 dims from OpenAI
    conversation_history_embedding: np.ndarray  # 768 dims
    user_expertise_level: float  # 0.0-1.0
    query_complexity: float  # 0.0-1.0
    available_budget: float  # remaining cost budget
    current_latency: float  # current response time
    time_of_day: float  # 0.0-1.0 (normalized hour)
    
    def to_vector(self) -> np.ndarray:
        """Convert state to vector for neural network."""
        return np.concatenate([
            self.query_embedding,
            self.conversation_history_embedding,
            np.array([
                self.user_expertise_level,
                self.query_complexity,
                self.available_budget,
                self.current_latency,
                self.time_of_day
            ])
        ])


@dataclass
class Action:
    """Action space for the agent."""
    model_selection: str  # "gpt-4", "claude", "gemini", "gpt-3.5"
    strategy: str  # "simple", "rag", "deep_research"
    temperature: float  # 0.0-1.0
    max_tokens: int  # 256, 512, 1024, 2048
    rag_k: int  # 3, 5, 10
    max_hops: int  # 1, 3, 5
    
    def to_dict(self) -> Dict[str, Any]:
        """Convert action to dictionary."""
        return {
            "model_selection": self.model_selection,
            "strategy": self.strategy,
            "temperature": self.temperature,
            "max_tokens": self.max_tokens,
            "rag_k": self.rag_k,
            "max_hops": self.max_hops
        }


class NAEEnvironment:
    """RL Environment for NAE-2."""
    
    # Action space definitions
    MODELS = ["gpt-4", "claude-3-opus", "gemini-pro", "gpt-3.5-turbo"]
    STRATEGIES = ["simple", "rag", "deep_research"]
    TEMPERATURES = [0.0, 0.3, 0.7, 1.0]
    MAX_TOKENS = [256, 512, 1024, 2048]
    RAG_K = [3, 5, 10]
    MAX_HOPS = [1, 3, 5]
    
    def __init__(self):
        self.current_state: Optional[State] = None
        self.episode_step = 0
        self.max_steps = 10
        
    def reset(self, query: str, user_profile: Dict[str, Any]) -> State:
        """Reset environment for new episode."""
        self.episode_step = 0
        
        # Create initial state
        self.current_state = State(
            query_embedding=self._embed_query(query),
            conversation_history_embedding=self._embed_history(user_profile.get("history", [])),
            user_expertise_level=user_profile.get("expertise", 0.5),
            query_complexity=self._estimate_complexity(query),
            available_budget=user_profile.get("budget", 0.1),
            current_latency=0.0,
            time_of_day=self._get_normalized_time()
        )
        
        logger.info("environment_reset", query_complexity=self.current_state.query_complexity)
        return self.current_state
    
    async def step(self, action: Action, response: Dict[str, Any], 
                   feedback: Dict[str, Any]) -> Tuple[State, float, bool, Dict[str, Any]]:
        """Execute action and return next state, reward, done, info."""
        self.episode_step += 1
        
        # Calculate reward
        reward = self._calculate_reward(response, feedback)
        
        # Check if episode is done
        done = self.episode_step >= self.max_steps or feedback.get("conversation_ended", False)
        
        # Create next state
        next_state = State(
            query_embedding=self.current_state.query_embedding,
            conversation_history_embedding=self._update_history_embedding(response),
            user_expertise_level=self.current_state.user_expertise_level,
            query_complexity=self.current_state.query_complexity,
            available_budget=self.current_state.available_budget - response.get("cost", 0.0),
            current_latency=response.get("latency", 0.0),
            time_of_day=self._get_normalized_time()
        )
        
        # Info dict
        info = {
            "episode_step": self.episode_step,
            "total_cost": response.get("cost", 0.0),
            "latency": response.get("latency", 0.0),
            "quality_score": feedback.get("quality_score", 0.0)
        }
        
        self.current_state = next_state
        
        logger.info("environment_step", 
                   reward=reward, 
                   done=done, 
                   step=self.episode_step)
        
        return next_state, reward, done, info
    
    def _calculate_reward(self, response: Dict[str, Any], feedback: Dict[str, Any]) -> float:
        """Calculate reward based on response quality and feedback."""
        reward = 0.0
        
        # 1. User rating (most important)
        rating = feedback.get("rating", 0)
        if rating >= 4:
            reward += 10.0
        elif rating == 3:
            reward += 5.0
        elif rating <= 2:
            reward -= 10.0
        
        # 2. Latency (important)
        latency = response.get("latency", 0.0)
        if latency < 3.0:
            reward += 5.0
        elif latency > 10.0:
            reward -= 5.0
        elif latency > 15.0:
            reward -= 10.0
        
        # 3. Cost (important)
        cost = response.get("cost", 0.0)
        if cost < 0.01:
            reward += 3.0
        elif cost > 0.05:
            reward -= 3.0
        elif cost > 0.10:
            reward -= 5.0
        
        # 4. Groundedness (critical)
        groundedness = response.get("groundedness", 0.0)
        if groundedness > 0.8:
            reward += 5.0
        elif groundedness < 0.5:
            reward -= 10.0  # Heavy penalty for hallucination
        
        # 5. Citations (important)
        has_citations = response.get("has_valid_citations", False)
        if has_citations:
            reward += 3.0
        else:
            reward -= 2.0
        
        # 6. User engagement (implicit signals)
        if feedback.get("copied_response", False):
            reward += 2.0
        if feedback.get("continued_conversation", False):
            reward += 3.0
        if feedback.get("abandoned", False):
            reward -= 5.0
        if feedback.get("shared_response", False):
            reward += 5.0
        
        # 7. Coherence
        coherence = response.get("coherence", 0.0)
        if coherence > 0.8:
            reward += 2.0
        elif coherence < 0.5:
            reward -= 3.0
        
        # 8. Relevance
        relevance = response.get("relevance", 0.0)
        if relevance > 0.8:
            reward += 2.0
        elif relevance < 0.5:
            reward -= 5.0
        
        logger.debug("reward_calculated", 
                    reward=reward,
                    rating=rating,
                    latency=latency,
                    cost=cost,
                    groundedness=groundedness)
        
        return reward
    
    def _embed_query(self, query: str) -> np.ndarray:
        """Embed query using OpenAI embeddings."""
        # Placeholder - would use actual embedding model
        return np.random.randn(1536)
    
    def _embed_history(self, history: List[Dict[str, Any]]) -> np.ndarray:
        """Embed conversation history."""
        # Placeholder - would use actual embedding model
        return np.random.randn(768)
    
    def _update_history_embedding(self, response: Dict[str, Any]) -> np.ndarray:
        """Update history embedding with new response."""
        # Placeholder - would update with actual response
        return np.random.randn(768)
    
    def _estimate_complexity(self, query: str) -> float:
        """Estimate query complexity (0.0-1.0)."""
        # Simple heuristic - would use ML model
        length_score = min(len(query) / 500, 1.0)
        question_marks = query.count("?") / 5
        return min((length_score + question_marks) / 2, 1.0)
    
    def _get_normalized_time(self) -> float:
        """Get normalized time of day (0.0-1.0)."""
        from datetime import datetime
        now = datetime.now()
        return now.hour / 24.0
    
    def get_action_space_size(self) -> int:
        """Get total action space size."""
        return (len(self.MODELS) * 
                len(self.STRATEGIES) * 
                len(self.TEMPERATURES) * 
                len(self.MAX_TOKENS) * 
                len(self.RAG_K) * 
                len(self.MAX_HOPS))
    
    def action_to_index(self, action: Action) -> int:
        """Convert action to discrete index."""
        model_idx = self.MODELS.index(action.model_selection)
        strategy_idx = self.STRATEGIES.index(action.strategy)
        temp_idx = self.TEMPERATURES.index(action.temperature)
        tokens_idx = self.MAX_TOKENS.index(action.max_tokens)
        rag_idx = self.RAG_K.index(action.rag_k)
        hops_idx = self.MAX_HOPS.index(action.max_hops)
        
        # Convert to single index
        index = (model_idx * len(self.STRATEGIES) * len(self.TEMPERATURES) * 
                len(self.MAX_TOKENS) * len(self.RAG_K) * len(self.MAX_HOPS) +
                strategy_idx * len(self.TEMPERATURES) * len(self.MAX_TOKENS) * 
                len(self.RAG_K) * len(self.MAX_HOPS) +
                temp_idx * len(self.MAX_TOKENS) * len(self.RAG_K) * len(self.MAX_HOPS) +
                tokens_idx * len(self.RAG_K) * len(self.MAX_HOPS) +
                rag_idx * len(self.MAX_HOPS) +
                hops_idx)
        
        return index
    
    def index_to_action(self, index: int) -> Action:
        """Convert discrete index to action."""
        total = self.get_action_space_size()
        
        hops_idx = index % len(self.MAX_HOPS)
        index //= len(self.MAX_HOPS)
        
        rag_idx = index % len(self.RAG_K)
        index //= len(self.RAG_K)
        
        tokens_idx = index % len(self.MAX_TOKENS)
        index //= len(self.MAX_TOKENS)
        
        temp_idx = index % len(self.TEMPERATURES)
        index //= len(self.TEMPERATURES)
        
        strategy_idx = index % len(self.STRATEGIES)
        index //= len(self.STRATEGIES)
        
        model_idx = index
        
        return Action(
            model_selection=self.MODELS[model_idx],
            strategy=self.STRATEGIES[strategy_idx],
            temperature=self.TEMPERATURES[temp_idx],
            max_tokens=self.MAX_TOKENS[tokens_idx],
            rag_k=self.RAG_K[rag_idx],
            max_hops=self.MAX_HOPS[hops_idx]
        )

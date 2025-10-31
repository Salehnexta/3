"""RL Agent using PPO (Proximal Policy Optimization)."""

from typing import Dict, Any, List, Tuple, Optional
import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F
from torch.distributions import Categorical
from torch.optim import Adam
import structlog

from app.rl.environment import State, Action, NAEEnvironment

logger = structlog.get_logger()


class PolicyNetwork(nn.Module):
    """Policy network for action selection."""
    
    def __init__(self, state_dim: int, action_dim: int, hidden_dim: int = 512):
        super().__init__()
        self.network = nn.Sequential(
            nn.Linear(state_dim, hidden_dim),
            nn.ReLU(),
            nn.Dropout(0.2),
            nn.Linear(hidden_dim, hidden_dim // 2),
            nn.ReLU(),
            nn.Dropout(0.2),
            nn.Linear(hidden_dim // 2, action_dim),
            nn.Softmax(dim=-1)
        )
    
    def forward(self, state: torch.Tensor) -> torch.Tensor:
        """Forward pass."""
        return self.network(state)


class ValueNetwork(nn.Module):
    """Value network for state value estimation."""
    
    def __init__(self, state_dim: int, hidden_dim: int = 512):
        super().__init__()
        self.network = nn.Sequential(
            nn.Linear(state_dim, hidden_dim),
            nn.ReLU(),
            nn.Dropout(0.2),
            nn.Linear(hidden_dim, hidden_dim // 2),
            nn.ReLU(),
            nn.Dropout(0.2),
            nn.Linear(hidden_dim // 2, 1)
        )
    
    def forward(self, state: torch.Tensor) -> torch.Tensor:
        """Forward pass."""
        return self.network(state)


class PPOAgent:
    """PPO Agent for NAE-2 optimization."""
    
    def __init__(
        self,
        state_dim: int = 2309,  # 1536 + 768 + 5
        action_dim: int = 1440,  # 4*3*4*4*3*3
        learning_rate: float = 3e-4,
        gamma: float = 0.99,
        lambda_gae: float = 0.95,
        clip_epsilon: float = 0.2,
        epochs: int = 10,
        batch_size: int = 64
    ):
        self.device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
        
        # Networks
        self.policy_net = PolicyNetwork(state_dim, action_dim).to(self.device)
        self.value_net = ValueNetwork(state_dim).to(self.device)
        
        # Optimizers
        self.policy_optimizer = Adam(self.policy_net.parameters(), lr=learning_rate)
        self.value_optimizer = Adam(self.value_net.parameters(), lr=learning_rate)
        
        # Hyperparameters
        self.gamma = gamma
        self.lambda_gae = lambda_gae
        self.clip_epsilon = clip_epsilon
        self.epochs = epochs
        self.batch_size = batch_size
        
        # Training stats
        self.training_steps = 0
        self.episode_rewards = []
        
        logger.info("ppo_agent_initialized",
                   state_dim=state_dim,
                   action_dim=action_dim,
                   device=str(self.device))
    
    def select_action(self, state: State, deterministic: bool = False) -> Tuple[int, float]:
        """Select action using current policy."""
        state_tensor = torch.FloatTensor(state.to_vector()).unsqueeze(0).to(self.device)
        
        with torch.no_grad():
            action_probs = self.policy_net(state_tensor)
            
            if deterministic:
                # Greedy action
                action = torch.argmax(action_probs, dim=-1).item()
                log_prob = torch.log(action_probs[0, action]).item()
            else:
                # Sample from distribution
                dist = Categorical(action_probs)
                action = dist.sample().item()
                log_prob = dist.log_prob(torch.tensor(action)).item()
        
        return action, log_prob
    
    def compute_gae(
        self,
        rewards: List[float],
        values: List[float],
        next_values: List[float],
        dones: List[bool]
    ) -> np.ndarray:
        """Compute Generalized Advantage Estimation."""
        advantages = []
        gae = 0
        
        for t in reversed(range(len(rewards))):
            if dones[t]:
                delta = rewards[t] - values[t]
                gae = delta
            else:
                delta = rewards[t] + self.gamma * next_values[t] - values[t]
                gae = delta + self.gamma * self.lambda_gae * gae
            
            advantages.insert(0, gae)
        
        return np.array(advantages)
    
    def train_step(self, trajectories: Dict[str, List]) -> Dict[str, float]:
        """Perform one training step using PPO."""
        states = torch.FloatTensor(np.array(trajectories["states"])).to(self.device)
        actions = torch.LongTensor(trajectories["actions"]).to(self.device)
        old_log_probs = torch.FloatTensor(trajectories["log_probs"]).to(self.device)
        rewards = trajectories["rewards"]
        next_states = torch.FloatTensor(np.array(trajectories["next_states"])).to(self.device)
        dones = trajectories["dones"]
        
        # Compute values
        with torch.no_grad():
            values = self.value_net(states).squeeze().cpu().numpy()
            next_values = self.value_net(next_states).squeeze().cpu().numpy()
        
        # Compute advantages and returns
        advantages = self.compute_gae(rewards, values.tolist(), next_values.tolist(), dones)
        advantages = torch.FloatTensor(advantages).to(self.device)
        returns = advantages + torch.FloatTensor(values).to(self.device)
        
        # Normalize advantages
        advantages = (advantages - advantages.mean()) / (advantages.std() + 1e-8)
        
        # PPO update
        total_policy_loss = 0
        total_value_loss = 0
        
        for epoch in range(self.epochs):
            # Shuffle data
            indices = np.random.permutation(len(states))
            
            for start_idx in range(0, len(states), self.batch_size):
                end_idx = min(start_idx + self.batch_size, len(states))
                batch_indices = indices[start_idx:end_idx]
                
                batch_states = states[batch_indices]
                batch_actions = actions[batch_indices]
                batch_old_log_probs = old_log_probs[batch_indices]
                batch_advantages = advantages[batch_indices]
                batch_returns = returns[batch_indices]
                
                # Policy loss
                action_probs = self.policy_net(batch_states)
                dist = Categorical(action_probs)
                new_log_probs = dist.log_prob(batch_actions)
                
                ratio = torch.exp(new_log_probs - batch_old_log_probs)
                clipped_ratio = torch.clamp(ratio, 1 - self.clip_epsilon, 1 + self.clip_epsilon)
                
                policy_loss = -torch.min(
                    ratio * batch_advantages,
                    clipped_ratio * batch_advantages
                ).mean()
                
                # Value loss
                value_pred = self.value_net(batch_states).squeeze()
                value_loss = F.mse_loss(value_pred, batch_returns)
                
                # Update policy
                self.policy_optimizer.zero_grad()
                policy_loss.backward()
                torch.nn.utils.clip_grad_norm_(self.policy_net.parameters(), 0.5)
                self.policy_optimizer.step()
                
                # Update value
                self.value_optimizer.zero_grad()
                value_loss.backward()
                torch.nn.utils.clip_grad_norm_(self.value_net.parameters(), 0.5)
                self.value_optimizer.step()
                
                total_policy_loss += policy_loss.item()
                total_value_loss += value_loss.item()
        
        self.training_steps += 1
        
        metrics = {
            "policy_loss": total_policy_loss / (self.epochs * (len(states) // self.batch_size)),
            "value_loss": total_value_loss / (self.epochs * (len(states) // self.batch_size)),
            "mean_advantage": advantages.mean().item(),
            "mean_return": returns.mean().item()
        }
        
        logger.info("training_step_completed",
                   step=self.training_steps,
                   **metrics)
        
        return metrics
    
    def save(self, path: str):
        """Save agent checkpoint."""
        torch.save({
            "policy_net": self.policy_net.state_dict(),
            "value_net": self.value_net.state_dict(),
            "policy_optimizer": self.policy_optimizer.state_dict(),
            "value_optimizer": self.value_optimizer.state_dict(),
            "training_steps": self.training_steps,
            "episode_rewards": self.episode_rewards
        }, path)
        
        logger.info("agent_saved", path=path)
    
    def load(self, path: str):
        """Load agent checkpoint."""
        checkpoint = torch.load(path, map_location=self.device)
        
        self.policy_net.load_state_dict(checkpoint["policy_net"])
        self.value_net.load_state_dict(checkpoint["value_net"])
        self.policy_optimizer.load_state_dict(checkpoint["policy_optimizer"])
        self.value_optimizer.load_state_dict(checkpoint["value_optimizer"])
        self.training_steps = checkpoint["training_steps"]
        self.episode_rewards = checkpoint["episode_rewards"]
        
        logger.info("agent_loaded", path=path, training_steps=self.training_steps)

"""Cost management and budget enforcement."""

from datetime import datetime, date
from decimal import Decimal
from typing import Optional

import structlog
from redis import Redis

from app.core.config import settings

logger = structlog.get_logger()


class CostManager:
    """Manage AI model costs and enforce budgets."""

    def __init__(self, redis_client: Redis):
        """
        Initialize cost manager.

        Args:
            redis_client: Redis client for storing cost data
        """
        self.redis = redis_client
        self.daily_budget = Decimal(str(settings.COST_BUDGET_DAILY_USD))

    def _get_cost_key(self, user_id: str, date_str: Optional[str] = None) -> str:
        """Generate Redis key for cost tracking."""
        if date_str is None:
            date_str = date.today().isoformat()
        return f"cost:{user_id}:{date_str}"

    def _get_budget_key(self, user_id: str) -> str:
        """Generate Redis key for user budget."""
        return f"budget:{user_id}:limit"

    async def check_budget(
        self, user_id: str, estimated_cost: Decimal
    ) -> tuple[bool, str]:
        """
        Check if request is within budget.

        Args:
            user_id: User identifier
            estimated_cost: Estimated cost of operation

        Returns:
            Tuple of (is_allowed, reason)
        """
        cost_key = self._get_cost_key(user_id)
        budget_key = self._get_budget_key(user_id)

        # Get current spend and budget
        current_spend = Decimal(self.redis.get(cost_key) or "0")
        user_budget = Decimal(
            self.redis.get(budget_key) or str(self.daily_budget)
        )

        projected_spend = current_spend + estimated_cost

        logger.info(
            "budget_check",
            user_id=user_id,
            current_spend=float(current_spend),
            estimated_cost=float(estimated_cost),
            projected_spend=float(projected_spend),
            budget=float(user_budget),
        )

        if projected_spend > user_budget:
            logger.warning(
                "budget_exceeded",
                user_id=user_id,
                projected_spend=float(projected_spend),
                budget=float(user_budget),
            )
            return False, f"Budget exceeded: ${projected_spend:.2f} > ${user_budget:.2f}"

        return True, "Budget OK"

    async def record_cost(
        self,
        user_id: str,
        actual_cost: Decimal,
        model: str,
        tokens: int,
        metadata: Optional[dict] = None,
    ) -> None:
        """
        Record actual cost incurred.

        Args:
            user_id: User identifier
            actual_cost: Actual cost of operation
            model: Model used
            tokens: Tokens consumed
            metadata: Optional metadata
        """
        cost_key = self._get_cost_key(user_id)

        # Increment daily cost
        self.redis.incrbyfloat(cost_key, float(actual_cost))
        # Set expiry to 48 hours
        self.redis.expire(cost_key, 48 * 3600)

        # Record detailed metrics
        metrics_key = f"metrics:{user_id}:{date.today().isoformat()}"
        self.redis.hincrby(metrics_key, f"tokens:{model}", tokens)
        self.redis.hincrbyfloat(metrics_key, f"cost:{model}", float(actual_cost))
        self.redis.expire(metrics_key, 48 * 3600)

        logger.info(
            "cost_recorded",
            user_id=user_id,
            cost=float(actual_cost),
            model=model,
            tokens=tokens,
        )

    async def get_user_costs(self, user_id: str, days: int = 7) -> dict:
        """
        Get user's cost history.

        Args:
            user_id: User identifier
            days: Number of days to retrieve

        Returns:
            Dictionary with cost history
        """
        costs = {}
        for i in range(days):
            date_str = (date.today() - timedelta(days=i)).isoformat()
            cost_key = self._get_cost_key(user_id, date_str)
            cost = self.redis.get(cost_key)
            costs[date_str] = float(cost) if cost else 0.0

        return costs

    async def set_user_budget(self, user_id: str, budget: Decimal) -> None:
        """
        Set user's daily budget.

        Args:
            user_id: User identifier
            budget: Daily budget in USD
        """
        budget_key = self._get_budget_key(user_id)
        self.redis.set(budget_key, str(budget))
        logger.info("budget_updated", user_id=user_id, budget=float(budget))

    def estimate_cost(self, model: str, tokens: int) -> Decimal:
        """
        Estimate cost for a model call.

        Args:
            model: Model identifier
            tokens: Estimated tokens

        Returns:
            Estimated cost in USD
        """
        # Pricing per 1K tokens (approximate)
        pricing = {
            "gpt-4-turbo-preview": Decimal("0.01"),
            "gpt-4": Decimal("0.03"),
            "gpt-3.5-turbo": Decimal("0.0015"),
            "claude-3-opus": Decimal("0.015"),
            "claude-3-sonnet": Decimal("0.003"),
            "claude-3-haiku": Decimal("0.00025"),
            "gemini-pro": Decimal("0.00025"),
        }

        rate = pricing.get(model, Decimal("0.01"))  # Default rate
        cost = (Decimal(tokens) / Decimal("1000")) * rate

        return cost


from datetime import timedelta

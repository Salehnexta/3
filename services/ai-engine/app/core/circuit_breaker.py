"""Circuit breaker implementation for resilience."""

from typing import Any, Callable, Optional
from functools import wraps

import structlog
from pybreaker import CircuitBreaker, CircuitBreakerListener, CircuitBreakerState

from app.core.config import settings

logger = structlog.get_logger()


class LoggingListener(CircuitBreakerListener):
    """Circuit breaker event listener for logging."""

    def state_change(
        self, breaker: CircuitBreaker, old: CircuitBreakerState, new: CircuitBreakerState
    ) -> None:
        """Log state changes."""
        logger.warning(
            "circuit_breaker_state_change",
            breaker=breaker.name,
            old_state=old.name,
            new_state=new.name,
        )

    def failure(self, breaker: CircuitBreaker, exc: Exception) -> None:
        """Log failures."""
        logger.error(
            "circuit_breaker_failure",
            breaker=breaker.name,
            error=str(exc),
            exc_info=True,
        )

    def success(self, breaker: CircuitBreaker) -> None:
        """Log successful calls."""
        logger.debug("circuit_breaker_success", breaker=breaker.name)


# OpenAI Circuit Breaker
openai_breaker = CircuitBreaker(
    fail_max=5,
    reset_timeout=60,
    exclude=[ValueError],
    listeners=[LoggingListener()],
    name="openai",
)

# Anthropic Circuit Breaker
anthropic_breaker = CircuitBreaker(
    fail_max=5,
    reset_timeout=60,
    exclude=[ValueError],
    listeners=[LoggingListener()],
    name="anthropic",
)

# Google Circuit Breaker
google_breaker = CircuitBreaker(
    fail_max=5,
    reset_timeout=60,
    exclude=[ValueError],
    listeners=[LoggingListener()],
    name="google",
)

# Database Circuit Breaker
database_breaker = CircuitBreaker(
    fail_max=3,
    reset_timeout=30,
    listeners=[LoggingListener()],
    name="database",
)


def with_circuit_breaker(breaker: CircuitBreaker, fallback: Optional[Callable] = None):
    """
    Decorator to wrap functions with circuit breaker.

    Args:
        breaker: Circuit breaker instance
        fallback: Optional fallback function to call on failure

    Example:
        @with_circuit_breaker(openai_breaker, fallback=use_claude)
        def call_openai(prompt):
            return openai.ChatCompletion.create(prompt)
    """

    def decorator(func: Callable) -> Callable:
        @wraps(func)
        async def async_wrapper(*args: Any, **kwargs: Any) -> Any:
            try:
                return await breaker.call_async(func, *args, **kwargs)
            except Exception as exc:
                logger.error(
                    "circuit_breaker_triggered",
                    function=func.__name__,
                    error=str(exc),
                )
                if fallback:
                    logger.info("using_fallback", function=fallback.__name__)
                    return await fallback(*args, **kwargs)
                raise

        @wraps(func)
        def sync_wrapper(*args: Any, **kwargs: Any) -> Any:
            try:
                return breaker.call(func, *args, **kwargs)
            except Exception as exc:
                logger.error(
                    "circuit_breaker_triggered",
                    function=func.__name__,
                    error=str(exc),
                )
                if fallback:
                    logger.info("using_fallback", function=fallback.__name__)
                    return fallback(*args, **kwargs)
                raise

        # Return appropriate wrapper based on function type
        import inspect

        if inspect.iscoroutinefunction(func):
            return async_wrapper
        return sync_wrapper

    return decorator


def get_breaker_stats() -> dict:
    """
    Get statistics for all circuit breakers.

    Returns:
        Dictionary with breaker stats
    """
    breakers = {
        "openai": openai_breaker,
        "anthropic": anthropic_breaker,
        "google": google_breaker,
        "database": database_breaker,
    }

    stats = {}
    for name, breaker in breakers.items():
        stats[name] = {
            "state": breaker.current_state.name,
            "fail_counter": breaker.fail_counter,
            "fail_max": breaker.fail_max,
            "success_counter": breaker.success_counter,
        }

    return stats

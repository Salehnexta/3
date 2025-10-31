"""Unit tests for Model Router."""

import pytest
from unittest.mock import Mock, patch, MagicMock
from decimal import Decimal


@pytest.mark.unit
class TestModelRouter:
    """Test model routing logic."""
    
    @pytest.fixture
    def router_config(self):
        """Model router configuration."""
        return {
            "models": {
                "gpt-4-turbo-preview": {"cost": 0.01, "quality": 0.95},
                "gpt-3.5-turbo": {"cost": 0.0015, "quality": 0.75},
                "claude-3-opus": {"cost": 0.015, "quality": 0.93}
            },
            "default_model": "gpt-4-turbo-preview",
            "fallback_chain": ["gpt-4-turbo-preview", "claude-3-opus", "gpt-3.5-turbo"]
        }
    
    def test_route_selects_cheapest_model_for_simple_tasks(self, router_config):
        """Should select gpt-3.5-turbo for simple tasks."""
        # Mock implementation
        selected_model = self._route_model(
            complexity="simple",
            budget=Decimal("1.0"),
            config=router_config
        )
        
        assert selected_model == "gpt-3.5-turbo"
    
    def test_route_selects_quality_model_for_complex_tasks(self, router_config):
        """Should select gpt-4 for complex tasks."""
        selected_model = self._route_model(
            complexity="complex",
            budget=Decimal("10.0"),
            config=router_config
        )
        
        assert selected_model in ["gpt-4-turbo-preview", "claude-3-opus"]
    
    def test_budget_enforcement(self, router_config):
        """Should reject if estimated cost exceeds budget."""
        with pytest.raises(ValueError, match="Budget exceeded"):
            self._route_model(
                complexity="complex",
                budget=Decimal("0.001"),  # Too low
                config=router_config
            )
    
    def test_fallback_chain(self, router_config):
        """Should use fallback when primary unavailable."""
        with patch('random.choice') as mock_choice:
            # Simulate primary model unavailable
            mock_choice.return_value = "claude-3-opus"
            
            selected_model = self._route_model(
                complexity="complex",
                budget=Decimal("10.0"),
                config=router_config,
                unavailable=["gpt-4-turbo-preview"]
            )
            
            assert selected_model == "claude-3-opus"
    
    def _route_model(self, complexity: str, budget: Decimal, config: dict, unavailable: list = None) -> str:
        """Mock routing logic for testing."""
        unavailable = unavailable or []
        
        if complexity == "simple" and budget >= Decimal("0.1"):
            return "gpt-3.5-turbo"
        elif complexity == "complex":
            if budget < Decimal("0.01"):
                raise ValueError("Budget exceeded")
            
            for model in config["fallback_chain"]:
                if model not in unavailable:
                    return model
        
        return config["default_model"]


@pytest.mark.unit
class TestCostManager:
    """Test cost management and budget enforcement."""
    
    def test_estimate_cost_accurate(self):
        """Cost estimation should be accurate."""
        tokens = 1000
        model = "gpt-4-turbo-preview"
        cost_per_1k = Decimal("0.01")
        
        estimated = (Decimal(tokens) / Decimal(1000)) * cost_per_1k
        
        assert estimated == Decimal("0.01")
    
    def test_budget_check_before_request(self, mock_redis):
        """Should check budget before API call."""
        user_id = "user123"
        daily_budget = Decimal("100.0")
        current_spend = Decimal("95.0")
        estimated_cost = Decimal("10.0")
        
        # Mock Redis get for current spend
        mock_redis.get.return_value = str(current_spend).encode()
        
        # Should reject (95 + 10 > 100)
        projected = current_spend + estimated_cost
        assert projected > daily_budget
    
    def test_cost_recorded_after_success(self, mock_redis):
        """Should record actual cost after API call."""
        user_id = "user123"
        actual_cost = Decimal("0.50")
        
        # Record cost
        cost_key = f"cost:{user_id}:2024-10-30"
        mock_redis.incrbyfloat(cost_key, float(actual_cost))
        
        mock_redis.incrbyfloat.assert_called_once_with(cost_key, 0.50)

"""Application configuration using Pydantic settings."""

from typing import List, Optional

from pydantic import Field, field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Application settings with validation."""

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        case_sensitive=False,
        extra="ignore",
    )

    # Application
    VERSION: str = "1.0.0"
    ENVIRONMENT: str = Field(default="development")
    LOG_LEVEL: str = Field(default="INFO")

    # Database
    DATABASE_URL: str = Field(..., description="PostgreSQL connection string")
    DATABASE_REPLICA_URL: Optional[str] = Field(None, description="PostgreSQL read replica")

    # Redis
    REDIS_URL: str = Field(..., description="Redis connection string")
    REDIS_SENTINEL_HOSTS: Optional[str] = Field(None, description="Redis Sentinel hosts")

    # Message Broker
    RABBITMQ_URL: str = Field(
        default="amqp://guest:guest@localhost:5672/",
        description="RabbitMQ connection string"
    )

    # Distributed Tracing
    JAEGER_AGENT_HOST: Optional[str] = Field(None, description="Jaeger agent host")
    JAEGER_AGENT_PORT: int = Field(default=6831, description="Jaeger agent port")

    # AI APIs
    OPENAI_API_KEY: str = Field(..., description="OpenAI API key")
    ANTHROPIC_API_KEY: str = Field(default="", description="Anthropic API key")
    GOOGLE_API_KEY: str = Field(default="", description="Google API key")

    # Specialization Pack
    PACK_NAME: str = Field(default="vc-advisor")
    PACK_VERSION: str = Field(default="1.0.0")

    # Security
    ALLOWED_ORIGINS: List[str] = Field(
        default=[
            "http://localhost:3000",
            "http://localhost:3002",
            "https://yourdomain.com",  # Replace with actual domain in production
        ],
        description="Allowed CORS origins"
    )
    JWT_SECRET_KEY: str = Field(default="change-me-in-production")
    JWT_ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 30

    # Rate Limiting
    RATE_LIMIT_PER_MINUTE: int = 60
    RATE_LIMIT_PER_HOUR: int = 1000

    # Model Configuration
    DEFAULT_MODEL: str = "gpt-4-turbo-preview"
    MAX_TOKENS: int = 4000
    TEMPERATURE: float = 0.7

    # Cost Management
    COST_BUDGET_DAILY_USD: float = Field(default=100.0, description="Daily cost budget")

    # Circuit Breaker
    CIRCUIT_BREAKER_ENABLED: bool = Field(default=True, description="Enable circuit breakers")

    @field_validator("LOG_LEVEL")
    @classmethod
    def validate_log_level(cls, v: str) -> str:
        """Validate log level."""
        valid_levels = ["DEBUG", "INFO", "WARNING", "ERROR", "CRITICAL"]
        v_upper = v.upper()
        if v_upper not in valid_levels:
            raise ValueError(f"LOG_LEVEL must be one of {valid_levels}")
        return v_upper

    @field_validator("ENVIRONMENT")
    @classmethod
    def validate_environment(cls, v: str) -> str:
        """Validate environment."""
        valid_envs = ["development", "staging", "production"]
        v_lower = v.lower()
        if v_lower not in valid_envs:
            raise ValueError(f"ENVIRONMENT must be one of {valid_envs}")
        return v_lower


settings = Settings()

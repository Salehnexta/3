"""LangGraph orchestrator configuration."""

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Orchestrator settings."""

    model_config = SettingsConfigDict(env_file=".env", case_sensitive=False, extra="ignore")

    DATABASE_URL: str = Field(..., description="PostgreSQL connection string")
    REDIS_URL: str = Field(..., description="Redis connection string")
    OPENAI_API_KEY: str = Field(..., description="OpenAI API key")

    PACK_NAME: str = Field(default="vc-advisor")
    LOG_LEVEL: str = Field(default="INFO")

    # Deep/HOP Mode
    ENABLE_DEEPAGENTS: bool = Field(default=False)
    ORCHESTRATION_ROUTING: str = Field(default="auto", description="auto, graph, or deep")
    MAX_STEPS: int = Field(default=10)
    MAX_TIME_SECONDS: int = Field(default=30)


settings = Settings()

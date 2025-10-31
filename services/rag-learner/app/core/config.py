"""RAG Learner configuration."""

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """RAG Learner settings."""

    model_config = SettingsConfigDict(env_file=".env", case_sensitive=False, extra="ignore")

    DATABASE_URL: str = Field(..., description="PostgreSQL connection string")
    REDIS_URL: str = Field(..., description="Redis connection string")
    OPENAI_API_KEY: str = Field(..., description="OpenAI API key")
    PACK_NAME: str = Field(default="vc-advisor")
    LOG_LEVEL: str = Field(default="INFO")

    # RAG Configuration
    CHUNK_SIZE: int = Field(default=800)
    CHUNK_OVERLAP: int = Field(default=150)
    EMBEDDING_MODEL: str = Field(default="text-embedding-3-large")
    EMBEDDING_DIMENSION: int = Field(default=1536)
    TOP_K: int = Field(default=10)
    SIMILARITY_THRESHOLD: float = Field(default=0.7)


settings = Settings()

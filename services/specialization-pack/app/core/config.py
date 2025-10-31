"""Specialization pack configuration."""

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Specialization pack settings."""

    model_config = SettingsConfigDict(env_file=".env", case_sensitive=False, extra="ignore")

    PACK_NAME: str = Field(default="vc-advisor")
    PACK_VERSION: str = Field(default="1.0.0")
    LOG_LEVEL: str = Field(default="INFO")


settings = Settings()

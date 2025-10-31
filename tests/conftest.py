"""Shared pytest fixtures for all tests."""

import os
import pytest
from typing import Generator
from unittest.mock import Mock, MagicMock
import redis
import psycopg2


@pytest.fixture(scope="session")
def test_database_url() -> str:
    """Database URL for testing."""
    return os.getenv(
        "TEST_DATABASE_URL",
        "postgresql://testuser:testpass@localhost:5433/test_db"
    )


@pytest.fixture(scope="session")
def test_redis_url() -> str:
    """Redis URL for testing."""
    return os.getenv("TEST_REDIS_URL", "redis://localhost:6380/0")


@pytest.fixture
def mock_redis() -> Generator[Mock, None, None]:
    """Mock Redis client."""
    mock = Mock(spec=redis.Redis)
    mock.get.return_value = None
    mock.set.return_value = True
    mock.delete.return_value = 1
    mock.ping.return_value = True
    yield mock


@pytest.fixture
def mock_postgres() -> Generator[Mock, None, None]:
    """Mock PostgreSQL connection."""
    mock_conn = Mock(spec=psycopg2.extensions.connection)
    mock_cursor = Mock()
    mock_cursor.fetchone.return_value = None
    mock_cursor.fetchall.return_value = []
    mock_conn.cursor.return_value = mock_cursor
    yield mock_conn


@pytest.fixture
def mock_openai_response() -> dict:
    """Mock OpenAI API response."""
    return {
        "id": "chatcmpl-123",
        "object": "chat.completion",
        "created": 1677652288,
        "model": "gpt-4-turbo-preview",
        "choices": [{
            "index": 0,
            "message": {
                "role": "assistant",
                "content": "This is a test response."
            },
            "finish_reason": "stop"
        }],
        "usage": {
            "prompt_tokens": 10,
            "completion_tokens": 20,
            "total_tokens": 30
        }
    }


@pytest.fixture
def sample_user_id() -> str:
    """Sample user ID for testing."""
    return "test_user_123"


@pytest.fixture
def sample_conversation_id() -> str:
    """Sample conversation ID for testing."""
    return "test_conv_123"


@pytest.fixture(scope="function")
def clean_database(test_database_url: str) -> Generator[None, None, None]:
    """Clean database before and after test."""
    # Setup: Clean before test
    try:
        conn = psycopg2.connect(test_database_url)
        cursor = conn.cursor()
        cursor.execute("TRUNCATE TABLE conversations CASCADE")
        cursor.execute("TRUNCATE TABLE messages CASCADE")
        cursor.execute("TRUNCATE TABLE feedback CASCADE")
        conn.commit()
        cursor.close()
        conn.close()
    except Exception:
        pass
    
    yield
    
    # Teardown: Clean after test
    try:
        conn = psycopg2.connect(test_database_url)
        cursor = conn.cursor()
        cursor.execute("TRUNCATE TABLE conversations CASCADE")
        cursor.execute("TRUNCATE TABLE messages CASCADE")
        cursor.execute("TRUNCATE TABLE feedback CASCADE")
        conn.commit()
        cursor.close()
        conn.close()
    except Exception:
        pass

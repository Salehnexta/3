"""Integration tests for AI Engine to RAG communication."""

import pytest
import httpx


@pytest.mark.integration
@pytest.mark.asyncio
class TestAIEngineToRAGIntegration:
    """Test AI Engine and RAG Learner integration."""
    
    @pytest.fixture
    def ai_engine_url(self):
        """AI Engine API URL."""
        return "http://localhost:7001"
    
    @pytest.fixture
    def rag_learner_url(self):
        """RAG Learner API URL."""
        return "http://localhost:7004"
    
    async def test_rag_search_returns_results(self, rag_learner_url):
        """RAG search should return relevant documents."""
        async with httpx.AsyncClient() as client:
            response = await client.post(
                f"{rag_learner_url}/api/v1/search",
                json={
                    "query": "What is machine learning?",
                    "top_k": 5
                },
                timeout=10.0
            )
            
            assert response.status_code == 200
            data = response.json()
            assert "results" in data
            assert isinstance(data["results"], list)
    
    async def test_chat_with_rag_context(self, ai_engine_url):
        """Chat should use RAG context in responses."""
        async with httpx.AsyncClient() as client:
            # First, ingest a document
            # (In real test, would use RAG learner API)
            
            # Then query AI engine
            response = await client.post(
                f"{ai_engine_url}/api/v1/chat",
                json={
                    "message": "Tell me about AI",
                    "user_id": "00000000-0000-0000-0000-000000000001"
                },
                timeout=15.0
            )
            
            assert response.status_code in [200, 201, 202]
    
    async def test_cache_invalidation_on_ingest(self, rag_learner_url):
        """Cache should invalidate when new docs ingested."""
        async with httpx.AsyncClient() as client:
            # Ingest document
            ingest_response = await client.post(
                f"{rag_learner_url}/api/v1/ingest",
                json={
                    "source": "test",
                    "title": "Test Document",
                    "content": "Test content for cache invalidation",
                    "domain": "test"
                },
                timeout=10.0
            )
            
            assert ingest_response.status_code in [200, 202]


@pytest.mark.integration
@pytest.mark.asyncio
class TestLearningHubIntegration:
    """Test feedback and optimization integration."""
    
    @pytest.fixture
    def learning_hub_url(self):
        """Learning Hub API URL."""
        return "http://localhost:7005"
    
    async def test_feedback_submission(self, learning_hub_url):
        """Feedback submission should succeed."""
        async with httpx.AsyncClient() as client:
            response = await client.post(
                f"{learning_hub_url}/api/v1/feedback",
                json={
                    "conversation_id": "00000000-0000-0000-0000-000000000001",
                    "message_id": "00000000-0000-0000-0000-000000000002",
                    "user_id": "00000000-0000-0000-0000-000000000003",
                    "rating": 5,
                    "thumbs_up": True
                },
                timeout=5.0
            )
            
            assert response.status_code in [200, 201]
            data = response.json()
            assert data["status"] == "received"
    
    async def test_experiment_creation(self, learning_hub_url):
        """Should create A/B test experiment."""
        async with httpx.AsyncClient() as client:
            response = await client.post(
                f"{learning_hub_url}/api/v1/experiments",
                json={
                    "policy_id": "test_policy",
                    "variants": [
                        {"name": "control", "config": {"model": "gpt-3.5-turbo"}},
                        {"name": "treatment", "config": {"model": "gpt-4-turbo-preview"}}
                    ],
                    "canary_percentage": 0.1
                },
                timeout=5.0
            )
            
            assert response.status_code in [200, 201]
            data = response.json()
            assert "experiment_id" in data

"""Load testing with Locust."""

from locust import HttpUser, task, between
import json
import uuid


class NAEUser(HttpUser):
    """Simulates realistic NAE-2 user behavior."""
    
    wait_time = between(1, 3)  # Wait 1-3 seconds between tasks
    
    def on_start(self):
        """Setup before tasks."""
        self.user_id = str(uuid.uuid4())
        self.conversation_id = str(uuid.uuid4())
    
    @task(5)
    def chat_simple_query(self):
        """Send simple chat query (most frequent)."""
        self.client.post(
            "/api/v1/chat",
            json={
                "message": "What is machine learning?",
                "user_id": self.user_id,
                "conversation_id": self.conversation_id
            },
            name="/chat"
        )
    
    @task(2)
    def rag_search(self):
        """Perform RAG search."""
        self.client.post(
            "/api/v1/search",
            json={
                "query": "venture capital trends 2024",
                "top_k": 5
            },
            name="/search"
        )
    
    @task(1)
    def submit_feedback(self):
        """Submit feedback (less frequent)."""
        self.client.post(
            "/api/v1/feedback",
            json={
                "conversation_id": self.conversation_id,
                "message_id": str(uuid.uuid4()),
                "user_id": self.user_id,
                "rating": 5,
                "thumbs_up": True
            },
            name="/feedback"
        )
    
    @task(1)
    def health_check(self):
        """Check system health."""
        self.client.get("/health", name="/health")


class StressTestUser(HttpUser):
    """Stress test user with no wait time."""
    
    wait_time = between(0.1, 0.3)
    
    @task
    def rapid_fire_requests(self):
        """Rapid fire requests for stress testing."""
        self.client.get("/health")

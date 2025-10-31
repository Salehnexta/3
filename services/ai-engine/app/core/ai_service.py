"""AI processing service with model router integration."""

import asyncio
import time
from typing import Dict, List, Optional, Any
from uuid import UUID, uuid4

import httpx
import structlog
from pydantic import BaseModel, Field

from app.core.config import settings

logger = structlog.get_logger()


class AIMessage(BaseModel):
    """AI conversation message."""
    role: str = Field(..., description="Message role (user/assistant/system)")
    content: str = Field(..., description="Message content")
    timestamp: float = Field(default_factory=time.time)


class AIConversation:
    """AI conversation with message history."""
    def __init__(self, conversation_id: UUID, user_id: UUID):
        self.conversation_id = conversation_id
        self.user_id = user_id
        self.messages: List[AIMessage] = []
        self.created_at = time.time()
        self.last_activity = time.time()

    def add_message(self, message: AIMessage) -> None:
        """Add message to conversation."""
        self.messages.append(message)
        self.last_activity = time.time()

    def get_recent_messages(self, limit: int = 10) -> List[AIMessage]:
        """Get recent messages for context."""
        return self.messages[-limit:] if self.messages else []

    def get_message_count(self) -> int:
        """Get total message count."""
        return len(self.messages)


class AIProcessingError(Exception):
    """AI processing error."""
    pass


class AIProcessingTimeout(AIProcessingError):
    """AI processing timeout error."""
    pass


class ModelRouterError(AIProcessingError):
    """Model router communication error."""
    pass


class AIService:
    """AI processing service with model router integration."""

    def __init__(self):
        self.conversations: Dict[UUID, AIConversation] = {}
        self.client = httpx.AsyncClient(timeout=30.0)
        self.max_retries = 3
        self.retry_delay = 1.0

    async def process_chat(
        self,
        message: str,
        conversation_id: Optional[UUID],
        user_id: UUID,
        stream: bool = False,
    ) -> Dict[str, Any]:
        """
        Process chat message with AI integration.

        Args:
            message: User message
            conversation_id: Existing conversation ID or None for new
            user_id: User identifier
            stream: Whether to stream response

        Returns:
            Processing result with response and metadata

        Raises:
            AIProcessingError: If processing fails
        """
        start_time = time.time()

        try:
            # Get or create conversation
            conversation = await self._get_or_create_conversation(conversation_id, user_id)

            # Add user message to conversation
            user_message = AIMessage(role="user", content=message)
            conversation.add_message(user_message)

            # Route to appropriate model
            routing_result = await self._route_to_model(message, conversation)

            # Generate AI response
            ai_response = await self._generate_ai_response(
                message=message,
                conversation=conversation,
                routing_result=routing_result,
                stream=stream,
            )

            # Add AI response to conversation
            ai_message = AIMessage(role="assistant", content=ai_response["response"])
            conversation.add_message(ai_message)

            processing_time = time.time() - start_time

            result = {
                "conversation_id": conversation.conversation_id,
                "message_id": ai_response.get("message_id"),
                "response": ai_response["response"],
                "model_used": routing_result["selected_model"],
                "provider": routing_result["provider"],
                "tokens_used": ai_response.get("tokens_used", 0),
                "cost_usd": ai_response.get("cost_usd", 0.0),
                "processing_time_seconds": processing_time,
                "confidence": routing_result.get("confidence", 0.5),
                "routing_strategy": routing_result.get("routing_strategy", "default"),
            }

            logger.info(
                "chat_processed_successfully",
                conversation_id=str(conversation.conversation_id),
                user_id=str(user_id),
                model_used=routing_result["selected_model"],
                processing_time=processing_time,
                tokens_used=result["tokens_used"],
                cost_usd=result["cost_usd"],
            )

            return result

        except Exception as e:
            processing_time = time.time() - start_time
            logger.error(
                "chat_processing_failed",
                conversation_id=str(conversation_id) if conversation_id else None,
                user_id=str(user_id),
                error=str(e),
                processing_time=processing_time,
                exc_info=True,
            )
            raise AIProcessingError(f"Failed to process chat: {str(e)}") from e

    async def _get_or_create_conversation(self, conversation_id: Optional[UUID], user_id: UUID) -> AIConversation:
        """Get existing conversation or create new one."""
        if conversation_id and conversation_id in self.conversations:
            return self.conversations[conversation_id]

        # Create new conversation
        new_conversation_id = conversation_id or uuid4()
        conversation = AIConversation(new_conversation_id, user_id)
        self.conversations[new_conversation_id] = conversation

        logger.info(
            "conversation_created",
            conversation_id=str(new_conversation_id),
            user_id=str(user_id),
        )

        return conversation

    async def _route_to_model(self, message: str, conversation: AIConversation) -> Dict[str, Any]:
        """
        Route to appropriate AI model via model router.

        Args:
            message: User message
            conversation: Conversation context

        Returns:
            Routing decision from model router
        """
        try:
            # Determine task complexity from message and context
            complexity = self._analyze_complexity(message, conversation)

            # Prepare routing request
            routing_request = {
                "task_type": self._classify_task_type(message, conversation),
                "complexity": complexity,
                "max_cost": 0.1,  # Reasonable cost limit
                "max_latency": 10.0,  # Reasonable latency limit
                "quality_priority": self._determine_quality_priority(message, complexity),
            }

            # Call model router (placeholder - would use actual HTTP call)
            routing_result = await self._call_model_router(routing_request)

            logger.info(
                "model_routing_completed",
                conversation_id=str(conversation.conversation_id),
                selected_model=routing_result["selected_model"],
                confidence=routing_result.get("confidence", 0.5),
                routing_strategy=routing_result.get("routing_strategy", "default"),
            )

            return routing_result

        except Exception as e:
            logger.error(
                "model_routing_failed",
                conversation_id=str(conversation.conversation_id),
                error=str(e),
            )
            # Fallback to default model
            return {
                "selected_model": settings.DEFAULT_MODEL,
                "provider": "openai",
                "estimated_cost": 0.01,
                "estimated_latency": 2.5,
                "confidence": 0.3,
                "routing_strategy": "fallback",
            }

    async def _call_model_router(self, routing_request: Dict[str, Any]) -> Dict[str, Any]:
        """
        Call model router service.

        Args:
            routing_request: Routing parameters

        Returns:
            Routing decision
        """
        try:
            # Real HTTP call to model router service
            response = await self.client.post(
                "http://nae2-model-router:7007/route",
                json=routing_request,
                timeout=5.0
            )
            
            if response.status_code == 200:
                return response.json()
            else:
                logger.warning(
                    "model_router_error",
                    status_code=response.status_code,
                    error=response.text
                )
                raise Exception(f"Model router returned {response.status_code}")
                
        except Exception as e:
            logger.error(
                "model_router_call_failed",
                error=str(e),
            )
            # Fallback to default model on error
            complexity = routing_request.get("complexity", "medium")
            if complexity == "high":
                return {
                    "selected_model": "gpt-4-turbo-preview",
                    "provider": "openai",
                    "estimated_cost": 0.01,
                    "estimated_latency": 2.5,
                    "confidence": 0.5,
                    "routing_strategy": "fallback_high_complexity",
                }
            else:
                return {
                    "selected_model": "gpt-3.5-turbo",
                    "provider": "openai",
                    "estimated_cost": 0.0005,
                    "estimated_latency": 0.8,
                    "confidence": 0.5,
                    "routing_strategy": "fallback_default",
                }

    async def _generate_ai_response(
        self,
        message: str,
        conversation: AIConversation,
        routing_result: Dict[str, Any],
        stream: bool = False,
    ) -> Dict[str, Any]:
        """
        Generate AI response using selected model.

        Args:
            message: User message
            conversation: Conversation context
            routing_result: Model routing decision
            stream: Whether to stream response

        Returns:
            AI response with metadata
        """
        try:
            model = routing_result["selected_model"]
            provider = routing_result["provider"]

            # Get conversation context
            context_messages = conversation.get_recent_messages(limit=5)

            # Prepare messages for AI API
            messages = []
            for msg in context_messages:
                messages.append({"role": msg.role, "content": msg.content})

            # Add current message if not already in context
            if not messages or messages[-1]["content"] != message:
                messages.append({"role": "user", "content": message})

            # Call AI provider (placeholder implementation)
            response_data = await self._call_ai_provider(
                provider=provider,
                model=model,
                messages=messages,
                stream=stream,
            )

            return response_data

        except Exception as e:
            logger.error(
                "ai_response_generation_failed",
                conversation_id=str(conversation.conversation_id),
                model=routing_result.get("selected_model"),
                provider=routing_result.get("provider"),
                error=str(e),
            )
            # Return fallback response
            return {
                "response": "I apologize, but I'm experiencing technical difficulties. Please try again in a moment.",
                "tokens_used": 20,
                "cost_usd": 0.0002,
                "message_id": str(uuid4()),
            }

    async def _call_ai_provider(
        self,
        provider: str,
        model: str,
        messages: List[Dict[str, str]],
        stream: bool = False,
    ) -> Dict[str, Any]:
        """
        Call AI provider API.

        Args:
            provider: AI provider (openai, anthropic, google)
            model: Model name
            messages: Conversation messages
            stream: Whether to stream response

        Returns:
            AI response data
        """
        message_id = str(uuid4())
        
        try:
            if provider == "openai":
                return await self._call_openai(model, messages, message_id, stream)
            elif provider == "anthropic":
                return await self._call_anthropic(model, messages, message_id, stream)
            else:
                logger.warning(
                    "unsupported_provider",
                    provider=provider,
                    model=model,
                )
                return {
                    "response": f"Provider '{provider}' is not yet supported. Supported providers: openai, anthropic.",
                    "tokens_used": 20,
                    "cost_usd": 0.0,
                    "message_id": message_id,
                }
        except Exception as e:
            logger.error(
                "ai_provider_call_failed",
                provider=provider,
                model=model,
                error=str(e),
                exc_info=True,
            )
            return {
                "response": f"I apologize, but I encountered an error while processing your request: {str(e)}",
                "tokens_used": 20,
                "cost_usd": 0.0,
                "message_id": message_id,
            }
    
    async def _call_openai(
        self,
        model: str,
        messages: List[Dict[str, str]],
        message_id: str,
        stream: bool = False,
    ) -> Dict[str, Any]:
        """Call OpenAI API."""
        try:
            response = await self.client.post(
                "https://api.openai.com/v1/chat/completions",
                headers={
                    "Authorization": f"Bearer {settings.OPENAI_API_KEY}",
                    "Content-Type": "application/json",
                },
                json={
                    "model": model,
                    "messages": messages,
                    "temperature": settings.TEMPERATURE,
                    "max_tokens": settings.MAX_TOKENS,
                },
                timeout=60.0,
            )
            
            if response.status_code == 200:
                data = response.json()
                usage = data.get("usage", {})
                
                # Calculate cost based on model
                prompt_tokens = usage.get("prompt_tokens", 0)
                completion_tokens = usage.get("completion_tokens", 0)
                total_tokens = usage.get("total_tokens", prompt_tokens + completion_tokens)
                
                # Rough cost calculation (update with actual pricing)
                cost_per_1k_tokens = 0.002 if "gpt-4" in model else 0.0005
                cost_usd = (total_tokens / 1000) * cost_per_1k_tokens
                
                return {
                    "response": data["choices"][0]["message"]["content"],
                    "tokens_used": total_tokens,
                    "cost_usd": cost_usd,
                    "message_id": message_id,
                }
            else:
                error_detail = response.text
                logger.error(
                    "openai_api_error",
                    status_code=response.status_code,
                    error=error_detail,
                )
                raise Exception(f"OpenAI API returned {response.status_code}: {error_detail}")
                
        except Exception as e:
            logger.error(
                "openai_call_failed",
                model=model,
                error=str(e),
            )
            raise
    
    async def _call_anthropic(
        self,
        model: str,
        messages: List[Dict[str, str]],
        message_id: str,
        stream: bool = False,
    ) -> Dict[str, Any]:
        """Call Anthropic API."""
        try:
            # Convert messages to Anthropic format
            system_message = None
            anthropic_messages = []
            
            for msg in messages:
                if msg["role"] == "system":
                    system_message = msg["content"]
                else:
                    anthropic_messages.append({
                        "role": msg["role"],
                        "content": msg["content"]
                    })
            
            request_body = {
                "model": model,
                "messages": anthropic_messages,
                "max_tokens": settings.MAX_TOKENS,
            }
            
            if system_message:
                request_body["system"] = system_message
            
            response = await self.client.post(
                "https://api.anthropic.com/v1/messages",
                headers={
                    "x-api-key": settings.ANTHROPIC_API_KEY,
                    "anthropic-version": "2023-06-01",
                    "Content-Type": "application/json",
                },
                json=request_body,
                timeout=60.0,
            )
            
            if response.status_code == 200:
                data = response.json()
                usage = data.get("usage", {})
                
                # Calculate cost based on model
                input_tokens = usage.get("input_tokens", 0)
                output_tokens = usage.get("output_tokens", 0)
                total_tokens = input_tokens + output_tokens
                
                # Rough cost calculation (update with actual pricing)
                cost_usd = (total_tokens / 1000) * 0.008
                
                return {
                    "response": data["content"][0]["text"],
                    "tokens_used": total_tokens,
                    "cost_usd": cost_usd,
                    "message_id": message_id,
                }
            else:
                error_detail = response.text
                logger.error(
                    "anthropic_api_error",
                    status_code=response.status_code,
                    error=error_detail,
                )
                raise Exception(f"Anthropic API returned {response.status_code}: {error_detail}")
                
        except Exception as e:
            logger.error(
                "anthropic_call_failed",
                model=model,
                error=str(e),
            )
            raise

    def _analyze_complexity(self, message: str, conversation: AIConversation) -> str:
        """Analyze message complexity."""
        message_length = len(message.split())
        conversation_length = conversation.get_message_count()

        # Simple heuristics for complexity
        if message_length > 100 or conversation_length > 10:
            return "high"
        elif message_length < 20 and conversation_length < 3:
            return "low"
        else:
            return "medium"

    def _classify_task_type(self, message: str, conversation: AIConversation) -> str:
        """Classify task type from message."""
        message_lower = message.lower()

        # Simple keyword-based classification
        if any(word in message_lower for word in ["code", "programming", "function", "class"]):
            return "code_generation"
        elif any(word in message_lower for word in ["explain", "how", "what", "why"]):
            return "explanation"
        elif any(word in message_lower for word in ["review", "check", "analyze"]):
            return "code_review"
        else:
            return "general_chat"

    def _determine_quality_priority(self, message: str, complexity: str) -> float:
        """Determine quality vs cost priority."""
        if complexity == "high":
            return 0.8  # High quality for complex tasks
        elif complexity == "low":
            return 0.3  # Cost-effective for simple tasks
        else:
            return 0.5  # Balanced for medium complexity

    async def get_conversation_history(self, conversation_id: UUID) -> Dict[str, Any]:
        """Get conversation history."""
        if conversation_id not in self.conversations:
            raise AIProcessingError(f"Conversation {conversation_id} not found")

        conversation = self.conversations[conversation_id]

        return {
            "conversation_id": conversation.conversation_id,
            "user_id": conversation.user_id,
            "message_count": conversation.get_message_count(),
            "messages": [
                {
                    "role": msg.role,
                    "content": msg.content,
                    "timestamp": msg.timestamp,
                }
                for msg in conversation.messages
            ],
            "created_at": conversation.created_at,
            "last_activity": conversation.last_activity,
            "status": "active",
        }

    async def cleanup_old_conversations(self, max_age_hours: int = 24) -> int:
        """Clean up old conversations."""
        cutoff_time = time.time() - (max_age_hours * 3600)
        to_remove = []

        for conv_id, conversation in self.conversations.items():
            if conversation.last_activity < cutoff_time:
                to_remove.append(conv_id)

        for conv_id in to_remove:
            del self.conversations[conv_id]

        if to_remove:
            logger.info("conversations_cleaned_up", count=len(to_remove))

        return len(to_remove)

    async def close(self):
        """Close service and cleanup resources."""
        await self.client.aclose()


# Global AI service instance
ai_service = AIService()

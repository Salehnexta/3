"""Synthetic data generation for accelerated learning."""

from typing import List, Dict, Any
import numpy as np
import asyncio
import structlog

logger = structlog.get_logger()


class SyntheticDataGenerator:
    """Generate synthetic training data."""
    
    DOMAINS = ["finance", "technology", "medical", "legal", "general"]
    
    COMPLEXITY_LEVELS = ["simple", "medium", "complex"]
    
    QUERY_TEMPLATES = {
        "finance": [
            "What are the key trends in {topic} for {year}?",
            "Explain the difference between {concept1} and {concept2}",
            "How do I value a {type} startup?",
            "What are the best practices for {activity}?",
            "Compare {option1} and {option2} for {purpose}"
        ],
        "technology": [
            "How does {technology} work?",
            "What are the advantages of {approach1} over {approach2}?",
            "Explain {concept} in simple terms",
            "What are the security implications of {technology}?",
            "How to implement {feature} using {framework}?"
        ],
        "medical": [
            "What are the symptoms of {condition}?",
            "How is {disease} treated?",
            "What are the side effects of {medication}?",
            "Explain the difference between {term1} and {term2}",
            "What causes {condition}?"
        ],
        "legal": [
            "What are the legal requirements for {activity}?",
            "Explain {legal_concept} in simple terms",
            "What are my rights regarding {situation}?",
            "How does {law} affect {group}?",
            "What is the difference between {term1} and {term2}?"
        ],
        "general": [
            "What is {topic}?",
            "How do I {action}?",
            "Why does {phenomenon} happen?",
            "What are the benefits of {activity}?",
            "Compare {option1} and {option2}"
        ]
    }
    
    def __init__(self):
        self.generated_count = 0
    
    async def generate_training_data(
        self,
        target_samples: int = 10000,
        domains: List[str] = None,
        complexity_levels: List[str] = None
    ) -> List[Dict[str, Any]]:
        """Generate synthetic training data."""
        
        if domains is None:
            domains = self.DOMAINS
        if complexity_levels is None:
            complexity_levels = self.COMPLEXITY_LEVELS
        
        logger.info("starting_synthetic_data_generation",
                   target_samples=target_samples,
                   domains=domains)
        
        samples_per_domain = target_samples // len(domains)
        
        all_samples = []
        
        for domain in domains:
            domain_samples = await self._generate_domain_samples(
                domain=domain,
                count=samples_per_domain,
                complexity_levels=complexity_levels
            )
            all_samples.extend(domain_samples)
        
        logger.info("synthetic_data_generation_completed",
                   total_samples=len(all_samples))
        
        return all_samples
    
    async def _generate_domain_samples(
        self,
        domain: str,
        count: int,
        complexity_levels: List[str]
    ) -> List[Dict[str, Any]]:
        """Generate samples for specific domain."""
        
        samples = []
        samples_per_complexity = count // len(complexity_levels)
        
        for complexity in complexity_levels:
            for i in range(samples_per_complexity):
                sample = await self._generate_single_sample(domain, complexity)
                samples.append(sample)
        
        logger.info("domain_samples_generated",
                   domain=domain,
                   count=len(samples))
        
        return samples
    
    async def _generate_single_sample(
        self,
        domain: str,
        complexity: str
    ) -> Dict[str, Any]:
        """Generate single training sample."""
        
        # Generate query
        query = self._generate_query(domain, complexity)
        
        # Generate multiple responses with different models/strategies
        responses = await self._generate_responses(query, domain, complexity)
        
        # Auto-evaluate responses
        evaluated_responses = []
        for response in responses:
            evaluation = await self._auto_evaluate(query, response, domain)
            evaluated_responses.append({
                "response": response,
                "evaluation": evaluation
            })
        
        self.generated_count += 1
        
        return {
            "id": self.generated_count,
            "query": query,
            "domain": domain,
            "complexity": complexity,
            "responses": evaluated_responses
        }
    
    def _generate_query(self, domain: str, complexity: str) -> str:
        """Generate query from templates."""
        
        templates = self.QUERY_TEMPLATES.get(domain, self.QUERY_TEMPLATES["general"])
        template = np.random.choice(templates)
        
        # Fill template with random terms
        filled = template
        
        # Simple placeholder filling
        placeholders = {
            "{topic}": ["AI", "blockchain", "cloud computing", "cybersecurity"],
            "{year}": ["2024", "2025"],
            "{concept1}": ["Series A", "Series B", "Seed funding"],
            "{concept2}": ["Angel investment", "VC funding"],
            "{type}": ["pre-revenue", "early-stage", "growth-stage"],
            "{activity}": ["due diligence", "fundraising", "valuation"],
            "{option1}": ["YC", "Techstars"],
            "{option2}": ["500 Startups", "Seedcamp"],
            "{purpose}": ["early-stage startups", "scaling companies"],
            "{technology}": ["blockchain", "machine learning", "quantum computing"],
            "{approach1}": ["microservices", "serverless"],
            "{approach2}": ["monolithic architecture", "traditional hosting"],
            "{concept}": ["REST API", "GraphQL", "WebSockets"],
            "{feature}": ["authentication", "real-time updates"],
            "{framework}": ["React", "Vue", "Angular"],
            "{condition}": ["diabetes", "hypertension"],
            "{disease}": ["COVID-19", "influenza"],
            "{medication}": ["aspirin", "ibuprofen"],
            "{term1}": ["Type 1", "Type 2"],
            "{term2}": ["diabetes", "prediabetes"],
            "{legal_concept}": ["intellectual property", "contract law"],
            "{situation}": ["employment", "housing"],
            "{law}": ["GDPR", "CCPA"],
            "{group}": ["consumers", "businesses"],
            "{phenomenon}": ["inflation", "recession"],
            "{action}": ["start a business", "file taxes"]
        }
        
        for placeholder, options in placeholders.items():
            if placeholder in filled:
                filled = filled.replace(placeholder, np.random.choice(options))
        
        # Adjust complexity
        if complexity == "complex":
            filled = f"Provide a detailed analysis: {filled}"
        elif complexity == "medium":
            filled = f"Explain: {filled}"
        
        return filled
    
    async def _generate_responses(
        self,
        query: str,
        domain: str,
        complexity: str
    ) -> List[Dict[str, Any]]:
        """Generate multiple response variations."""
        
        models = ["gpt-4", "claude-3-opus", "gemini-pro", "gpt-3.5-turbo"]
        strategies = ["simple", "rag", "deep_research"]
        
        responses = []
        
        # Generate 3-5 variations
        num_variations = np.random.randint(3, 6)
        
        for _ in range(num_variations):
            model = np.random.choice(models)
            strategy = np.random.choice(strategies)
            
            response = {
                "model": model,
                "strategy": strategy,
                "text": self._generate_response_text(query, model, strategy, complexity),
                "latency": self._simulate_latency(model, strategy),
                "cost": self._simulate_cost(model, strategy),
                "has_citations": strategy in ["rag", "deep_research"]
            }
            
            responses.append(response)
        
        return responses
    
    def _generate_response_text(
        self,
        query: str,
        model: str,
        strategy: str,
        complexity: str
    ) -> str:
        """Generate synthetic response text."""
        
        # Quality varies by model
        quality_map = {
            "gpt-4": 0.9,
            "claude-3-opus": 0.85,
            "gemini-pro": 0.8,
            "gpt-3.5-turbo": 0.7
        }
        
        base_quality = quality_map.get(model, 0.75)
        
        # Strategy affects quality
        if strategy == "deep_research":
            base_quality += 0.05
        elif strategy == "rag":
            base_quality += 0.03
        
        # Simulate response based on quality
        if base_quality > 0.85:
            return f"High quality response to: {query[:50]}... [Detailed analysis with citations]"
        elif base_quality > 0.7:
            return f"Good response to: {query[:50]}... [Clear explanation]"
        else:
            return f"Basic response to: {query[:50]}... [Simple answer]"
    
    def _simulate_latency(self, model: str, strategy: str) -> float:
        """Simulate response latency."""
        
        base_latency = {
            "gpt-4": 3.0,
            "claude-3-opus": 2.5,
            "gemini-pro": 2.0,
            "gpt-3.5-turbo": 1.0
        }.get(model, 2.0)
        
        if strategy == "deep_research":
            base_latency *= 3
        elif strategy == "rag":
            base_latency += 1.0
        
        return base_latency + np.random.normal(0, 0.5)
    
    def _simulate_cost(self, model: str, strategy: str) -> float:
        """Simulate response cost."""
        
        base_cost = {
            "gpt-4": 0.03,
            "claude-3-opus": 0.025,
            "gemini-pro": 0.02,
            "gpt-3.5-turbo": 0.002
        }.get(model, 0.01)
        
        if strategy == "deep_research":
            base_cost *= 3
        elif strategy == "rag":
            base_cost += 0.005
        
        return base_cost + np.random.normal(0, 0.002)
    
    async def _auto_evaluate(
        self,
        query: str,
        response: Dict[str, Any],
        domain: str
    ) -> Dict[str, Any]:
        """Auto-evaluate response quality."""
        
        # Simulate evaluation scores
        model_quality = {
            "gpt-4": 0.9,
            "claude-3-opus": 0.85,
            "gemini-pro": 0.8,
            "gpt-3.5-turbo": 0.7
        }.get(response["model"], 0.75)
        
        strategy_bonus = {
            "deep_research": 0.05,
            "rag": 0.03,
            "simple": 0.0
        }.get(response["strategy"], 0.0)
        
        base_score = model_quality + strategy_bonus
        
        evaluation = {
            "groundedness": min(base_score + np.random.normal(0, 0.05), 1.0),
            "coherence": min(base_score + np.random.normal(0, 0.05), 1.0),
            "relevance": min(base_score + np.random.normal(0, 0.05), 1.0),
            "completeness": min(base_score + np.random.normal(0, 0.05), 1.0),
            "citation_quality": 0.9 if response["has_citations"] else 0.3
        }
        
        # Overall quality score
        evaluation["overall_quality"] = np.mean(list(evaluation.values()))
        
        # Simulated user rating
        if evaluation["overall_quality"] > 0.8:
            evaluation["rating"] = np.random.choice([4, 5], p=[0.3, 0.7])
        elif evaluation["overall_quality"] > 0.6:
            evaluation["rating"] = np.random.choice([3, 4], p=[0.6, 0.4])
        else:
            evaluation["rating"] = np.random.choice([1, 2, 3], p=[0.3, 0.5, 0.2])
        
        return evaluation

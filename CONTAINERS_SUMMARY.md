# NAE-2 Container Overview - Actual 11 Containers

## Core Application Services

### **nae2-frontend** (Port: 3002)
- **Role**: React/Next.js user interface
- **Connections**: nae2-gateway:80
- **Key Features**: User dashboard, conversation interface

### **nae2-gateway** (Port: 80)
- **Role**: Main API gateway and reverse proxy
- **Connections**: nae2-ai-engine:7001
- **Key Features**: Request routing, load balancing, health checks

### **nae2-ai-engine** (Port: 7001)
- **Role**: Core AI processing engine
- **Connections**: nae2-postgres:5432, nae2-redis:6379, nae2-rabbitmq:5672
- **Key Features**: LLM inference, model management, conversation processing

### **nae2-feedback-processor** (Port: 7005)
- **Role**: User feedback collection and analysis
- **Connections**: nae2-postgres:5432, nae2-redis:6379, nae2-rabbitmq:5672
- **Key Features**: Sentiment analysis, feedback aggregation

### **nae2-langgraph-orchestrator** (Port: 7003)
- **Role**: Intelligent workflow orchestrator
- **Connections**: nae2-postgres:5432, nae2-redis:6379
- **Key Features**: LangGraph workflows, task coordination

### **nae2-rag-learner** (Port: 7004)
- **Role**: RAG (Retrieval-Augmented Generation) system
- **Connections**: nae2-postgres:5432, nae2-redis:6379
- **Key Features**: Document learning, knowledge base updates

### **nae2-specialization-pack** (Port: 7009)
- **Role**: VC-Advisor specialization service
- **Connections**: Internal processing
- **Key Features**: VC-specific AI capabilities, policy enforcement

## Infrastructure Services

### **nae2-postgres** (Port: 5432)
- **Role**: Primary PostgreSQL database with pgvector extension
- **Connections**: All services connect directly
- **Features**: Conversation storage, vector embeddings, user data

### **nae2-redis** (Port: 6379)
- **Role**: Redis cache and session storage
- **Connections**: nae2-ai-engine, nae2-langgraph-orchestrator, nae2-rag-learner
- **Features**: Session management, caching, rate limiting

### **nae2-rabbitmq** (Port: 5672, Management: 15672)
- **Role**: Message queue system
- **Connections**: nae2-ai-engine, nae2-feedback-processor
- **Features**: Async task processing, event handling, message routing

### **nae2-grafana** (Port: 3001)
- **Role**: Monitoring dashboard and visualization
- **Connections**: Internal metrics collection
- **Features**: Service monitoring, performance dashboards, alerting

## Quick Connection Reference

| Service | Container Name | Internal URL | External URL |
|---------|----------------|--------------|--------------|
| Frontend | nae2-frontend | http://nae2-frontend:8080 | http://localhost:3002 |
| Gateway | nae2-gateway | http://nae2-gateway:80 | http://localhost:80 |
| AI Engine | nae2-ai-engine | http://nae2-ai-engine:7001 | http://localhost:7001 |
| Feedback | nae2-feedback-processor | http://nae2-feedback-processor:7005 | http://localhost:7005 |
| Orchestrator | nae2-langgraph-orchestrator | http://nae2-langgraph-orchestrator:7003 | http://localhost:7003 |
| RAG Learner | nae2-rag-learner | http://nae2-rag-learner:7004 | http://localhost:7004 |
| Specialization | nae2-specialization-pack | http://nae2-specialization-pack:7009 | http://localhost:7009 |
| PostgreSQL | nae2-postgres | nae2-postgres:5432 | localhost:5432 |
| Redis | nae2-redis | nae2-redis:6379 | localhost:6379 |
| RabbitMQ | nae2-rabbitmq | nae2-rabbitmq:5672 | localhost:5672 |
| Grafana | nae2-grafana | http://nae2-grafana:3000 | http://localhost:3001 |

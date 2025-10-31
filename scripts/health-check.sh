#!/bin/bash
# Health check for all 14 containers

echo "🏥 NAE-2 Health Check"
echo "===================="

SERVICES=(
  "nae2-postgres:5432"
  "nae2-redis:6379"
  "nae2-rabbitmq:5672"
  "nae2-ai-engine:7001"
  "nae2-langgraph-orchestrator:7003"
  "nae2-rag-learner:7004"
  "learning-hub:7005"
  "nae2-model-router:7007"
  "nae2-connectors:7008"
  "nae2-specialization-pack:7009"
  "nae2-gateway:80"
  "nae2-frontend:3002"
  "nae2-prometheus:9090"
  "nae2-grafana:3001"
)

for service in "${SERVICES[@]}"; do
  name=$(echo $service | cut -d: -f1)
  port=$(echo $service | cut -d: -f2)
  
  if docker ps | grep -q $name; then
    if nc -z localhost $port 2>/dev/null; then
      echo "✅ $name (port $port)"
    else
      echo "⚠️  $name running but port $port not responding"
    fi
  else
    echo "❌ $name not running"
  fi
done

echo ""
echo "Run 'docker-compose ps' for details"

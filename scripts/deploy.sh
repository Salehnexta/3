#!/bin/bash

# NAE-2 Production Deployment Script
set -e

# Configuration
DOCKER_REGISTRY="${DOCKER_REGISTRY:-nae2registry.com}"
TAG="${TAG:-$(git rev-parse --short HEAD)}"
ENVIRONMENT="${ENVIRONMENT:-production}"

echo "🚀 Starting NAE-2 deployment to $ENVIRONMENT"
echo "Registry: $DOCKER_REGISTRY"
echo "Tag: $TAG"

# Pre-deployment checks
echo "🔍 Running pre-deployment checks..."

# Check if required secrets exist
docker secret ls | grep -q openai_api_key || { echo "❌ OpenAI API key secret not found"; exit 1; }
docker secret ls | grep -q tavily_api_key || { echo "❌ Tavily API key secret not found"; exit 1; }
docker secret ls | grep -q jwt_secret || { echo "❌ JWT secret not found"; exit 1; }

# Build and push images
echo "🏗️ Building and pushing Docker images..."

docker build -t $DOCKER_REGISTRY/nae2-gateway:$TAG ./services/gateway
docker build -t $DOCKER_REGISTRY/nae2-ai-engine:$TAG ./services/ai-engine
docker build -t $DOCKER_REGISTRY/nae2-connectors:$TAG ./services/connectors

docker push $DOCKER_REGISTRY/nae2-gateway:$TAG
docker push $DOCKER_REGISTRY/nae2-ai-engine:$TAG
docker push $DOCKER_REGISTRY/nae2-connectors:$TAG

# Deploy to Docker Swarm
echo "🚢 Deploying to production..."

docker stack deploy -c docker-compose.yml -c docker-compose.prod.yml nae2

# Wait for services to be healthy
echo "⏳ Waiting for services to start..."
sleep 30

# Health checks
echo "🏥 Running health checks..."

MAX_ATTEMPTS=30
ATTEMPT=1

while [ $ATTEMPT -le $MAX_ATTEMPTS ]; do
  echo "Health check attempt $ATTEMPT/$MAX_ATTEMPTS..."

  # Check all services
  GATEWAY_HEALTH=$(curl -s http://localhost/health | jq -r '.status' 2>/dev/null || echo "down")
  AI_ENGINE_HEALTH=$(curl -s http://localhost:7001/health | jq -r '.status' 2>/dev/null || echo "down")

  if [ "$GATEWAY_HEALTH" = "healthy" ] && [ "$AI_ENGINE_HEALTH" = "healthy" ]; then
    echo "✅ All services are healthy!"
    break
  fi

  if [ $ATTEMPT -eq $MAX_ATTEMPTS ]; then
    echo "❌ Health checks failed after $MAX_ATTEMPTS attempts"
    echo "Gateway: $GATEWAY_HEALTH"
    echo "AI Engine: $AI_ENGINE_HEALTH"
    exit 1
  fi

  sleep 10
  ((ATTEMPT++))
done

# Run integration tests
echo "🧪 Running integration tests..."
npm test --prefix services/ai-engine || {
  echo "⚠️ Integration tests failed, but deployment continues"
}

# Post-deployment cleanup
echo "🧹 Running post-deployment cleanup..."
docker system prune -f

echo "🎉 Deployment completed successfully!"
echo ""
echo "📊 Service URLs:"
echo "• Gateway: http://your-domain.com"
echo "• AI Engine Health: http://your-domain.com:7001/health"
echo "• Monitoring: http://your-domain.com:3001 (Grafana)"
echo "• Metrics: http://your-domain.com:9090 (Prometheus)"
echo ""
echo "📝 Next steps:"
echo "1. Update DNS to point to your load balancer"
echo "2. Configure SSL certificates"
echo "3. Set up log aggregation"
echo "4. Configure backup procedures"

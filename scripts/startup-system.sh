#!/bin/bash
# System Architect + DevOps Engineer: Proper System Startup
# Starts all services in correct dependency order

set -e

echo "🚀 Starting NAE-2 System"
echo "======================="
echo ""

cd "$(dirname "$0")/.."

# Step 1: Start databases
echo "📦 Step 1: Starting databases..."
docker-compose --env-file .env.test up -d nae2-postgres nae2-redis nae2-rabbitmq
echo "⏳ Waiting for databases to be healthy (30s)..."
sleep 30

# Step 2: Check database health
echo ""
echo "🏥 Step 2: Checking database health..."
docker exec nae2-postgres pg_isready -U nexta && echo "✅ PostgreSQL ready" || echo "❌ PostgreSQL not ready"
docker exec nae2-redis redis-cli ping && echo "✅ Redis ready" || echo "❌ Redis not ready"

# Step 3: Start AI Engine
echo ""
echo "🤖 Step 3: Starting AI Engine..."
docker-compose --env-file .env.test up -d nae2-ai-engine
echo "⏳ Waiting for AI Engine (20s)..."
sleep 20

# Step 4: Start Model Router  
echo ""
echo "🔀 Step 4: Starting Model Router..."
docker-compose --env-file .env.test up -d nae2-model-router
sleep 10

# Step 5: Start Gateway
echo ""
echo "🚪 Step 5: Starting Gateway..."
docker-compose --env-file .env.test up -d nae2-gateway
sleep 10

# Step 6: Start Frontend & nginx
echo ""
echo "🎨 Step 6: Starting Frontend & nginx..."
docker-compose --env-file .env.test up -d nae2-frontend nae2-nginx
sleep 5

# Step 7: Show status
echo ""
echo "📊 Step 7: System Status"
echo "======================="
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}" | grep -v buildx

echo ""
echo "✅ System startup complete!"
echo ""
echo "🔗 Access Points:"
echo "  Frontend:     http://localhost:3002"
echo "  Frontend SSL: https://localhost"
echo "  AI Engine:    http://localhost:7001"
echo "  Model Router: http://localhost:7007"
echo ""
echo "📝 Next: Run ./scripts/verify-system.sh to verify"

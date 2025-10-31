#!/bin/bash
# Verify NAE-2 build completeness

echo "🔍 NAE-2 Build Verification"
echo "================================"

# Check docker-compose
echo -n "✓ docker-compose.yml: "
if [ -f docker-compose.yml ]; then
    SERVICES=$(docker-compose config --services 2>/dev/null | wc -l)
    echo "$SERVICES services defined"
    if [ "$SERVICES" -eq 14 ]; then
        echo "  ✅ Correct count (14)"
    else
        echo "  ❌ Expected 14, found $SERVICES"
    fi
else
    echo "❌ Missing"
fi

# Check .env
echo -n "✓ .env.example: "
if [ -f .env.example ]; then
    echo "✅ Present"
else
    echo "❌ Missing"
fi

# Check services
echo ""
echo "📦 Service Implementation Check:"
echo "================================"

SERVICES=(
    "ai-engine"
    "langgraph-orchestrator"
    "rag-learner"
    "learning-hub"
    "model-router"
    "specialization-pack"
    "connectors"
    "nae2-frontend"
)

for service in "${SERVICES[@]}"; do
    echo -n "  $service: "
    if [ -f "services/$service/Dockerfile" ]; then
        if [ -f "services/$service/requirements.txt" ] || [ -f "services/$service/package.json" ]; then
            echo "✅"
        else
            echo "⚠️  Missing dependencies file"
        fi
    else
        echo "❌ Missing Dockerfile"
    fi
done

# Check database
echo ""
echo "🗄️  Database Schemas:"
echo "================================"
for schema in 01_extensions 02_schema_conversations 03_schema_auth 04_schema_vc; do
    echo -n "  $schema.sql: "
    if [ -f "database/init/${schema}.sql" ]; then
        echo "✅"
    else
        echo "❌"
    fi
done

echo ""
echo "================================"
echo "Build verification complete!"
echo ""
echo "Ready to deploy:"
echo "  docker-compose up -d"

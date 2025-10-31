#!/bin/bash
# Pre-deployment checks for NAE-2

set -e

echo "🔍 NAE-2 Pre-Deployment Checks"
echo "================================"
echo ""

# Check Docker
echo -n "✓ Docker: "
if docker --version > /dev/null 2>&1; then
    echo "✅ $(docker --version | cut -d' ' -f3)"
else
    echo "❌ Docker not installed"
    exit 1
fi

# Check Docker Compose
echo -n "✓ Docker Compose: "
if docker-compose --version > /dev/null 2>&1; then
    echo "✅ $(docker-compose --version | cut -d' ' -f4)"
else
    echo "❌ Docker Compose not installed"
    exit 1
fi

# Check .env
echo -n "✓ .env file: "
if [ -f .env ]; then
    echo "✅ Present"
    
    # Check critical variables
    if ! grep -q "OPENAI_API_KEY=sk-" .env; then
        echo "  ⚠️  Warning: OPENAI_API_KEY not set properly"
    fi
else
    echo "⚠️  Missing (will use .env.example defaults)"
fi

# Validate docker-compose.yml
echo -n "✓ docker-compose.yml: "
if docker-compose config > /dev/null 2>&1; then
    echo "✅ Valid"
else
    echo "❌ Invalid YAML"
    exit 1
fi

# Check disk space
echo -n "✓ Disk space: "
AVAILABLE=$(df -h . | awk 'NR==2 {print $4}')
echo "$AVAILABLE available"

# Check required ports
echo ""
echo "🔌 Port Availability Check:"
PORTS=(5432 6379 5672 7001 7003 7004 7005 7007 7008 7009 80 3002 9090 3001)
for port in "${PORTS[@]}"; do
    if lsof -Pi :$port -sTCP:LISTEN -t >/dev/null 2>&1; then
        echo "  ⚠️  Port $port is already in use"
    else
        echo "  ✅ Port $port available"
    fi
done

echo ""
echo "================================"
echo "✅ Pre-deployment checks complete!"
echo ""
echo "To deploy:"
echo "  docker-compose up -d"

#!/bin/bash
# NAE-2 Stability Check Script
# يفحص جميع جوانب استقرار النظام

set -e

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

SCORE=0
TOTAL=0

check() {
    TOTAL=$((TOTAL + 1))
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✓${NC} $1"
        SCORE=$((SCORE + 1))
    else
        echo -e "${RED}✗${NC} $1"
    fi
}

warn() {
    echo -e "${YELLOW}⚠${NC} $1"
}

echo "=========================================="
echo "  NAE-2 Stability Check"
echo "=========================================="
echo ""

# 1. Security Checks
echo "🔒 1. Security Checks"
echo "----------------------------------------"

# Check if .env exists
if [ -f .env ]; then
    check ".env file exists"
    
    # Check for default passwords
    if grep -q "POSTGRES_PASSWORD=$" .env || grep -q "POSTGRES_PASSWORD=\"\"" .env; then
        warn "PostgreSQL password is empty!"
    else
        check "PostgreSQL password is set"
    fi
    
    if grep -q "REDIS_PASSWORD=$" .env || grep -q "REDIS_PASSWORD=\"\"" .env; then
        warn "Redis password is empty!"
    else
        check "Redis password is set"
    fi
    
    if grep -q "JWT_SECRET=$" .env || grep -q "JWT_SECRET=\"\"" .env; then
        warn "JWT secret is empty!"
    else
        check "JWT secret is set"
    fi
else
    warn ".env file not found!"
fi

echo ""

# 2. Services Health
echo "🏥 2. Services Health"
echo "----------------------------------------"

HEALTHY=$(docker-compose ps | grep -c "healthy" || true)
TOTAL_SERVICES=11

echo "Healthy services: $HEALTHY/$TOTAL_SERVICES"
if [ "$HEALTHY" -ge 8 ]; then
    check "Most services are healthy"
else
    warn "Only $HEALTHY/$TOTAL_SERVICES services are healthy"
fi

echo ""

# 3. Database Checks
echo "💾 3. Database Checks"
echo "----------------------------------------"

# Check PostgreSQL
if docker exec nae2-postgres pg_isready -U nexta > /dev/null 2>&1; then
    check "PostgreSQL is ready"
else
    warn "PostgreSQL is not ready"
fi

# Check pgvector
PGVECTOR=$(docker exec nae2-postgres psql -U nexta -d nexta_main -t -c "SELECT extversion FROM pg_extension WHERE extname = 'vector';" 2>/dev/null | tr -d ' ' || echo "")
if [ -n "$PGVECTOR" ]; then
    check "pgvector extension installed (v$PGVECTOR)"
else
    warn "pgvector extension not found"
fi

# Check data
DOCS=$(docker exec nae2-postgres psql -U nexta -d nexta_main -t -c "SELECT COUNT(*) FROM knowledge.documents;" 2>/dev/null | tr -d ' ' || echo "0")
CHUNKS=$(docker exec nae2-postgres psql -U nexta -d nexta_main -t -c "SELECT COUNT(*) FROM knowledge.doc_chunks WHERE embedding IS NOT NULL;" 2>/dev/null | tr -d ' ' || echo "0")

echo "Documents: $DOCS | Chunks with embeddings: $CHUNKS"
if [ "$CHUNKS" -gt 0 ]; then
    check "Vector database has data"
else
    warn "No embeddings in database"
fi

echo ""

# 4. Performance Checks
echo "⚡ 4. Performance Checks"
echo "----------------------------------------"

# Check Redis
if docker exec nae2-redis redis-cli ping > /dev/null 2>&1; then
    check "Redis is responding"
else
    warn "Redis is not responding"
fi

# Check AI Engine response time
START=$(date +%s%N)
RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:7001/health --max-time 5 || echo "000")
END=$(date +%s%N)
DURATION=$(( (END - START) / 1000000 ))

if [ "$RESPONSE" = "200" ] && [ "$DURATION" -lt 1000 ]; then
    check "AI Engine responds quickly (${DURATION}ms)"
elif [ "$RESPONSE" = "200" ]; then
    warn "AI Engine responds slowly (${DURATION}ms)"
else
    warn "AI Engine not responding"
fi

echo ""

# 5. Monitoring
echo "📊 5. Monitoring"
echo "----------------------------------------"

# Check Grafana
if curl -s http://localhost:3001/api/health | grep -q "ok" 2>/dev/null; then
    check "Grafana is running"
else
    warn "Grafana is not accessible"
fi

# Check Prometheus (if running)
if docker ps | grep -q prometheus 2>/dev/null; then
    check "Prometheus is running"
else
    warn "Prometheus not found"
fi

echo ""

# 6. Backups
echo "💿 6. Backups"
echo "----------------------------------------"

if [ -d "database/backups" ]; then
    BACKUP_COUNT=$(ls -1 database/backups/*.sql 2>/dev/null | wc -l || echo "0")
    if [ "$BACKUP_COUNT" -gt 0 ]; then
        LATEST=$(ls -t database/backups/*.sql 2>/dev/null | head -1)
        BACKUP_AGE=$(( ($(date +%s) - $(stat -f %m "$LATEST" 2>/dev/null || stat -c %Y "$LATEST" 2>/dev/null || echo "0")) / 86400 ))
        
        if [ "$BACKUP_AGE" -le 1 ]; then
            check "Recent backup exists (<24h old)"
        else
            warn "Latest backup is $BACKUP_AGE days old"
        fi
    else
        warn "No backups found"
    fi
else
    warn "Backup directory not found"
fi

echo ""

# 7. Resources
echo "💻 7. Resource Usage"
echo "----------------------------------------"

# Check disk space
DISK_USAGE=$(df -h . | tail -1 | awk '{print $5}' | sed 's/%//')
if [ "$DISK_USAGE" -lt 80 ]; then
    check "Disk usage is healthy ($DISK_USAGE%)"
else
    warn "Disk usage is high ($DISK_USAGE%)"
fi

# Check Docker disk usage
DOCKER_DISK=$(docker system df --format "{{.Type}}\t{{.Size}}" 2>/dev/null | grep "Images" | awk '{print $2}' || echo "Unknown")
echo "Docker images size: $DOCKER_DISK"

echo ""

# 8. Configuration
echo "⚙️  8. Configuration"
echo "----------------------------------------"

# Check if SSL certs exist
if [ -d "config/ssl" ] && [ "$(ls -A config/ssl 2>/dev/null)" ]; then
    check "SSL certificates directory exists"
else
    warn "SSL certificates not configured"
fi

# Check rate limiting config
if grep -q "RATE_LIMIT" .env 2>/dev/null; then
    check "Rate limiting configured"
else
    warn "Rate limiting not configured"
fi

echo ""

# Final Score
echo "=========================================="
echo "  Final Score: $SCORE/$TOTAL"
echo "=========================================="

PERCENTAGE=$(( SCORE * 100 / TOTAL ))

if [ "$PERCENTAGE" -ge 90 ]; then
    echo -e "${GREEN}✓ System is STABLE${NC}"
    exit 0
elif [ "$PERCENTAGE" -ge 70 ]; then
    echo -e "${YELLOW}⚠ System is MOSTLY STABLE (needs attention)${NC}"
    exit 1
else
    echo -e "${RED}✗ System is UNSTABLE (immediate action required)${NC}"
    exit 2
fi

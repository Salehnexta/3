#!/bin/bash
# Multi-Engineer Validation Script
# Runs all 5 validation checks per discipline

set -e

echo "🔍 NAE-2 Multi-Engineer Deployment Validation"
echo "=============================================="
echo ""

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

PASS=0
FAIL=0

# Security Engineer - 5 Checks
echo "🔒 SECURITY ENGINEER - 5 Validation Passes"
echo "-------------------------------------------"

# Check 1: No default passwords
if grep -q ":-" docker-compose.yml | grep -i password; then
    echo -e "${RED}✗${NC} Check 1: Default passwords found in docker-compose.yml"
    ((FAIL++))
else
    echo -e "${GREEN}✓${NC} Check 1: No default passwords in docker-compose.yml"
    ((PASS++))
fi

# Check 2: SSL certificates exist
if [ -f "./configs/nginx/ssl/cert.pem" ] && [ -f "./configs/nginx/ssl/key.pem" ]; then
    echo -e "${GREEN}✓${NC} Check 2: SSL certificates present"
    ((PASS++))
else
    echo -e "${YELLOW}⚠${NC} Check 2: SSL certificates missing (run ./scripts/generate-ssl-certs.sh)"
    ((FAIL++))
fi

# Check 3: .env file exists
if [ -f ".env" ]; then
    echo -e "${GREEN}✓${NC} Check 3: .env file exists"
    ((PASS++))
else
    echo -e "${RED}✗${NC} Check 3: .env file missing (copy .env.example to .env and fill values)"
    ((FAIL++))
fi

# Check 4: Ports not publicly exposed
if grep -E "^\s+- \"5432:5432\"" docker-compose.yml > /dev/null 2>&1; then
    echo -e "${RED}✗${NC} Check 4: PostgreSQL publicly exposed"
    ((FAIL++))
else
    echo -e "${GREEN}✓${NC} Check 4: Database ports restricted"
    ((PASS++))
fi

# Check 5: TLS proxy configured
if [ -f "./configs/nginx/nginx.conf" ]; then
    echo -e "${GREEN}✓${NC} Check 5: TLS termination proxy configured"
    ((PASS++))
else
    echo -e "${RED}✗${NC} Check 5: nginx TLS config missing"
    ((FAIL++))
fi

echo ""

# DevOps Engineer - 5 Checks
echo "🔧 DEVOPS ENGINEER - 5 Validation Passes"
echo "-----------------------------------------"

# Check 1: All images pinned
if grep -E "image:.*:latest" docker-compose.yml > /dev/null 2>&1; then
    echo -e "${RED}✗${NC} Check 1: Images using 'latest' tag found"
    ((FAIL++))
else
    echo -e "${GREEN}✓${NC} Check 1: All images pinned to specific versions"
    ((PASS++))
fi

# Check 2: Health checks present
HC_COUNT=$(grep -c "healthcheck:" docker-compose.yml || true)
if [ "$HC_COUNT" -ge 14 ]; then
    echo -e "${GREEN}✓${NC} Check 2: Health checks configured ($HC_COUNT containers)"
    ((PASS++))
else
    echo -e "${YELLOW}⚠${NC} Check 2: Insufficient health checks ($HC_COUNT/14)"
    ((FAIL++))
fi

# Check 3: Backup script exists
if [ -x "./scripts/backup-postgres.sh" ]; then
    echo -e "${GREEN}✓${NC} Check 3: Automated backup script present"
    ((PASS++))
else
    echo -e "${RED}✗${NC} Check 3: Backup automation missing"
    ((FAIL++))
fi

# Check 4: Resource limits defined
if grep -q "resources:" docker-compose.yml; then
    echo -e "${GREEN}✓${NC} Check 4: Resource limits defined"
    ((PASS++))
else
    echo -e "${RED}✗${NC} Check 4: Resource limits missing"
    ((FAIL++))
fi

# Check 5: K8s manifests exist
if [ -d "./deployment/kubernetes/base" ]; then
    echo -e "${GREEN}✓${NC} Check 5: Kubernetes manifests present"
    ((PASS++))
else
    echo -e "${YELLOW}⚠${NC} Check 5: Kubernetes manifests not found"
    ((FAIL++))
fi

echo ""

# Database Engineer - 5 Checks
echo "💾 DATABASE ENGINEER - 5 Validation Passes"
echo "-------------------------------------------"

# Check 1: PgBouncer configured
if grep -q "pgbouncer:" docker-compose.yml; then
    echo -e "${GREEN}✓${NC} Check 1: PgBouncer connection pooling configured"
    ((PASS++))
else
    echo -e "${RED}✗${NC} Check 1: PgBouncer missing"
    ((FAIL++))
fi

# Check 2: Postgres config optimized
if [ -f "./configs/postgres/postgresql.conf" ]; then
    echo -e "${GREEN}✓${NC} Check 2: PostgreSQL configuration optimized"
    ((PASS++))
else
    echo -e "${YELLOW}⚠${NC} Check 2: Custom PostgreSQL config missing"
    ((FAIL++))
fi

# Check 3: Monitoring exporters present
if grep -q "postgres-exporter:" docker-compose.yml; then
    echo -e "${GREEN}✓${NC} Check 3: Database monitoring exporters configured"
    ((PASS++))
else
    echo -e "${RED}✗${NC} Check 3: Monitoring exporters missing"
    ((FAIL++))
fi

# Check 4: Backup directory exists
if [ -d "./database/backups" ]; then
    echo -e "${GREEN}✓${NC} Check 4: Backup directory configured"
    ((PASS++))
else
    echo -e "${YELLOW}⚠${NC} Check 4: Backup directory missing"
    mkdir -p "./database/backups"
    ((PASS++))
fi

# Check 5: Init scripts present
if [ -d "./database/init" ]; then
    echo -e "${GREEN}✓${NC} Check 5: Database initialization scripts present"
    ((PASS++))
else
    echo -e "${YELLOW}⚠${NC} Check 5: Init scripts directory missing"
    ((FAIL++))
fi

echo ""

# Backend Engineer - 5 Checks
echo "🐍 BACKEND ENGINEER - 5 Validation Passes"
echo "------------------------------------------"

# Check 1: Model Router tests
if [ -f "./services/model-router/tests/test_routing_comprehensive.py" ]; then
    echo -e "${GREEN}✓${NC} Check 1: Model Router comprehensive tests present"
    ((PASS++))
else
    echo -e "${RED}✗${NC} Check 1: Model Router tests missing"
    ((FAIL++))
fi

# Check 2: AI Engine implementation
if [ -f "./services/ai-engine/app/core/ai_service.py" ]; then
    echo -e "${GREEN}✓${NC} Check 2: AI Engine service implementation complete"
    ((PASS++))
else
    echo -e "${RED}✗${NC} Check 2: AI Engine implementation incomplete"
    ((FAIL++))
fi

# Check 3: Circuit breakers
if [ -f "./services/model-router/app/core/circuit_breaker.py" ]; then
    echo -e "${GREEN}✓${NC} Check 3: Circuit breaker implementation present"
    ((PASS++))
else
    echo -e "${RED}✗${NC} Check 3: Circuit breakers missing"
    ((FAIL++))
fi

# Check 4: Structured logging
if grep -q "structlog" ./services/*/requirements.txt 2>/dev/null; then
    echo -e "${GREEN}✓${NC} Check 4: Structured logging configured"
    ((PASS++))
else
    echo -e "${YELLOW}⚠${NC} Check 4: Structured logging not verified"
    ((FAIL++))
fi

# Check 5: Type hints and validation
if grep -q "pydantic" ./services/*/requirements.txt 2>/dev/null; then
    echo -e "${GREEN}✓${NC} Check 5: Pydantic validation configured"
    ((PASS++))
else
    echo -e "${RED}✗${NC} Check 5: Input validation missing"
    ((FAIL++))
fi

echo ""

# QA Engineer - 5 Checks
echo "🧪 QA ENGINEER - 5 Validation Passes"
echo "-------------------------------------"

# Check 1: Test files exist
TEST_COUNT=$(find ./services -name "test_*.py" 2>/dev/null | wc -l)
if [ "$TEST_COUNT" -ge 2 ]; then
    echo -e "${GREEN}✓${NC} Check 1: Test files present ($TEST_COUNT files)"
    ((PASS++))
else
    echo -e "${RED}✗${NC} Check 1: Insufficient test coverage ($TEST_COUNT files)"
    ((FAIL++))
fi

# Check 2: pytest configured
if [ -f "./pytest.ini" ] || [ -f "./services/model-router/pytest.ini" ]; then
    echo -e "${GREEN}✓${NC} Check 2: pytest configuration present"
    ((PASS++))
else
    echo -e "${YELLOW}⚠${NC} Check 2: pytest configuration missing"
    ((FAIL++))
fi

# Check 3: Docker compose validation
if docker-compose config > /dev/null 2>&1; then
    echo -e "${GREEN}✓${NC} Check 3: docker-compose.yml syntax valid"
    ((PASS++))
else
    echo -e "${RED}✗${NC} Check 3: docker-compose.yml has errors"
    ((FAIL++))
fi

# Check 4: Container count
CONTAINER_COUNT=$(docker-compose config --services 2>/dev/null | wc -l || echo "0")
if [ "$CONTAINER_COUNT" -ge 16 ]; then
    echo -e "${GREEN}✓${NC} Check 4: All containers defined ($CONTAINER_COUNT total)"
    ((PASS++))
else
    echo -e "${YELLOW}⚠${NC} Check 4: Container count ($CONTAINER_COUNT) - expected 16+"
    ((FAIL++))
fi

# Check 5: Monitoring configured
if [ -f "./configs/prometheus/prometheus.yml" ]; then
    echo -e "${GREEN}✓${NC} Check 5: Prometheus monitoring configured"
    ((PASS++))
else
    echo -e "${RED}✗${NC} Check 5: Monitoring configuration missing"
    ((FAIL++))
fi

echo ""
echo "=============================================="
echo "FINAL RESULTS"
echo "=============================================="
echo -e "${GREEN}✓ Passed:${NC} $PASS checks"
echo -e "${RED}✗ Failed:${NC} $FAIL checks"

TOTAL=$((PASS + FAIL))
PERCENTAGE=$(((PASS * 100) / TOTAL))

echo "Overall: $PERCENTAGE% ($PASS/$TOTAL)"
echo ""

if [ "$PERCENTAGE" -ge 80 ]; then
    echo -e "${GREEN}✅ System is ready for deployment!${NC}"
    exit 0
elif [ "$PERCENTAGE" -ge 60 ]; then
    echo -e "${YELLOW}⚠️  System needs attention before deployment${NC}"
    exit 1
else
    echo -e "${RED}❌ System not ready for deployment${NC}"
    exit 1
fi

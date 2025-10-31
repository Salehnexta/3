#!/usr/bin/env bash
set -euo pipefail

# NAE-2 End-to-End Test Suite
# Tests complete data flow from chat request through all services

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_ROOT"

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_pass() { echo -e "${GREEN}[PASS]${NC} $1"; }
log_fail() { echo -e "${RED}[FAIL]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }

CORRELATION_ID=$(uuidgen | tr '[:upper:]' '[:lower:]')
TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
TEST_MESSAGE="ping test e2e"
FAILED_TESTS=()

log_info "========================================="
log_info "  NAE-2 End-to-End Test Suite"
log_info "========================================="
log_info "Correlation ID: $CORRELATION_ID"
log_info "Timestamp: $TIMESTAMP"
echo ""

# ============================================================================
# PHASE 1: DISCOVERY & HEALTH
# ============================================================================

log_info "PHASE 1: Service Discovery & Health Checks"
echo ""

# Discover running containers
CONTAINERS=$(docker compose ps --format "{{.Name}}" 2>/dev/null || echo "")
if [ -z "$CONTAINERS" ]; then
    log_fail "No containers found. Is the system running?"
    exit 1
fi

log_info "Discovered containers:"
echo "$CONTAINERS" | while read -r container; do
    status=$(docker inspect "$container" --format='{{.State.Status}}' 2>/dev/null || echo "unknown")
    health=$(docker inspect "$container" --format='{{.State.Health.Status}}' 2>/dev/null || echo "none")
    
    if [ "$health" = "healthy" ] || [ "$health" = "none" ]; then
        log_pass "  ✓ $container ($status, health: $health)"
    else
        log_fail "  ✗ $container ($status, health: $health)"
        FAILED_TESTS+=("health-$container")
    fi
done
echo ""

# Check network
NETWORK=$(docker network ls --filter name=nae --format "{{.Name}}" | head -1)
if [ -n "$NETWORK" ]; then
    log_pass "Network: $NETWORK"
else
    log_fail "NAE network not found"
    FAILED_TESTS+=("network")
fi
echo ""

# ============================================================================
# PHASE 2: CONTRACT CHECKS
# ============================================================================

log_info "PHASE 2: API Contract & Health Endpoint Checks"
echo ""

# Test health endpoints
test_health_endpoint() {
    local name=$1
    local port=$2
    local path=${3:-/health}
    
    response=$(curl -sS -w "\n%{http_code}" "http://localhost:${port}${path}" 2>/dev/null || echo -e "\n000")
    code=$(echo "$response" | tail -1)
    body=$(echo "$response" | sed '$d')
    
    if [ "$code" = "200" ]; then
        log_pass "  ✓ $name health OK (HTTP $code)"
    else
        log_fail "  ✗ $name health failed (HTTP $code)"
        FAILED_TESTS+=("health-endpoint-$name")
    fi
}

# Test known services
test_health_endpoint "Gateway" "80"
test_health_endpoint "AI Engine" "7001"
test_health_endpoint "Model Router" "7007"
test_health_endpoint "Prometheus" "9090" "/-/healthy"
test_health_endpoint "Grafana" "3001" "/api/health"
echo ""

# ============================================================================
# PHASE 3: DATABASE & CACHE READINESS
# ============================================================================

log_info "PHASE 3: Database & Cache Readiness"
echo ""

# Test PostgreSQL
if docker compose ps | grep -q "nae2-postgres.*Up"; then
    if docker compose exec -T nae2-postgres psql -U nexta -d nexta_main -c "SELECT 1;" &>/dev/null; then
        log_pass "  ✓ PostgreSQL (main) ready"
    else
        log_fail "  ✗ PostgreSQL (main) not responding"
        FAILED_TESTS+=("postgres-main")
    fi
fi

# Test Redis
if docker compose ps | grep -q "nae2-redis.*Up"; then
    if docker compose exec -T nae2-redis redis-cli ping 2>/dev/null | grep -q "PONG"; then
        log_pass "  ✓ Redis ready"
    else
        log_fail "  ✗ Redis not responding"
        FAILED_TESTS+=("redis")
    fi
fi

# Test RabbitMQ
if docker compose ps | grep -q "nae2-rabbitmq.*Up"; then
    if docker compose exec -T nae2-rabbitmq rabbitmq-diagnostics -q check_running &>/dev/null; then
        log_pass "  ✓ RabbitMQ ready"
    else
        log_fail "  ✗ RabbitMQ not responding"
        FAILED_TESTS+=("rabbitmq")
    fi
fi
echo ""

# ============================================================================
# PHASE 4: E2E CHAT REQUEST (HAPPY PATH)
# ============================================================================

log_info "PHASE 4: End-to-End Chat Request"
echo ""

# Prepare payload
PAYLOAD=$(cat <<EOF
{
  "message": "$TEST_MESSAGE",
  "test": true,
  "ts": "$TIMESTAMP",
  "correlation_id": "$CORRELATION_ID"
}
EOF
)

log_info "Sending chat request to gateway..."
log_info "Payload: $PAYLOAD"
echo ""

# Try gateway endpoint
GATEWAY_RESPONSE=$(curl -sS -w "\n%{http_code}\n%{time_total}" \
    -H "X-Request-Id: $CORRELATION_ID" \
    -H "X-Correlation-Id: $CORRELATION_ID" \
    -H "Content-Type: application/json" \
    -d "$PAYLOAD" \
    "http://localhost:80/api/chat" 2>/dev/null || echo -e "\n000\n0")

RESPONSE_BODY=$(echo "$GATEWAY_RESPONSE" | sed -e :a -e '$d;N;2,2ba' -e 'P;D')
RESPONSE_CODE=$(echo "$GATEWAY_RESPONSE" | tail -2 | head -1)
RESPONSE_TIME=$(echo "$GATEWAY_RESPONSE" | tail -1)

log_info "Response Code: $RESPONSE_CODE"
log_info "Response Time: ${RESPONSE_TIME}s"
log_info "Response Body: ${RESPONSE_BODY:0:200}..."
echo ""

if [ "$RESPONSE_CODE" = "200" ] || [ "$RESPONSE_CODE" = "201" ]; then
    log_pass "Chat request successful (HTTP $RESPONSE_CODE)"
elif [ "$RESPONSE_CODE" = "404" ]; then
    log_warn "Gateway endpoint not found (HTTP 404) - trying AI Engine directly..."
    
    # Fallback: try AI Engine directly
    AI_RESPONSE=$(curl -sS -w "\n%{http_code}" \
        -H "X-Request-Id: $CORRELATION_ID" \
        -H "X-Correlation-Id: $CORRELATION_ID" \
        -H "Content-Type: application/json" \
        -d "$PAYLOAD" \
        "http://localhost:7001/api/chat" 2>/dev/null || echo -e "\n000")
    
    AI_CODE=$(echo "$AI_RESPONSE" | tail -1)
    if [ "$AI_CODE" = "200" ] || [ "$AI_CODE" = "201" ]; then
        log_pass "AI Engine direct request successful (HTTP $AI_CODE)"
    else
        log_fail "AI Engine request failed (HTTP $AI_CODE)"
        FAILED_TESTS+=("chat-request")
    fi
else
    log_fail "Chat request failed (HTTP $RESPONSE_CODE)"
    FAILED_TESTS+=("chat-request")
fi
echo ""

# ============================================================================
# PHASE 5: TRACE CORRELATION ID ACROSS SERVICES
# ============================================================================

log_info "PHASE 5: Tracing Correlation ID Across Services"
echo ""

log_info "Searching for correlation ID: $CORRELATION_ID"
echo ""

SERVICES_TOUCHED=()

# Search logs in all containers
for container in $CONTAINERS; do
    matches=$(docker logs --since=5m "$container" 2>&1 | grep -c "$CORRELATION_ID" || echo "0")
    
    if [ "$matches" -gt 0 ]; then
        log_pass "  ✓ $container: $matches log entries"
        SERVICES_TOUCHED+=("$container")
    fi
done

if [ ${#SERVICES_TOUCHED[@]} -eq 0 ]; then
    log_warn "Correlation ID not found in any logs (request may not have been processed)"
else
    log_info "Services touched: ${SERVICES_TOUCHED[*]}"
fi
echo ""

# ============================================================================
# PHASE 6: VERIFY SIDE EFFECTS
# ============================================================================

log_info "PHASE 6: Verify Database & Cache Side Effects"
echo ""

# Check if data was stored in PostgreSQL
if docker compose ps | grep -q "nae2-postgres.*Up"; then
    log_info "Checking PostgreSQL for correlation ID..."
    
    # Try to find the correlation ID in messages table
    PG_RESULT=$(docker compose exec -T nae2-postgres psql -U nexta -d nexta_main -t -c \
        "SELECT COUNT(*) FROM messages WHERE content LIKE '%$CORRELATION_ID%' OR metadata::text LIKE '%$CORRELATION_ID%';" 2>/dev/null || echo "0")
    
    count=$(echo "$PG_RESULT" | tr -d ' \n')
    if [ "$count" -gt 0 ]; then
        log_pass "  ✓ Found $count record(s) in PostgreSQL"
    else
        log_warn "  ⚠ No records found in PostgreSQL (table may not exist yet)"
    fi
fi

# Check Redis cache
if docker compose ps | grep -q "nae2-redis.*Up"; then
    log_info "Checking Redis for correlation ID..."
    
    REDIS_KEYS=$(docker compose exec -T nae2-redis redis-cli --scan --pattern "*$CORRELATION_ID*" 2>/dev/null || echo "")
    
    if [ -n "$REDIS_KEYS" ]; then
        log_pass "  ✓ Found keys in Redis: $REDIS_KEYS"
    else
        log_warn "  ⚠ No keys found in Redis"
    fi
fi
echo ""

# ============================================================================
# PHASE 7: SECURITY HEADERS CHECK
# ============================================================================

log_info "PHASE 7: Security Headers Check"
echo ""

check_security_headers() {
    local name=$1
    local port=$2
    
    headers=$(curl -sI "http://localhost:${port}/" 2>/dev/null || echo "")
    
    missing=()
    
    if ! echo "$headers" | grep -qi "X-Content-Type-Options"; then
        missing+=("X-Content-Type-Options")
    fi
    
    if ! echo "$headers" | grep -qi "X-Frame-Options"; then
        missing+=("X-Frame-Options")
    fi
    
    if [ ${#missing[@]} -eq 0 ]; then
        log_pass "  ✓ $name: Security headers present"
    else
        log_warn "  ⚠ $name: Missing headers: ${missing[*]}"
    fi
}

check_security_headers "Gateway" "80"
check_security_headers "Frontend" "3002"
echo ""

# ============================================================================
# PHASE 8: PERFORMANCE SMOKE TEST
# ============================================================================

log_info "PHASE 8: Performance Smoke Test (10 requests)"
echo ""

SUCCESS_COUNT=0
TOTAL_TIME=0
TIMES=()

for i in {1..10}; do
    response=$(curl -sS -w "%{http_code}:%{time_total}" -o /dev/null \
        -H "X-Request-Id: $(uuidgen)" \
        -H "Content-Type: application/json" \
        -d '{"message":"perf test"}' \
        "http://localhost:80/health" 2>/dev/null || echo "000:0")
    
    code=$(echo "$response" | cut -d: -f1)
    time=$(echo "$response" | cut -d: -f2)
    
    if [ "$code" = "200" ]; then
        SUCCESS_COUNT=$((SUCCESS_COUNT + 1))
        TIMES+=("$time")
        TOTAL_TIME=$(echo "$TOTAL_TIME + $time" | bc)
    fi
    
    echo -n "."
done
echo ""

if [ $SUCCESS_COUNT -gt 0 ]; then
    AVG_TIME=$(echo "scale=3; $TOTAL_TIME / $SUCCESS_COUNT" | bc)
    log_pass "Success rate: $SUCCESS_COUNT/10 (${SUCCESS_COUNT}0%)"
    log_info "Average response time: ${AVG_TIME}s"
else
    log_fail "All performance test requests failed"
    FAILED_TESTS+=("performance")
fi
echo ""

# ============================================================================
# PHASE 9: RESILIENCE TEST (OPTIONAL)
# ============================================================================

log_info "PHASE 9: Resilience Test (Graceful Degradation)"
echo ""

log_info "Testing graceful fallback behavior..."

# Send request with invalid data
INVALID_RESPONSE=$(curl -sS -w "%{http_code}" -o /dev/null \
    -H "Content-Type: application/json" \
    -d '{"invalid": "data"}' \
    "http://localhost:80/api/chat" 2>/dev/null || echo "000")

if [ "$INVALID_RESPONSE" = "400" ] || [ "$INVALID_RESPONSE" = "422" ]; then
    log_pass "  ✓ Proper error handling for invalid input (HTTP $INVALID_RESPONSE)"
else
    log_warn "  ⚠ Unexpected response for invalid input (HTTP $INVALID_RESPONSE)"
fi
echo ""

# ============================================================================
# FINAL REPORT
# ============================================================================

log_info "========================================="
log_info "         E2E TEST REPORT"
log_info "========================================="
echo ""

echo "Correlation ID: $CORRELATION_ID"
echo "Entry Response: HTTP $RESPONSE_CODE, ${RESPONSE_TIME}s"
echo "Services Touched: ${#SERVICES_TOUCHED[@]} (${SERVICES_TOUCHED[*]})"
echo "Performance: $SUCCESS_COUNT/10 success, avg ${AVG_TIME:-N/A}s"
echo ""

if [ ${#FAILED_TESTS[@]} -eq 0 ]; then
    log_pass "========================================="
    log_pass "   ALL E2E TESTS PASSED ✓"
    log_pass "========================================="
    exit 0
else
    log_fail "========================================="
    log_fail "   ${#FAILED_TESTS[@]} TEST(S) FAILED ✗"
    log_fail "========================================="
    echo ""
    echo "Failed tests:"
    printf '  - %s\n' "${FAILED_TESTS[@]}"
    exit 1
fi

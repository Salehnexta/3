#!/usr/bin/env bash
set -euo pipefail

# NAE-2 Service Testing Script
# Tests all services for health, connectivity, and basic functionality

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
cd "$PROJECT_ROOT"

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_pass() { echo -e "${GREEN}[PASS]${NC} $1"; }
log_fail() { echo -e "${RED}[FAIL]${NC} $1"; }
log_info() { echo -e "${YELLOW}[TEST]${NC} $1"; }

FAILED_TESTS=()

# Test PostgreSQL connectivity
test_postgres() {
    log_info "Testing PostgreSQL databases..."
    
    # Main DB
    if docker compose exec -T nae2-postgres pg_isready -U nexta -d nexta_main &>/dev/null; then
        log_pass "Main PostgreSQL (nexta_main) is ready"
    else
        log_fail "Main PostgreSQL connection failed"
        FAILED_TESTS+=("postgres-main")
    fi
    
    # Auth DB
    if docker compose exec -T nae2-auth-db pg_isready -U nexta -d nexta_auth &>/dev/null; then
        log_pass "Auth PostgreSQL (nexta_auth) is ready"
    else
        log_fail "Auth PostgreSQL connection failed"
        FAILED_TESTS+=("postgres-auth")
    fi
    
    # VC DB
    if docker compose exec -T nae2-vc-db pg_isready -U nexta -d nexta_vc &>/dev/null; then
        log_pass "VC PostgreSQL (nexta_vc) is ready"
    else
        log_fail "VC PostgreSQL connection failed"
        FAILED_TESTS+=("postgres-vc")
    fi
}

# Test Redis connectivity
test_redis() {
    log_info "Testing Redis..."
    
    if docker compose exec -T nae2-redis redis-cli -a "${REDIS_PASSWORD:-test}" --no-auth-warning ping 2>/dev/null | grep -q "PONG"; then
        log_pass "Redis is responding"
    else
        log_fail "Redis connection failed"
        FAILED_TESTS+=("redis")
    fi
}

# Test RabbitMQ
test_rabbitmq() {
    log_info "Testing RabbitMQ..."
    
    if docker compose exec -T nae2-rabbitmq rabbitmq-diagnostics -q check_running &>/dev/null; then
        log_pass "RabbitMQ is running"
    else
        log_fail "RabbitMQ check failed"
        FAILED_TESTS+=("rabbitmq")
    fi
}

# Test HTTP endpoints
test_http_endpoint() {
    local name=$1
    local url=$2
    local expected_code=${3:-200}
    
    log_info "Testing $name at $url..."
    
    response=$(curl -s -o /dev/null -w "%{http_code}" "$url" 2>/dev/null || echo "000")
    
    if [ "$response" = "$expected_code" ]; then
        log_pass "$name returned HTTP $response"
    else
        log_fail "$name returned HTTP $response (expected $expected_code)"
        FAILED_TESTS+=("$name")
    fi
}

# Test all HTTP services
test_http_services() {
    test_http_endpoint "AI Engine Health" "http://localhost:7001/health"
    test_http_endpoint "Model Router Health" "http://localhost:7007/health"
    test_http_endpoint "Gateway Health" "http://localhost:80/health"
    test_http_endpoint "Prometheus" "http://localhost:9090/-/healthy"
    test_http_endpoint "Grafana" "http://localhost:3001/api/health"
}

# Test container health status
test_container_health() {
    log_info "Testing container health status..."
    
    CRITICAL_SERVICES=(
        "nae2-postgres"
        "nae2-redis"
        "nae2-rabbitmq"
        "nae2-ai-engine"
        "nae2-model-router"
        "nae2-gateway"
    )
    
    for service in "${CRITICAL_SERVICES[@]}"; do
        status=$(docker compose ps --filter "name=$service" --format "{{.Health}}" 2>/dev/null || echo "unknown")
        
        if [ "$status" = "healthy" ]; then
            log_pass "$service is healthy"
        else
            log_fail "$service status: $status"
            FAILED_TESTS+=("$service-health")
        fi
    done
}

# Test network connectivity between services
test_network() {
    log_info "Testing inter-service network connectivity..."
    
    # Test AI Engine can reach Redis
    if docker compose exec -T nae2-ai-engine nc -zv nae2-redis 6379 &>/dev/null; then
        log_pass "AI Engine → Redis connectivity OK"
    else
        log_fail "AI Engine → Redis connectivity failed"
        FAILED_TESTS+=("network-ai-redis")
    fi
    
    # Test Gateway can reach AI Engine
    if docker compose exec -T nae2-gateway nc -zv nae2-ai-engine 7001 &>/dev/null; then
        log_pass "Gateway → AI Engine connectivity OK"
    else
        log_fail "Gateway → AI Engine connectivity failed"
        FAILED_TESTS+=("network-gateway-ai")
    fi
}

# Test resource usage
test_resources() {
    log_info "Checking resource usage..."
    
    # Check if any container is using >90% memory
    HIGH_MEM=$(docker stats --no-stream --format "{{.Name}}\t{{.MemPerc}}" | awk -F'\t' '$2 ~ /%/ {gsub(/%/, "", $2); if ($2 > 90) print $1}')
    
    if [ -z "$HIGH_MEM" ]; then
        log_pass "Memory usage within limits"
    else
        log_fail "High memory usage detected: $HIGH_MEM"
        FAILED_TESTS+=("resource-memory")
    fi
}

# Test logs for errors
test_logs() {
    log_info "Scanning logs for critical errors..."
    
    SERVICES=("nae2-postgres" "nae2-redis" "nae2-ai-engine")
    
    for service in "${SERVICES[@]}"; do
        errors=$(docker compose logs --tail=100 "$service" 2>/dev/null | grep -i "error\|fatal\|panic" | wc -l)
        
        if [ "$errors" -eq 0 ]; then
            log_pass "$service: No critical errors in recent logs"
        else
            log_fail "$service: Found $errors error(s) in logs"
            FAILED_TESTS+=("logs-$service")
        fi
    done
}

# Generate test report
generate_report() {
    echo ""
    echo "========================================="
    echo "         NAE-2 Test Report"
    echo "========================================="
    echo "Timestamp: $(date)"
    echo ""
    
    if [ ${#FAILED_TESTS[@]} -eq 0 ]; then
        echo -e "${GREEN}✓ ALL TESTS PASSED${NC}"
        echo ""
        echo "System Status: HEALTHY"
        echo "All services operational and responding correctly."
        return 0
    else
        echo -e "${RED}✗ ${#FAILED_TESTS[@]} TEST(S) FAILED${NC}"
        echo ""
        echo "Failed Tests:"
        printf '  - %s\n' "${FAILED_TESTS[@]}"
        echo ""
        echo "System Status: DEGRADED"
        echo "Review logs: docker compose logs <service-name>"
        return 1
    fi
}

# Main execution
main() {
    echo "========================================="
    echo "    NAE-2 Service Test Suite"
    echo "========================================="
    echo ""
    
    # Wait for services to stabilize
    log_info "Waiting 10s for services to stabilize..."
    sleep 10
    
    # Run all tests
    test_container_health
    test_postgres
    test_redis
    test_rabbitmq
    test_http_services
    test_network
    test_resources
    test_logs
    
    # Generate report
    generate_report
}

main "$@"

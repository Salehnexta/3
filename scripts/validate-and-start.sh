#!/usr/bin/env bash
set -euo pipefail

# NAE-2 System Validation and Startup Script
# Validates configuration, checks dependencies, and starts services safely

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
cd "$PROJECT_ROOT"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# Check prerequisites
check_prerequisites() {
    log_info "Checking prerequisites..."
    
    if ! command -v docker &> /dev/null; then
        log_error "Docker is not installed"
        exit 1
    fi
    
    if ! command -v docker compose &> /dev/null; then
        log_error "Docker Compose is not installed"
        exit 1
    fi
    
    if ! docker info &> /dev/null; then
        log_error "Docker daemon is not running"
        exit 1
    fi
    
    log_info "✓ Prerequisites check passed"
}

# Validate .env file
validate_env() {
    log_info "Validating .env file..."
    
    if [ ! -f .env ]; then
        log_error ".env file not found. Creating from template..."
        cp .env.example .env
        log_warn "Please edit .env and set all required values (marked with 'Generate:' comments)"
        log_warn "Run: openssl rand -base64 32  # for passwords"
        log_warn "Run: openssl rand -base64 64  # for JWT_SECRET"
        exit 1
    fi
    
    # Check critical variables
    REQUIRED_VARS=(
        "POSTGRES_PASSWORD"
        "REDIS_PASSWORD"
        "RABBITMQ_PASSWORD"
        "JWT_SECRET"
        "OPENAI_API_KEY"
    )
    
    MISSING_VARS=()
    for var in "${REQUIRED_VARS[@]}"; do
        if ! grep -q "^${var}=.\+" .env; then
            MISSING_VARS+=("$var")
        fi
    done
    
    if [ ${#MISSING_VARS[@]} -gt 0 ]; then
        log_error "Missing required environment variables:"
        printf '%s\n' "${MISSING_VARS[@]}"
        exit 1
    fi
    
    log_info "✓ Environment validation passed"
}

# Validate docker-compose.yml
validate_compose() {
    log_info "Validating docker-compose.yml..."
    
    if ! docker compose config --quiet; then
        log_error "docker-compose.yml validation failed"
        exit 1
    fi
    
    log_info "✓ Docker Compose configuration valid"
}

# Check disk space
check_disk_space() {
    log_info "Checking disk space..."
    
    AVAILABLE_GB=$(df -BG . | tail -1 | awk '{print $4}' | sed 's/G//')
    REQUIRED_GB=20
    
    if [ "$AVAILABLE_GB" -lt "$REQUIRED_GB" ]; then
        log_warn "Low disk space: ${AVAILABLE_GB}GB available, ${REQUIRED_GB}GB recommended"
        log_warn "Consider running: docker system prune -a --volumes"
    else
        log_info "✓ Sufficient disk space: ${AVAILABLE_GB}GB available"
    fi
}

# Prune old resources (optional)
prune_resources() {
    log_info "Pruning unused Docker resources..."
    docker system prune -f --volumes || true
    log_info "✓ Cleanup complete"
}

# Build services
build_services() {
    log_info "Building services..."
    docker compose build --no-cache --parallel
    log_info "✓ Build complete"
}

# Start infrastructure services first
start_infrastructure() {
    log_info "Starting infrastructure services (postgres, redis, rabbitmq)..."
    docker compose up -d nae2-postgres nae2-auth-db nae2-vc-db nae2-redis nae2-rabbitmq
    
    log_info "Waiting for infrastructure to be healthy..."
    sleep 10
    
    for i in {1..30}; do
        if docker compose ps --filter "status=healthy" | grep -q "nae2-postgres"; then
            if docker compose ps --filter "status=healthy" | grep -q "nae2-redis"; then
                if docker compose ps --filter "status=healthy" | grep -q "nae2-rabbitmq"; then
                    log_info "✓ Infrastructure services healthy"
                    return 0
                fi
            fi
        fi
        echo -n "."
        sleep 2
    done
    
    log_error "Infrastructure services failed to become healthy"
    docker compose logs nae2-postgres nae2-redis nae2-rabbitmq
    exit 1
}

# Start application services
start_applications() {
    log_info "Starting application services..."
    docker compose up -d
    
    log_info "Waiting for application services..."
    sleep 15
    
    log_info "✓ Application services started"
}

# Health check
health_check() {
    log_info "Running health checks..."
    
    SERVICES=(
        "nae2-postgres:5432"
        "nae2-redis:6379"
        "nae2-ai-engine:7001"
        "nae2-model-router:7007"
        "nae2-gateway:80"
    )
    
    FAILED=()
    for service in "${SERVICES[@]}"; do
        name="${service%%:*}"
        port="${service##*:}"
        
        if docker compose ps | grep -q "$name.*Up"; then
            log_info "✓ $name is running"
        else
            FAILED+=("$name")
            log_error "✗ $name is not running"
        fi
    done
    
    if [ ${#FAILED[@]} -gt 0 ]; then
        log_error "Health check failed for: ${FAILED[*]}"
        log_info "Showing logs for failed services..."
        for svc in "${FAILED[@]}"; do
            docker compose logs --tail=50 "$svc"
        done
        exit 1
    fi
    
    log_info "✓ All critical services healthy"
}

# Show status
show_status() {
    log_info "Service Status:"
    docker compose ps
    
    log_info "\nResource Usage:"
    docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}" $(docker compose ps -q)
    
    log_info "\nAccess URLs:"
    echo "  Gateway:     http://localhost:80"
    echo "  AI Engine:   http://localhost:7001"
    echo "  Grafana:     http://localhost:3001 (admin/check .env)"
    echo "  Prometheus:  http://localhost:9090"
    echo "  Frontend:    http://localhost:3002"
}

# Main execution
main() {
    log_info "=== NAE-2 System Validation & Startup ==="
    
    check_prerequisites
    validate_env
    validate_compose
    check_disk_space
    
    # Optional: prune old resources
    read -p "Prune unused Docker resources? (y/N): " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        prune_resources
    fi
    
    build_services
    start_infrastructure
    start_applications
    health_check
    show_status
    
    log_info "\n=== NAE-2 System Started Successfully ==="
    log_info "Monitor logs: docker compose logs -f"
    log_info "Stop system:  docker compose down"
}

main "$@"

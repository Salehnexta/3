#!/bin/bash
# NAE-2 Testing Script
# Purpose: Run all tests across services

set -e

echo "======================================"
echo "NAE-2 Test Suite"
echo "======================================"

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

FAILED=0
PASSED=0

# Function to run tests for a service
run_service_tests() {
    local service=$1
    local service_path="services/$service"
    
    if [ -d "$service_path" ]; then
        echo -e "\n${YELLOW}Testing $service...${NC}"
        cd "$service_path"
        
        # Install dependencies
        if [ -f "requirements.txt" ]; then
            pip install -q -r requirements.txt
        fi
        
        # Run linting
        echo "Running flake8..."
        if flake8 app/ --max-line-length=100 --exclude=__pycache__; then
            echo -e "${GREEN}✓ Linting passed${NC}"
            ((PASSED++))
        else
            echo -e "${RED}✗ Linting failed${NC}"
            ((FAILED++))
        fi
        
        # Run type checking
        echo "Running mypy..."
        if mypy app/ --ignore-missing-imports; then
            echo -e "${GREEN}✓ Type checking passed${NC}"
            ((PASSED++))
        else
            echo -e "${RED}✗ Type checking failed${NC}"
            ((FAILED++))
        fi
        
        # Run tests
        echo "Running pytest..."
        if pytest tests/ --cov=app --cov-report=term-missing; then
            echo -e "${GREEN}✓ Tests passed${NC}"
            ((PASSED++))
        else
            echo -e "${RED}✗ Tests failed${NC}"
            ((FAILED++))
        fi
        
        # Run security checks
        echo "Running bandit..."
        if bandit -r app/ -ll; then
            echo -e "${GREEN}✓ Security check passed${NC}"
            ((PASSED++))
        else
            echo -e "${RED}✗ Security issues found${NC}"
            ((FAILED++))
        fi
        
        cd ../..
    fi
}

# Test all services
services=("ai-engine" "langgraph-orchestrator" "rag-learner" "feedback-processor" "skills-autotuner" "model-router" "connectors" "specialization-pack")

for service in "${services[@]}"; do
    run_service_tests "$service"
done

# Summary
echo -e "\n======================================"
echo "Test Summary"
echo "======================================"
echo -e "${GREEN}Passed: $PASSED${NC}"
echo -e "${RED}Failed: $FAILED${NC}"

if [ $FAILED -eq 0 ]; then
    echo -e "\n${GREEN}All tests passed! ✓${NC}"
    exit 0
else
    echo -e "\n${RED}Some tests failed ✗${NC}"
    exit 1
fi

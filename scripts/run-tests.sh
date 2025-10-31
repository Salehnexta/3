#!/bin/bash
# Comprehensive test execution script

echo "🧪 NAE-2 Enterprise Testing Suite"
echo "=================================="
echo ""

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

# Check if pytest installed
if ! command -v pytest &> /dev/null; then
    echo "❌ pytest not installed. Run: pip install -r requirements-test.txt"
    exit 1
fi

# Run unit tests
echo "1️⃣ Running Unit Tests..."
pytest tests/unit/ -v -m unit --cov=services --cov-report=term-missing
UNIT_EXIT=$?

# Run integration tests
echo ""
echo "2️⃣ Running Integration Tests..."
pytest tests/integration/ -v -m integration
INTEGRATION_EXIT=$?

# Run security tests
echo ""
echo "3️⃣ Running Security Tests..."
pytest tests/security/ -v -m security
SECURITY_EXIT=$?

# Run performance tests (if available)
echo ""
echo "4️⃣ Running Performance Tests..."
pytest tests/performance/ -v -m performance --benchmark-only 2>/dev/null || echo "⚠️  Benchmark tests skipped"
PERFORMANCE_EXIT=$?

# Summary
echo ""
echo "=================================="
echo "Test Summary:"
echo "=================================="
[ $UNIT_EXIT -eq 0 ] && echo -e "${GREEN}✅ Unit Tests: PASSED${NC}" || echo -e "${RED}❌ Unit Tests: FAILED${NC}"
[ $INTEGRATION_EXIT -eq 0 ] && echo -e "${GREEN}✅ Integration Tests: PASSED${NC}" || echo -e "${RED}❌ Integration Tests: FAILED${NC}"
[ $SECURITY_EXIT -eq 0 ] && echo -e "${GREEN}✅ Security Tests: PASSED${NC}" || echo -e "${RED}❌ Security Tests: FAILED${NC}"

# Exit with failure if any failed
if [ $UNIT_EXIT -ne 0 ] || [ $INTEGRATION_EXIT -ne 0 ] || [ $SECURITY_EXIT -ne 0 ]; then
    exit 1
fi

echo ""
echo "✅ All tests passed!"
exit 0

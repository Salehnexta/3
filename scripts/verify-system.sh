#!/bin/bash
# Multi-Engineer System Verification
# Verifies all 7 engineering disciplines

set -e

echo "🏗️  NAE-2 MULTI-ENGINEER SYSTEM VERIFICATION"
echo "==========================================="
echo ""

PASS=0
FAIL=0

# System Architect: Verify Architecture
echo "🏛️  SYSTEM ARCHITECT: Architecture Verification"
echo "-------------------------------------------"

CONTAINER_COUNT=$(docker-compose --env-file .env.test ps --format "{{.Name}}" 2>/dev/null | wc -l | tr -d ' ')
if [ "$CONTAINER_COUNT" -ge 8 ]; then
  echo "✅ Container architecture: $CONTAINER_COUNT containers running"
  ((PASS++))
else
  echo "❌ Container architecture: Only $CONTAINER_COUNT containers"
  ((FAIL++))
fi

echo ""

# Database Engineer: Verify Database
echo "💾 DATABASE ENGINEER: Database Verification"
echo "-------------------------------------------"

if docker exec nae-postgres pg_isready -U nexta 2>/dev/null | grep -q "accepting"; then
  echo "✅ PostgreSQL: Ready and accepting connections"
  ((PASS++))
else
  echo "❌ PostgreSQL: Not ready"
  ((FAIL++))
fi

if docker exec nae-redis redis-cli ping 2>/dev/null | grep -q "PONG"; then
  echo "✅ Redis: Ready and responding"
  ((PASS++))
else
  echo "❌ Redis: Not responding"
  ((FAIL++))
fi

echo ""

# Backend Engineer: Verify API Endpoints
echo "🐍 BACKEND ENGINEER: API Endpoint Verification"
echo "-------------------------------------------"

AI_HEALTH=$(curl -s http://localhost:7001/health 2>/dev/null || echo "{}")
if echo "$AI_HEALTH" | grep -q "healthy"; then
  echo "✅ AI Engine API: Healthy"
  ((PASS++))
else
  echo "❌ AI Engine API: Not responding"
  ((FAIL++))
fi

ROUTER_HEALTH=$(curl -s http://localhost:7007/health 2>/dev/null || echo "{}")
if echo "$ROUTER_HEALTH" | grep -q "healthy"; then
  echo "✅ Model Router API: Healthy"
  ((PASS++))
else
  echo "❌ Model Router API: Not responding"
  ((FAIL++))
fi

echo ""

# DevOps Engineer: Verify Services
echo "🔧 DEVOPS ENGINEER: Service Health Verification"
echo "-------------------------------------------"

HEALTHY_COUNT=$(docker-compose --env-file .env.test ps --format "{{.Status}}" 2>/dev/null | grep -c "healthy" || echo "0")
if [ "$HEALTHY_COUNT" -ge 4 ]; then
  echo "✅ Service Health: $HEALTHY_COUNT services healthy"
  ((PASS++))
else
  echo "⚠️  Service Health: Only $HEALTHY_COUNT services healthy"
fi

echo ""

# Security Engineer: Verify Security
echo "🔒 SECURITY ENGINEER: Security Verification"
echo "-------------------------------------------"

FRONTEND_RESPONSE=$(curl -sI http://localhost:3002/ 2>/dev/null || echo "")
if echo "$FRONTEND_RESPONSE" | grep -q "X-Frame-Options"; then
  echo "✅ Security Headers: Present"
  ((PASS++))
else
  echo "❌ Security Headers: Missing"
  ((FAIL++))
fi

if [ -f ".env.test" ]; then
  echo "✅ Environment Config: Found"
  ((PASS++))
else
  echo "❌ Environment Config: Missing"
  ((FAIL++))
fi

echo ""

# QA Engineer: Verify Testing
echo "🧪 QA ENGINEER: Testing Verification"
echo "-------------------------------------------"

TEST_FILES=$(find ./services -name "test_*.py" 2>/dev/null | wc -l | tr -d ' ')
if [ "$TEST_FILES" -ge 2 ]; then
  echo "✅ Test Coverage: $TEST_FILES test files found"
  ((PASS++))
else
  echo "⚠️  Test Coverage: Only $TEST_FILES test files"
fi

echo ""

# Frontend Engineer: Verify Frontend
echo "🎨 FRONTEND ENGINEER: Frontend Verification"
echo "-------------------------------------------"

FRONTEND_STATUS=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:3002/ 2>/dev/null || echo "000")
if [ "$FRONTEND_STATUS" = "200" ]; then
  echo "✅ Frontend: Responding (HTTP $FRONTEND_STATUS)"
  ((PASS++))
else
  echo "❌ Frontend: Not responding (HTTP $FRONTEND_STATUS)"
  ((FAIL++))
fi

echo ""

# Summary
echo "==========================================="
echo "VERIFICATION RESULTS"
echo "==========================================="
echo "✅ Passed: $PASS checks"
echo "❌ Failed: $FAIL checks"

TOTAL=$((PASS + FAIL))
if [ "$TOTAL" -eq 0 ]; then
  echo "⚠️  No tests could be run"
  exit 1
fi

PERCENTAGE=$(((PASS * 100) / TOTAL))

echo "Overall: $PERCENTAGE% ($PASS/$TOTAL)"
echo ""

if [ "$PERCENTAGE" -ge 70 ]; then
  echo "✅ System verification PASSED"
  echo "🚀 NAE-2 is operational!"
  exit 0
else
  echo "❌ System verification FAILED"
  echo "⚠️  Review failed checks above"
  exit 1
fi

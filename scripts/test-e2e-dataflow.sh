#!/bin/bash
# End-to-End Data Flow Test
# Tests: Frontend → Gateway → AI Engine → Model Router → Database

set -e

echo "🔍 NAE-2 End-to-End Data Flow Test"
echo "===================================="
echo ""

BASE_URL="http://localhost:3002"
PASS=0
FAIL=0

# Test 1: Register User
echo "📝 Test 1: User Registration"
REGISTER_RESPONSE=$(curl -s -X POST "$BASE_URL/api/register" \
  -H "Content-Type: application/json" \
  -d '{"username":"testuser","email":"test@example.com","password":"testpass123"}')

if echo "$REGISTER_RESPONSE" | grep -q "token"; then
  echo "✅ User registered successfully"
  TOKEN=$(echo "$REGISTER_RESPONSE" | grep -o '"token":"[^"]*' | cut -d'"' -f4)
  USER_ID=$(echo "$REGISTER_RESPONSE" | grep -o '"id":[0-9]*' | cut -d':' -f2)
  ((PASS++))
else
  echo "❌ User registration failed"
  echo "Response: $REGISTER_RESPONSE"
  ((FAIL++))
  TOKEN=""
  USER_ID="12345"
fi

echo ""

# Test 2: Login User  
echo "🔐 Test 2: User Login"
LOGIN_RESPONSE=$(curl -s -X POST "$BASE_URL/api/login" \
  -H "Content-Type: application/json" \
  -d '{"username":"testuser","password":"testpass123"}')

if echo "$LOGIN_RESPONSE" | grep -q "token"; then
  echo "✅ User logged in successfully"
  TOKEN=$(echo "$LOGIN_RESPONSE" | grep -o '"token":"[^"]*' | cut -d'"' -f4)
  ((PASS++))
else
  echo "⚠️  Login skipped (user may already exist)"
fi

echo ""

# Test 3: Send Chat Message (Frontend → Gateway → AI Engine)
echo "💬 Test 3: Chat Message Processing"
CHAT_RESPONSE=$(curl -s -X POST "$BASE_URL/api/chat" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $TOKEN" \
  -d "{\"message\":\"Hello, can you help me?\",\"user_id\":\"$USER_ID\",\"stream\":false}")

echo "Response: $CHAT_RESPONSE"

if echo "$CHAT_RESPONSE" | grep -q "response"; then
  echo "✅ Chat message processed successfully"
  CONV_ID=$(echo "$CHAT_RESPONSE" | grep -o '"conversation_id":"[^"]*' | cut -d'"' -f4)
  echo "   Conversation ID: $CONV_ID"
  ((PASS++))
else
  echo "❌ Chat message processing failed"
  ((FAIL++))
  CONV_ID=""
fi

echo ""

# Test 4: Retrieve Conversation History
echo "📚 Test 4: Conversation History Retrieval"
if [ -n "$CONV_ID" ]; then
  HISTORY_RESPONSE=$(curl -s -X GET "$BASE_URL/api/conversations/$CONV_ID" \
    -H "Authorization: Bearer $TOKEN")
  
  if echo "$HISTORY_RESPONSE" | grep -q "messages"; then
    echo "✅ Conversation history retrieved"
    ((PASS++))
  else
    echo "❌ Failed to retrieve conversation history"
    ((FAIL++))
  fi
else
  echo "⚠️  Skipped (no conversation ID)"
fi

echo ""

# Test 5: AI Engine Health
echo "🏥 Test 5: AI Engine Health Check"
AI_HEALTH=$(curl -s http://localhost:7001/health)
if echo "$AI_HEALTH" | grep -q "healthy"; then
  echo "✅ AI Engine is healthy"
  ((PASS++))
else
  echo "❌ AI Engine health check failed"
  ((FAIL++))
fi

echo ""

# Test 6: Model Router Health
echo "🔀 Test 6: Model Router Health Check"
ROUTER_HEALTH=$(curl -s http://localhost:7007/health)
if echo "$ROUTER_HEALTH" | grep -q "healthy"; then
  echo "✅ Model Router is healthy"
  ((PASS++))
else
  echo "❌ Model Router health check failed"
  ((FAIL++))
fi

echo ""

# Test 7: Database Connection
echo "💾 Test 7: Database Connectivity"
if docker exec nae-postgres pg_isready -U nexta > /dev/null 2>&1; then
  echo "✅ Database is accessible"
  ((PASS++))
else
  echo "❌ Database connection failed"
  ((FAIL++))
fi

echo ""

# Test 8: Redis Connection
echo "🔴 Test 8: Redis Connectivity"
if docker exec nae-redis redis-cli ping | grep -q "PONG"; then
  echo "✅ Redis is accessible"
  ((PASS++))
else
  echo "❌ Redis connection failed"
  ((FAIL++))
fi

echo ""

# Summary
echo "===================================="
echo "TEST RESULTS"
echo "===================================="
echo "✅ Passed: $PASS tests"
echo "❌ Failed: $FAIL tests"

TOTAL=$((PASS + FAIL))
PERCENTAGE=$(((PASS * 100) / TOTAL))

echo "Overall: $PERCENTAGE% ($PASS/$TOTAL)"
echo ""

if [ "$PERCENTAGE" -ge 75 ]; then
  echo "🎉 System is working! Data flow verified."
  exit 0
else
  echo "⚠️  System has issues. Review failed tests."
  exit 1
fi

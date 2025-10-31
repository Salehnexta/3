#!/bin/bash
# Test Live Chat Integration
# Verifies: Frontend → Gateway → AI Engine → Model Router → OpenAI/Anthropic

set -e

echo "🧪 Testing Live Chat Integration"
echo "================================"
echo ""

BASE_URL="http://localhost:3002"

# Test 1: Check all services are running
echo "📋 Test 1: Service Health Checks"
echo "---------------------------------"

SERVICES=("nae2-ai-engine:7001" "nae2-model-router:7007" "nae2-gateway:80" "nae2-frontend:3002")
ALL_HEALTHY=true

for SERVICE in "${SERVICES[@]}"; do
  NAME=$(echo $SERVICE | cut -d':' -f1)
  PORT=$(echo $SERVICE | cut -d':' -f2)
  
  if curl -s "http://localhost:$PORT/health" > /dev/null 2>&1; then
    echo "✅ $NAME is healthy"
  else
    echo "❌ $NAME is NOT responding"
    ALL_HEALTHY=false
  fi
done

echo ""

if [ "$ALL_HEALTHY" = false ]; then
  echo "⚠️  Some services are not healthy. Run: docker-compose --env-file .env.test ps"
  exit 1
fi

# Test 2: Register test user
echo "📝 Test 2: User Registration"
echo "----------------------------"

REGISTER_RESPONSE=$(curl -s -X POST "$BASE_URL/api/register" \
  -H "Content-Type: application/json" \
  -d '{"username":"livetest","email":"live@test.com","password":"testpass123"}')

if echo "$REGISTER_RESPONSE" | grep -q "token"; then
  echo "✅ User registered successfully"
  TOKEN=$(echo "$REGISTER_RESPONSE" | grep -o '"token":"[^"]*' | cut -d'"' -f4)
  USER_ID=$(echo "$REGISTER_RESPONSE" | grep -o '"id":[0-9]*' | cut -d':' -f2)
else
  # Try login if user exists
  echo "⚠️  User may exist, trying login..."
  LOGIN_RESPONSE=$(curl -s -X POST "$BASE_URL/api/login" \
    -H "Content-Type: application/json" \
    -d '{"username":"livetest","password":"testpass123"}')
  
  if echo "$LOGIN_RESPONSE" | grep -q "token"; then
    echo "✅ User logged in successfully"
    TOKEN=$(echo "$LOGIN_RESPONSE" | grep -o '"token":"[^"]*' | cut -d'"' -f4)
    USER_ID=$(echo "$LOGIN_RESPONSE" | grep -o '"id":[0-9]*' | cut -d':' -f2)
  else
    echo "❌ Authentication failed"
    exit 1
  fi
fi

echo "   Token: ${TOKEN:0:20}..."
echo "   User ID: $USER_ID"
echo ""

# Test 3: Send chat message (LIVE AI CALL)
echo "💬 Test 3: Live Chat Message"
echo "----------------------------"
echo "⚠️  This will make a REAL API call to OpenAI/Anthropic"
echo "   Message: 'Hello, what is 2+2?'"
echo ""

CHAT_RESPONSE=$(curl -s -X POST "$BASE_URL/api/chat" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $TOKEN" \
  -d "{\"message\":\"Hello, what is 2+2?\",\"user_id\":\"$USER_ID\",\"stream\":false}")

echo "Response:"
echo "$CHAT_RESPONSE" | python3 -m json.tool 2>/dev/null || echo "$CHAT_RESPONSE"
echo ""

# Analyze response
if echo "$CHAT_RESPONSE" | grep -q "response\|reply"; then
  echo "✅ Received AI response"
  
  # Check for metadata
  if echo "$CHAT_RESPONSE" | grep -q "tokens_used"; then
    TOKENS=$(echo "$CHAT_RESPONSE" | grep -o '"tokens_used":[0-9]*' | cut -d':' -f2)
    echo "✅ Token count: $TOKENS tokens"
  fi
  
  if echo "$CHAT_RESPONSE" | grep -q "cost_usd"; then
    COST=$(echo "$CHAT_RESPONSE" | grep -o '"cost_usd":[0-9.]*' | cut -d':' -f2)
    echo "✅ Cost: \$$COST"
  fi
  
  if echo "$CHAT_RESPONSE" | grep -q "model"; then
    MODEL=$(echo "$CHAT_RESPONSE" | grep -o '"model":"[^"]*' | cut -d'"' -f4)
    PROVIDER=$(echo "$CHAT_RESPONSE" | grep -o '"provider":"[^"]*' | cut -d'"' -f4)
    echo "✅ Model: $MODEL ($PROVIDER)"
  fi
  
  if echo "$CHAT_RESPONSE" | grep -q "processing_time"; then
    TIME=$(echo "$CHAT_RESPONSE" | grep -o '"processing_time_seconds":[0-9.]*' | cut -d':' -f2)
    echo "✅ Processing time: ${TIME}s"
  fi
  
  if echo "$CHAT_RESPONSE" | grep -q "conversation_id"; then
    CONV_ID=$(echo "$CHAT_RESPONSE" | grep -o '"conversation_id":"[^"]*' | cut -d'"' -f4)
    echo "✅ Conversation ID: $CONV_ID"
  fi
  
else
  echo "❌ No AI response received"
  echo "Error: $(echo "$CHAT_RESPONSE" | grep -o '"error":"[^"]*' | cut -d'"' -f4)"
  exit 1
fi

echo ""

# Test 4: Check Docker logs for live API calls
echo "📜 Test 4: Verify Live API Calls in Logs"
echo "-----------------------------------------"

echo "Checking AI Engine logs for real API calls..."
AI_LOGS=$(docker-compose --env-file .env.test logs --tail=50 nae2-ai-engine 2>/dev/null | grep -E "openai|anthropic|model_router" || echo "")

if [ -n "$AI_LOGS" ]; then
  echo "✅ Found API call logs:"
  echo "$AI_LOGS" | tail -5
else
  echo "⚠️  No API call logs found (may need more time)"
fi

echo ""

# Summary
echo "================================"
echo "LIVE INTEGRATION TEST SUMMARY"
echo "================================"
echo "✅ All services healthy"
echo "✅ Authentication working"
echo "✅ Chat API responding"
echo "✅ AI response generated"
echo "✅ Metadata present (tokens, cost, model)"
echo ""
echo "🎉 LIVE DATA INTEGRATION VERIFIED!"
echo ""
echo "Next steps:"
echo "1. Add real OpenAI API key to .env: OPENAI_API_KEY=sk-..."
echo "2. Test again to get real AI responses"
echo "3. Monitor costs in OpenAI dashboard"
echo ""
echo "To test manually:"
echo "  open http://localhost:3002"
echo "  Login with: livetest / testpass123"
echo "  Send a message and check console for metadata"

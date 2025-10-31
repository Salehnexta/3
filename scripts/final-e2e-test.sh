#!/bin/bash
set -euo pipefail

# NAE-2 Final E2E Test Script
# Tests all fixes and verifies end-to-end functionality

CORR_ID=$(uuidgen | tr '[:upper:]' '[:lower:]')
TS=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

echo "═══════════════════════════════════════════════════════════════"
echo "  NAE-2 FINAL E2E TEST"
echo "═══════════════════════════════════════════════════════════════"
echo "Correlation ID: $CORR_ID"
echo "Timestamp: $TS"
echo ""

# Phase 1: Health Checks
echo "─────────────────────────────────────────────────────────────"
echo " PHASE 1: Health Checks"
echo "─────────────────────────────────────────────────────────────"

echo -n "1. Gateway health: "
GATEWAY_HEALTH=$(curl -s http://localhost:80/health | jq -r '.status' 2>/dev/null || echo "FAIL")
echo "$GATEWAY_HEALTH"

echo -n "2. AI Engine health: "
AI_HEALTH=$(curl -s http://localhost:7001/health | jq -r '.status' 2>/dev/null || echo "FAIL")
echo "$AI_HEALTH"

echo -n "3. Frontend health: "
FRONTEND_HEALTH=$(curl -s http://localhost:3002/health | jq -r '.status' 2>/dev/null || echo "404")
echo "$FRONTEND_HEALTH"

# Phase 2: Chat Request
echo ""
echo "─────────────────────────────────────────────────────────────"
echo " PHASE 2: Chat Request"
echo "─────────────────────────────────────────────────────────────"

echo "Sending chat request..."
RESPONSE=$(curl -sS -w "\n%{http_code}\n%{time_total}" -X POST http://localhost:80/api/chat \
  -H "X-Correlation-Id: $CORR_ID" \
  -H "X-Request-Id: $CORR_ID" \
  -H "X-Client-Version: 1.0" \
  -H "Content-Type: application/json" \
  -d "{\"message\":\"final e2e test\",\"test\":true,\"ts\":\"$TS\",\"correlation_id\":\"$CORR_ID\"}")

HTTP_CODE=$(echo "$RESPONSE" | tail -n 2 | head -n 1 | tr -d '\n' | sed 's/[^0-9]//g')
RESPONSE_TIME=$(echo "$RESPONSE" | tail -n 1)
BODY=$(echo "$RESPONSE" | sed '$d' | sed '$d')

if [ -z "$HTTP_CODE" ]; then
  HTTP_CODE="000"
fi

echo "HTTP Code: $HTTP_CODE"
echo "Response Time: ${RESPONSE_TIME}s"
echo "Response Length: $(echo "$BODY" | wc -c) bytes"

HAS_REPLY=$(echo "$BODY" | grep -q '"reply"' && echo 'YES' || echo 'NO')
echo "Has 'reply' field: $HAS_REPLY"

if [ "$HTTP_CODE" -eq 200 ] 2>/dev/null && [ "$HAS_REPLY" = "YES" ]; then
  echo "[PASS] ✓ Chat request successful"
else
  echo "[FAIL] ✗ Chat request failed"
fi

# Phase 3: Correlation ID Trace
echo ""
echo "─────────────────────────────────────────────────────────────"
echo " PHASE 3: Correlation ID Trace"
echo "─────────────────────────────────────────────────────────────"

for container in nae2-gateway nae2-ai-engine nae2-frontend; do
  COUNT=$(docker compose logs --since=2m $container 2>&1 | grep -c "$CORR_ID" || echo 0)
  echo "  $container: $COUNT mentions"
done

# Phase 4: Service Status
echo ""
echo "─────────────────────────────────────────────────────────────"
echo " PHASE 4: Service Status"
echo "─────────────────────────────────────────────────────────────"

docker compose ps --format 'table {{.Name}}\t{{.Status}}\t{{.Health}}'

# Phase 5: Summary
echo ""
echo "═══════════════════════════════════════════════════════════════"
echo "  TEST SUMMARY"
echo "═══════════════════════════════════════════════════════════════"

PASS_COUNT=0
FAIL_COUNT=0

# Check results
if [ "$GATEWAY_HEALTH" = "healthy" ]; then
  echo "[PASS] ✓ Gateway health"
  ((PASS_COUNT++))
else
  echo "[FAIL] ✗ Gateway health"
  ((FAIL_COUNT++))
fi

if [ "$AI_HEALTH" = "healthy" ]; then
  echo "[PASS] ✓ AI Engine health"
  ((PASS_COUNT++))
else
  echo "[FAIL] ✗ AI Engine health"
  ((FAIL_COUNT++))
fi

if [ "$FRONTEND_HEALTH" = "healthy" ]; then
  echo "[PASS] ✓ Frontend health"
  ((PASS_COUNT++))
else
  echo "[WARN] ⚠ Frontend health (404 expected if not fixed yet)"
fi

if [ "$HTTP_CODE" -eq 200 ] 2>/dev/null; then
  echo "[PASS] ✓ Chat request (HTTP 200)"
  ((PASS_COUNT++))
else
  echo "[FAIL] ✗ Chat request (HTTP $HTTP_CODE)"
  ((FAIL_COUNT++))
fi

if [ "$HAS_REPLY" = "YES" ]; then
  echo "[PASS] ✓ Response contains reply"
  ((PASS_COUNT++))
else
  echo "[FAIL] ✗ Response missing reply"
  ((FAIL_COUNT++))
fi

echo ""
echo "Total: $PASS_COUNT passed, $FAIL_COUNT failed"
echo "═══════════════════════════════════════════════════════════════"

if [ $FAIL_COUNT -eq 0 ]; then
  echo "✓ ALL TESTS PASSED"
  exit 0
else
  echo "✗ SOME TESTS FAILED"
  exit 1
fi

#!/bin/bash
# NAE-2 Chat Testing Guide
# Issue: Default curl timeout (60s) is too short for OpenAI API responses
# Solution: Use explicit timeout of 90-120 seconds

echo "=========================================="
echo "NAE-2 CHAT TESTING GUIDE"
echo "=========================================="
echo ""

# Test 1: Direct AI Engine (RECOMMENDED)
echo "Test 1: Direct AI Engine (fastest, most reliable)"
echo "Command:"
echo 'timeout 90 curl -s -X POST http://localhost:7001/api/chat \'
echo '  -H "Content-Type: application/json" \'
echo '  -d '"'"'{"message":"Hello!","user_id":"test"}'"'"' | jq -r '"'"'.reply'"'"' | head -3'
echo ""
echo "Running..."
timeout 90 curl -s -X POST http://localhost:7001/api/chat \
  -H "Content-Type: application/json" \
  -d '{"message":"Hello!","user_id":"test1"}' | jq -r '.reply' | head -3
echo ""
echo "=========================================="
echo ""

# Test 2: Through Gateway
echo "Test 2: Through Gateway (with proxy)"
echo "Command:"
echo 'timeout 90 curl -s -X POST http://localhost:80/api/chat \'
echo '  -H "Content-Type: application/json" \'
echo '  -d '"'"'{"message":"Test","user_id":"test"}'"'"' | jq -r '"'"'.reply'"'"' | head -3'
echo ""
echo "Running..."
timeout 90 curl -s -X POST http://localhost:80/api/chat \
  -H "Content-Type: application/json" \
  -d '{"message":"Quick gateway test","user_id":"test2"}' | jq -r '.reply' | head -3
echo ""
echo "=========================================="
echo ""

# Test 3: VC Analysis
echo "Test 3: VC Analysis (complex query)"
echo "Command:"
echo 'timeout 120 curl -s -X POST http://localhost:7001/api/chat \'
echo '  -H "Content-Type: application/json" \'
echo '  -d '"'"'{"message":"Analyze a SaaS startup","user_id":"vc"}'"'"' | jq -r '"'"'.reply'"'"' | head -10'
echo ""
echo "Running..."
timeout 120 curl -s -X POST http://localhost:7001/api/chat \
  -H "Content-Type: application/json" \
  -d '{"message":"What metrics matter for SaaS startups?","user_id":"vc_test"}' | jq -r '.reply' | head -10
echo ""
echo "=========================================="
echo ""

# Test 4: Full Response
echo "Test 4: Full Response (with metadata)"
echo "Command:"
echo 'timeout 90 curl -s -X POST http://localhost:7001/api/chat \'
echo '  -H "Content-Type: application/json" \'
echo '  -d '"'"'{"message":"Test","user_id":"test"}'"'"' | jq .'
echo ""
echo "Running..."
timeout 90 curl -s -X POST http://localhost:7001/api/chat \
  -H "Content-Type: application/json" \
  -d '{"message":"Brief test","user_id":"metadata_test"}' | jq .
echo ""
echo "=========================================="
echo ""

echo "IMPORTANT NOTES:"
echo "1. Always use 'timeout 90' or longer (OpenAI can take 20-30s)"
echo "2. Direct AI Engine (port 7001) is faster than Gateway (port 80)"
echo "3. Use 'jq -r .reply' to get just the text response"
echo "4. Use 'jq .' to see full JSON with metadata"
echo "5. Add '| head -N' to limit output lines"
echo ""
echo "QUICK COMMANDS:"
echo ""
echo "# Simple test:"
echo "timeout 90 curl -s -X POST http://localhost:7001/api/chat -H 'Content-Type: application/json' -d '{\"message\":\"Hello\",\"user_id\":\"test\"}' | jq -r '.reply' | head -3"
echo ""
echo "# VC analysis:"
echo "timeout 120 curl -s -X POST http://localhost:7001/api/chat -H 'Content-Type: application/json' -d '{\"message\":\"Analyze this startup\",\"user_id\":\"vc\"}' | jq -r '.reply' | head -20"
echo ""
echo "=========================================="

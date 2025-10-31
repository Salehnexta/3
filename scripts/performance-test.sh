#!/bin/bash
# Performance testing script

echo "⚡ NAE-2 Performance Tests"
echo "========================"

if ! command -v locust &> /dev/null; then
    echo "❌ Locust not installed. Run: pip install locust"
    exit 1
fi

echo "Starting load test..."
echo "Target: http://localhost:80"
echo "Users: 100 concurrent"
echo "Spawn rate: 10/sec"
echo "Duration: 5 minutes"
echo ""

locust -f tests/performance/locustfile.py \
    --headless \
    --host=http://localhost:80 \
    --users 100 \
    --spawn-rate 10 \
    --run-time 5m \
    --html=performance-report.html

echo ""
echo "✓ Performance test complete"
echo "Report: performance-report.html"

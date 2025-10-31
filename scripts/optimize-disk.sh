#!/bin/bash
# Disk Optimization Script

echo "🚀 تحسين استخدام المساحة..."
echo ""

# 1. حذف volumes القديمة غير المستخدمة
echo "1️⃣ حذف volumes قديمة..."
docker volume ls -qf dangling=true | xargs -r docker volume rm 2>/dev/null || true

# 2. تنظيف build cache
echo "2️⃣ تنظيف build cache..."
docker builder prune -af --filter "until=24h" 2>/dev/null || true

# 3. حذف images قديمة (أكثر من 30 يوم)
echo "3️⃣ حذف images قديمة..."
docker image prune -af --filter "until=720h" 2>/dev/null || true

# 4. تنظيف logs
echo "4️⃣ تنظيف logs..."
find /Users/s-nexta/Desktop/NAE-2 -name "*.log" -mtime +7 -delete 2>/dev/null || true

# 5. تنظيف npm cache
echo "5️⃣ تنظيف npm cache..."
docker-compose exec -T nae2-ai-engine npm cache clean --force 2>/dev/null || true

# 6. النتيجة
echo ""
echo "✅ تم التنظيف!"
echo ""
echo "📊 المساحة الحالية:"
df -h /Users/s-nexta/Desktop/NAE-2 | tail -1
echo ""
docker system df

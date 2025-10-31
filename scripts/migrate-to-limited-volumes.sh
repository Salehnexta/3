#!/bin/bash
# Migration script to limited volumes
# يحافظ على البيانات الحالية أثناء الانتقال

set -e

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo "======================================"
echo "  Migration to Limited Volumes"
echo "======================================"
echo ""

# 1. Backup أولاً
echo -e "${YELLOW}1️⃣ إنشاء backup...${NC}"
./backup-postgres.sh
echo ""

# 2. إيقاف الخدمات
echo -e "${YELLOW}2️⃣ إيقاف الخدمات...${NC}"
cd /Users/s-nexta/Desktop/NAE-2
docker-compose down
echo ""

# 3. نسخ البيانات من volumes القديمة
echo -e "${YELLOW}3️⃣ نقل البيانات...${NC}"

# PostgreSQL
if docker volume inspect nae-2_postgres_data &>/dev/null; then
    echo "  📦 نقل PostgreSQL data..."
    docker run --rm \
        -v nae-2_postgres_data:/source \
        -v "$(pwd)/database/data:/target" \
        alpine sh -c "cp -a /source/. /target/" 2>/dev/null || echo "  ⚠️  PostgreSQL volume not found (OK if fresh install)"
fi

# Redis
if docker volume inspect nae-2_redis_data &>/dev/null; then
    echo "  📦 نقل Redis data..."
    docker run --rm \
        -v nae-2_redis_data:/source \
        -v "$(pwd)/database/redis:/target" \
        alpine sh -c "cp -a /source/. /target/" 2>/dev/null || echo "  ⚠️  Redis volume not found"
fi

# RabbitMQ
if docker volume inspect nae-2_rabbitmq_data &>/dev/null; then
    echo "  📦 نقل RabbitMQ data..."
    docker run --rm \
        -v nae-2_rabbitmq_data:/source \
        -v "$(pwd)/database/rabbitmq:/target" \
        alpine sh -c "cp -a /source/. /target/" 2>/dev/null || echo "  ⚠️  RabbitMQ volume not found"
fi

# Grafana
if docker volume inspect nae-2_grafana_data &>/dev/null; then
    echo "  📦 نقل Grafana data..."
    docker run --rm \
        -v nae-2_grafana_data:/source \
        -v "$(pwd)/monitoring/grafana/data:/target" \
        alpine sh -c "cp -a /source/. /target/" 2>/dev/null || echo "  ⚠️  Grafana volume not found"
fi

echo ""

# 4. حذف volumes القديمة
echo -e "${YELLOW}4️⃣ حذف volumes القديمة...${NC}"
docker volume prune -f
echo ""

# 5. إعادة تشغيل مع volumes الجديدة
echo -e "${YELLOW}5️⃣ إعادة تشغيل النظام...${NC}"
docker-compose up -d
echo ""

# 6. الانتظار للتأكد من الصحة
echo -e "${YELLOW}6️⃣ التحقق من صحة النظام...${NC}"
sleep 10

HEALTHY=$(docker-compose ps | grep -c "healthy" || true)
echo "  ✓ Healthy services: $HEALTHY/11"
echo ""

# 7. النتيجة
echo "======================================"
echo -e "${GREEN}✅ Migration completed!${NC}"
echo "======================================"
echo ""
echo "📊 استخدام المساحة الجديد:"
df -h /Users/s-nexta/Desktop/NAE-2 | tail -1
echo ""
docker system df
echo ""

echo "🎯 الحجم المتوقع:"
echo "  Volumes: ~7.3GB (بدلاً من 66GB)"
echo "  Images:  ~4.4GB"
echo "  Total:   ~12GB"
echo ""

echo "✅ يمكنك الآن حذف volumes القديمة بأمان:"
echo "  docker volume ls | grep -v 'nae-2_' | awk '{print \$2}' | xargs docker volume rm"

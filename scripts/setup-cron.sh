#!/bin/bash
# DevOps Engineer - Pass 3: Automated Job Setup

set -e

PROJECT_DIR=$(cd "$(dirname "$0")/.." && pwd)

echo "🔧 Setting up automated maintenance jobs..."

# Make scripts executable
chmod +x "$PROJECT_DIR/scripts/backup-postgres.sh"
chmod +x "$PROJECT_DIR/scripts/restore-postgres.sh"

# Create cron jobs
CRON_FILE="/tmp/nae2-cron"

cat > "$CRON_FILE" << EOF
# NAE-2 Automated Maintenance Jobs

# Daily PostgreSQL backup at 2 AM
0 2 * * * cd $PROJECT_DIR && ./scripts/backup-postgres.sh >> ./logs/backup.log 2>&1

# Weekly SSL certificate renewal (if using Let's Encrypt)
0 3 * * 0 cd $PROJECT_DIR && ./scripts/renew-ssl.sh >> ./logs/ssl-renew.log 2>&1

# Daily log rotation at 3 AM
0 3 * * * docker-compose logs --tail=1000 > ./logs/docker-compose_\$(date +\%Y\%m\%d).log 2>&1

# Weekly Docker system cleanup at 4 AM Sunday
0 4 * * 0 docker system prune -f >> ./logs/docker-cleanup.log 2>&1
EOF

# Install crontab
if crontab -l > /dev/null 2>&1; then
    echo "⚠️  Existing crontab found. Appending NAE-2 jobs..."
    (crontab -l 2>/dev/null; cat "$CRON_FILE") | crontab -
else
    crontab "$CRON_FILE"
fi

rm "$CRON_FILE"

echo "✅ Cron jobs installed:"
crontab -l | grep -A 10 "NAE-2"

echo ""
echo "📋 Manual verification:"
echo "  - Daily backups: ./database/backups/"
echo "  - Logs: ./logs/"
echo ""
echo "To remove cron jobs: crontab -e"

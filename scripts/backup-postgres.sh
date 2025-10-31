#!/bin/bash
# DevOps Engineer - Pass 3: Automated PostgreSQL Backup
# Run daily via cron: 0 2 * * * /path/to/backup-postgres.sh

set -e

BACKUP_DIR="./database/backups"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
RETENTION_DAYS=30

mkdir -p "$BACKUP_DIR"

echo "🔄 Starting PostgreSQL backup at $(date)"

# Backup all databases
docker-compose exec -T nae-postgres pg_dumpall -U nexta | gzip > "$BACKUP_DIR/backup_all_${TIMESTAMP}.sql.gz"

# Backup main database separately
docker-compose exec -T nae-postgres pg_dump -U nexta nexta_main | gzip > "$BACKUP_DIR/backup_main_${TIMESTAMP}.sql.gz"

# Calculate backup sizes
BACKUP_SIZE=$(du -sh "$BACKUP_DIR/backup_all_${TIMESTAMP}.sql.gz" | cut -f1)
echo "✅ Backup completed: backup_all_${TIMESTAMP}.sql.gz ($BACKUP_SIZE)"

# Remove old backups
find "$BACKUP_DIR" -name "backup_*.sql.gz" -type f -mtime +$RETENTION_DAYS -delete
echo "🗑️  Removed backups older than $RETENTION_DAYS days"

# Verify backup integrity
if gunzip -t "$BACKUP_DIR/backup_all_${TIMESTAMP}.sql.gz"; then
    echo "✅ Backup integrity verified"
else
    echo "❌ Backup integrity check failed!"
    exit 1
fi

echo "✅ Backup process completed at $(date)"

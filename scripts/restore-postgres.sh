#!/bin/bash
# DevOps Engineer - Pass 3: PostgreSQL Restore Script

set -e

BACKUP_DIR="./database/backups"

if [ -z "$1" ]; then
    echo "❌ Error: Backup file not specified"
    echo "Usage: $0 <backup_file.sql.gz>"
    echo ""
    echo "Available backups:"
    ls -lh "$BACKUP_DIR"/backup_*.sql.gz 2>/dev/null || echo "No backups found"
    exit 1
fi

BACKUP_FILE="$1"

if [ ! -f "$BACKUP_FILE" ]; then
    echo "❌ Error: Backup file not found: $BACKUP_FILE"
    exit 1
fi

echo "⚠️  WARNING: This will restore the database from backup"
echo "Backup file: $BACKUP_FILE"
read -p "Continue? (yes/no): " CONFIRM

if [ "$CONFIRM" != "yes" ]; then
    echo "❌ Restore cancelled"
    exit 0
fi

echo "🔄 Restoring PostgreSQL from backup..."

# Stop services that depend on database
docker-compose stop nae-ai-engine nae2-langgraph-orchestrator nae2-rag-learner learning-hub

# Restore database
gunzip < "$BACKUP_FILE" | docker-compose exec -T nae-postgres psql -U nexta

# Restart services
docker-compose start nae-ai-engine nae2-langgraph-orchestrator nae2-rag-learner learning-hub

echo "✅ Database restored successfully"
echo "🔄 Restarting dependent services..."

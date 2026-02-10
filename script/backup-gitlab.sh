#!/bin/bash

# ================================================
# GITLAB BACKUP SCRIPT
# ================================================
# Script ini akan backup GitLab secara lengkap
# dan menghapus backup lama sesuai retention policy

set -e  # Exit on error

# Load environment variables
if [ -f .env ]; then
    export $(cat .env | grep -v '^#' | xargs)
else
    echo "Error: .env file not found!"
    exit 1
fi

# Configuration
BACKUP_DIR="./backups"
RETENTION_DAYS=${BACKUP_RETENTION_DAYS:-7}
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
LOG_FILE="$BACKUP_DIR/backup_${TIMESTAMP}.log"

# Create backup directory if not exists
mkdir -p "$BACKUP_DIR"

# Function to log messages
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

# Function to send notification (customize as needed)
send_notification() {
    local status=$1
    local message=$2
    
    # Example: Send to Slack, Telegram, or email
    # Uncomment and customize as needed:
    # curl -X POST -H 'Content-type: application/json' \
    #   --data "{\"text\":\"GitLab Backup $status: $message\"}" \
    #   "$SLACK_WEBHOOK_URL"
    
    log "$status: $message"
}

# Start backup
log "========================================="
log "Starting GitLab backup process..."
log "========================================="

# Check if GitLab container is running
if ! docker ps | grep -q "${APP_NAME}"; then
    send_notification "FAILED" "GitLab container is not running!"
    exit 1
fi

# 1. Create GitLab backup
log "Creating GitLab application backup..."
if docker exec -t ${APP_NAME} gitlab-backup create CRON=1 SKIP=registry; then
    log "✓ GitLab backup created successfully"
else
    send_notification "FAILED" "Failed to create GitLab backup"
    exit 1
fi

# 2. Backup configuration files
log "Backing up configuration files..."
BACKUP_CONFIG_DIR="$BACKUP_DIR/config_${TIMESTAMP}"
mkdir -p "$BACKUP_CONFIG_DIR"

if docker exec -t ${APP_NAME} bash -c "tar czf /tmp/gitlab-config.tar.gz /etc/gitlab"; then
    docker cp ${APP_NAME}:/tmp/gitlab-config.tar.gz "$BACKUP_CONFIG_DIR/"
    docker exec -t ${APP_NAME} rm /tmp/gitlab-config.tar.gz
    log "✓ Configuration backed up successfully"
else
    send_notification "WARNING" "Failed to backup configuration files"
fi

# 3. Backup secrets
log "Backing up secrets..."
if docker exec -t ${APP_NAME} bash -c "cp /etc/gitlab/gitlab-secrets.json /tmp/ && cp /etc/gitlab/gitlab.rb /tmp/"; then
    docker cp ${APP_NAME}:/tmp/gitlab-secrets.json "$BACKUP_CONFIG_DIR/"
    docker cp ${APP_NAME}:/tmp/gitlab.rb "$BACKUP_CONFIG_DIR/"
    docker exec -t ${APP_NAME} bash -c "rm /tmp/gitlab-secrets.json /tmp/gitlab.rb"
    log "✓ Secrets backed up successfully"
else
    send_notification "WARNING" "Failed to backup secrets"
fi

# 4. Copy backup from container to host
log "Copying backup files to host..."
LATEST_BACKUP=$(docker exec -t ${APP_NAME} bash -c "ls -t /var/opt/gitlab/backups/*.tar | head -1" | tr -d '\r')
if [ -n "$LATEST_BACKUP" ]; then
    docker cp ${APP_NAME}:$LATEST_BACKUP "$BACKUP_DIR/gitlab_backup_${TIMESTAMP}.tar"
    log "✓ Backup copied to: $BACKUP_DIR/gitlab_backup_${TIMESTAMP}.tar"
else
    send_notification "FAILED" "Failed to find backup file"
    exit 1
fi

# 5. Backup database separately (extra safety)
log "Creating separate database backup..."
if docker exec -t ${APP_NAME}-postgres pg_dump -U gitlab gitlabhq_production | gzip > "$BACKUP_DIR/db_backup_${TIMESTAMP}.sql.gz"; then
    log "✓ Database backup created"
else
    send_notification "WARNING" "Failed to backup database separately"
fi

# 6. Create backup manifest
log "Creating backup manifest..."
cat > "$BACKUP_DIR/manifest_${TIMESTAMP}.txt" <<EOF
GitLab Backup Manifest
=====================
Date: $(date)
GitLab Version: $(docker exec ${APP_NAME} cat /opt/gitlab/version-manifest.txt | head -1)
Backup Files:
- gitlab_backup_${TIMESTAMP}.tar
- config_${TIMESTAMP}/
- db_backup_${TIMESTAMP}.sql.gz

To restore:
1. Copy backup files to new server
2. Run: ./scripts/restore-gitlab.sh gitlab_backup_${TIMESTAMP}.tar
EOF

log "✓ Backup manifest created"

# 7. Calculate backup size
BACKUP_SIZE=$(du -sh "$BACKUP_DIR" | cut -f1)
log "Total backup size: $BACKUP_SIZE"

# 8. Cleanup old backups
log "Cleaning up old backups (keeping last $RETENTION_DAYS days)..."
find "$BACKUP_DIR" -name "gitlab_backup_*.tar" -mtime +$RETENTION_DAYS -delete
find "$BACKUP_DIR" -name "config_*" -type d -mtime +$RETENTION_DAYS -exec rm -rf {} + 2>/dev/null || true
find "$BACKUP_DIR" -name "db_backup_*.sql.gz" -mtime +$RETENTION_DAYS -delete
find "$BACKUP_DIR" -name "manifest_*.txt" -mtime +$RETENTION_DAYS -delete
log "✓ Old backups cleaned up"

# 9. Verify backup integrity
log "Verifying backup integrity..."
if tar -tzf "$BACKUP_DIR/gitlab_backup_${TIMESTAMP}.tar" > /dev/null 2>&1; then
    log "✓ Backup integrity verified"
else
    send_notification "FAILED" "Backup file is corrupted!"
    exit 1
fi

# Final status
log "========================================="
log "Backup completed successfully!"
log "Backup location: $BACKUP_DIR"
log "Backup size: $BACKUP_SIZE"
log "========================================="

send_notification "SUCCESS" "GitLab backup completed (Size: $BACKUP_SIZE)"

# Optional: Upload to remote storage (S3, Google Drive, etc)
# Uncomment and customize as needed:
# if command -v rclone &> /dev/null; then
#     log "Uploading to remote storage..."
#     rclone copy "$BACKUP_DIR/gitlab_backup_${TIMESTAMP}.tar" remote:gitlab-backups/
#     log "✓ Uploaded to remote storage"
# fi

exit 0

#!/bin/bash

# ================================================
# GITLAB RESTORE SCRIPT
# ================================================
# Script ini akan restore GitLab dari backup
# PERINGATAN: Proses ini akan OVERWRITE data yang ada!

set -e

# Load environment variables
if [ -f .env ]; then
    export $(cat .env | grep -v '^#' | xargs)
else
    echo "Error: .env file not found!"
    exit 1
fi

# Configuration
BACKUP_FILE=$1
LOG_FILE="./restore_$(date +%Y%m%d_%H%M%S).log"

# Function to log messages
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

# Validation
if [ -z "$BACKUP_FILE" ]; then
    echo "Usage: $0 <backup_file.tar>"
    echo "Example: $0 ./backups/gitlab_backup_20240101_120000.tar"
    exit 1
fi

if [ ! -f "$BACKUP_FILE" ]; then
    echo "Error: Backup file not found: $BACKUP_FILE"
    exit 1
fi

# Warning
log "========================================="
log "GitLab RESTORE Process"
log "========================================="
log "WARNING: This will OVERWRITE all current GitLab data!"
log "Backup file: $BACKUP_FILE"
log ""
read -p "Are you sure you want to continue? (yes/no): " -r
if [[ ! $REPLY =~ ^[Yy][Ee][Ss]$ ]]; then
    log "Restore cancelled by user"
    exit 0
fi

# Check if GitLab is running
if ! docker ps | grep -q "${APP_NAME}"; then
    log "Starting GitLab container..."
    docker-compose up -d gitlab
    log "Waiting for GitLab to be ready..."
    sleep 60
fi

# 1. Stop GitLab processes (but keep container running)
log "Stopping GitLab processes..."
docker exec -t ${APP_NAME} gitlab-ctl stop puma
docker exec -t ${APP_NAME} gitlab-ctl stop sidekiq
log "✓ GitLab processes stopped"

# 2. Verify backup integrity
log "Verifying backup integrity..."
if ! tar -tzf "$BACKUP_FILE" > /dev/null 2>&1; then
    log "ERROR: Backup file is corrupted!"
    exit 1
fi
log "✓ Backup integrity verified"

# 3. Copy backup to container
log "Copying backup file to container..."
BACKUP_FILENAME=$(basename "$BACKUP_FILE")
docker cp "$BACKUP_FILE" ${APP_NAME}:/var/opt/gitlab/backups/
log "✓ Backup copied to container"

# 4. Extract timestamp from backup filename
TIMESTAMP=$(echo "$BACKUP_FILENAME" | sed 's/.*_\([0-9]\{8\}_[0-9]\{6\}\).*/\1/')
log "Backup timestamp: $TIMESTAMP"

# 5. Restore from backup
log "Starting restore process..."
log "This may take several minutes..."

if docker exec -t ${APP_NAME} gitlab-backup restore BACKUP=$TIMESTAMP force=yes; then
    log "✓ GitLab data restored successfully"
else
    log "ERROR: Failed to restore GitLab data"
    exit 1
fi

# 6. Restore configuration (if available)
CONFIG_DIR="./backups/config_${TIMESTAMP}"
if [ -d "$CONFIG_DIR" ]; then
    log "Restoring configuration files..."
    
    if [ -f "$CONFIG_DIR/gitlab-secrets.json" ]; then
        docker cp "$CONFIG_DIR/gitlab-secrets.json" ${APP_NAME}:/etc/gitlab/
        log "✓ Secrets restored"
    fi
    
    if [ -f "$CONFIG_DIR/gitlab.rb" ]; then
        docker cp "$CONFIG_DIR/gitlab.rb" ${APP_NAME}:/etc/gitlab/
        log "✓ Configuration restored"
    fi
fi

# 7. Reconfigure GitLab
log "Reconfiguring GitLab..."
docker exec -t ${APP_NAME} gitlab-ctl reconfigure
log "✓ GitLab reconfigured"

# 8. Restart GitLab
log "Restarting GitLab..."
docker exec -t ${APP_NAME} gitlab-ctl restart
log "✓ GitLab restarted"

# 9. Check GitLab status
log "Checking GitLab status..."
sleep 30
docker exec -t ${APP_NAME} gitlab-rake gitlab:check SANITIZE=true
log "✓ GitLab check completed"

# 10. Verify restore
log "Verifying restore..."
if docker exec -t ${APP_NAME} gitlab-rake gitlab:env:info; then
    log "✓ GitLab is operational"
else
    log "WARNING: GitLab may not be fully operational. Check logs."
fi

# Final status
log "========================================="
log "Restore completed successfully!"
log "========================================="
log "Next steps:"
log "1. Test GitLab access: https://${DOMAIN_GITLAB}"
log "2. Verify all projects and data"
log "3. Check GitLab logs if any issues"
log "4. Update any changed credentials"
log ""
log "To check logs: docker logs ${APP_NAME}"
log "========================================="

exit 0

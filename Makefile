# ================================================
# GITLAB DOCKER COMPOSE MAKEFILE
# ================================================
# Mempermudah management GitLab Docker setup

.PHONY: help init up down restart logs backup restore clean health check update

# Default target
.DEFAULT_GOAL := help

# Load environment variables
ifneq (,$(wildcard ./.env))
    include .env
    export
endif

# Colors for output
RED=\033[0;31m
GREEN=\033[0;32m
YELLOW=\033[1;33m
BLUE=\033[0;34m
NC=\033[0m # No Color

help: ## Show this help message
	@echo "$(BLUE)GitLab Docker Compose - Available Commands$(NC)"
	@echo "=============================================="
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "$(GREEN)%-20s$(NC) %s\n", $$1, $$2}'

# ===== SETUP COMMANDS =====

init: ## Initialize project (first time setup)
	@echo "$(YELLOW)Initializing project...$(NC)"
	@if [ ! -f .env ]; then \
		cp .env.example .env; \
		echo "$(GREEN)✓ Created .env file. Please edit it with your settings.$(NC)"; \
	else \
		echo "$(YELLOW)⚠ .env already exists. Skipping...$(NC)"; \
	fi
	@mkdir -p traefik/dynamic
	@mkdir -p scripts
	@mkdir -p secrets
	@mkdir -p letsencrypt
	@mkdir -p backups
	@chmod +x scripts/*.sh || true
	@if ! docker network ls | grep -q "external"; then \
		docker network create external; \
		echo "$(GREEN)✓ Created external network$(NC)"; \
	else \
		echo "$(YELLOW)⚠ External network already exists$(NC)"; \
	fi
	@echo "$(GREEN)✓ Initialization complete!$(NC)"
	@echo "$(YELLOW)Next steps:$(NC)"
	@echo "  1. Edit .env file with your settings"
	@echo "  2. Run: make check"
	@echo "  3. Run: make up"

check: ## Validate configuration
	@echo "$(YELLOW)Validating configuration...$(NC)"
	@if [ ! -f .env ]; then \
		echo "$(RED)✗ .env file not found! Run 'make init' first.$(NC)"; \
		exit 1; \
	fi
	@docker-compose config > /dev/null && echo "$(GREEN)✓ Docker Compose configuration is valid$(NC)" || echo "$(RED)✗ Docker Compose configuration is invalid$(NC)"
	@if [ -z "$(DOMAIN_GITLAB)" ]; then \
		echo "$(RED)✗ DOMAIN_GITLAB is not set in .env$(NC)"; \
		exit 1; \
	fi
	@echo "$(GREEN)✓ Configuration check passed$(NC)"

# ===== CONTAINER MANAGEMENT =====

up: check ## Start all services
	@echo "$(YELLOW)Starting services...$(NC)"
	docker-compose up -d
	@echo "$(GREEN)✓ Services started successfully$(NC)"
	@echo "$(YELLOW)GitLab is starting... This may take 5-10 minutes.$(NC)"
	@echo "Access at: https://$(DOMAIN_GITLAB)"

down: ## Stop all services
	@echo "$(YELLOW)Stopping services...$(NC)"
	docker-compose down
	@echo "$(GREEN)✓ Services stopped$(NC)"

restart: ## Restart all services
	@echo "$(YELLOW)Restarting services...$(NC)"
	docker-compose restart
	@echo "$(GREEN)✓ Services restarted$(NC)"

stop: ## Stop services without removing containers
	@echo "$(YELLOW)Stopping services...$(NC)"
	docker-compose stop
	@echo "$(GREEN)✓ Services stopped$(NC)"

start: ## Start stopped services
	@echo "$(YELLOW)Starting services...$(NC)"
	docker-compose start
	@echo "$(GREEN)✓ Services started$(NC)"

# ===== LOGS & MONITORING =====

logs: ## Show logs from all services
	docker-compose logs -f

logs-gitlab: ## Show GitLab logs only
	docker logs -f $(APP_NAME)

logs-traefik: ## Show Traefik logs only
	docker logs -f traefik

logs-postgres: ## Show PostgreSQL logs only
	docker logs -f $(APP_NAME)-postgres

status: ## Show service status
	@echo "$(BLUE)Service Status:$(NC)"
	@docker-compose ps

health: ## Check health of all services
	@echo "$(BLUE)Health Check:$(NC)"
	@docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

# ===== BACKUP & RESTORE =====

backup: ## Create backup
	@echo "$(YELLOW)Creating backup...$(NC)"
	@if [ ! -f scripts/backup-gitlab.sh ]; then \
		echo "$(RED)✗ Backup script not found!$(NC)"; \
		exit 1; \
	fi
	@./scripts/backup-gitlab.sh
	@echo "$(GREEN)✓ Backup completed$(NC)"

restore: ## Restore from backup (Usage: make restore BACKUP_FILE=path/to/backup.tar)
	@if [ -z "$(BACKUP_FILE)" ]; then \
		echo "$(RED)✗ Please specify BACKUP_FILE$(NC)"; \
		echo "Usage: make restore BACKUP_FILE=./backups/gitlab_backup_20240101_120000.tar"; \
		exit 1; \
	fi
	@echo "$(YELLOW)Restoring from backup: $(BACKUP_FILE)$(NC)"
	@./scripts/restore-gitlab.sh $(BACKUP_FILE)

list-backups: ## List available backups
	@echo "$(BLUE)Available Backups:$(NC)"
	@ls -lh ./backups/*.tar 2>/dev/null || echo "$(YELLOW)No backups found$(NC)"

# ===== MAINTENANCE =====

update: ## Update GitLab to latest version
	@echo "$(YELLOW)Creating backup before update...$(NC)"
	@make backup
	@echo "$(YELLOW)Pulling latest images...$(NC)"
	docker-compose pull
	@echo "$(YELLOW)Recreating containers...$(NC)"
	docker-compose up -d
	@echo "$(GREEN)✓ Update completed$(NC)"
	@echo "$(YELLOW)Check logs: make logs-gitlab$(NC)"

clean: ## Clean up unused Docker resources
	@echo "$(YELLOW)Cleaning up Docker resources...$(NC)"
	docker system prune -f
	@echo "$(GREEN)✓ Cleanup completed$(NC)"

clean-all: ## Clean up everything (WARNING: removes all data!)
	@echo "$(RED)⚠️  WARNING: This will remove ALL data including volumes!$(NC)"
	@read -p "Are you sure? Type 'yes' to confirm: " confirm; \
	if [ "$$confirm" = "yes" ]; then \
		docker-compose down -v; \
		docker system prune -a -f; \
		echo "$(GREEN)✓ All data cleaned$(NC)"; \
	else \
		echo "$(YELLOW)Cancelled$(NC)"; \
	fi

# ===== GITLAB SPECIFIC =====

gitlab-check: ## Run GitLab health check
	@echo "$(YELLOW)Running GitLab health check...$(NC)"
	docker exec $(APP_NAME) gitlab-rake gitlab:check SANITIZE=true

gitlab-console: ## Open GitLab Rails console
	docker exec -it $(APP_NAME) gitlab-rails console

gitlab-restart: ## Restart GitLab services
	@echo "$(YELLOW)Restarting GitLab...$(NC)"
	docker exec $(APP_NAME) gitlab-ctl restart
	@echo "$(GREEN)✓ GitLab restarted$(NC)"

gitlab-reconfigure: ## Reconfigure GitLab
	@echo "$(YELLOW)Reconfiguring GitLab...$(NC)"
	docker exec $(APP_NAME) gitlab-ctl reconfigure
	@echo "$(GREEN)✓ GitLab reconfigured$(NC)"

gitlab-version: ## Show GitLab version
	@docker exec $(APP_NAME) cat /opt/gitlab/version-manifest.txt | head -1

# ===== RUNNER MANAGEMENT =====

runner-up: ## Start GitLab Runner
	docker-compose --profile runner up -d gitlab-runner
	@echo "$(GREEN)✓ Runner started$(NC)"
	@echo "$(YELLOW)Register runner with: make runner-register$(NC)"

runner-down: ## Stop GitLab Runner
	docker-compose --profile runner down gitlab-runner

runner-register: ## Register GitLab Runner (interactive)
	@echo "$(YELLOW)Get registration token from:$(NC)"
	@echo "https://$(DOMAIN_GITLAB)/admin/runners"
	@docker exec -it $(APP_NAME)-runner gitlab-runner register

runner-list: ## List registered runners
	docker exec $(APP_NAME)-runner gitlab-runner list

# ===== DATABASE =====

db-backup: ## Backup database separately
	@echo "$(YELLOW)Backing up database...$(NC)"
	@mkdir -p ./backups
	docker exec $(APP_NAME)-postgres pg_dump -U gitlab gitlabhq_production | gzip > ./backups/db_$(shell date +%Y%m%d_%H%M%S).sql.gz
	@echo "$(GREEN)✓ Database backup completed$(NC)"

db-console: ## Open PostgreSQL console
	docker exec -it $(APP_NAME)-postgres psql -U gitlab -d gitlabhq_production

# ===== UTILITIES =====

shell-gitlab: ## Open shell in GitLab container
	docker exec -it $(APP_NAME) bash

shell-traefik: ## Open shell in Traefik container
	docker exec -it traefik sh

shell-postgres: ## Open shell in PostgreSQL container
	docker exec -it $(APP_NAME)-postgres bash

shell-redis: ## Open shell in Redis container
	docker exec -it $(APP_NAME)-redis sh

secrets-generate: ## Generate secure passwords
	@echo "$(BLUE)Generated Secure Passwords:$(NC)"
	@echo "DB_PASSWORD:          $(shell openssl rand -base64 32)"
	@echo "REDIS_PASSWORD:       $(shell openssl rand -base64 32)"
	@echo "GITLAB_ROOT_PASSWORD: $(shell openssl rand -base64 32)"

htpasswd-generate: ## Generate htpasswd for Traefik (Usage: make htpasswd-generate USER=admin PASS=password)
	@if [ -z "$(USER)" ] || [ -z "$(PASS)" ]; then \
		echo "$(RED)Usage: make htpasswd-generate USER=admin PASS=yourpassword$(NC)"; \
	else \
		htpasswd -nb $(USER) $(PASS); \
	fi

# ===== INFO =====

info: ## Show current configuration
	@echo "$(BLUE)Current Configuration:$(NC)"
	@echo "App Name:     $(APP_NAME)"
	@echo "Domain:       $(DOMAIN_GITLAB)"
	@echo "SSH Port:     $(GITLAB_SSH_PORT)"
	@echo "CPU Limit:    $(CPU_LIMIT)"
	@echo "Memory Limit: $(MEMORY_LIMIT)"
	@echo "Network:      $(NETWORK)"

urls: ## Show all URLs
	@echo "$(BLUE)Access URLs:$(NC)"
	@echo "GitLab:           https://$(DOMAIN_GITLAB)"
	@echo "Traefik Dashboard: https://traefik.$(DOMAIN_GITLAB)"
	@echo "GitLab SSH:       ssh://git@$(DOMAIN_GITLAB):$(GITLAB_SSH_PORT)"

# ===== DEVELOPMENT =====

dev-up: ## Start services in development mode (with build)
	docker-compose up --build

dev-logs: ## Follow all logs in dev mode
	docker-compose logs -f --tail=100

# ===== CI/CD =====

ci-test: check ## Run CI tests
	@echo "$(YELLOW)Running tests...$(NC)"
	@docker-compose config --quiet
	@echo "$(GREEN)✓ All tests passed$(NC)"

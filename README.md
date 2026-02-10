# 🚀 GitLab CE Docker Compose - Production Ready

GitLab Community Edition deployment dengan Docker Compose, Traefik reverse proxy, dan SSL otomatis menggunakan Let's Encrypt.

![GitLab Version](https://img.shields.io/badge/GitLab-18.6.2--ce.0-orange)
![Docker](https://img.shields.io/badge/Docker-20.10%2B-blue)
![License](https://img.shields.io/badge/License-MIT-green)

## ✨ Features

- ✅ **Production-Ready**: Resource management, health checks, auto-restart
- ✅ **SSL/TLS Otomatis**: Let's Encrypt via Cloudflare DNS challenge
- ✅ **Security Hardened**: Security headers, rate limiting, IP whitelisting
- ✅ **Database Terpisah**: PostgreSQL dan Redis eksternal untuk performa optimal
- ✅ **Auto Backup**: Script backup otomatis dengan retention policy
- ✅ **Easy Restore**: Script restore dengan satu command
- ✅ **GitLab Runner**: Optional CI/CD runner support
- ✅ **Monitoring Ready**: Health checks dan Prometheus metrics
- ✅ **Makefile Commands**: Management commands untuk kemudahan

## 📋 Requirements

- **Server**: 4GB RAM, 2 CPU cores, 50GB storage
- **OS**: Ubuntu 20.04+, CentOS 8+, Debian 11+
- **Software**: Docker 20.10+, Docker Compose 2.0+
- **Network**: Domain dengan akses Cloudflare DNS

## 🚀 Quick Start

```bash
# 1. Clone/Download project
git clone <repository> gitlab-docker
cd gitlab-docker

# 2. Initialize project
make init

# 3. Edit .env file dengan settings Anda
nano .env

# 4. Create database password secret
echo "your_secure_password" > secrets/db_password.txt
chmod 600 secrets/db_password.txt

# 5. Start services
make up

# 6. Follow logs (GitLab butuh 5-10 menit untuk start)
make logs-gitlab
```

## 📁 Project Structure

```
gitlab-docker/
├── docker-compose.yml          # Main compose file
├── .env.example                # Environment variables template
├── .env                        # Your config (create from .env.example)
├── Makefile                    # Management commands
├── SETUP.md                    # Detailed setup guide
│
├── traefik/
│   ├── traefik.yml            # Traefik configuration
│   └── dynamic/
│       └── middlewares.yml    # Security middlewares
│
├── scripts/
│   ├── backup-gitlab.sh       # Backup script
│   └── restore-gitlab.sh      # Restore script
│
├── secrets/
│   └── db_password.txt        # Database password (create this)
│
├── backups/                   # Backup storage
├── letsencrypt/              # SSL certificates
└── postgres/                 # PostgreSQL init scripts
```

## ⚙️ Configuration

### Minimal Configuration (.env)

```bash
# Domain & Network
DOMAIN_GITLAB=gitlab.yourdomain.com
APP_NAME=gitlab
NETWORK=external

# Passwords (WAJIB DIGANTI!)
DB_PASSWORD=your_secure_db_password
REDIS_PASSWORD=your_secure_redis_password
GITLAB_ROOT_PASSWORD=your_secure_root_password

# Cloudflare (untuk SSL)
CLOUDFLARE_EMAIL=your@email.com
CLOUDFLARE_API_KEY=your_cloudflare_token

# Resources
CPU_LIMIT=2
MEMORY_LIMIT=4G
```

**📖 Untuk konfigurasi lengkap, lihat [SETUP.md](SETUP.md)**

## 🎯 Common Commands

```bash
# Start services
make up

# Stop services
make down

# Restart services
make restart

# View logs
make logs              # All services
make logs-gitlab       # GitLab only
make logs-traefik      # Traefik only

# Backup & Restore
make backup            # Create backup
make list-backups      # List backups
make restore BACKUP_FILE=./backups/backup.tar

# Health & Status
make status            # Service status
make health            # Health checks
make gitlab-check      # GitLab health check

# Maintenance
make update            # Update GitLab
make clean             # Clean Docker resources
make gitlab-restart    # Restart GitLab

# Utilities
make info              # Show config
make urls              # Show access URLs
make secrets-generate  # Generate passwords

# See all commands
make help
```

## 🔐 First Time Access

After services are started:

1. **Wait** for GitLab to fully start (5-10 minutes)
2. **Access**: https://gitlab.yourdomain.com
3. **Login**:
   - Username: `root`
   - Password: Your `GITLAB_ROOT_PASSWORD` from .env
4. **Change password immediately**
5. **Setup 2FA** (recommended)

## 💾 Backup Strategy

### Automatic Backup (Recommended)

```bash
# Setup cron job
crontab -e

# Add this line (daily backup at 2 AM)
0 2 * * * cd /path/to/gitlab-docker && make backup >> backups/cron.log 2>&1
```

### Manual Backup

```bash
# Create backup
make backup

# Backups stored in ./backups/ with:
# - gitlab_backup_TIMESTAMP.tar (GitLab data)
# - config_TIMESTAMP/ (Configuration files)
# - db_backup_TIMESTAMP.sql.gz (Database)
# - manifest_TIMESTAMP.txt (Backup info)
```

### Restore

```bash
# List available backups
make list-backups

# Restore from backup
make restore BACKUP_FILE=./backups/gitlab_backup_20240101_120000.tar
```

## 🔧 Services

### GitLab CE
- **Port**: 80 (internal), HTTPS via Traefik
- **SSH**: Port 2222 (configurable)
- **Data**: Stored in Docker volumes

### Traefik
- **Reverse Proxy**: Auto SSL/TLS
- **Dashboard**: https://traefik.yourdomain.com (secured)
- **Features**: Rate limiting, security headers, compression

### PostgreSQL
- **Version**: 15-alpine
- **Database**: gitlabhq_production
- **Managed separately** for better performance

### Redis
- **Version**: 7-alpine
- **Used for**: Caching, session storage

### GitLab Runner (Optional)
```bash
make runner-up        # Start runner
make runner-register  # Register runner
```

## 📊 Resource Usage

### Minimum
- CPU: 2 cores
- RAM: 4GB
- Disk: 50GB

### Recommended (Production)
- CPU: 4 cores
- RAM: 8GB
- Disk: 100GB SSD

### Resource Limits (Configurable in .env)
```bash
CPU_LIMIT=2       # CPU cores
MEMORY_LIMIT=4G   # RAM
```

## 🛡️ Security Features

- ✅ SSL/TLS with auto-renewal
- ✅ Security headers (HSTS, CSP, etc)
- ✅ Rate limiting
- ✅ IP whitelisting support
- ✅ Secrets management
- ✅ Non-root containers
- ✅ Network isolation
- ✅ Regular backups
- ✅ Health monitoring

## 🔍 Troubleshooting

### GitLab tidak bisa diakses
```bash
# Check status
make status

# Check logs
make logs-gitlab

# Restart
make restart
```

### SSL/Certificate Issues
```bash
# Check Traefik logs
make logs-traefik

# Remove old certificates
rm -rf ./letsencrypt/*
make restart
```

### Memory Issues
```bash
# Increase memory limit
# Edit .env: MEMORY_LIMIT=6G
make restart
```

### Database Connection Issues
```bash
# Check database
make logs-postgres

# Open database console
make db-console
```

**📖 Untuk troubleshooting lengkap, lihat [SETUP.md](SETUP.md)**

## 📚 Documentation

- [SETUP.md](SETUP.md) - Complete setup guide
- [Official GitLab Docs](https://docs.gitlab.com/)
- [Traefik Docs](https://doc.traefik.io/traefik/)
- [Docker Compose Docs](https://docs.docker.com/compose/)

## 🔄 Update GitLab

```bash
# Automatic update (with backup)
make update

# Manual update
# 1. Edit .env: GITLAB_VERSION=18.7.0-ce.0
# 2. Run: make backup
# 3. Run: docker-compose pull
# 4. Run: make up
```

## 🚧 Production Checklist

Before going to production:

- [ ] Update all passwords in .env
- [ ] Setup automatic backups
- [ ] Configure email (SMTP)
- [ ] Enable 2FA for all users
- [ ] Setup firewall rules
- [ ] Test backup & restore
- [ ] Configure monitoring
- [ ] Setup log rotation
- [ ] Document your setup
- [ ] Test disaster recovery

## 🤝 Contributing

Contributions welcome! Silakan buat issue atau pull request.

## 📄 License

MIT License - Free to use and modify

## 💬 Support

Butuh bantuan? 

1. Check [SETUP.md](SETUP.md) untuk dokumentasi lengkap
2. Lihat troubleshooting section
3. Check GitLab documentation
4. Create an issue

## 🎉 Credits

- GitLab Team for amazing software
- Traefik for reverse proxy
- Community contributors

---

**Made with ❤️ for Production Use**

**⭐ If this helps you, give it a star!**

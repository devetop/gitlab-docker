# 🚀 GitLab CE Docker Setup - Complete Guide

Panduan lengkap untuk deploy GitLab CE dengan Docker Compose, Traefik, dan SSL otomatis.

## 📋 Daftar Isi

- [Kebutuhan Sistem](#kebutuhan-sistem)
- [Persiapan Awal](#persiapan-awal)
- [Instalasi](#instalasi)
- [Konfigurasi](#konfigurasi)
- [Deployment](#deployment)
- [Backup & Restore](#backup--restore)
- [Troubleshooting](#troubleshooting)
- [Maintenance](#maintenance)

---

## 💻 Kebutuhan Sistem

### Minimum Requirements
- **CPU**: 2 cores
- **RAM**: 4GB
- **Storage**: 50GB SSD
- **OS**: Ubuntu 20.04/22.04 atau CentOS 8

### Recommended (Production)
- **CPU**: 4 cores
- **RAM**: 8GB
- **Storage**: 100GB SSD
- **Network**: 100Mbps

### Software Requirements
```bash
# Docker
docker --version  # >= 20.10.0

# Docker Compose
docker-compose --version  # >= 2.0.0

# Domain & DNS
# - Domain yang sudah disetup
# - Akses ke Cloudflare DNS
```

---

## 🔧 Persiapan Awal

### 1. Instalasi Docker & Docker Compose

```bash
# Update system
sudo apt update && sudo apt upgrade -y

# Install Docker
curl -fsSL https://get.docker.com -o get-docker.sh
sudo sh get-docker.sh

# Install Docker Compose
sudo curl -L "https://github.com/docker/compose/releases/latest/download/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
sudo chmod +x /usr/local/bin/docker-compose

# Add user to docker group
sudo usermod -aG docker $USER
newgrp docker

# Verify installation
docker --version
docker-compose --version
```

### 2. Setup Cloudflare DNS

1. Login ke Cloudflare Dashboard
2. Pilih domain Anda
3. Tambahkan A Record:
   ```
   Type: A
   Name: gitlab (atau subdomain pilihan Anda)
   IPv4: [IP_SERVER_ANDA]
   Proxy status: DNS only (cloud abu-abu)
   TTL: Auto
   ```
4. Buat API Token:
   - Go to: Profile → API Tokens → Create Token
   - Template: Edit zone DNS
   - Zone Resources: Include → Specific zone → [domain Anda]
   - Copy token yang dihasilkan

### 3. Generate Password & Secrets

```bash
# Generate secure passwords
openssl rand -base64 32  # Untuk DB_PASSWORD
openssl rand -base64 32  # Untuk REDIS_PASSWORD
openssl rand -base64 32  # Untuk GITLAB_ROOT_PASSWORD

# Generate htpasswd untuk Traefik Dashboard
htpasswd -nb admin your_password
# Atau online: https://hostingcanada.org/htpasswd-generator/
```

---

## 📦 Instalasi

### 1. Clone/Download Project

```bash
# Buat direktori project
mkdir -p ~/gitlab-docker
cd ~/gitlab-docker

# Download semua file (atau git clone jika ada repo)
# Struktur folder harus seperti ini:
# gitlab-docker/
# ├── docker-compose.yml
# ├── .env.example
# ├── traefik/
# │   ├── traefik.yml
# │   └── dynamic/
# │       └── middlewares.yml
# ├── scripts/
# │   ├── backup-gitlab.sh
# │   └── restore-gitlab.sh
# └── secrets/
```

### 2. Setup Struktur Folder

```bash
# Buat folder yang dibutuhkan
mkdir -p traefik/dynamic
mkdir -p scripts
mkdir -p secrets
mkdir -p letsencrypt
mkdir -p backups
mkdir -p postgres/init

# Set permissions
chmod 600 secrets/
chmod +x scripts/*.sh
```

### 3. Create External Network

```bash
# Buat network untuk Traefik
docker network create external
```

---

## ⚙️ Konfigurasi

### 1. Setup Environment Variables

```bash
# Copy .env.example ke .env
cp .env.example .env

# Edit .env dengan editor favorit
nano .env
```

**Konfigurasi WAJIB yang harus diubah:**

```bash
# Domain Configuration
DOMAIN_GITLAB=gitlab.yourdomain.com  # Ganti dengan domain Anda

# Database & Redis Passwords
DB_PASSWORD=your_secure_db_password_here
REDIS_PASSWORD=your_secure_redis_password_here

# GitLab Root Password
GITLAB_ROOT_PASSWORD=YourSecurePassword123!

# Cloudflare Configuration
CLOUDFLARE_EMAIL=your-email@example.com
CLOUDFLARE_API_KEY=your_cloudflare_api_token

# Email Configuration (untuk notifikasi)
SMTP_ENABLE=true
SMTP_ADDRESS=smtp.gmail.com
SMTP_USERNAME=your-email@gmail.com
SMTP_PASSWORD=your-app-password
GITLAB_EMAIL_FROM=gitlab@yourdomain.com

# Traefik Dashboard
TRAEFIK_DASHBOARD_USER=admin:$apr1$xyz...  # Dari htpasswd
```

### 2. Setup Secrets

```bash
# Buat file secret untuk database password
echo "your_secure_db_password" > secrets/db_password.txt

# Set permissions
chmod 600 secrets/db_password.txt
```

### 3. Update Traefik Configuration

Edit `traefik/traefik.yml` dan ganti email di bagian:

```yaml
certificatesResolvers:
  cloudflare:
    acme:
      email: your-email@example.com  # Ganti dengan email Anda
```

### 4. Verifikasi Konfigurasi

```bash
# Check .env file
cat .env

# Validate docker-compose
docker-compose config

# Test DNS resolution
nslookup gitlab.yourdomain.com
```

---

## 🚀 Deployment

### 1. Start Services

```bash
# Start semua services
docker-compose up -d

# Check status
docker-compose ps

# Follow logs
docker-compose logs -f
```

**⏰ GitLab butuh waktu 5-10 menit untuk fully startup pertama kali!**

### 2. Monitor Startup Progress

```bash
# Watch GitLab logs
docker logs -f gitlab

# Check health status
docker inspect gitlab | grep -A 10 Health

# Wait until you see:
# "GitLab Reconfigure Complete"
```

### 3. Access GitLab

Setelah startup selesai:

```
URL: https://gitlab.yourdomain.com
Username: root
Password: [GITLAB_ROOT_PASSWORD dari .env]
```

### 4. Post-Installation Steps

1. **Login sebagai root**
2. **Ubah password** (Settings → Password)
3. **Disable Sign-up** (Admin → Settings → Sign-up restrictions)
4. **Setup 2FA** (Profile → Account → Two-Factor Authentication)
5. **Create New User** (Admin → Users → New user)
6. **Create Project** untuk testing

### 5. Optional: Start GitLab Runner

```bash
# Start runner
docker-compose --profile runner up -d

# Register runner
docker exec -it gitlab-runner gitlab-runner register \
  --url https://gitlab.yourdomain.com \
  --registration-token YOUR_REGISTRATION_TOKEN \
  --executor docker \
  --docker-image alpine:latest \
  --description "docker-runner" \
  --tag-list "docker,linux" \
  --run-untagged="true" \
  --locked="false"
```

---

## 💾 Backup & Restore

### Setup Automatic Backup

1. **Make script executable:**
```bash
chmod +x scripts/backup-gitlab.sh
```

2. **Test backup:**
```bash
./scripts/backup-gitlab.sh
```

3. **Setup cron job:**
```bash
# Edit crontab
crontab -e

# Add this line (backup setiap hari jam 2 pagi)
0 2 * * * cd ~/gitlab-docker && ./scripts/backup-gitlab.sh >> ./backups/cron.log 2>&1
```

### Manual Backup

```bash
# Run backup script
./scripts/backup-gitlab.sh

# Backup akan tersimpan di folder ./backups/
```

### Restore from Backup

```bash
# List available backups
ls -lh ./backups/

# Restore from specific backup
./scripts/restore-gitlab.sh ./backups/gitlab_backup_20240101_120000.tar
```

---

## 🔍 Troubleshooting

### GitLab tidak bisa diakses

```bash
# Check container status
docker-compose ps

# Check logs
docker logs gitlab

# Check Traefik logs
docker logs traefik

# Check SSL certificate
curl -I https://gitlab.yourdomain.com

# Restart services
docker-compose restart
```

### Memory Issues

```bash
# Check memory usage
docker stats

# Increase memory limit di .env
MEMORY_LIMIT=6G

# Restart
docker-compose up -d
```

### SSL Certificate Issues

```bash
# Check Traefik logs
docker logs traefik | grep -i error

# Remove old certificates
rm -rf ./letsencrypt/*

# Restart Traefik
docker-compose restart traefik
```

### Database Connection Issues

```bash
# Check PostgreSQL
docker logs gitlab-postgres

# Test connection
docker exec -it gitlab-postgres psql -U gitlab -d gitlabhq_production

# Check Redis
docker exec -it gitlab-redis redis-cli ping
```

### GitLab Slow Performance

```bash
# Check resource usage
docker stats gitlab

# Increase resources di .env
CPU_LIMIT=4
MEMORY_LIMIT=8G

# Disable unused features
PROMETHEUS_ENABLE=false
PAGES_ENABLE=false
REGISTRY_ENABLE=false

# Restart
docker-compose up -d
```

---

## 🔧 Maintenance

### Update GitLab

```bash
# Backup terlebih dahulu!
./scripts/backup-gitlab.sh

# Update version di .env
GITLAB_VERSION=18.7.0-ce.0

# Pull new image
docker-compose pull gitlab

# Stop and start
docker-compose up -d gitlab

# Check logs
docker logs -f gitlab
```

### Check GitLab Health

```bash
# GitLab health check
docker exec gitlab gitlab-rake gitlab:check SANITIZE=true

# Database check
docker exec gitlab gitlab-rake gitlab:doctor:secrets

# Check for updates
docker exec gitlab cat /opt/gitlab/version-manifest.txt
```

### Clean Up Old Data

```bash
# Clean old Docker images
docker image prune -a

# Clean old backups (older than 30 days)
find ./backups -name "*.tar" -mtime +30 -delete

# Clean GitLab artifacts (inside GitLab UI)
# Admin → Settings → Repository → Artifacts
```

### Monitor Disk Usage

```bash
# Check overall disk usage
df -h

# Check Docker volumes
docker system df

# Check GitLab data size
du -sh ./gitlab-data/
```

---

## 📊 Monitoring (Optional)

### Setup Prometheus + Grafana

Uncomment di `.env`:
```bash
PROMETHEUS_ENABLE=true
```

Restart GitLab:
```bash
docker-compose up -d gitlab
```

Access metrics:
```
http://gitlab.yourdomain.com/-/metrics
```

---

## 🔒 Security Best Practices

1. **Selalu gunakan password yang kuat**
2. **Enable 2FA untuk semua user**
3. **Regular backup (minimal daily)**
4. **Update GitLab secara berkala**
5. **Monitor logs untuk aktivitas mencurigakan**
6. **Batasi akses SSH hanya dari IP trusted**
7. **Setup firewall (UFW/iptables)**
8. **Disable root login via SSH**
9. **Regular security audit**
10. **Keep system updated**

---

## 📚 Useful Commands

```bash
# View all logs
docker-compose logs -f

# Restart specific service
docker-compose restart gitlab

# Stop all services
docker-compose down

# Start with specific profile
docker-compose --profile runner up -d

# Execute command in container
docker exec -it gitlab bash

# GitLab console
docker exec -it gitlab gitlab-rails console

# Check GitLab version
docker exec gitlab cat /opt/gitlab/version-manifest.txt

# Reconfigure GitLab
docker exec gitlab gitlab-ctl reconfigure
```

---

## 🆘 Support

Jika ada masalah:

1. Check logs: `docker-compose logs`
2. Check GitLab documentation: https://docs.gitlab.com
3. Check Traefik documentation: https://doc.traefik.io
4. GitLab Community Forum: https://forum.gitlab.com

---

## 📝 License

Free to use. Adjust sesuai kebutuhan Anda.

---

**Happy Coding! 🚀**

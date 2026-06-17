# Installation Guide

## Prerequisites

### System Requirements

- **OS:** Ubuntu 22.04 LTS, 24.04 LTS, Debian 12, or Rocky Linux 8/9
- **Disk Space:** 50GB minimum
- **RAM:** 12GB minimum (16GB recommended)
- **CPU:** 4 cores minimum (8 cores recommended)
- **GPU:** Optional (NVIDIA with 12GB+ VRAM for Phi-4 acceleration)

### Software Requirements

```bash
# Check Docker
docker --version
docker-compose --version

# Check Git
git --version
```

If missing, install:
```bash
# Ubuntu/Debian
sudo apt-get update
sudo apt-get install docker.io docker-compose git

# Start Docker
sudo systemctl enable --now docker
sudo usermod -aG docker $USER  # Add your user to docker group
```

---

## Quick Install (Automated)

### 1. Clone Repository

```bash
git clone https://github.com/yourusername/ai-siem-rag.git
cd ai-siem-rag
```

### 2. Run Setup

```bash
bash setup.sh
```

The script will:
1. Check Docker and requirements
2. Clone official Wazuh repo
3. Generate TLS certificates
4. Start Wazuh stack
5. Create RAG configuration
6. Pull Ollama model (~15 min first time)
7. Start RAG stack
8. Verify health

### 3. Wait for Completion

Total time: **30-45 minutes**
- First run adds ~15 minutes for Ollama model download
- Subsequent runs: ~10 minutes

### 4. Access Dashboards

After setup.sh completes:

```
Wazuh SIEM:  https://192.168.1.99:443
RAG Agent:   http://192.168.1.99:8080
```

Credentials:
```
Username: admin
Password: (auto-generated, see .env)
```

---

## Manual Install (Step-by-Step)

### Step 1: Deploy Official Wazuh

```bash
# Clone Wazuh repo
git clone https://github.com/wazuh/wazuh-docker.git
cd wazuh-docker/single-node

# Generate certificates
bash certs/certgen.sh

# Start Wazuh
docker-compose up -d

# Wait for services (2-3 min)
docker-compose ps

# Get Wazuh password
grep INDEXER_PASSWORD .env
```

### Step 2: Deploy RAG Stack

```bash
# Go back to repo root
cd ../..

# Copy example env
cp .env.example .env

# Edit configuration
nano .env
# Set WAZUH_PASS from step 1

# Pull Ollama model
docker run --rm -v ollama_data:/root/.ollama \
  ollama/ollama:latest \
  ollama pull phi4-reasoning:plus

# Start RAG stack
docker-compose -f docker-compose-rag.yml up -d
```

### Step 3: Verify Deployment

```bash
# Check containers
docker ps

# Test RAG Agent
curl http://localhost:8080/health

# View logs
docker logs -f rag-agent
```

---

## Verify Installation

### Health Check Script

```bash
bash scripts/health-check.sh
```

Should show:
- All containers running
- RAG agent: healthy
- Wazuh: accessible

### Manual Tests

```bash
# Test RAG Agent
curl http://localhost:8080/health
# Expected: {"status":"healthy","wazuh":"connected",...}

# Query RAG Agent
curl -X POST http://localhost:8080/query \
  -H "Content-Type: application/json" \
  -d '{"question":"test","model":"local"}'

# Test Wazuh
curl -k https://192.168.1.99:443/
# Expected: Wazuh login page (SSL warning OK)

# Test Ollama
curl http://localhost:11434/api/tags
# Expected: List of available models
```

---

## Troubleshooting Installation

### Docker Not Running

```bash
sudo systemctl start docker
sudo systemctl enable docker
```

### Port Already in Use

```bash
# Find what's using the port
lsof -i :8080  # RAG Agent
lsof -i :443   # Wazuh
lsof -i :11434 # Ollama

# Kill the process or edit docker-compose to use different port
```

### Ollama Model Download Timeout

Model is 9GB, first download can take 15+ minutes on slow connections.

```bash
# Manual pull in background
docker run --rm -v ollama_data:/root/.ollama \
  ollama/ollama:latest \
  ollama pull phi4-reasoning:plus

# Monitor with
docker logs -f <container-id>
```

### Postgres Won't Start

```bash
# Fix volume permissions
sudo chown 999:999 postgres_data/

# Restart
docker-compose -f docker-compose-rag.yml restart rag-postgres
```

### Wrong Wazuh Password

```bash
# Edit .env
nano .env

# Update WAZUH_PASS with correct value
# Restart agent
docker-compose -f docker-compose-rag.yml restart rag-agent
```

---

## Post-Installation

### 1. Login to Wazuh

```
https://192.168.1.99:443
Username: admin
Password: (from setup or .env)
```

### 2. Enroll Wazuh Agents (Optional)

To monitor endpoints:
1. Open Wazuh Dashboard
2. Go to "Deploy new agent"
3. Follow instructions for your OS
4. Returns to Dashboard after enrollment

### 3. Configure RAG (Optional)

Edit `agent_app.py` to add:
- Additional tools
- Custom Wazuh queries
- Integration with other services

### 4. Backup Configuration

```bash
# Backup important files
mkdir -p backup
cp .env backup/
cp wazuh-docker/single-node/.env backup/

# Backup data
bash scripts/backup.sh
```

---

## Next Steps

- [Configuration Guide](CONFIGURATION.md) — Customize settings
- [Architecture](ARCHITECTURE.md) — Understand the system
- [API Reference](API.md) — RAG Agent endpoints
- [Troubleshooting](TROUBLESHOOTING.md) — Common issues

---

## Support

- Check [TROUBLESHOOTING.md](TROUBLESHOOTING.md) for common issues
- Open an issue on GitHub
- Review logs: `docker logs <container>`


# Troubleshooting Guide

## Common Issues

### Issue: Docker Command Not Found

**Error:** `command not found: docker`

**Solutions:**
1. Install Docker: https://docs.docker.com/engine/install/
2. Add user to docker group: `sudo usermod -aG docker $USER`
3. Restart terminal or run: `newgrp docker`

---

### Issue: Docker Daemon Not Running

**Error:** `Cannot connect to Docker daemon`

**Solution:**
```bash
sudo systemctl start docker
sudo systemctl enable docker  # Auto-start on reboot
```

---

### Issue: Port Already in Use

**Error:** `bind: address already in use`

**Solution:**
```bash
# Find what's using the port
lsof -i :8080    # RAG Agent
lsof -i :443     # Wazuh
lsof -i :11434   # Ollama
lsof -i :5432    # Postgres

# Kill the process
kill -9 <PID>

# Or change port in docker-compose file
# Edit docker-compose-rag.yml:
#   ports:
#     - "8090:8080"  # Use 8090 instead
```

---

### Issue: Ollama Model Download Hangs

**Symptoms:** Stuck on "pulling phi4-reasoning:plus"

**Why:** Model is 9GB, network-dependent

**Solution:**
```bash
# Monitor download
docker logs -f rag-ollama

# If stuck >30 min, kill and retry
docker stop rag-ollama
docker rm rag-ollama
docker-compose restart rag-ollama

# Manual pull in background
docker run --rm -v ollama_data:/root/.ollama \
  ollama/ollama:latest \
  ollama pull phi4-reasoning:plus &
```

---

### Issue: Postgres Won't Start

**Error:** `permission denied` or immediate crash

**Solution:**
```bash
# Fix volume permissions
sudo chown 999:999 postgres_data/
sudo chmod 700 postgres_data/

# Restart container
docker-compose -f docker-compose-rag.yml restart rag-postgres

# Check logs
docker logs rag-postgres
```

---

### Issue: RAG Agent Can't Connect to Wazuh

**Error:** `[FAIL] Wazuh unavailable` in health check

**Cause:** Wrong password or Wazuh not running

**Solution:**
```bash
# Verify Wazuh is running
docker ps | grep wazuh

# Check Wazuh password in .env
grep WAZUH_PASS .env

# Get correct password
cd wazuh-docker/single-node
grep INDEXER_PASSWORD .env
cd -

# Update .env with correct password
nano .env

# Restart agent
docker-compose -f docker-compose-rag.yml restart rag-agent

# Verify
curl http://localhost:8080/health
```

---

### Issue: Containers Keep Restarting

**Symptoms:** `docker ps` shows containers in "Restarting" state

**Solution:**
```bash
# Check logs for error
docker logs <container-name>

# Common fixes:
# 1. Restart all services
docker-compose -f docker-compose-rag.yml restart

# 2. Increase memory limits (if OOM)
# Edit docker-compose-rag.yml, add under service:
#   mem_limit: 4g
#   memswap_limit: 4g

# 3. Check disk space
df -h
```

---

### Issue: High Memory Usage

**Symptom:** System becomes slow

**Cause:** Ollama model + Postgres consuming RAM

**Solution:**
```bash
# Check memory usage
docker stats

# If Ollama using too much:
# Disable GPU (use CPU instead)
# Edit docker-compose-rag.yml:
#   environment:
#     - CUDA_VISIBLE_DEVICES=-1

# Restart
docker-compose -f docker-compose-rag.yml up -d
```

---

### Issue: Wazuh Dashboard Not Loading

**Error:** HTTPS timeout or connection refused

**Solution:**
```bash
# Verify Wazuh is running
docker ps | grep wazuh.dashboard

# Check Wazuh logs
docker logs wazuh.dashboard

# Wait for full startup (2-3 min)
# Then try: https://192.168.1.99:443

# If still down, restart Wazuh
cd wazuh-docker/single-node
docker-compose restart
```

---

### Issue: RAG Agent API Not Responding

**Error:** `curl: (7) Failed to connect to localhost port 8080`

**Solution:**
```bash
# Check if container is running
docker ps | grep rag-agent

# If not, check why
docker logs rag-agent

# Restart
docker-compose -f docker-compose-rag.yml restart rag-agent

# Wait 30 seconds, then test
sleep 30
curl http://localhost:8080/health
```

---

## Debugging Commands

```bash
# View all containers
docker ps -a

# View logs (live)
docker logs -f <container>

# View logs (last 50 lines)
docker logs --tail 50 <container>

# Check container stats
docker stats <container>

# Inspect container config
docker inspect <container>

# Execute command in container
docker exec -it <container> bash

# Check network connectivity
docker exec <container> ping <other-container>

# View network
docker network ls
docker network inspect rag-net
```

---

## System Checks

```bash
# Disk space
df -h

# Memory
free -h

# Docker disk usage
docker system df

# Network
docker network inspect rag-net
docker network inspect wazuh-net
```

---

## Reset/Clean Up

```bash
# Stop all services
docker-compose -f docker-compose-rag.yml down
cd wazuh-docker/single-node && docker-compose down

# Remove data
rm -rf postgres_data/ ollama_data/

# Full cleanup (careful!)
bash scripts/cleanup.sh
```

---

## Still Having Issues?

1. Check logs: `docker logs <container>`
2. Verify requirements: `bash scripts/health-check.sh`
3. Check disk space: `df -h`
4. Review [INSTALL.md](INSTALL.md)
5. Open GitHub issue with logs


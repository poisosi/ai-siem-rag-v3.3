#!/bin/bash
# Must be run from repo root: bash scripts/cleanup.sh
echo "WARNING: This will remove all containers and data!"
read -p "Continue? (yes/no): " confirm
if [ "$confirm" != "yes" ]; then
  echo "Cancelled"
  exit 0
fi

# Detect compose command
if command -v docker-compose &>/dev/null; then DC="docker-compose"
elif docker compose version &>/dev/null 2>&1; then DC="docker compose"
else echo "Docker Compose not found"; exit 1; fi

echo "Stopping RAG stack..."
$DC -f docker-compose-rag.yml down -v 2>/dev/null || true

echo "Stopping Wazuh stack..."
cd wazuh-docker/single-node 2>/dev/null && $DC down -v 2>/dev/null || true
cd - >/dev/null 2>/dev/null

echo "Removing volumes..."
docker volume rm $(docker volume ls -q | grep -E "ollama|siem") 2>/dev/null || true

echo "✓ Cleanup complete"

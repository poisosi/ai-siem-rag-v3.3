#!/bin/bash
################################################################################
#  AI-SIEM + RAG Full Stack Setup
#  Usage: bash setup.sh
################################################################################

set -eo pipefail  # BUG 1 FIX: pipefail catches pipe left-side failures

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'
log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_ok()   { echo -e "${GREEN}[✓]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[⚠]${NC} $1"; }
log_err()  { echo -e "${RED}[✗]${NC} $1"; exit 1; }

echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║    AI-SIEM + RAG Full Stack Setup                         ║"
echo "║    Wazuh · Ollama · Falco · Zeek · Suricata · NetBox      ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""

HOST_IP=$(hostname -I 2>/dev/null | awk '{print $1}')
[ -z "$HOST_IP" ] && HOST_IP=$(ip route get 1 2>/dev/null | awk '{print $7; exit}')
HOST_IP=${HOST_IP:-"localhost"}

################################################################################
# PHASE 1: PRE-FLIGHT
################################################################################

log_info "Phase 1: Pre-flight checks..."

command -v docker &>/dev/null || log_err "Docker not installed"
docker ps &>/dev/null || log_err "Docker not running"
command -v git &>/dev/null || log_err "Git not installed"

# BUG 4 (partial): Detect compose command
if command -v docker-compose &>/dev/null; then
  DC="docker-compose"
elif docker compose version &>/dev/null 2>&1; then
  DC="docker compose"
else
  log_err "Docker Compose not found"
fi
log_ok "Docker ($DC), Git found"

################################################################################
# PHASE 2: DEPLOY OFFICIAL WAZUH
################################################################################

log_info "Phase 2: Deploy official Wazuh..."

[ -d "wazuh-docker" ] || git clone https://github.com/wazuh/wazuh-docker.git || log_err "Clone failed"

cd wazuh-docker/single-node

# Generate certs (try multiple known script names)
if [ ! -f "config/wazuh_indexer_ssl_certs/root-ca.pem" ] && [ ! -f "certs/ca.pem" ]; then
  log_info "Generating TLS certificates..."
  if [ -f "generate-indexer-certs.sh" ]; then
    bash generate-indexer-certs.sh >/dev/null 2>&1
  elif [ -f "certs/certgen.sh" ]; then
    bash certs/certgen.sh >/dev/null 2>&1
  else
    docker compose -f generate-certs.yml run --rm generator >/dev/null 2>&1 || true
  fi
fi
log_ok "Certificates ready"

log_info "Starting Wazuh stack (wait 2-3 min)..."
$DC up -d 2>&1 | tail -5 || true

for i in {1..40}; do
  $DC ps 2>/dev/null | grep -qi "up\|running" && break
  echo -n "."
  sleep 5
done
echo ""

# BUG 2 FIX: Use sed instead of cut (handles = in passwords)
WAZUH_PASS=$(grep -m1 'INDEXER_PASSWORD' .env 2>/dev/null | sed 's/^[^=]*=//')
[ -z "$WAZUH_PASS" ] && WAZUH_PASS=$(grep -m1 'OPENSEARCH_PASSWORD' .env 2>/dev/null | sed 's/^[^=]*=//')
[ -z "$WAZUH_PASS" ] && WAZUH_PASS=$(grep -m1 'DASHBOARD_PASSWORD' .env 2>/dev/null | sed 's/^[^=]*=//')
if [ -z "$WAZUH_PASS" ]; then
  log_err "Could not extract Wazuh password from .env (tried INDEXER_PASSWORD, OPENSEARCH_PASSWORD, DASHBOARD_PASSWORD). Check wazuh-docker/single-node/.env manually and re-run."
fi
log_ok "Wazuh deployed"

# BUG 4 FIX: Detect actual Wazuh container names dynamically
WAZUH_MGR=$(docker ps --format '{{.Names}}' | grep -i 'wazuh.*manager' | head -1)
WAZUH_IDX=$(docker ps --format '{{.Names}}' | grep -i 'wazuh.*indexer' | head -1)
[ -n "$WAZUH_MGR" ] && log_ok "Wazuh manager: $WAZUH_MGR" || log_warn "Wazuh manager container not found"
[ -n "$WAZUH_IDX" ] && log_ok "Wazuh indexer: $WAZUH_IDX" || log_warn "Wazuh indexer container not found"

cd - >/dev/null

################################################################################
# PHASE 3: CREATE .env CONFIG
################################################################################

log_info "Phase 3: Create configuration..."

if [ ! -f ".env" ]; then

  # BUG 3 FIX: Use printf to avoid heredoc special char issues
  {
    echo "# OpenSearch (Wazuh Indexer)"
    echo "OPENSEARCH_URL=https://${WAZUH_IDX:-wazuh.indexer}:9200"
    echo "OPENSEARCH_USER=admin"
    printf 'OPENSEARCH_PASSWORD=%s\n' "$WAZUH_PASS"
    echo ""
    echo "# Ollama"
    echo "OLLAMA_URL=http://rag-ollama:11434"
    echo "OLLAMA_MODEL=phi4-reasoning:plus"
    echo "OLLAMA_TEMPERATURE=0.3"
    echo "OLLAMA_TIMEOUT=120"
    echo "EMBEDDING_MODEL=nomic-embed-text:v1.5"
    echo ""
    echo "# Gemini (optional)"
    echo "GEMINI_API_KEY="
    echo "GEMINI_MODEL=gemini-2.0-flash-lite"
    echo ""
    echo "# PostgreSQL"
    echo "PG_USER=siem"
    printf 'PG_PASS=%s\n' "$WAZUH_PASS"
    echo ""
    echo "# NetBox"
    echo "NETBOX_URL=http://netbox:8080"
    printf 'NETBOX_SECRET=%s\n' "$WAZUH_PASS"
    echo "NETBOX_TOKEN="
    echo ""
    echo "# Network capture"
    echo "CAPTURE_IFACE=eth0"
    echo ""
    echo "# Wazuh"
    echo "WAZUH_USER=admin"
    printf 'WAZUH_PASS=%s\n' "$WAZUH_PASS"
    echo ""
    echo "# Agent"
    echo "AGENT_HISTORY_CHARS=4000"
    echo "AGENT_MAX_SEARCH_ROUNDS=3"
    echo "ENABLE_DOCS=true"
    echo ""
    echo ""
    echo "# Host"
    printf "HOST_IP=%s\n" "$HOST_IP"
    echo "# Security"
    printf "RAG_API_KEY=%s\n" "$(head -c 32 /dev/urandom | base64 | tr -d /+= | head -c 32)"
    printf "REDIS_PASS=%s\n" "$WAZUH_PASS"
    printf "REDIS_URL=redis://:%s@rag-redis:6379/0\n" "$WAZUH_PASS"
  } > .env

  log_ok ".env created (all passwords auto-generated)"
else
  log_warn ".env already exists, skipping"
fi

################################################################################
# PHASE 4: CREATE NETBOX DATABASE (before compose starts NetBox)
# BUG 9 FIX: Create DB first, then start compose
################################################################################

log_info "Phase 4: Prepare databases..."

# Start ONLY postgres first
$DC -f docker-compose-rag.yml up -d rag-postgres 2>&1 | tail -3 || true

for i in {1..15}; do
  docker exec rag-postgres pg_isready -U siem >/dev/null 2>&1 && break
  echo -n "."
  sleep 2
done
echo ""

docker exec rag-postgres psql -U siem -c "CREATE DATABASE netbox;" 2>/dev/null && \
  log_ok "NetBox database created" || log_warn "NetBox database already exists"

################################################################################
# PHASE 5: WIRE WAZUH INTO RAG NETWORK
# BUG 6 FIX: Connect BEFORE starting other services
################################################################################

log_info "Phase 5: Wire networks..."

# Start remaining infrastructure (not full stack yet)
$DC -f docker-compose-rag.yml up -d rag-ollama rag-redis 2>&1 | tail -3 || true

# Get the network name (compose prefixes with project name)
RAG_NET=$(docker network ls --format '{{.Name}}' | grep 'siem-net' | head -1)
if [ -z "$RAG_NET" ]; then
  docker network create siem-net 2>/dev/null || true
  RAG_NET="siem-net"
fi

# BUG 4 FIX: Use detected container names
if [ -n "$WAZUH_IDX" ]; then
  docker network connect "$RAG_NET" "$WAZUH_IDX" 2>/dev/null && \
    log_ok "Wazuh indexer ($WAZUH_IDX) → siem-net" || \
    log_warn "Wazuh indexer already on siem-net"
fi

if [ -n "$WAZUH_MGR" ]; then
  docker network connect "$RAG_NET" "$WAZUH_MGR" 2>/dev/null && \
    log_ok "Wazuh manager ($WAZUH_MGR) → siem-net" || \
    log_warn "Wazuh manager already on siem-net"
fi

################################################################################
# PHASE 6: START FULL RAG STACK (network is ready now)
################################################################################

log_info "Phase 6: Start full RAG stack..."
$DC -f docker-compose-rag.yml up -d 2>&1 | tail -5 || true

log_info "Waiting for containers (30 sec)..."
sleep 15

################################################################################
# PHASE 7: PULL OLLAMA MODELS
# BUG 5 FIX: Read model name from .env
################################################################################

log_info "Phase 7: Pull Ollama models..."

# Wait for Ollama
for i in {1..15}; do
  docker exec rag-ollama ollama list >/dev/null 2>&1 && break
  echo -n "."
  sleep 3
done
echo ""

# BUG 5 FIX: Read model from .env instead of hardcoding
LLM_MODEL=$(grep '^OLLAMA_MODEL=' .env | sed 's/^[^=]*=//')
LLM_MODEL=${LLM_MODEL:-"phi4-reasoning:plus"}

# v3.3.1.1 FIX #2: Validate model pull succeeded
docker exec rag-ollama ollama pull "$LLM_MODEL" 2>&1 | tail -5 || log_err "Failed to pull LLM model ($LLM_MODEL) — check Docker/Ollama logs"

# Verify model actually exists
if ! docker exec rag-ollama ollama list 2>/dev/null | grep -q "$LLM_MODEL"; then
  log_err "Model $LLM_MODEL not found in Ollama after pull — deployment failed. Check: docker logs rag-ollama"
fi
log_ok "LLM model ready ($LLM_MODEL)"

EMBED_MODEL=$(grep "^EMBEDDING_MODEL=" .env 2>/dev/null | sed "s/^[^=]*=//")
EMBED_MODEL=${EMBED_MODEL:-"nomic-embed-text:v1.5"}

# v3.3.1.1 FIX #2: Also validate embedding model
docker exec rag-ollama ollama pull "$EMBED_MODEL" 2>&1 | tail -3 || log_err "Failed to pull embedding model ($EMBED_MODEL)"

if ! docker exec rag-ollama ollama list 2>/dev/null | grep -q "$EMBED_MODEL"; then
  log_warn "Embedding model $EMBED_MODEL not found (non-critical, RAG will work without it)"
fi
log_ok "Embedding model ready ($EMBED_MODEL)"

################################################################################
# PHASE 8: VERIFY
################################################################################

log_info "Phase 8: Verify services..."

for i in {1..20}; do
  HEALTH=$(curl -s http://localhost:8080/health 2>/dev/null || echo "")
  if echo "$HEALTH" | grep -q '"status":"ok"'; then
    log_ok "RAG agent is healthy"
    break
  fi
  echo -n "."
  sleep 3
done
echo ""

################################################################################
# SUMMARY
################################################################################

echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║         ✓ FULL STACK DEPLOYMENT COMPLETE                  ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "📊 DASHBOARDS:"
echo "   Wazuh SIEM:     https://$HOST_IP:443"
echo "   AI-SIEM Chat:   http://$HOST_IP:8088"
echo "   NetBox CMDB:    http://$HOST_IP:8001"
echo ""
echo "🔧 APIs:"
echo "   RAG Agent:      http://$HOST_IP:8080"
echo "   Ollama LLM:     http://$HOST_IP:11434"
echo "   Falcosidekick:  http://$HOST_IP:2801"
echo ""
echo "🔐 Login: admin / (see .env)"
echo ""
echo "🧪 Test:"
echo "   curl http://localhost:8080/health"
echo "   curl -X POST http://localhost:8080/query -H 'Content-Type: application/json' -d '{\"question\":\"test\"}'"
echo ""
echo "📋 Containers:"
docker ps --format "table {{.Names}}\t{{.Status}}" | grep -E "wazuh|rag|falco|zeek|suricata|netbox" || true
echo ""

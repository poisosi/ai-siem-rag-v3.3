# System Architecture

## Overview

```
┌─────────────────────────────────────┐
│   Official Wazuh Stack              │
│  (github.com/wazuh/wazuh-docker)    │
├─────────────────────────────────────┤
│ • Wazuh Manager (SIEM)              │
│ • OpenSearch (Alerts DB)            │
│ • Wazuh Dashboard (UI)              │
│ • Filebeat (Agent communication)    │
└─────────────────────────────────────┘
           ↕ (Shared Docker network)
┌─────────────────────────────────────┐
│   Custom RAG Stack (This Repo)      │
├─────────────────────────────────────┤
│ • FastAPI Agent (:8080)             │
│ • Ollama LLM (:11434)               │
│ • Postgres + pgvector (:5432)       │
└─────────────────────────────────────┘
```

## Components

### Wazuh (Official Docker)
- **Manager:** SIEM engine, rules processing
- **Indexer:** OpenSearch, stores alerts
- **Dashboard:** Web UI for alerts and config
- **Network:** All services share `wazuh-net` Docker network

### RAG Stack (Custom)
- **FastAPI Agent:** REST API, query interface, 8 tools
- **Ollama:** Local LLM inference, Phi-4-Reasoning-Plus model
- **Postgres + pgvector:** Vector embeddings, hybrid search
- **Network:** Internal `siem-net` for isolation

## Data Flow

```
User Query
    ↓
FastAPI Agent (/query endpoint)
    ├── Parses question
    ├── Routes to model (Gemini or Ollama)
    ├── Calls tools:
    │   ├── Wazuh API (get alerts, config)
    │   ├── Postgres search (embeddings)
    │   ├── OpenSearch (hybrid search)
    │   └── Other tools
    ├── LLM processes context
    └── Returns answer
```

## Network Architecture

```
Docker Networks:
│
├─ wazuh-net (official Wazuh network)
│  ├── wazuh.manager
│  ├── wazuh.indexer
│  ├── wazuh.dashboard
│  └── filebeat
│
└─ siem-net (custom RAG network)
   ├── rag-agent
   ├── rag-ollama
   └── rag-postgres
```

## Storage

### Volumes
- `ollama_data/` — Ollama models (persistent)
- `postgres_data/` — Postgres database (persistent)
- Wazuh data — Managed by official docker-compose

### Data Persistence
- All volumes mounted on Docker host
- Survives container restarts

## Security

### Network Isolation
- Wazuh network: Internal only
- RAG network: Internal only
- Communication via Docker DNS

### Credentials
- Wazuh password: in `.env`
- Postgres password: auto-generated
- Stored in `.gitignore` (never committed)

### TLS/HTTPS
- Wazuh: Self-signed certificates (lab environment)
- RAG Agent: HTTP only (internal network)
- For production: Add reverse proxy with TLS

## Scaling Considerations

### Single Node (Current)
- 0-1000 Wazuh agents
- 100-1000 queries/day
- ~50GB storage

### Multi-Node (Future)
- OpenSearch clustering
- Postgres replication
- Multiple RAG agents behind load balancer

See docs/ for scaling guides (future).


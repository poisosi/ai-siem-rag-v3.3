# RAG Agent API Reference

Base URL: `http://<host>:8080`

When `RAG_API_KEY` is set in `.env`, all requests require header:
```
X-API-Key: <your-key>
```

---

## Endpoints

### GET /health

```json
{
  "status": "ok",
  "model": "local",
  "available": {
    "local": {"name": "phi4-reasoning:plus", "type": "ollama", "status": "ready"},
    "gemini": {"name": "gemini-2.0-flash-lite", "type": "google", "status": "no_api_key"}
  },
  "history_msgs": 4,
  "history_chars": 1280,
  "history_char_cap": 12000
}
```

`available.local.status` is cached for 30 seconds (checked against Ollama's `/api/tags`) so this endpoint stays fast even if Ollama is slow. Possible values: `ready`, `not_pulled`, `unknown`, `unreachable`.

`history_chars` / `history_char_cap` report character usage against the conversation memory limit (`AGENT_HISTORY_CHARS` env var) — `history_msgs` is the message count, a separate metric.

### GET /models

```json
{
  "active": "local",
  "available": {
    "local": {"name": "phi4-reasoning:plus", "type": "ollama", "status": "ready"},
    "gemini": {"name": "gemini-2.0-flash-lite", "type": "google", "status": "ready"}
  }
}
```

### POST /model

Switch active LLM.

**Request:**
```json
{"model": "gemini"}
```

**Response:**
```json
{
  "active": "gemini",
  "switched_to": {"name": "gemini-2.0-flash-lite", "type": "google", "status": "ready"}
}
```

### POST /query

Ask the RAG agent a question. Uses whichever model is currently active.

**Request:**
```json
{"question": "How many critical alerts today?"}
```

**Response:**
```json
{
  "answer": "There are 3 critical alerts...",
  "tools_used": ["alerts"],
  "model": "local"
}
```

The agent automatically decides whether to search data sources or answer directly.

### GET /data/summary

```json
{
  "critical": 3,
  "high": 12,
  "medium": 45,
  "low": 120,
  "cve": 8,
  "falco": 15,
  "compliance": 0
}
```

### GET /data/alerts

```json
{
  "rows": [
    {"time": "2026-06-16T10:30:00", "level": 12, "desc": "SSH brute force", "agent": "web-01"}
  ]
}
```

### GET /data/cve

```json
{
  "rows": [
    {"id": "CVE-2026-1234", "severity": "HIGH", "desc": "Remote code execution in..."}
  ]
}
```

### GET /data/runtime

Falco events.

```json
{
  "rows": [
    {"time": "2026-06-16T10:30:00", "priority": "Warning", "rule": "Terminal shell in container", "output": "..."}
  ]
}
```

### GET /data/network

Suricata + Zeek combined.

```json
{
  "rows": [
    {"src": "suricata", "sig": "ET MALWARE", "srcip": "10.0.0.5", "destip": "1.2.3.4"},
    {"src": "zeek", "sig": "dns", "srcip": "10.0.0.2", "destip": "8.8.8.8"}
  ]
}
```

### GET /data/compliance

```json
{
  "rows": [
    {"host": "web-01", "rule": "Ensure SSH root login disabled", "result": "fail"}
  ]
}
```

### GET /data/assets

NetBox devices. Requires `NETBOX_TOKEN` in `.env`.

```json
{
  "rows": [
    {"name": "fw-01", "role": "Firewall", "ip": "10.0.0.1/24", "site": "DC-1"}
  ]
}
```

---

## Error Responses

**401** — Missing or invalid API key (when RAG_API_KEY is set):
```json
{"detail": "Invalid or missing API key"}
```

**422** — Invalid request body:
```json
{"detail": [{"msg": "field required", "type": "value_error.missing"}]}
```

---

## Data Sources

The `/query` endpoint can search these sources automatically:

| Source | OpenSearch Index | Description |
|--------|-----------------|-------------|
| alerts | wazuh-alerts-* | SIEM alerts |
| cve | wazuh-cve-* | CVE records |
| compliance | wazuh-compliance-* | OpenSCAP results |
| falco | falco-* | Runtime events |
| suricata | suricata-* | Network IDS |
| zeek | zeek-* | Network logs |
| runbooks | runbooks-knn,attack-knn | Playbooks + MITRE |
| netbox | NetBox API | Device inventory |

---

## Quick Test

```bash
# Health
curl http://localhost:8080/health

# Query
curl -X POST http://localhost:8080/query \
  -H "Content-Type: application/json" \
  -d '{"question":"Show me high severity alerts"}'

# Switch model
curl -X POST http://localhost:8080/model \
  -H "Content-Type: application/json" \
  -d '{"model":"gemini"}'

# Data
curl http://localhost:8080/data/summary
curl http://localhost:8080/data/alerts
```

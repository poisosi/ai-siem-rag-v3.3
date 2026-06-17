# AI-SIEM + RAG Stack

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Docker](https://img.shields.io/badge/Docker-Supported-blue.svg)](https://www.docker.com/)
[![Python 3.12+](https://img.shields.io/badge/Python-3.12%2B-green.svg)](https://www.python.org/)

**Wazuh SIEM + FastAPI RAG Agent with Ollama + Postgres Vector Store**

Enterprise-grade Security Information and Event Management (SIEM) with AI-powered Retrieval-Augmented Generation (RAG) for intelligent threat analysis and response.

---

## 🎯 What This Is

Complete, production-ready SIEM stack combining:

- **Wazuh 4.14.5** — SIEM engine (alerts, rules, agent management)
- **OpenSearch** — Vector database for alerts and security events
- **FastAPI RAG Agent** — AI-powered query interface with 8 tools
- **Ollama + Phi-4-Reasoning-Plus** — Local LLM (GPU-accelerated)
- **PostgreSQL + pgvector** — Vector embeddings for intelligent search
- **Redis** — Session cache and rate limiting
- **Gemini API** — Cloud LLM fallback (optional)

Deploy in **30 minutes**. No custom Wazuh builds. No state machines. Just works.

---

## 🚀 Quick Start

```bash
# Clone repo
git clone https://github.com/yourusername/ai-siem-rag.git
cd ai-siem-rag

# Deploy (one command)
bash setup.sh

# Wait 30-40 minutes (first time: +15 min for Ollama model)
# Access:
#   Wazuh:     https://192.168.1.99:443
#   RAG Agent: http://192.168.1.99:8080
```

---

## 📋 Requirements

- **Docker** + Docker Compose
- **50GB** free disk space
- **12GB RAM** (16GB recommended)
- **Optional:** NVIDIA GPU (10GB+ VRAM for Phi-4)

### Supported Platforms

- Ubuntu 22.04 LTS ✅
- Ubuntu 24.04 LTS ✅
- Debian 12 ✅
- Rocky Linux 8/9 ✅
- macOS with Docker Desktop ✅ (slower)

---

## 📁 Repository Structure

```
ai-siem-rag/
├── README.md                      ← You are here
├── LICENSE                        ← MIT License
├── .gitignore                     ← Git ignore rules
├── setup.sh                       ← Main deployment script
├── docker-compose-wazuh.yml       ← Wazuh stack (official)
├── docker-compose-rag.yml         ← RAG stack (custom)
├── agent_app.py                   ← FastAPI RAG agent
├── .env.example                   ← Config template
│
├── scripts/
│   ├── deploy.sh                  ← Deployment helper
│   ├── cleanup.sh                 ← Remove everything
│   ├── logs.sh                    ← View container logs
│   ├── health-check.sh            ← Verify deployment
│   └── backup.sh                  ← Backup data
│
├── docs/
│   ├── INSTALL.md                 ← Installation guide
│   ├── ARCHITECTURE.md            ← System design
│   ├── CONFIGURATION.md           ← Config options
│   ├── TROUBLESHOOTING.md         ← Common issues
│   ├── API.md                     ← RAG agent API
│   └── CONTRIBUTING.md            ← How to contribute
│
├── examples/
│   ├── .env.production            ← Production config
│   ├── .env.development           ← Dev config
│   ├── queries.sh                 ← Example API calls
│   └── wazuh-rules.yml            ← Custom Wazuh rules
│
└── .github/
    └── workflows/
        └── test.yml               ← CI/CD pipeline
```

---

## 🏗️ Architecture

```
┌─────────────────────────────────────┐
│   Official Wazuh Stack              │
│  (github.com/wazuh/wazuh-docker)    │
├─────────────────────────────────────┤
│ • Wazuh Manager (SIEM)              │
│ • OpenSearch (Alerts DB)            │
│ • Wazuh Dashboard (UI)              │
└─────────────────────────────────────┘
           ↕ (Docker network)
┌─────────────────────────────────────┐
│   Custom RAG Stack (This Repo)      │
├─────────────────────────────────────┤
│ • FastAPI Agent (:8080)             │
│   - 8 Tools (Wazuh, search, etc)    │
│   - Dual-model router               │
│   - REST API                        │
│                                     │
│ • Ollama LLM (:11434)               │
│   - Phi-4-Reasoning-Plus (local)    │
│   - GPU accelerated                 │
│                                     │
│ • Postgres + pgvector (:5432)       │
│   - Vector embeddings               │
│   - Hybrid search                   │
│                                     │
│ • Redis (:6379)                     │
│   - Session cache                   │
│   - Rate limiting                   │
└─────────────────────────────────────┘
```

---

## 🔧 Installation

### Option 1: Automated (Recommended)

```bash
bash setup.sh
# Walks through everything automatically
```

### Option 2: Manual Steps

See [INSTALL.md](docs/INSTALL.md) for step-by-step guide.

---

## 📊 What You Get After Deployment

### Dashboards

| Dashboard | URL | Purpose |
|-----------|-----|---------|
| Wazuh SIEM | `https://192.168.1.99:443` | Alerts, rules, agents |
| RAG Agent | `http://192.168.1.99:8080` | Query interface (API) |
| Ollama | `http://192.168.1.99:11434` | LLM management |

### Access

```
Username: admin
Password: (auto-generated, saved in .env)
```

### Test

```bash
# Health check
curl http://localhost:8080/health

# Query agent
curl -X POST http://localhost:8080/query \
  -H "Content-Type: application/json" \
  -d '{"question":"How many alerts?","model":"local"}'
```

---

## 🛠️ Usage

### View Logs

```bash
bash scripts/logs.sh rag-agent
bash scripts/logs.sh rag-ollama
bash scripts/logs.sh rag-postgres
```

### Health Check

```bash
bash scripts/health-check.sh
```

### Backup Data

```bash
bash scripts/backup.sh
# Creates backup/ directory with all data
```

### Cleanup

```bash
bash scripts/cleanup.sh
# Removes all containers and data (careful!)
```

---

## 🔐 Security

### Production Checklist

- [ ] Change default Wazuh password
- [ ] Enable TLS for agent connections
- [ ] Set strong Postgres password (.env)
- [ ] Configure firewall (restrict ports)
- [ ] Enable Gemini API key (optional)
- [ ] Set up log rotation
- [ ] Regular backups

See [CONFIGURATION.md](docs/CONFIGURATION.md) for details.

---

## 📈 Performance

### Tested On

| Hardware | Result |
|----------|--------|
| 4-core CPU, 16GB RAM | ✅ Works, CPU inference ~5 sec/query |
| 8-core CPU, 32GB RAM | ✅ Recommended baseline |
| GPU (RTX 3080, 12GB VRAM) | ✅ Optimal, ~1 sec/query |

### Scaling

- Single node: 0-1000 agents
- Multi-node: See [ARCHITECTURE.md](docs/ARCHITECTURE.md)

---

## 🐛 Troubleshooting

Common issues and solutions in [TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md).

Quick fixes:

```bash
# Docker not running
sudo systemctl start docker

# Containers won't start
docker-compose logs rag-agent

# Reset everything
bash scripts/cleanup.sh
bash setup.sh
```

---

## 📚 Documentation

- [Installation Guide](docs/INSTALL.md) — Step-by-step setup
- [Architecture](docs/ARCHITECTURE.md) — System design
- [Configuration](docs/CONFIGURATION.md) — All options
- [API Reference](docs/API.md) — RAG agent endpoints
- [Troubleshooting](docs/TROUBLESHOOTING.md) — Common issues
- [Contributing](docs/CONTRIBUTING.md) — How to help

---

## 🤝 Contributing

Contributions welcome! See [CONTRIBUTING.md](docs/CONTRIBUTING.md).

Areas we need help:
- [ ] Additional tools (new data sources)
- [ ] UI dashboard (web interface)
- [ ] Performance optimization
- [ ] Documentation improvements
- [ ] Multi-node scaling

---

## 📜 License

MIT License. See [LICENSE](LICENSE) file.

---

## 🙋 Support

- **Issues:** GitHub Issues (check existing first)
- **Discussions:** GitHub Discussions
- **Email:** support@example.com

---

## 🎯 Roadmap

### v1.0 (Current)
- ✅ Wazuh SIEM integration
- ✅ RAG agent with 8 tools
- ✅ Ollama + Phi-4 support
- ✅ Postgres + pgvector
- ✅ Basic UI

### v1.1 (Next)
- [ ] Web dashboard (React)
- [ ] Multi-model selector UI
- [ ] NetBox CMDB integration
- [ ] Falco runtime security
- [ ] Zeek network logs

### v2.0 (Future)
- [ ] Multi-node clustering
- [ ] Kubernetes support
- [ ] Advanced RAG (multi-step reasoning)
- [ ] Custom model fine-tuning
- [ ] Commercial support option

---

## 📊 Stats

- **Setup Time:** 30-40 min (first: +15 min model)
- **Disk Space:** 50GB
- **Memory:** 12GB minimum
- **Docker Images:** 8
- **Containers:** 7 (4 Wazuh + 3 RAG)
- **Languages:** Bash, Python, YAML
- **License:** MIT (open source)

---

## 🙌 Acknowledgments

Built on:
- [Wazuh](https://wazuh.com/) — SIEM
- [OpenSearch](https://opensearch.org/) — Search engine
- [Ollama](https://ollama.ai/) — Local LLM
- [FastAPI](https://fastapi.tiangolo.com/) — Web framework
- [pgvector](https://github.com/pgvector/pgvector) — Vector search

---

## ⭐ If You Use This

Give us a star! ⭐

Helps others discover the project.

---

**Last Updated:** June 2026  
**Status:** Stable, Production Ready


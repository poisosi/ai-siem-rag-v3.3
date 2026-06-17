#!/bin/bash
SERVICE=${1:-rag-agent}
echo "=== Logs for: $SERVICE ==="
docker logs -f "$SERVICE" 2>/dev/null || echo "Container not found: $SERVICE"

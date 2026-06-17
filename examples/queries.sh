#!/bin/bash
# Example API Queries — match actual agent endpoints
BASE="http://localhost:8080"
KEY="${RAG_API_KEY:-change-me}"

echo "=== 1. Health Check ==="
curl -s -H "X-API-Key: $KEY" "$BASE/health" | python3 -m json.tool
echo ""

echo "=== 2. List Models ==="
curl -s -H "X-API-Key: $KEY" "$BASE/models" | python3 -m json.tool
echo ""

echo "=== 3. Query (Local LLM) ==="
curl -s -X POST -H "X-API-Key: $KEY" -H "Content-Type: application/json" \
  "$BASE/query" -d '{"question":"How many alerts today?"}' | python3 -m json.tool
echo ""

echo "=== 4. Data Summary ==="
curl -s -H "X-API-Key: $KEY" "$BASE/data/summary" | python3 -m json.tool
echo ""

echo "=== 5. Switch to Gemini ==="
curl -s -X POST -H "X-API-Key: $KEY" -H "Content-Type: application/json" \
  "$BASE/model" -d '{"model":"gemini"}' | python3 -m json.tool
echo ""

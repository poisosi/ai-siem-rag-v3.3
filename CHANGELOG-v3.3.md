# v3.2 → v3.3 Changes

Patched 2 issues found during final pre-upload review of the v3.2 "FIXED" release.

## Fixed

1. **`_OLLAMA_CACHE` dict mutated without a lock** (agent_app.py)
   Two concurrent requests could race on the cache dict (read-check-write,
   non-atomic). Added a dedicated `_OLLAMA_CACHE_LOCK`, scoped to dict
   reads/writes only — the network call to Ollama happens *outside* the
   lock so a slow Ollama still can't block other requests.
   Worst-case before this fix was a harmless duplicate HTTP call, never
   data corruption — but it was the same class of bug already fixed
   everywhere else, so it's now fixed here too for consistency.

2. **`docs/API.md` didn't document `history_chars` / `history_char_cap`**
   The `/health` endpoint started returning these fields in v3.1 but the
   docs were never updated. Added documentation + explanation of how
   they differ from `history_msgs`.

## Cleaned up (cosmetic, no functional change)

- All docs referenced a file named `agent_app_FIXED.py` that doesn't
  exist in the repo — the actual file is `agent_app.py`. Fixed all
  references in `docs-FIXES/*.md` and `RELEASE_NOTES.md`.
- `EXECUTIVE-SUMMARY.md` claimed a fabricated "5000ms → 1ms / 5000x"
  performance number for `/health`. Replaced with an accurate
  description: `/health` no longer blocks on a slow/down Ollama
  (previously up to 5s timeout, now <5ms via 30s TTL cache).

## Verified unchanged (no regressions)

`docker-compose-rag.yml`, `.env.example`, `requirements.txt`,
`filebeat.yml`, `nginx.conf`, all of `scripts/`, `examples/queries.sh`
are byte-identical to the verified v3.1 baseline. Only `agent_app.py`
and documentation were touched.

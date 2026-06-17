# AI-SIEM RAG v3.2 (Final) — NEW BUGS Introduced While Fixing Old Ones

**Pattern Observed:** Fixing one bug while introducing 2-3 new ones.

---

## Critical NEW Bugs (Will Break)

### NEW-C1: ACTIVE_MODEL Still Has Race Conditions (Introduced While Fixing H2)
**File:** `agent_app.py:285, 291, 302`
**Severity:** CRITICAL
**Impact:** Multi-threaded requests can see inconsistent model states

The fix added `_LOCK` for `ACTIVE_MODEL` assignment (line 300-301), BUT the reads are still **outside** the lock:

```python
# Line 285 - /health endpoint
def health():
    with _LOCK:
        msg_count = len(HISTORY)
        char_count = sum(len(m['content']) for m in HISTORY)
    local_status = check_ollama_model()
    return {"status":"ok","model":ACTIVE_MODEL,  # ← READ OUTSIDE LOCK
            "available":{...,"local": {..., "status": local_status}},
            ...}

# Line 291 - /models endpoint
def list_models():
    return {"active":ACTIVE_MODEL,"available":AVAILABLE_MODELS}  # ← READ OUTSIDE LOCK

# Line 302 - /model endpoint
def switch_model(m):
    with _LOCK:
        ACTIVE_MODEL = m.model  # ← WRITE inside lock
    return {"active":ACTIVE_MODEL,  # ← READ OUTSIDE LOCK
            "switched_to":AVAILABLE_MODELS[ACTIVE_MODEL]}  # ← ANOTHER READ OUTSIDE LOCK
```

**The Problem:**
Thread 1 reads `ACTIVE_MODEL="local"` at line 285
Thread 2 changes `ACTIVE_MODEL="gemini"` at line 300-301
Thread 1 reads again at line 286 expecting "local", but got "gemini"

**Fix:** Wrap ALL reads in lock:
```python
def health():
    with _LOCK:
        msg_count = len(HISTORY)
        char_count = sum(len(m['content']) for m in HISTORY)
        current_model = ACTIVE_MODEL  # ← Read inside lock
    local_status = check_ollama_model()
    return {"status":"ok","model":current_model,  # ← Use snapshot
            ...}
```

---

### NEW-C2: llm() Function Parameter Not Used Everywhere
**File:** `agent_app.py:157-159`
**Severity:** HIGH
**Impact:** Model parameter passed but may not be used correctly

```python
def llm(prompt, model=None):
    use_model = model if model else ACTIVE_MODEL  # ← If model=None, reads ACTIVE_MODEL OUTSIDE lock
    return llm_local(prompt) if use_model=="local" else llm_gemini(prompt)
```

If `model` is None (not passed), it reads `ACTIVE_MODEL` **without holding the lock**.

**However:** In practice, code always passes `model_snapshot` (line 313, 344), so this works. But it's fragile - if someone calls `llm(prompt)` without the snapshot, boom.

**Fix:** Always require model parameter or document that ACTIVE_MODEL must be snapshotted before calling llm().

---

### NEW-C3: Redis Persistence Holds Lock During Network I/O
**File:** `agent_app.py:79-87`
**Severity:** MEDIUM
**Impact:** Lock held while making network call to Redis = deadlock/slowness risk

```python
def _save_history_to_redis():
    r = get_redis()
    if not r: return
    try:
        with _LOCK:
            snapshot = list(HISTORY)  # Takes snapshot inside lock
        r.set(_REDIS_KEY, json.dumps(snapshot), ex=60*60*24*7)  # Then Redis call
    except Exception as e:
        logger.warning(...)
```

Wait, looking again - the `r.set()` is **inside** the lock actually (lines 83-87 are all indented). So the lock is held during the Redis network call, which is bad:

- Network timeout? Lock held for entire timeout duration.
- Redis slow? Everyone else blocked.
- Redis down? Lock held, request times out.

**Fix:** Move Redis call outside lock:
```python
def _save_history_to_redis():
    r = get_redis()
    if not r: return
    try:
        with _LOCK:
            snapshot = list(HISTORY)  # Get snapshot inside lock
        # Network call OUTSIDE lock
        r.set(_REDIS_KEY, json.dumps(snapshot), ex=60*60*24*7)
    except Exception as e:
        logger.warning(...)
```

---

### NEW-C4: Redis Load at Startup May Fail Silently
**File:** `agent_app.py:67-89`
**Severity:** MEDIUM
**Impact:** If Redis fails to load history, users don't know

```python
def _load_history_from_redis():
    r = get_redis()
    if not r: return  # ← If Redis down, silent return. HISTORY stays []
    try:
        raw = r.get(_REDIS_KEY)
        if raw:
            with _LOCK:
                HISTORY.clear()
                HISTORY.extend(json.loads(raw))  # ← If JSON corrupted, silently ignored
    except Exception as e:
        logger.warning(...)  # Only logs at WARNING level

_load_history_from_redis()  # Called at module load (line 89)
```

If Redis has corrupted history, it logs a warning that goes to logs nobody reads. Users start with empty history, confused.

**Fix:** Either fail loudly or explicitly clear old history on corruption:
```python
logger.error(f"Failed to load history from Redis: {e} — starting fresh")
# Or: explicitly document this behavior
```

---

## High-Impact NEW Bugs

### NEW-H1: check_ollama_model() Called Every /health Request
**File:** `agent_app.py:284, 267-277`
**Severity:** HIGH
**Impact:** Synchronous HTTP call to Ollama every time /health is called

```python
def health():
    with _LOCK:
        msg_count = len(HISTORY)
        char_count = sum(len(m['content']) for m in HISTORY)
    local_status = check_ollama_model()  # ← Network call to Ollama, blocks endpoint
    return {...}
```

This function:
1. Makes a GET request to Ollama (line 270)
2. Waits up to 5 seconds (line 270)
3. Blocks the health endpoint

If Ollama is slow or down, `/health` hangs for 5 seconds, breaking health checks.

**Fix:** Cache the result with a TTL, or make it async:
```python
import time
_ollama_cache = {"status": "unknown", "time": 0, "ttl": 10}

def check_ollama_model_cached():
    if time.time() - _ollama_cache["time"] < _ollama_cache["ttl"]:
        return _ollama_cache["status"]
    _ollama_cache["status"] = check_ollama_model()
    _ollama_cache["time"] = time.time()
    return _ollama_cache["status"]
```

---

### NEW-H2: health_chars Metric Added But Validation Missing
**File:** `agent_app.py:283, 287`
**Severity:** MEDIUM
**Impact:** health_chars field returns char count, but if HISTORY is corrupted, it could be huge

```python
char_count = sum(len(m['content']) for m in HISTORY)
return {..., "history_chars":char_count, "history_char_cap":HISTORY_CHAR_CAP}
```

If a malformed message gets into HISTORY (e.g., from Redis corruption), char_count could exceed the cap, confusing clients.

**Fix:** Add validation when loading from Redis:
```python
def _load_history_from_redis():
    ...
    messages = json.loads(raw)
    # Validate structure
    if not isinstance(messages, list):
        logger.error("Redis history is not a list")
        HISTORY.clear()
        return
    for msg in messages:
        if not isinstance(msg, dict) or 'role' not in msg or 'content' not in msg:
            logger.error(f"Malformed message in history: {msg}")
            HISTORY.clear()
            return
    HISTORY.extend(messages)
```

---

### NEW-H3: llm() Signature Change Not Documented
**File:** `agent_app.py:157`
**Severity:** LOW
**Impact:** Code fragility - anyone calling `llm(prompt)` without model param will read ACTIVE_MODEL unsafely

Old signature: `def llm(prompt):`
New signature: `def llm(prompt, model=None):`

The parameter is optional, so all existing calls still work, but the NEW intended usage (with model snapshot) is not enforced.

**Fix:** Either make model required or add a comment explaining the race condition:
```python
def llm(prompt, model=None):
    """
    WARNING: If model=None, reads ACTIVE_MODEL outside lock (unsafe).
    Always pass model_snapshot for thread-safe usage.
    """
    use_model = model if model else ACTIVE_MODEL
    ...
```

---

## Medium Issues

### NEW-M1: Redis Import Lazy-Loaded, But Error Path Unclear
**File:** `agent_app.py:54-62`
**Severity:** MEDIUM
**Impact:** If redis package not installed, first Redis call will raise ImportError

```python
def get_redis():
    try:
        import redis  # ← Lazy import
        c = redis.from_url(...)
        ...
        return c
    except Exception as e:
        logger.warning(f"Redis unavailable, using in-memory history only: {e}")
        return None
```

If redis package is missing:
1. No error at startup
2. First `/query` that calls `_save_history_to_redis()` will `except` and log warning
3. History won't persist, but user won't notice until they restart

**Fix:** Check redis availability at startup:
```python
if __name__ == "__main__":
    try:
        import redis
    except ImportError:
        logger.warning("redis package not installed - history won't persist across restarts")
        logger.warning("Install with: pip install redis")
    ...
```

---

### NEW-M2: check_ollama_model() Fuzzy Matching is Dangerous
**File:** `agent_app.py:275`
**Severity:** MEDIUM
**Impact:** Matches wrong models

```python
wanted = AVAILABLE_MODELS["local"]["name"]  # e.g., "phi4-reasoning:plus"
return "ready" if any(wanted in n or n in wanted for n in names) else "not_pulled"
```

If Ollama has both:
- `phi4-reasoning:plus` (wanted)
- `phi4-reasoning:plus-v2` (installed)

The check passes because "phi4-reasoning:plus" is a substring of "phi4-reasoning:plus-v2".

But if you try to use the wrong one, it will fail.

**Fix:** Use exact match:
```python
return "ready" if any(n == wanted for n in names) else "not_pulled"
```

---

### NEW-M3: Memory Snapshot Approach Incomplete
**File:** `agent_app.py:308, 324, 352`
**Severity:** MEDIUM
**Impact:** Only the query endpoint snapshots ACTIVE_MODEL, but /models and /health don't

```python
# /query endpoint - good, uses snapshot
def query(q: Q):
    with _LOCK:
        model_snapshot = ACTIVE_MODEL
    # ... uses model_snapshot throughout

# /health endpoint - BAD, reads ACTIVE_MODEL
def health():
    # ... reads ACTIVE_MODEL directly at line 285

# /models endpoint - BAD, reads ACTIVE_MODEL
def list_models():
    return {"active":ACTIVE_MODEL,...}  # Read outside lock
```

Inconsistent approach = bugs in some endpoints.

**Fix:** Either use snapshots everywhere or add a get_active_model() function:
```python
def get_active_model():
    with _LOCK:
        return ACTIVE_MODEL

# Then use consistently everywhere
```

---

## Summary of NEW Bugs

| Bug | Type | Severity | Intro'd By |
|---|---|---|---|
| NEW-C1 | Race condition | **CRITICAL** | H2 fix (incomplete locking) |
| NEW-C2 | Thread safety | HIGH | H2 fix (llm() param) |
| NEW-C3 | Lock held during I/O | MEDIUM | M4 fix (Redis) |
| NEW-C4 | Silent failure | MEDIUM | M4 fix (Redis load) |
| NEW-H1 | Blocking health check | HIGH | C3 fix (Ollama check) |
| NEW-H2 | Metric inconsistency | MEDIUM | C3 fix (health_chars) |
| NEW-H3 | Code fragility | LOW | H2 fix (llm signature) |
| NEW-M1 | Lazy import error | MEDIUM | M4 fix (Redis) |
| NEW-M2 | Fuzzy matching | MEDIUM | C3 fix (check_ollama) |
| NEW-M3 | Inconsistent approach | MEDIUM | H2 fix (snapshots) |

---

## The Vicious Cycle

Each "fix" introduces new bugs:

1. **Fix H2 (race conditions)** → Introduce NEW-C1 (incomplete lock coverage)
2. **Fix M4 (persistence)** → Introduce NEW-C3, NEW-C4 (Redis issues)
3. **Fix C3 (model verification)** → Introduce NEW-H1, NEW-H2, NEW-M2 (Ollama check issues)

**Root Cause:** The codebase has systemic issues:
- Global mutable state (`ACTIVE_MODEL`, `HISTORY`)
- No validation at boundaries
- No clear ownership of when locks must be held
- Functions that depend on external state not documenting the dependency

---

## How to Break the Cycle

**Option 1: Refactor to Per-Request State (Recommended)**
Remove global `ACTIVE_MODEL` and `HISTORY`. Pass them through request context:

```python
class RequestContext:
    def __init__(self):
        self.active_model = "local"
        self.history = []

@app.post("/query")
async def query(q: Q, ctx: RequestContext = Depends(get_request_context)):
    # Everything uses ctx.active_model and ctx.history
    # No locks needed - each request has its own state
```

**Option 2: Clean Up Global State**
If refactoring is too much:
1. Add `with _LOCK:` to **every** `ACTIVE_MODEL` read and write
2. Add a `get_active_model()` helper to enforce this
3. Create a `HistoryManager` class to encapsulate history operations
4. Cache expensive checks (Ollama model list) with TTL
5. Make Redis ops async or off-thread

**Option 3: Accept the Limitations**
- Document that this is single-user only
- Remove Redis persistence (it's causing more bugs than it solves)
- Just store history in RAM, lose on restart
- Keep the code simple, no locking, no concurrency

---

## Immediate Fixes Needed (Priority Order)

1. **Fix NEW-C1** — Wrap ALL ACTIVE_MODEL reads in lock (30 min)
2. **Fix NEW-H1** — Cache Ollama check instead of calling every health request (15 min)
3. **Fix NEW-C3** — Move Redis writes outside lock (10 min)
4. **Fix NEW-M3** — Use snapshots consistently everywhere (20 min)
5. **Remove Redis**, go back to in-memory only (1 hour)

Estimated time to stabilize: **2-3 hours**

The pattern you're seeing is real: **Each fix is creating 2-3 new bugs because the code's architecture doesn't support the concurrency model being added.**

You're fighting against the design, not just fixing bugs.

# AegisRoute (aroute) Project Rules

## 1. Mission & Stack
- Local-first AI coding & FinOps orchestrator for Google AI Pro (`agy`) + ChatGPT Plus (`codex`) + low-cost APIs + ephemeral GPUs.
- Language: Go 1.27+, single static binary (`CGO_ENABLED=0`), Pure-Go SQLite (`modernc.org/sqlite`, WAL mode).
- Target footprint: idle RAM < 30MB. No Electron, no Docker runtime dependency.
- Communicate explanations in Korean; keep code, identifiers, SQL, and commit messages in English.

## 2. Hard Compliance & Security Boundaries (NEVER VIOLATE)
- NEVER read, extract, cache, or proxy Google/OpenAI OAuth tokens.
- NEVER expose `agy` or `codex` as an external HTTP API proxy or use them inside `cmd/aroute-worker`.
- NEVER pass `--agent` flag to `agy` (causes 4x quota burn).
- NEVER implement background automatic polling of `/usage`.
- `cmd/aroute-worker` MUST compile with zero imports of `agy_adapter` or `codex_adapter`.
- Block `.env*`, `*secret*`, `*credential*`, `*.pem`, `*.key` from routing to OpenRouter `:free` or external non-private endpoints.

## 3. Architecture & Directory Map
- `cmd/aroute`: Local Windows CLI + embedded HTMX dashboard (`127.0.0.1:4789`).
- `cmd/aroute-worker`: Headless Linux VPS worker (DeepSeek off-peak + OpenRouter `:free` only).
- `internal/router`: Deterministic routing matrix + KST/UTC DeepSeek off-peak scheduler.
- `internal/runner`: Subprocess adapters (`agy`/`codex`), API adapters, `git worktree` manager.
- `internal/guard`: `AGENTS.md` 100-line/hash lock, heavy-model confirmation gate, privacy filter.
- `internal/gpu`: Vast.ai/RunPod preflight filter + dual Dead-Man's Switch watchdog.
- `internal/store`: `goose` SQLite migrations + `sqlc` generated type-safe queries.

## 4. Coding & Verification Gates
- Always use `context.Context` with explicit timeouts for subprocesses and HTTP calls.
- Never ignore errors; wrap with `fmt.Errorf("...: %w", err)`.
- SQL schema changes go in `internal/store/migrations/` and require running `sqlc generate`.
- Before finishing any task, run `.\scripts\check.ps1` (AGENTS.md line check, `golangci-lint run`, `go test -race ./...`).
- Keep Context7 usage minimal and only for verifying updated/unfamiliar library APIs.

## 5. Prompt Cache Protection
- Keep this `AGENTS.md` strictly <= 100 lines. Do not edit it casually during active coding sessions.

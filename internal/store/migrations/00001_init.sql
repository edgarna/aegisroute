-- +goose Up
CREATE TABLE IF NOT EXISTS runs (
    id TEXT PRIMARY KEY,
    created_at TEXT NOT NULL DEFAULT (datetime('now')),
    task_type TEXT NOT NULL,
    lane TEXT NOT NULL,
    model TEXT NOT NULL,
    privacy_level TEXT NOT NULL,
    input_tokens INTEGER NOT NULL DEFAULT 0,
    cached_tokens INTEGER NOT NULL DEFAULT 0,
    output_tokens INTEGER NOT NULL DEFAULT 0,
    estimated_cost_usd REAL NOT NULL DEFAULT 0.0,
    is_offpeak INTEGER NOT NULL DEFAULT 0,
    exit_code INTEGER NOT NULL DEFAULT 0,
    duration_ms INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS gpu_jobs (
    job_id TEXT PRIMARY KEY,
    provider TEXT NOT NULL,
    instance_id TEXT NOT NULL,
    hourly_rate_usd REAL NOT NULL,
    max_budget_usd REAL NOT NULL,
    started_at TEXT NOT NULL,
    ttl_deadline TEXT NOT NULL,
    status TEXT NOT NULL,
    destroyed_at TEXT
);

-- +goose Down
DROP TABLE IF EXISTS gpu_jobs;
DROP TABLE IF EXISTS runs;

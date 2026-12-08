-- name: InsertRun :exec
INSERT INTO runs (
    id, task_type, lane, model, privacy_level,
    input_tokens, cached_tokens, output_tokens,
    estimated_cost_usd, is_offpeak, exit_code, duration_ms
) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);

-- name: ListRecentRuns :many
SELECT * FROM runs
ORDER BY created_at DESC
LIMIT ?;

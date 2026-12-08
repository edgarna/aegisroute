$ErrorActionPreference = "Stop"

$lines = (Get-Content -Path "AGENTS.md").Count
if ($lines -gt 100) {
    Write-Error "FAIL: AGENTS.md has $lines lines (limit: 100)."
    exit 1
}
Write-Host "[OK] AGENTS.md lines: $lines / 100"

golangci-lint run
Write-Host "[OK] golangci-lint passed"

go test -race ./...
Write-Host "[OK] go test -race passed"

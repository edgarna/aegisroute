$ErrorActionPreference = "Stop"

# 1) AGENTS.md 100줄 상한 검사 (프롬프트 캐시 보호)
$lines = (Get-Content -Path "AGENTS.md").Count
if ($lines -gt 100) {
    Write-Error "FAIL: AGENTS.md has $lines lines (limit: 100)."
    exit 1
}
Write-Host "[OK] AGENTS.md lines: $lines / 100"

# 2) sqlcgen 외 실제 Go 소스 존재 여부 확인
$userGoFiles = Get-ChildItem -Path . -Recurse -Filter "*.go" -File |
    Where-Object { $_.FullName -notmatch '\\internal\\store\\sqlcgen\\' }

if (-not $userGoFiles) {
    Write-Host "[OK] No handwritten Go files yet; skipping lint and tests."
    exit 0
}

# 3) 정적 린트 + 보안 검사
golangci-lint run
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host "[OK] golangci-lint passed"

# 4) 테스트 실행 (Windows gcc 있으면 -race, 없으면 일반 테스트 -> CI에서 -race 강제)
if (Get-Command gcc -ErrorAction SilentlyContinue) {
    go test -race ./...
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Write-Host "[OK] go test -race passed"
} else {
    Write-Host "[INFO] gcc not found on Windows; running go test ./... (race enforced in CI)"
    go test ./...
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Write-Host "[OK] go test passed"
}

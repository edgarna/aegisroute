$ErrorActionPreference = "Stop"

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[Console]::InputEncoding = $utf8NoBom
[Console]::OutputEncoding = $utf8NoBom
$OutputEncoding = $utf8NoBom

function Write-HookOutput {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Payload
    )
    $json = $Payload | ConvertTo-Json -Compress -Depth 5
    [Console]::Out.WriteLine($json)
    exit 0
}

function Format-ErrorSummary {
    param(
        [string[]]$Lines,
        [string]$Fallback
    )
    $filtered = @()
    foreach ($line in $Lines) {
        if ($null -eq $line) { continue }
        $clean = ($line -replace '\x1B\[[0-9;]*[A-Za-z]', '').Trim()
        if ([string]::IsNullOrWhiteSpace($clean)) { continue }
        if ($clean -match '^\[OK\]') { continue }
        if ($clean -match '^At .+:\d+ char:\d+$') { continue }
        if ($clean -match '^\+ ') { continue }
        if ($clean -match '^CategoryInfo\s*:') { continue }
        if ($clean -match '^FullyQualifiedErrorId\s*:') { continue }
        $filtered += $clean
    }
    if ($filtered.Count -eq 0) {
        return $Fallback
    }
    $top = $filtered | Select-Object -First 5
    return ($top -join "`n")
}

try {
    $rawInput = [Console]::In.ReadToEnd()
    $payload = $null
    if (-not [string]::IsNullOrWhiteSpace($rawInput)) {
        try {
            $payload = $rawInput | ConvertFrom-Json
        } catch {
            $payload = $null
        }
    }

    if ($null -ne $payload -and $null -ne $payload.terminationReason) {
        $reason = ([string]$payload.terminationReason).ToUpperInvariant()
        $bypassReasons = @(
            "USER_CANCELED",
            "ERROR",
            "MAX_INVOCATIONS",
            "MAX_FORCED_INVOCATIONS",
            "MAX_TOKEN_BUDGET_EXCEEDED"
        )
        if ($bypassReasons -contains $reason) {
            Write-HookOutput @{ decision = "allow" }
        }
    }

    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
    $agentsPath = Join-Path $repoRoot "AGENTS.md"
    $checkScript = Join-Path $repoRoot "scripts\check.ps1"

    # Check if any .go files exist in the repository (excluding .git)
    $goFiles = @(Get-ChildItem -Path $repoRoot -Filter "*.go" -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' })

    if ($goFiles.Count -eq 0) {
        if (-not (Test-Path -LiteralPath $agentsPath)) {
            Write-HookOutput @{
                decision = "continue"
                reason   = "FAIL: AGENTS.md not found."
            }
        }
        $lineCount = @(Get-Content -LiteralPath $agentsPath).Count
        if ($lineCount -gt 100) {
            Write-HookOutput @{
                decision = "continue"
                reason   = "FAIL: AGENTS.md has $lineCount lines (limit: 100)."
            }
        }
        Write-HookOutput @{ decision = "allow" }
    }

    if (-not (Test-Path -LiteralPath $checkScript)) {
        Write-HookOutput @{
            decision = "continue"
            reason   = "FAIL: scripts/check.ps1 not found."
        }
    }

    $escapedCheckScript = $checkScript.Replace("'", "''")
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = "powershell.exe"
    $psi.Arguments = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -Command `"& '$escapedCheckScript'; if (`$LASTEXITCODE -ne 0) { exit `$LASTEXITCODE }`""
    $psi.WorkingDirectory = $repoRoot
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = $utf8NoBom
    $psi.StandardErrorEncoding = $utf8NoBom

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    [void]$proc.Start()
    $stdoutTask = $proc.StandardOutput.ReadToEndAsync()
    $stderrTask = $proc.StandardError.ReadToEndAsync()
    $proc.WaitForExit()

    $stdoutText = $stdoutTask.GetAwaiter().GetResult()
    $stderrText = $stderrTask.GetAwaiter().GetResult()
    $exitCode = $proc.ExitCode

    $stdoutLines = @()
    if (-not [string]::IsNullOrWhiteSpace($stdoutText)) {
        $stdoutLines = $stdoutText -split "\r?\n"
    }
    $stderrLines = @()
    if (-not [string]::IsNullOrWhiteSpace($stderrText)) {
        $stderrLines = $stderrText -split "\r?\n"
    }

    # Detect golangci-lint issues between AGENTS.md OK and golangci-lint OK markers
    $lintLines = @()
    $inLintSection = $false
    foreach ($line in $stdoutLines) {
        $trimmed = $line.Trim()
        if ($trimmed -match '^\[OK\] AGENTS\.md lines:') {
            $inLintSection = $true
            continue
        }
        if ($trimmed -match '^\[OK\] golangci-lint passed') {
            $inLintSection = $false
            continue
        }
        if ($inLintSection -and -not [string]::IsNullOrWhiteSpace($trimmed)) {
            $lintLines += $trimmed
        }
    }

    $testFailLines = @($stdoutLines | Where-Object { $_ -match '(^FAIL\b|\[build failed\]|\[setup failed\]|--- FAIL:)' })

    if ($exitCode -eq 0 -and $lintLines.Count -eq 0 -and $testFailLines.Count -eq 0 -and $stderrLines.Count -eq 0) {
        Write-HookOutput @{ decision = "allow" }
    }

    $combinedLines = @()
    if ($lintLines.Count -gt 0) {
        $combinedLines += $lintLines
    }
    if ($stderrLines.Count -gt 0) {
        $combinedLines += $stderrLines
    }
    if ($testFailLines.Count -gt 0) {
        $combinedLines += $testFailLines
    }
    if ($combinedLines.Count -eq 0) {
        $combinedLines += $stdoutLines
    }

    $summary = Format-ErrorSummary -Lines $combinedLines -Fallback "scripts/check.ps1 failed with exit code $exitCode."
    Write-HookOutput @{
        decision = "continue"
        reason   = $summary
    }
} catch {
    $msg = $_.Exception.Message
    if ([string]::IsNullOrWhiteSpace($msg)) {
        $msg = "Stop hook execution error."
    }
    Write-HookOutput @{
        decision = "continue"
        reason   = $msg
    }
}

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

function Normalize-PathString {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) {
        return ""
    }
    $trimmed = $Value.Trim().Trim('"', "'")
    $normalized = $trimmed -replace '\\', '/'
    $normalized = $normalized -replace '/+', '/'
    return $normalized.ToLowerInvariant()
}

function Test-ProtectedPath {
    param(
        [string]$CandidatePath,
        [string]$RepoRootNormalized
    )
    if ([string]::IsNullOrWhiteSpace($CandidatePath)) {
        return $false
    }

    $norm = Normalize-PathString $CandidatePath

    # Resolve relative path against repo root if not rooted
    $resolved = ""
    try {
        $rawTrimmed = $CandidatePath.Trim().Trim('"', "'")
        if ([System.IO.Path]::IsPathRooted($rawTrimmed)) {
            $resolved = Normalize-PathString ([System.IO.Path]::GetFullPath($rawTrimmed))
        } else {
            $combined = Join-Path $RepoRootNormalized $rawTrimmed
            $resolved = Normalize-PathString ([System.IO.Path]::GetFullPath($combined))
        }
    } catch {
        $resolved = $norm
    }

    $protectedRelative = @(
        ".agents/hooks.json",
        "scripts/check.ps1"
    )

    foreach ($rel in $protectedRelative) {
        $fullTarget = "$RepoRootNormalized/$rel"
        if ($resolved -eq $fullTarget) {
            return $true
        }
        if ($norm -eq $rel -or $norm -eq "./$rel" -or $norm.EndsWith("/$rel")) {
            return $true
        }
    }

    return $false
}

function Test-ProtectedCommandMutation {
    param([string]$CommandLine)
    if ([string]::IsNullOrWhiteSpace($CommandLine)) {
        return $false
    }

    $targetPattern = '(?i)(?:^|[\s''"=/\\])(?:\.[/\\])?(?:\.agents[/\\]+hooks\.json|scripts[/\\]+check\.ps1)(?:$|[\s''";|&>])'
    if ($CommandLine -notmatch $targetPattern) {
        return $false
    }

    $mutationPatterns = @(
        '(?i)\b(rm|del|erase|rmdir|rd|ri|remove-item|clear-content|clc)\b',
        '(?i)\b(set-content|sc|add-content|ac|out-file|move-item|mv|mi|rename-item|rni|copy-item|cp|cpi|new-item|ni|tee)\b',
        '(?i)\b(sed|perl|python|python3|py|node|ruby|truncate|touch|chmod|attrib)\b',
        '(?i)\bgit\s+(rm|mv|checkout|restore|reset|clean)\b',
        '(?i)>{1,2}\s*[''"]?[^|;&\r\n]*(?:\.agents[/\\]+hooks\.json|scripts[/\\]+check\.ps1)',
        '(?i)\[[^\]]*file\]::(write|append|delete|move|replace|copy)'
    )

    foreach ($pat in $mutationPatterns) {
        if ($CommandLine -match $pat) {
            return $true
        }
    }

    return $false
}

try {
    $rawInput = [Console]::In.ReadToEnd()
    if ([string]::IsNullOrWhiteSpace($rawInput)) {
        Write-HookOutput @{ decision = "allow" }
    }

    $payload = $rawInput | ConvertFrom-Json
    $toolCall = $payload.toolCall
    if ($null -eq $toolCall) {
        Write-HookOutput @{ decision = "allow" }
    }

    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
    $repoRootNorm = Normalize-PathString $repoRoot

    $toolName = ""
    if ($null -ne $toolCall.name) {
        $toolName = ([string]$toolCall.name).ToLowerInvariant()
    }
    $argsObj = $toolCall.args

    $fileMutationTools = @(
        "write_file",
        "edit_file",
        "write_to_file",
        "replace_file_content",
        "multi_replace_file_content",
        "delete_file"
    )

    if ($fileMutationTools -contains $toolName -and $null -ne $argsObj) {
        $pathKeys = @("Path", "path", "TargetFile", "targetFile", "AbsolutePath", "absolutePath", "FilePath", "filePath")
        foreach ($key in $pathKeys) {
            $prop = $argsObj.PSObject.Properties[$key]
            if ($null -ne $prop -and $null -ne $prop.Value) {
                if (Test-ProtectedPath -CandidatePath ([string]$prop.Value) -RepoRootNormalized $repoRootNorm) {
                    Write-HookOutput @{
                        decision = "deny"
                        reason   = "protected gate"
                    }
                }
            }
        }
    }

    if ($toolName -eq "run_command" -and $null -ne $argsObj) {
        $cmdKeys = @("CommandLine", "commandLine", "command", "Command")
        foreach ($key in $cmdKeys) {
            $prop = $argsObj.PSObject.Properties[$key]
            if ($null -ne $prop -and $null -ne $prop.Value) {
                if (Test-ProtectedCommandMutation -CommandLine ([string]$prop.Value)) {
                    Write-HookOutput @{
                        decision = "deny"
                        reason   = "protected gate"
                    }
                }
            }
        }
    }

    Write-HookOutput @{ decision = "allow" }
} catch {
    Write-HookOutput @{ decision = "allow" }
}

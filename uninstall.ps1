param()

$ErrorActionPreference = "Stop"

function New-BackupFile {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        return $null
    }

    $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $backupPath = "$Path.bak.$timestamp"
    Copy-Item -LiteralPath $Path -Destination $backupPath -Force
    return $backupPath
}

$codexHome = Join-Path $env:USERPROFILE ".codex"
$targetScriptPath = Join-Path $codexHome "scripts\codex-notify.ps1"
$configPath = Join-Path $codexHome "config.toml"

$backupPath = New-BackupFile -Path $configPath

if (Test-Path -LiteralPath $configPath) {
    $content = Get-Content -LiteralPath $configPath -Raw
    $notifyPattern = '(?m)^notify\s*=\s*\["powershell",\s*"-NoProfile",\s*"-ExecutionPolicy",\s*"Bypass",\s*"-File",\s*".*codex-notify\.ps1"\]\s*\r?\n?'
    $updated = [System.Text.RegularExpressions.Regex]::Replace($content, $notifyPattern, "", 1)
    Set-Content -LiteralPath $configPath -Value $updated -Encoding UTF8
}

if (Test-Path -LiteralPath $targetScriptPath) {
    Remove-Item -LiteralPath $targetScriptPath -Force
}

Write-Host "Uninstalled Codex VS Code window flash notifier."
Write-Host "Removed script: $targetScriptPath"
Write-Host "Updated config: $configPath"
if ($backupPath) {
    Write-Host "Backup: $backupPath"
}

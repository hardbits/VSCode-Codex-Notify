param()

$ErrorActionPreference = "Stop"

function New-BackupFile {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        return $null
    }
asdsa
    $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $backupPath = "$Path.bak.$timestamp"
    Copy-Item -LiteralPath $Path -Destination $backupPath -Force
    return $backupPath
}

function Get-NotifyLine {
    param([string]$InstalledScriptPath)

    $escapedPath = $InstalledScriptPath.Replace("\", "\\")
    return 'notify = ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "' + $escapedPath + '"]'
}

function Set-CodexNotifyConfig {
    param(
        [string]$ConfigPath,
        [string]$NotifyLine
    )

    $content = ""
    if (Test-Path -LiteralPath $ConfigPath) {
        $content = Get-Content -LiteralPath $ConfigPath -Raw
    }

    $notifyPattern = '(?m)^notify\s*=\s*\[.*\]\s*\r?\n?'
    if ($content -match $notifyPattern) {
        $updated = [System.Text.RegularExpressions.Regex]::Replace(
            $content,
            $notifyPattern,
            $NotifyLine + [Environment]::NewLine,
            1
        )
    } else {
        if ($content.Length -gt 0 -and -not $content.EndsWith([Environment]::NewLine)) {
            $content += [Environment]::NewLine
        }

        if ($content.Length -gt 0) {
            $content += [Environment]::NewLine
        }

        $updated = $content + $NotifyLine + [Environment]::NewLine
    }

    Set-Content -LiteralPath $ConfigPath -Value $updated -Encoding UTF8
}

$bundleRoot = $PSScriptRoot
$sourceScriptPath = Join-Path $bundleRoot "scripts\codex-notify.ps1"

if (-not (Test-Path -LiteralPath $sourceScriptPath)) {
    throw "Source runtime script not found: $sourceScriptPath"
}

$codexHome = Join-Path $env:USERPROFILE ".codex"
$targetScriptDir = Join-Path $codexHome "scripts"
$targetScriptPath = Join-Path $targetScriptDir "codex-notify.ps1"
$configPath = Join-Path $codexHome "config.toml"

New-Item -ItemType Directory -Force -Path $targetScriptDir | Out-Null

$backupPath = New-BackupFile -Path $configPath
Copy-Item -LiteralPath $sourceScriptPath -Destination $targetScriptPath -Force

$notifyLine = Get-NotifyLine -InstalledScriptPath $targetScriptPath
Set-CodexNotifyConfig -ConfigPath $configPath -NotifyLine $notifyLine

Write-Host "Installed Codex VS Code window flash notifier."
Write-Host "Script: $targetScriptPath"
Write-Host "Config: $configPath"
if ($backupPath) {
    Write-Host "Backup: $backupPath"
}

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
    $installedNotifyPattern = '(?m)^notify\s*=\s*\["powershell",\s*"-NoProfile",\s*"-ExecutionPolicy",\s*"Bypass",\s*"-File",\s*".*codex-notify\.ps1"\]\s*\r?\n?'

    $content = [System.Text.RegularExpressions.Regex]::Replace(
        $content,
        $installedNotifyPattern,
        "",
        [System.Text.RegularExpressions.RegexOptions]::None
    )

    $firstTableMatch = [System.Text.RegularExpressions.Regex]::Match($content, '(?m)^\s*\[.+\]\s*$')
    $rootLength = $content.Length
    if ($firstTableMatch.Success) {
        $rootLength = $firstTableMatch.Index
    }

    $rootContent = $content.Substring(0, $rootLength)
    $tableContent = $content.Substring($rootLength)

    if ($rootContent -match $notifyPattern) {
        $updated = [System.Text.RegularExpressions.Regex]::Replace(
            $rootContent,
            $notifyPattern,
            $NotifyLine + [Environment]::NewLine,
            1
        ) + $tableContent
    } else {
        if ($rootContent.Length -gt 0 -and -not $rootContent.EndsWith([Environment]::NewLine)) {
            $rootContent += [Environment]::NewLine
        }

        if ($rootContent.Length -gt 0) {
            $rootContent += [Environment]::NewLine
        }

        if ($tableContent.Length -gt 0) {
            $updated = $rootContent + $NotifyLine + [Environment]::NewLine + [Environment]::NewLine + $tableContent
        } else {
            $updated = $rootContent + $NotifyLine + [Environment]::NewLine
        }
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

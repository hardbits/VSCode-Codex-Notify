# Codex VS Code Window Flash Notifier

This bundle installs a Codex `notify` hook that flashes the correct Visual Studio Code taskbar window on Windows when a Codex task finishes.

It is intended for Codex users who run multiple VS Code windows and want the Windows taskbar button for the relevant workspace to flash.

## What It Installs

- A runtime script at `~/.codex/scripts/codex-notify.ps1`
- A `notify = [...]` entry in `~/.codex/config.toml`
- A backup of your existing `~/.codex/config.toml` before changes are written

## Requirements

- Windows
- Visual Studio Code
- Codex CLI configured locally
- PowerShell 5.1 or newer

## Install

From this folder, run:

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

## Uninstall

From this folder, run:

```powershell
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

This removes the installed runtime script and removes the matching `notify = [...]` line from `~/.codex/config.toml`.

## How It Works

Codex calls the configured `notify` command when a task finishes. The installed PowerShell script:

- reads the Codex JSON payload
- extracts the workspace path when available
- enumerates visible `Code.exe` top-level windows
- scores each window title against the workspace path
- flashes the best-matching VS Code taskbar button using `FlashWindowEx`

## Files

- `install.ps1`: copies the runtime script into `~/.codex/scripts` and updates `~/.codex/config.toml`
- `uninstall.ps1`: removes the installed hook and script
- `scripts/codex-notify.ps1`: runtime notification script executed by Codex

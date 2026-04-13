param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$ArgsFromCodex
)

$ErrorActionPreference = "Stop"

if (-not ("CodexNotify.NativeMethods" -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

namespace CodexNotify {
    [StructLayout(LayoutKind.Sequential)]
    public struct FLASHWINFO {
        public UInt32 cbSize;
        public IntPtr hwnd;
        public UInt32 dwFlags;
        public UInt32 uCount;
        public UInt32 dwTimeout;
    }

    public static class NativeMethods {
        public const UInt32 FLASHW_STOP = 0;
        public const UInt32 FLASHW_CAPTION = 1;
        public const UInt32 FLASHW_TRAY = 2;
        public const UInt32 FLASHW_ALL = FLASHW_CAPTION | FLASHW_TRAY;
        public const UInt32 FLASHW_TIMERNOFG = 12;

        public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

        [DllImport("user32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool FlashWindowEx(ref FLASHWINFO pwfi);

        [DllImport("user32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);

        [DllImport("user32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool IsWindowVisible(IntPtr hWnd);

        [DllImport("user32.dll")]
        public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);

        [DllImport("user32.dll")]
        public static extern int GetWindowTextLength(IntPtr hWnd);

        [DllImport("user32.dll")]
        public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);
    }

    public sealed class WindowInfo {
        public IntPtr Handle { get; set; }
        public uint ProcessId { get; set; }
        public string Title { get; set; }
    }

    public static class WindowEnumerator {
        public static List<WindowInfo> GetVisibleCodeWindows() {
            var windows = new List<WindowInfo>();

            NativeMethods.EnumWindows((hWnd, lParam) => {
                if (!NativeMethods.IsWindowVisible(hWnd)) {
                    return true;
                }

                int titleLength = NativeMethods.GetWindowTextLength(hWnd);
                if (titleLength <= 0) {
                    return true;
                }

                uint processId;
                NativeMethods.GetWindowThreadProcessId(hWnd, out processId);

                try {
                    using (var process = Process.GetProcessById((int)processId)) {
                        if (!string.Equals(process.ProcessName, "Code", StringComparison.OrdinalIgnoreCase)) {
                            return true;
                        }
                    }
                } catch {
                    return true;
                }

                var titleBuilder = new StringBuilder(titleLength + 1);
                NativeMethods.GetWindowText(hWnd, titleBuilder, titleBuilder.Capacity);
                var title = titleBuilder.ToString();

                if (string.IsNullOrWhiteSpace(title)) {
                    return true;
                }

                windows.Add(new WindowInfo {
                    Handle = hWnd,
                    ProcessId = processId,
                    Title = title
                });

                return true;
            }, IntPtr.Zero);

            return windows;
        }
    }
}
"@
}

function Get-RawPayload {
    param([string[]]$ArgsFromCodex)

    if ($ArgsFromCodex -and $ArgsFromCodex.Count -gt 0) {
        $joined = ($ArgsFromCodex -join " ").Trim()
        if (-not [string]::IsNullOrWhiteSpace($joined)) {
            return $joined
        }
    }

    $stdinPayload = [Console]::In.ReadToEnd()
    if (-not [string]::IsNullOrWhiteSpace($stdinPayload)) {
        return $stdinPayload.Trim()
    }

    return $null
}

function Get-ParsedPayload {
    param([string]$RawPayload)

    if ([string]::IsNullOrWhiteSpace($RawPayload)) {
        return $null
    }

    try {
        return $RawPayload | ConvertFrom-Json
    } catch {
        return $null
    }
}

function Get-CandidateNames {
    param([string]$Cwd)

    $names = New-Object System.Collections.Generic.List[string]
    if ([string]::IsNullOrWhiteSpace($Cwd)) {
        return @()
    }

    $resolvedLeaf = Split-Path -Path $Cwd -Leaf
    if (-not [string]::IsNullOrWhiteSpace($resolvedLeaf)) {
        [void]$names.Add($resolvedLeaf)
    }

    $parentLeaf = Split-Path -Path (Split-Path -Path $Cwd -Parent) -Leaf
    if (-not [string]::IsNullOrWhiteSpace($parentLeaf)) {
        [void]$names.Add($parentLeaf)
    }

    $fileName = [System.IO.Path]::GetFileNameWithoutExtension($Cwd)
    if (-not [string]::IsNullOrWhiteSpace($fileName)) {
        [void]$names.Add($fileName)
    }

    return @($names | Select-Object -Unique)
}

function Get-CodeWindows {
    return [CodexNotify.WindowEnumerator]::GetVisibleCodeWindows()
}

function Select-CodeWindow {
    param(
        [object[]]$Windows,
        [string]$Cwd
    )

    if (-not $Windows -or $Windows.Count -eq 0) {
        return @()
    }

    $candidateNames = Get-CandidateNames -Cwd $Cwd
    if (-not $candidateNames -or $candidateNames.Count -eq 0) {
        return @($Windows)
    }

    $scored = foreach ($window in $Windows) {
        $title = [string]$window.Title
        $score = 0

        foreach ($name in $candidateNames) {
            if ([string]::IsNullOrWhiteSpace($name)) {
                continue
            }

            if ($title -like "*$name*") {
                $score += ($name.Length * 10)
            }
        }

        [PSCustomObject]@{
            Window = $window
            Score = $score
        }
    }

    $bestScore = ($scored | Measure-Object -Property Score -Maximum).Maximum
    if ($bestScore -le 0) {
        return @($Windows)
    }

    return @(
        $scored |
            Where-Object { $_.Score -eq $bestScore } |
            Select-Object -ExpandProperty Window
    )
}

function Flash-WindowHandle {
    param([IntPtr]$Handle)

    if ($Handle -eq [IntPtr]::Zero) {
        return
    }

    $flashInfo = New-Object CodexNotify.FLASHWINFO
    $flashInfo.cbSize = [System.Runtime.InteropServices.Marshal]::SizeOf([type][CodexNotify.FLASHWINFO])
    $flashInfo.hwnd = $Handle
    $flashInfo.dwFlags = [CodexNotify.NativeMethods]::FLASHW_TRAY -bor [CodexNotify.NativeMethods]::FLASHW_TIMERNOFG
    $flashInfo.uCount = 3
    $flashInfo.dwTimeout = 0

    [void][CodexNotify.NativeMethods]::FlashWindowEx([ref]$flashInfo)
}

$rawPayload = Get-RawPayload -ArgsFromCodex $ArgsFromCodex
$parsedPayload = Get-ParsedPayload -RawPayload $rawPayload

$cwd = $null
foreach ($propertyName in @("cwd", "workdir", "workspace")) {
    if ($parsedPayload -and $parsedPayload.PSObject.Properties.Name -contains $propertyName) {
        $cwd = [string]$parsedPayload.$propertyName
        break
    }
}

$windows = Get-CodeWindows
$targetWindows = Select-CodeWindow -Windows $windows -Cwd $cwd
foreach ($window in $targetWindows) {
    Flash-WindowHandle -Handle $window.Handle
}

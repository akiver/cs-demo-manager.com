# Saves a PNG of the CS2 window each time the plugin log reports that an "echo capture_<name>" command ran.
# Usage: capture-on-markers.ps1 -LogPath <csdm.log> -OutputFolder <folder> [-TimeoutSeconds 300] <name> [<name>...]
# Start it before the game. It ends once every name is captured or the timeout is reached.
param(
    [Parameter(Mandatory = $true)][string]$LogPath,
    [Parameter(Mandatory = $true)][string]$OutputFolder,
    [int]$TimeoutSeconds = 300,
    [Parameter(Mandatory = $true, ValueFromRemainingArguments = $true)][string[]]$Names
)

Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class CsdmCapture {
    [StructLayout(LayoutKind.Sequential)]
    public struct Rect { public int Left; public int Top; public int Right; public int Bottom; }
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr window, out Rect rect);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr window, IntPtr deviceContext, uint flags);
}
"@

# Without this, Windows reports a scaled window size on a display that isn't at 100% and the picture is cut.
[void][CsdmCapture]::SetProcessDPIAware()

function Save-Cs2Window([string]$outputPath) {
    $process = Get-Process -Name cs2 -ErrorAction SilentlyContinue |
        Where-Object { $_.MainWindowHandle -ne 0 } |
        Select-Object -First 1
    if ($null -eq $process) {
        Write-Output "no cs2 window for $outputPath"
        return
    }

    $rect = New-Object CsdmCapture+Rect
    [void][CsdmCapture]::GetClientRect($process.MainWindowHandle, [ref]$rect)
    $width = $rect.Right - $rect.Left
    $height = $rect.Bottom - $rect.Top
    if ($width -le 0 -or $height -le 0) {
        Write-Output "empty window for $outputPath"
        return
    }

    $bitmap = New-Object System.Drawing.Bitmap $width, $height
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $deviceContext = $graphics.GetHdc()
    # PW_CLIENTONLY | PW_RENDERFULLCONTENT asks the window for the frame it rendered, so the plugin panels are in the
    # picture and a window on top of the game isn't. A copy of the screen would take whatever is in front.
    $isCaptured = [CsdmCapture]::PrintWindow($process.MainWindowHandle, $deviceContext, 3)
    $graphics.ReleaseHdc($deviceContext)
    $bitmap.Save($outputPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $graphics.Dispose()
    $bitmap.Dispose()
    Write-Output "saved $outputPath ${width}x${height} captured=$isCaptured"
}

$startTime = Get-Date

function Read-Log {
    # The log of the previous playback stays until the game starts and empties it, and its markers must not count.
    $file = Get-Item -LiteralPath $LogPath -ErrorAction SilentlyContinue
    if ($null -eq $file -or $file.LastWriteTime -lt $startTime) {
        return ''
    }

    try {
        # The game keeps the file open for writing, so it is opened without asking for exclusive access.
        $stream = [System.IO.File]::Open($LogPath, 'Open', 'Read', 'ReadWrite,Delete')
        $reader = New-Object System.IO.StreamReader $stream
        $text = $reader.ReadToEnd()
        $reader.Dispose()
        return $text
    }
    catch {
        return ''
    }
}

[void](New-Item -ItemType Directory -Force -Path $OutputFolder)

$pending = New-Object System.Collections.Generic.List[string]
$Names | ForEach-Object { $pending.Add($_) }
$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
while ($pending.Count -gt 0 -and (Get-Date) -lt $deadline) {
    $text = Read-Log
    foreach ($name in @($pending)) {
        if ($text.Contains("Executed: echo capture_$name")) {
            Save-Cs2Window (Join-Path $OutputFolder "$name.png")
            [void]$pending.Remove($name)
        }
    }
    Start-Sleep -Milliseconds 50
}

if ($pending.Count -gt 0) {
    Write-Output "timed out waiting for: $($pending -join ', ')"
    exit 1
}

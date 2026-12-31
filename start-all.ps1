param(
    [switch]$NoHide,
    [switch]$NoProxy,
    [string]$Proxy = "",
    [string]$ProxyHost = "",
    [int]$ProxyPort = 0,
    [string]$ProxyScheme = "",
    [string]$ExePath = ""
)

$baseDir = $PSScriptRoot
. (Join-Path $baseDir "lib\common.ps1")

$ctx = Get-LauncherContext -BaseDir $baseDir `
    -ExePath $ExePath `
    -Proxy $Proxy `
    -ProxyHost $ProxyHost `
    -ProxyPort $ProxyPort `
    -ProxyScheme $ProxyScheme `
    -NoProxy:$NoProxy

if (-not (Test-Path -LiteralPath $ctx.ExePath)) {
    Write-Error "Antigravity.exe not found at: $($ctx.ExePath)"
    exit 1
}

$proxyArgs = Apply-LauncherProxy -Context $ctx

# Prevent duplicate concurrent launches from accidental double-clicks
$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, "Local\AntigravityDualLauncherMutex", [ref]$createdNew)
if (-not $createdNew) {
    $mutex.Dispose()
    exit 0
}

try {
    $sig = @'
[DllImport("user32.dll")]
public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
[DllImport("user32.dll")]
public static extern bool PostMessage(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);
'@
    $win32 = Add-Type -MemberDefinition $sig -Name "Win32" -Namespace "AntigravityNative" -PassThru

    # 1. Start WSL-side Antigravity (isolated user-data-dir)
    $wslArgs = @("--user-data-dir=`"$($ctx.WslDataDir)`"")
    $wslArgs += $proxyArgs
    if ($ctx.DisableGpuInAll) {
        $wslArgs += "--disable-gpu"
    }
    $wsl = Start-Process -FilePath $ctx.ExePath -ArgumentList $wslArgs -PassThru

    # 2. Wait for WSL window handle and hide it unless -NoHide is set
    $wslHwnd = [IntPtr]::Zero
    $maxPolls = [Math]::Max(1, [int]($ctx.WindowWaitTimeoutSec * 2))
    for ($i = 0; $i -lt $maxPolls; $i++) {
        $wsl.Refresh()
        if ($wsl.HasExited) {
            break
        }
        if ($wsl.MainWindowHandle -ne [IntPtr]::Zero) {
            $wslHwnd = $wsl.MainWindowHandle
            break
        }
        Start-Sleep -Milliseconds 500
    }
    if (-not $NoHide -and $wslHwnd -ne [IntPtr]::Zero) {
        if ($ctx.HideDelaySec -gt 0) {
            Start-Sleep -Seconds $ctx.HideDelaySec
        }
        $win32::ShowWindow($wslHwnd, 0) | Out-Null
    }

    # 3. Start Windows-side Antigravity using official default %APPDATA%\Antigravity
    if ($proxyArgs.Count -gt 0) {
        $winProc = Start-Process -FilePath $ctx.ExePath -ArgumentList $proxyArgs -PassThru
    }
    else {
        $winProc = Start-Process -FilePath $ctx.ExePath -PassThru
    }
    $winProc.WaitForExit()

    # 4. Gracefully close WSL-side window via WM_CLOSE, force-kill after timeout
    if (-not $wsl.HasExited) {
        if ($wslHwnd -ne [IntPtr]::Zero) {
            $win32::PostMessage($wslHwnd, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
        }
        if (-not $wsl.WaitForExit($ctx.GracefulCloseTimeoutMs)) {
            taskkill /PID $wsl.Id /T /F 2>$null | Out-Null
        }
    }
}
finally {
    try { $mutex.ReleaseMutex() } catch {}
    $mutex.Dispose()
}

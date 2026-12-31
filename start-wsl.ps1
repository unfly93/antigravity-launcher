param(
    [switch]$DisableGpu,
    [switch]$NoProxy,
    [string]$Proxy = "",
    [string]$ProxyHost = "",
    [int]$ProxyPort = 0,
    [string]$ProxyScheme = "",
    [string]$ExePath = "",
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$ExtraArgs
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

# Launch WSL-side Antigravity visibly for standalone debugging
$wslArgs = @("--user-data-dir=`"$($ctx.WslDataDir)`"")
$wslArgs += Apply-LauncherProxy -Context $ctx
if ($DisableGpu) {
    $wslArgs += "--disable-gpu"
}
if ($ExtraArgs) {
    $wslArgs += $ExtraArgs
}

Start-Process -FilePath $ctx.ExePath -ArgumentList $wslArgs

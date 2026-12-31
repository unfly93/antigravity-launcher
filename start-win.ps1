param(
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

# Launch Windows-side Antigravity using official default %APPDATA%\Antigravity
$winArgs = @()
$winArgs += Apply-LauncherProxy -Context $ctx
if ($ExtraArgs) {
    $winArgs += $ExtraArgs
}

if ($winArgs.Count -gt 0) {
    Start-Process -FilePath $ctx.ExePath -ArgumentList $winArgs
}
else {
    Start-Process -FilePath $ctx.ExePath
}

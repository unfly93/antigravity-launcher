function Read-JsonConfigFile {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return $null
    }

    $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    if ([string]::IsNullOrWhiteSpace($raw)) {
        return $null
    }

    return ($raw | ConvertFrom-Json)
}

function Get-OptionalProp {
    param(
        $Object,
        [Parameter(Mandatory = $true)]
        [string]$Name,
        $Default = $null
    )

    if ($null -eq $Object) {
        return $Default
    }

    $prop = $Object.PSObject.Properties[$Name]
    if ($null -eq $prop -or $null -eq $prop.Value) {
        return $Default
    }

    return $prop.Value
}

function Get-LauncherContext {
    param(
        [Parameter(Mandatory = $true)]
        [string]$BaseDir,
        [string]$ExePath = "",
        [string]$Proxy = "",
        [string]$ProxyHost = "",
        [int]$ProxyPort = 0,
        [string]$ProxyScheme = "",
        [switch]$NoProxy
    )

    $exampleCfg = Read-JsonConfigFile -Path (Join-Path $BaseDir "config.example.json")
    $localCfg   = Read-JsonConfigFile -Path (Join-Path $BaseDir "config.local.json")

    # Resolve Antigravity.exe path
    $resolvedExe = ""
    if (-not [string]::IsNullOrWhiteSpace($ExePath)) {
        $resolvedExe = $ExePath
    }
    elseif (-not [string]::IsNullOrWhiteSpace([string](Get-OptionalProp $localCfg "exePath" ""))) {
        $resolvedExe = [string](Get-OptionalProp $localCfg "exePath" "")
    }
    elseif (-not [string]::IsNullOrWhiteSpace([string](Get-OptionalProp $exampleCfg "exePath" ""))) {
        $resolvedExe = [string](Get-OptionalProp $exampleCfg "exePath" "")
    }
    else {
        $resolvedExe = Join-Path $env:LOCALAPPDATA "Programs\antigravity\Antigravity.exe"
    }

    # Resolve isolated WSL user-data-dir
    $wslDirRaw = [string](Get-OptionalProp $localCfg "wslDataDir" "")
    if ([string]::IsNullOrWhiteSpace($wslDirRaw)) {
        $wslDirRaw = [string](Get-OptionalProp $exampleCfg "wslDataDir" "Antigravity-wsl")
    }
    if ([System.IO.Path]::IsPathRooted($wslDirRaw)) {
        $resolvedWslData = $wslDirRaw
    }
    else {
        $resolvedWslData = Join-Path $BaseDir $wslDirRaw
    }

    # Merge proxy settings (example -> local -> CLI overrides)
    $exProxy  = Get-OptionalProp $exampleCfg "proxy" $null
    $locProxy = Get-OptionalProp $localCfg "proxy" $null

    $proxyEnabled = [bool](Get-OptionalProp $exProxy "enabled" $false)
    if ($null -ne $locProxy -and $null -ne $locProxy.PSObject.Properties["enabled"]) {
        $proxyEnabled = [bool]$locProxy.enabled
    }

    $scheme = [string](Get-OptionalProp $locProxy "scheme" "")
    if ([string]::IsNullOrWhiteSpace($scheme)) {
        $scheme = [string](Get-OptionalProp $exProxy "scheme" "http")
    }

    $pHost = [string](Get-OptionalProp $locProxy "host" "")
    if ([string]::IsNullOrWhiteSpace($pHost)) {
        $pHost = [string](Get-OptionalProp $exProxy "host" "127.0.0.1")
    }

    $pPort = [int](Get-OptionalProp $locProxy "port" 0)
    if ($pPort -le 0) {
        $pPort = [int](Get-OptionalProp $exProxy "port" 10808)
    }

    $noProxyList = [string](Get-OptionalProp $locProxy "noProxy" "")
    if ([string]::IsNullOrWhiteSpace($noProxyList)) {
        $noProxyList = [string](Get-OptionalProp $exProxy "noProxy" "localhost,127.0.0.1,::1")
    }

    if (-not [string]::IsNullOrWhiteSpace($ProxyScheme)) {
        $scheme = $ProxyScheme
        $proxyEnabled = $true
    }
    if (-not [string]::IsNullOrWhiteSpace($ProxyHost)) {
        $pHost = $ProxyHost
        $proxyEnabled = $true
    }
    if ($ProxyPort -gt 0) {
        $pPort = $ProxyPort
        $proxyEnabled = $true
    }

    $proxyUrl = ""
    if (-not $NoProxy) {
        if (-not [string]::IsNullOrWhiteSpace($Proxy)) {
            $proxyUrl = $Proxy
        }
        elseif ($proxyEnabled -and -not [string]::IsNullOrWhiteSpace($pHost) -and $pPort -gt 0) {
            $proxyUrl = $scheme + "://" + $pHost + ":" + $pPort
        }
    }

    # Merge WSL behavior settings
    $exWsl  = Get-OptionalProp $exampleCfg "wsl" $null
    $locWsl = Get-OptionalProp $localCfg "wsl" $null

    $disableGpuInAll = [bool](Get-OptionalProp $exWsl "disableGpuInAll" $true)
    if ($null -ne $locWsl -and $null -ne $locWsl.PSObject.Properties["disableGpuInAll"]) {
        $disableGpuInAll = [bool]$locWsl.disableGpuInAll
    }

    $waitTimeoutSec = [int](Get-OptionalProp $locWsl "windowWaitTimeoutSec" 0)
    if ($waitTimeoutSec -le 0) {
        $waitTimeoutSec = [int](Get-OptionalProp $exWsl "windowWaitTimeoutSec" 20)
    }

    $hideDelaySec = [int](Get-OptionalProp $locWsl "hideDelaySec" -1)
    if ($hideDelaySec -lt 0) {
        $hideDelaySec = [int](Get-OptionalProp $exWsl "hideDelaySec" 3)
    }

    $closeTimeoutMs = [int](Get-OptionalProp $locWsl "gracefulCloseTimeoutMs" 0)
    if ($closeTimeoutMs -le 0) {
        $closeTimeoutMs = [int](Get-OptionalProp $exWsl "gracefulCloseTimeoutMs" 5000)
    }

    return [PSCustomObject]@{
        ExePath                = $resolvedExe
        WslDataDir             = $resolvedWslData
        ProxyUrl               = $proxyUrl
        NoProxyList            = $noProxyList
        DisableGpuInAll        = $disableGpuInAll
        WindowWaitTimeoutSec   = $waitTimeoutSec
        HideDelaySec           = $hideDelaySec
        GracefulCloseTimeoutMs = $closeTimeoutMs
    }
}

function Apply-LauncherProxy {
    param(
        [Parameter(Mandatory = $true)]
        $Context
    )

    if ([string]::IsNullOrWhiteSpace($Context.ProxyUrl)) {
        return @()
    }

    $env:HTTP_PROXY  = $Context.ProxyUrl
    $env:HTTPS_PROXY = $Context.ProxyUrl
    $env:NO_PROXY    = $Context.NoProxyList

    return @("--proxy-server=$($Context.ProxyUrl)")
}

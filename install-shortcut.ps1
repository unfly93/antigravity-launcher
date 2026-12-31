param(
    [string]$Name = "Antigravity-all.lnk",
    [switch]$Desktop,
    [string]$ExePath = ""
)

$baseDir = $PSScriptRoot
. (Join-Path $baseDir "lib\common.ps1")

$ctx = Get-LauncherContext -BaseDir $baseDir -ExePath $ExePath
$startAllScript = Join-Path $baseDir "start-all.ps1"
if (-not (Test-Path -LiteralPath $startAllScript)) {
    Write-Error "start-all.ps1 not found at: $startAllScript"
    exit 1
}

if (-not $Name.EndsWith(".lnk", [System.StringComparison]::OrdinalIgnoreCase)) {
    $Name = "$Name.lnk"
}

$targetDir = if ($Desktop) { [Environment]::GetFolderPath("Desktop") } else { $baseDir }
$shortcutPath = Join-Path $targetDir $Name
$psExe = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"

$wsh = New-Object -ComObject WScript.Shell
$sc = $wsh.CreateShortcut($shortcutPath)
$sc.TargetPath = $psExe
$sc.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$startAllScript`""
$sc.WorkingDirectory = $baseDir
$sc.Description = "Launch Antigravity (Windows + hidden WSL instance)"
if (Test-Path -LiteralPath $ctx.ExePath) {
    $sc.IconLocation = "$($ctx.ExePath),0"
}
$sc.Save()

Write-Output "Created shortcut: $shortcutPath"

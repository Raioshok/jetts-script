# Jetts web launcher. Downloads the latest Jetts release from GitHub, checks it
# against the SHA-256 digest GitHub publishes, and starts it.
#
#   Jetts (opens as Administrator):
#     irm https://github.com/Raioshok/jetts-script/releases/latest/download/launch.ps1 | iex
#
#   Atlas installer, or Jetts without elevation:
#     & ([scriptblock]::Create((irm https://github.com/Raioshok/jetts-script/releases/latest/download/launch.ps1))) -Atlas
#     & ([scriptblock]::Create((irm https://github.com/Raioshok/jetts-script/releases/latest/download/launch.ps1))) -NoElevate
#     & ([scriptblock]::Create((irm https://github.com/Raioshok/jetts-script/releases/latest/download/launch.ps1))) -Atlas -PatchBuild
param(
    [switch]$Atlas,
    [switch]$NoElevate,
    # Anything else is passed to Jetts or the Atlas installer, e.g. -Atlas -PatchBuild
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$PassThru
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$repository = 'Raioshok/jetts-script'
$assetName = if ($Atlas) { 'Install-Atlas.ps1' } else { 'Jetts.ps1' }
$headers = @{ 'User-Agent' = 'JettsLauncher'; 'Accept' = 'application/vnd.github+json' }

Write-Host "Looking up the latest Jetts release..." -ForegroundColor Cyan
$release = Invoke-RestMethod -UseBasicParsing -Headers $headers -Uri "https://api.github.com/repos/$repository/releases/latest"
$asset = @($release.assets | Where-Object { $_.name -eq $assetName }) | Select-Object -First 1
if (-not $asset) { throw "Release $($release.tag_name) has no $assetName." }
$expected = if ($asset.PSObject.Properties['digest'] -and $asset.digest -match '^sha256:([0-9a-f]{64})$') { $Matches[1].ToUpperInvariant() } else { $null }

$folder = Join-Path $env:LOCALAPPDATA ("JettsOptimizer\bin\" + ($release.tag_name -replace '[^\w.-]', '_'))
$path = Join-Path $folder $assetName
$current = if (Test-Path -LiteralPath $path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash } else { $null }
if (-not $current -or ($expected -and $current -ne $expected)) {
    Write-Host "Downloading $assetName $($release.tag_name)..." -ForegroundColor Cyan
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    $partial = "$path.partial"
    Invoke-WebRequest -UseBasicParsing -Headers @{ 'User-Agent' = 'JettsLauncher' } -Uri $asset.browser_download_url -OutFile $partial
    if ($expected) {
        $actual = (Get-FileHash -LiteralPath $partial -Algorithm SHA256).Hash
        if ($actual -ne $expected) { Remove-Item -LiteralPath $partial -Force; throw "Download failed its SHA-256 check (expected $expected, got $actual)." }
    } else {
        Write-Warning 'GitHub did not publish a digest for this file, so it could not be verified.'
    }
    Move-Item -LiteralPath $partial -Destination $path -Force
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if ($Atlas -or $NoElevate -or $isAdmin) {
    # Atlas needs no elevation (AME Wizard asks for it) and runs in this console so you can answer its prompt.
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $path @PassThru
} else {
    Write-Host 'Starting Jetts as Administrator (approve the prompt)...' -ForegroundColor Cyan
    try { Start-Process powershell.exe -Verb RunAs -ArgumentList (@('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$path`"") + @($PassThru | Where-Object { $_ })) }
    catch { Write-Warning 'Elevation was declined; starting without Administrator. System-wide actions will be unavailable.'; & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $path @PassThru }
}

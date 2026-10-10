# Builds, verifies and publishes a Jetts release to GitHub.
#   powershell -NoProfile -File .\tools\release.ps1 -Version 1.0.1            (build and stage only)
#   powershell -NoProfile -File .\tools\release.ps1 -Version 1.0.1 -Publish   (also create the GitHub release)
param(
    [Parameter(Mandatory)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version,
    [switch]$Publish,
    [string]$Notes = ''
)
$ErrorActionPreference = 'Stop'
$root = Resolve-Path (Join-Path $PSScriptRoot '..')
Push-Location $root
try {
    & python .\tools\build_standalone.py
    if ($LASTEXITCODE -ne 0) { throw 'Build failed.' }
    & powershell.exe -NoProfile -File .\tools\verify_catalog.ps1
    if ($LASTEXITCODE -ne 0) { throw 'Catalog verification failed.' }
    foreach ($file in 'Jetts.ps1','Install-Atlas.ps1','launch.ps1') {
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $file), [ref]$null, [ref]$errors)
        if ($errors.Count) { throw "$file has parse errors." }
    }

    $dist = Join-Path $root 'dist'
    if (Test-Path $dist) { Remove-Item $dist -Recurse -Force }
    $stage = New-Item -ItemType Directory -Path (Join-Path $dist 'Jetts') -Force
    Copy-Item Jetts.ps1, Run-Jetts.cmd, Install-Atlas.ps1, Install-Atlas.cmd, README.md, NOTICE.md -Destination $stage
    Copy-Item licenses -Destination $stage -Recurse
    $zip = Join-Path $dist "Jetts-$Version.zip"
    Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip
    $assets = @((Join-Path $root 'Jetts.ps1'), (Join-Path $root 'Install-Atlas.ps1'), (Join-Path $root 'launch.ps1'), (Join-Path $root 'Run-Jetts.cmd'), $zip)
    $sums = foreach ($asset in $assets) { '{0}  {1}' -f (Get-FileHash $asset -Algorithm SHA256).Hash.ToLowerInvariant(), (Split-Path $asset -Leaf) }
    $sumsFile = Join-Path $dist 'SHA256SUMS.txt'
    $sums | Set-Content -Path $sumsFile -Encoding ASCII
    $assets += $sumsFile
    "Staged release $Version in $dist"
    $sums

    if ($Publish) {
        $tag = "v$Version"
        if (-not $Notes) {
            $Notes = @"
**Run Jetts** (PowerShell, opens as Administrator):
``````powershell
irm https://github.com/Raioshok/jetts-script/releases/latest/download/launch.ps1 | iex
``````
Or download **Jetts-$Version.zip**, extract it and double-click **Run-Jetts.cmd**.

**Atlas installer** (picks the right playbook for your Windows build):
``````powershell
& ([scriptblock]::Create((irm https://github.com/Raioshok/jetts-script/releases/latest/download/launch.ps1))) -Atlas
``````
Or double-click **Install-Atlas.cmd** from the zip.

SHA-256 checksums are in SHA256SUMS.txt.
"@
        }
        $notesFile = Join-Path $dist 'notes.md'
        $Notes | Set-Content -Path $notesFile -Encoding UTF8
        & gh release create $tag @assets --title "Jetts $Version" --notes-file $notesFile
        if ($LASTEXITCODE -ne 0) { throw 'gh release create failed.' }
    }
} finally { Pop-Location }

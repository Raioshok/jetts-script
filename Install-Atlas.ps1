# Atlas playbook installer. Detects the Windows build, picks the newest Atlas
# release whose playbook.conf lists that build, downloads the .apbx and AME
# Wizard from their GitHub releases, checks their SHA-256 digests, and opens
# AME Wizard. AME Wizard performs the actual installation interactively.
#
# Standalone:   powershell -NoProfile -ExecutionPolicy Bypass -File .\Install-Atlas.ps1 -PlanOnly
#               powershell -NoProfile -ExecutionPolicy Bypass -File .\Install-Atlas.ps1
# Inside Jetts: .\Jetts.ps1 -Atlas            (plan)
#               .\Jetts.ps1 -Atlas -Execute   (download and open AME Wizard)
#               .\Jetts.ps1 -Atlas -Execute -ArgumentJson '{"PatchBuild":true}'
#
# Builds that no release lists (for example Windows 11 22H2, 22621) are matched
# to a release for the same servicing family (22H2 and 23H2 share one codebase).
# -PatchBuild adds this build to a copy of the playbook's SupportedBuilds, the
# same edit Atlas's own local-build script makes with -Removals WinverRequirement.
# -SimulateBuild 22621 previews the choice for another build without changing anything.
#
# Dot-sourcing this file only defines functions.
param(
    [string]$Version,
    [switch]$IncludePrerelease,
    [switch]$Force,
    [switch]$PlanOnly,
    [string]$DownloadPath = (Join-Path $env:LOCALAPPDATA 'JettsOptimizer\atlas'),
    [switch]$NoLaunch,
    [switch]$PatchBuild,
    [int]$SimulateBuild
)

function Invoke-JettsGitHubApi {
    param([string]$Uri)
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    Invoke-RestMethod -Uri $Uri -UseBasicParsing -Headers @{ 'User-Agent'='JettsOptimizer'; 'Accept'='application/vnd.github+json' } -ErrorAction Stop
}

function Get-JettsWindowsInfo {
    $cv = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $arch = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
    $insider = $null
    $selfHost = 'HKLM:\SOFTWARE\Microsoft\WindowsSelfHost\Applicability'
    if (Test-Path -LiteralPath $selfHost) {
        $applicability = Get-ItemProperty -LiteralPath $selfHost -ErrorAction SilentlyContinue
        if ($applicability -and $applicability.PSObject.Properties['BranchName']) { $insider = [string]$applicability.BranchName }
    }
    $build = [int]$cv.CurrentBuildNumber
    [pscustomobject]@{
        Build = $build
        Ubr = [int]$cv.UBR
        DisplayVersion = if ($cv.PSObject.Properties['DisplayVersion']) { [string]$cv.DisplayVersion } else { [string]$cv.ReleaseId }
        Product = if ($build -ge 22000) { ([string]$cv.ProductName) -replace 'Windows 10', 'Windows 11' } else { [string]$cv.ProductName }
        EditionId = [string]$cv.EditionID
        InstallationType = [string]$cv.InstallationType
        Architecture = $arch
        InsiderBranch = $insider
    }
}

$script:JettsAtlasReleaseCache = @{}

function Get-JettsAtlasReleases {
    param([switch]$IncludePrerelease)
    $cacheKey = [string][bool]$IncludePrerelease
    if ($script:JettsAtlasReleaseCache.ContainsKey($cacheKey)) { return $script:JettsAtlasReleaseCache[$cacheKey] }
    $ProgressPreference = 'SilentlyContinue'
    # Windows PowerShell returns a JSON array as one object; piping unrolls it.
    $releases = @(Invoke-JettsGitHubApi -Uri 'https://api.github.com/repos/Atlas-OS/Atlas/releases?per_page=30' | ForEach-Object { $_ })
    $result = @(foreach ($release in ($releases | Sort-Object { [datetime]$_.published_at } -Descending)) {
        if ($release.draft -or ($release.prerelease -and -not $IncludePrerelease)) { continue }
        $asset = @($release.assets | Where-Object { $_.name -like '*.apbx' } | Select-Object -First 1)
        if (-not $asset) { continue }
        $builds = @(); $xml = $null
        # 0.3 and later keep playbook.conf in src/playbook; 0.1 and 0.2 keep it in src.
        foreach ($confPath in @('src/playbook/playbook.conf', 'src/playbook.conf')) {
            try {
                $conf = Invoke-WebRequest -UseBasicParsing -Uri "https://raw.githubusercontent.com/Atlas-OS/Atlas/$($release.tag_name)/$confPath" -Headers @{ 'User-Agent'='JettsOptimizer' } -ErrorAction Stop
                $xml = [xml]$conf.Content
                break
            } catch { }
        }
        try {
            if (-not $xml) { throw 'playbook.conf not found' }
            $builds = @($xml.SelectNodes('/Playbook/SupportedBuilds/string') | ForEach-Object { [int]$_.InnerText })
            $versionNode = $xml.SelectSingleNode('/Playbook/Version')
            $playbookVersion = if ($versionNode) { $versionNode.InnerText } else { '' }
            $node = $xml.SelectSingleNode('/Playbook/UpgradableFrom')
            $upgradable = if ($node) { $node.InnerText } else { '' }
        } catch { $upgradable = ''; $playbookVersion = '' }
        [pscustomobject]@{
            Tag = [string]$release.tag_name
            Published = [datetime]$release.published_at
            Prerelease = [bool]$release.prerelease
            SupportedBuilds = $builds
            UpgradableFrom = $upgradable
            PlaybookVersion = $playbookVersion
            AssetName = [string]$asset[0].name
            AssetUrl = [string]$asset[0].browser_download_url
            AssetSize = [long]$asset[0].size
            AssetSha256 = if ($asset[0].PSObject.Properties['digest'] -and $asset[0].digest -match '^sha256:([0-9a-f]{64})$') { $Matches[1].ToUpperInvariant() } else { $null }
            ReleaseUrl = [string]$release.html_url
        }
    })
    $script:JettsAtlasReleaseCache[$cacheKey] = $result
    return $result
}

function Get-JettsAmeWizardAsset {
    $release = Invoke-JettsGitHubApi -Uri 'https://api.github.com/repos/Ameliorated-LLC/trusted-uninstaller-cli/releases/latest'
    $asset = @($release.assets | Where-Object { $_.name -like 'AME-*.exe' } | Select-Object -First 1)
    if (-not $asset) { throw 'The latest AME Wizard release has no installer executable.' }
    [pscustomobject]@{
        Tag = [string]$release.tag_name
        AssetName = [string]$asset[0].name
        AssetUrl = [string]$asset[0].browser_download_url
        AssetSize = [long]$asset[0].size
        AssetSha256 = if ($asset[0].PSObject.Properties['digest'] -and $asset[0].digest -match '^sha256:([0-9a-f]{64})$') { $Matches[1].ToUpperInvariant() } else { $null }
    }
}

# Builds that ship as one codebase with enablement packages. A playbook made for
# one build in a family targets the same system files as the others.
$script:JettsBuildFamilies = @(
    [pscustomobject]@{ Name='Windows 10 2004-22H2'; Builds=@(19041,19042,19043,19044,19045); Latest=19045; Update='Install the Windows 10 22H2 enablement package (KB5015684) from Windows Update.' }
    [pscustomobject]@{ Name='Windows 11 22H2/23H2'; Builds=@(22621,22631); Latest=22631; Update='Install the Windows 11 23H2 enablement package (KB5027397): Settings > Windows Update > "Get the latest updates as soon as they are available".' }
    [pscustomobject]@{ Name='Windows 11 24H2/25H2'; Builds=@(26100,26200); Latest=26200; Update='Install the Windows 11 25H2 enablement package from Windows Update.' }
)

function Get-JettsBuildFamily([int]$Build) { $script:JettsBuildFamilies | Where-Object { $_.Builds -contains $Build } | Select-Object -First 1 }

function Get-JettsWindowsName([int]$Build) {
    $names = @{ 17763='Windows 10 1809'; 18362='Windows 10 1903'; 18363='Windows 10 1909'; 19041='Windows 10 2004'; 19042='Windows 10 20H2'; 19043='Windows 10 21H1'; 19044='Windows 10 21H2'; 19045='Windows 10 22H2'; 22000='Windows 11 21H2'; 22621='Windows 11 22H2'; 22631='Windows 11 23H2'; 26100='Windows 11 24H2'; 26200='Windows 11 25H2' }
    if ($names.ContainsKey($Build)) { return $names[$Build] }
    if ($Build -ge 22000) { return "Windows 11 (build $Build)" }
    return "Windows 10 (build $Build)"
}

function Select-JettsAtlasRelease {
    # Returns the release and how it matches: Exact, Family (same servicing branch), or Nearest.
    param([object[]]$Releases, [int]$Build)
    $exact = $Releases | Where-Object { $_.SupportedBuilds -contains $Build } | Select-Object -First 1
    if ($exact) { return [pscustomobject]@{ Release=$exact; Match='Exact'; TargetBuild=$Build } }
    $family = Get-JettsBuildFamily $Build
    if ($family) {
        $sibling = $Releases | Where-Object { @($_.SupportedBuilds | Where-Object { $family.Builds -contains $_ }).Count } | Select-Object -First 1
        if ($sibling) {
            $target = @($sibling.SupportedBuilds | Where-Object { $family.Builds -contains $_ } | Sort-Object -Descending)[0]
            return [pscustomobject]@{ Release=$sibling; Match='Family'; TargetBuild=$target; Family=$family }
        }
    }
    # Different codebase: same Windows generation, closest listed build, newest release on a tie.
    $isWin11 = $Build -ge 22000
    $best = $null; $bestDistance = [int]::MaxValue
    foreach ($release in $Releases) {
        foreach ($candidate in $release.SupportedBuilds) {
            if (($candidate -ge 22000) -ne $isWin11) { continue }
            $distance = [math]::Abs($candidate - $Build)
            if ($distance -lt $bestDistance) { $best = [pscustomobject]@{ Release=$release; Match='Nearest'; TargetBuild=$candidate }; $bestDistance = $distance }
        }
    }
    return $best
}

function Get-JettsInstalledAtlas {
    # AME Wizard records each applied playbook here.
    $root = 'HKLM:\SOFTWARE\AME\Playbooks\Applied'
    if (-not (Test-Path -LiteralPath $root)) { return $null }
    Get-ChildItem -LiteralPath $root | ForEach-Object {
        $name = [string]$_.GetValue('Name'); $version = [string]$_.GetValue('Version')
        if ($name -match 'Atlas') { [pscustomobject]@{ Name=$name; Version=$version; Applied=[string]$_.GetValue('AppliedTimeUTC') } }
    } | Sort-Object Applied -Descending | Select-Object -First 1
}

function Test-JettsPendingReboot {
    (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') -or
    (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')
}

function Get-JettsAtlasPlan {
    param([string]$Version, [switch]$IncludePrerelease, [switch]$PatchBuild, [switch]$Force, [int]$SimulateBuild)
    $os = Get-JettsWindowsInfo
    if ($SimulateBuild) { $os.Build = $SimulateBuild; $os.Ubr = 0; $os.DisplayVersion = '(simulated)'; $os.Product = Get-JettsWindowsName $SimulateBuild }
    $blockers = New-Object System.Collections.Generic.List[string]
    $warnings = New-Object System.Collections.Generic.List[string]

    if ($os.InstallationType -eq 'Server') { $blockers.Add('Windows Server is not supported by Atlas.') }
    if ($os.EditionId -like 'Core*') { $blockers.Add("Windows Home ($($os.EditionId)) is not supported by Atlas. Upgrade to Pro or install a Pro edition.") }
    if ($os.EditionId -match 'EnterpriseS|IoTEnterpriseS') { $blockers.Add('Enterprise LTSC editions are not supported by Atlas.') }
    if ($os.Architecture -notin @('AMD64','ARM64')) { $blockers.Add("A 64-bit Windows install is required; this one is $($os.Architecture).") }
    if ($os.Architecture -eq 'ARM64' -and $os.Build -lt 22000) { $blockers.Add('Atlas supports ARM64 only on Windows 11.') }
    if ($os.InsiderBranch) { $warnings.Add("This PC is enrolled in Windows Insider ($($os.InsiderBranch)); Atlas does not support pre-release builds.") }
    if (Test-JettsPendingReboot) { $warnings.Add('Windows has a pending restart. Restart and finish updates before installing.') }
    try {
        $batteries = @(Get-CimInstance Win32_Battery -ErrorAction Stop)
        if ($batteries.Count -and -not @($batteries | Where-Object { $_.BatteryStatus -in @(2,6,7,8,9) }).Count) { $warnings.Add('Running on battery. Plug in the charger before installing.') }
    } catch { }
    try {
        $av = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction Stop | Where-Object { $_.displayName -notmatch 'Windows Defender|Microsoft Defender' })
        if ($av.Count) { $warnings.Add("Uninstall third-party antivirus first: $(@($av.displayName) -join ', ').") }
    } catch { }
    $installed = Get-JettsInstalledAtlas
    if (-not $installed -and (Test-Path -LiteralPath (Join-Path $env:windir 'AtlasModules'))) { $installed = [pscustomobject]@{ Name='Atlas'; Version='unknown'; Applied='' } }
    if (-not $installed) { $warnings.Add('Atlas expects a fresh Windows install and cannot be uninstalled without reinstalling Windows.') }

    $releases = @(Get-JettsAtlasReleases -IncludePrerelease:$IncludePrerelease)
    if (-not $releases.Count) { throw 'No Atlas releases with a playbook were found on GitHub.' }
    $pool = $releases
    if ($Version) {
        $pool = @($releases | Where-Object { $_.Tag -eq $Version -or $_.Tag -eq "v$Version" })
        if (-not $pool.Count) { throw "Atlas release $Version was not found. Available: $(@($releases.Tag) -join ', ')" }
    }
    $choice = Select-JettsAtlasRelease -Releases $pool -Build $os.Build
    if (-not $choice) { $choice = [pscustomobject]@{ Release=$pool[0]; Match='None'; TargetBuild=0 } }
    $release = $choice.Release
    $windowsName = Get-JettsWindowsName $os.Build
    $needsPatch = $choice.Match -ne 'Exact'
    switch ($choice.Match) {
        'Exact' {
            if (-not $Version -and $release.Tag -ne $releases[0].Tag) {
                $warnings.Add("Atlas $($releases[0].Tag) is newer but does not list build $($os.Build); using $($release.Tag). Updating Windows to $($releases[0].SupportedBuilds -join ' or ') gets the latest Atlas.")
            }
        }
        'Family' {
            $message = "$windowsName (build $($os.Build)) is not listed by any Atlas release, but $($release.Tag) supports $(Get-JettsWindowsName $choice.TargetBuild) ($($choice.TargetBuild)) from the same $($choice.Family.Name) codebase."
            if ($PatchBuild) { $warnings.Add("$message Build $($os.Build) will be added to the playbook's supported builds.") }
            else { $blockers.Add("$message Either update Windows - $($choice.Family.Update) - or rerun with -PatchBuild to add build $($os.Build) to the playbook.") }
        }
        'Nearest' {
            $message = "No Atlas release supports $windowsName (build $($os.Build)) or its servicing family. The closest is $($release.Tag) for build $($choice.TargetBuild), a different codebase; tweaks and package removals may fail."
            if ($PatchBuild -and $Force) { $warnings.Add("$message Patching anyway because -Force was given.") }
            else { $blockers.Add("$message Update Windows to a supported build (recommended), or use -PatchBuild -Force at your own risk.") }
        }
        'None' { $blockers.Add("No Atlas release lists any $(if ($os.Build -ge 22000) { 'Windows 11' } else { 'Windows 10' }) build. Install a supported Windows version.") }
    }
    if ($needsPatch -and $PatchBuild) {
        $warnings.Add('A patched playbook is no longer the official package: its SupportedBuilds and verification product code change, and Atlas support may not help with problems.')
        if (-not (Get-Jetts7Zip)) { $blockers.Add('Patching needs 7-Zip or NanaZip. Install it with: winget install 7zip.7zip') }
    }
    if ($installed) {
        $upgradeFrom = @($release.UpgradableFrom -split '[,; ]+' | Where-Object { $_ })
        if ($installed.Version -eq $release.PlaybookVersion) { $warnings.Add("Atlas $($installed.Version) is already installed; $($release.Tag) would reapply the same version.") }
        elseif ($upgradeFrom -contains $installed.Version) { $warnings.Add("Atlas $($installed.Version) is installed and can be upgraded in place to $($release.Tag).") }
        else { $blockers.Add("Atlas $($installed.Version) is installed and $($release.Tag) cannot upgrade it in place (upgradable from: $(if ($upgradeFrom) { $upgradeFrom -join ', ' } else { 'none' })). Reinstall Windows first.") }
    }
    if (-not $release.AssetSha256) { $warnings.Add("GitHub did not publish a digest for $($release.AssetName); the download cannot be verified.") }

    [pscustomobject]@{
        Windows = "$($os.Product) $($os.DisplayVersion) build $($os.Build).$($os.Ubr) ($($os.EditionId), $($os.Architecture))"
        Build = $os.Build
        InstalledAtlas = if ($installed) { $installed.Version } else { 'none' }
        Release = $release.Tag
        Match = $(if ($needsPatch -and $PatchBuild) { "$($choice.Match) (patched for $($os.Build))" } else { $choice.Match })
        Patch = ($needsPatch -and $PatchBuild)
        Playbook = $release.AssetName
        PlaybookUrl = $release.AssetUrl
        PlaybookSha256 = $release.AssetSha256
        SizeMB = [math]::Round($release.AssetSize / 1MB, 1)
        SupportedBuilds = ($release.SupportedBuilds -join ', ')
        ReleaseNotes = $release.ReleaseUrl
        CanInstall = ($blockers.Count -eq 0)
        Blockers = @($blockers)
        Warnings = @($warnings)
        PlaybookAsset = $release
    }
}

function Save-JettsVerifiedDownload {
    param([string]$Url, [string]$Path, [string]$Sha256)
    if ((Test-Path -LiteralPath $Path) -and $Sha256 -and (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -eq $Sha256) { return $Path }
    New-Item -ItemType Directory -Path (Split-Path -Parent $Path) -Force | Out-Null
    $partial = "$Path.partial"
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $client = New-Object System.Net.WebClient
    $client.Headers.Add('User-Agent', 'JettsOptimizer')
    try { $client.DownloadFile($Url, $partial) } finally { $client.Dispose() }
    if ($Sha256) {
        $actual = (Get-FileHash -LiteralPath $partial -Algorithm SHA256).Hash
        if ($actual -ne $Sha256) { Remove-Item -LiteralPath $partial -Force; throw "SHA-256 mismatch for $(Split-Path -Leaf $Path): expected $Sha256, got $actual." }
    }
    Move-Item -LiteralPath $partial -Destination $Path -Force
    Unblock-File -LiteralPath $Path -ErrorAction SilentlyContinue
    return $Path
}

function Get-Jetts7Zip {
    foreach ($name in @('7z.exe','7zz.exe','NanaZipC.exe')) { $command = Get-Command $name -ErrorAction SilentlyContinue; if ($command) { return $command.Source } }
    foreach ($path in @("$env:ProgramFiles\7-Zip\7z.exe", "${env:ProgramFiles(x86)}\7-Zip\7z.exe")) { if ($path -and (Test-Path -LiteralPath $path)) { return $path } }
    return $null
}

function New-JettsPatchedPlaybook {
    # Copies the verified .apbx and adds Build to playbook.conf's SupportedBuilds.
    # The archive uses Atlas's published password "malte"; 0.5 and later are ZIP,
    # older releases are 7z, so the update keeps whichever format the source uses.
    param([string]$Source, [int]$Build)
    $sevenZip = Get-Jetts7Zip
    if (-not $sevenZip) { throw 'Patching needs 7-Zip or NanaZip. Install it with: winget install 7zip.7zip' }
    $target = [IO.Path]::ChangeExtension($Source, $null).TrimEnd('.') + "-build$Build.apbx"
    $work = Join-Path ([IO.Path]::GetTempPath()) ('jetts-atlas-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $work -Force | Out-Null
    try {
        Copy-Item -LiteralPath $Source -Destination "$target.partial" -Force
        $typeLine = & $sevenZip l -slt -pmalte "$target.partial" | Select-String -Pattern '^Type = (\w+)' | Select-Object -First 1
        $format = if ($typeLine) { $typeLine.Matches[0].Groups[1].Value.ToLowerInvariant() } else { '' }
        if ($format -notin @('zip','7z')) { throw "Unexpected playbook archive format '$format'." }
        & $sevenZip e -y -pmalte "-o$work" "$target.partial" playbook.conf | Out-Null
        $confPath = Join-Path $work 'playbook.conf'
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $confPath)) { throw "Could not read playbook.conf from the playbook (7-Zip exit $LASTEXITCODE)." }
        $lines = [IO.File]::ReadAllLines($confPath)
        $out = New-Object System.Collections.Generic.List[string]
        $added = $false
        foreach ($line in $lines) {
            if ($line -match '<ProductCode>') { continue }  # same as Atlas local builds (-Removals Verification)
            $out.Add($line)
            if (-not $added -and $line -match '^(\s*)<SupportedBuilds>') {
                $out.Add("$($Matches[1])`t<string>$Build</string>")
                $added = $true
            }
        }
        if (-not $added) { throw 'playbook.conf has no SupportedBuilds section to patch.' }
        [IO.File]::WriteAllLines($confPath, $out, (New-Object System.Text.UTF8Encoding($false)))
        Push-Location $work
        try { & $sevenZip u -y "-t$format" -pmalte "$target.partial" playbook.conf | Out-Null } finally { Pop-Location }
        if ($LASTEXITCODE -ne 0) { throw "Could not update the playbook archive (7-Zip exit $LASTEXITCODE)." }
        # Read it back to confirm the archive opens with the password and lists the build.
        Remove-Item -LiteralPath $confPath -Force
        & $sevenZip e -y -pmalte "-o$work" "$target.partial" playbook.conf | Out-Null
        if ($LASTEXITCODE -ne 0 -or -not (Select-String -LiteralPath $confPath -Pattern "<string>$Build</string>" -Quiet)) { throw 'The patched playbook failed verification.' }
        Move-Item -LiteralPath "$target.partial" -Destination $target -Force
        return $target
    } finally {
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath "$target.partial" -Force -ErrorAction SilentlyContinue
    }
}

function Install-JettsAtlas {
    param([string]$Version, [switch]$IncludePrerelease, [switch]$Force, [string]$DownloadPath = (Join-Path $env:LOCALAPPDATA 'JettsOptimizer\atlas'), [switch]$NoLaunch, [switch]$PatchBuild)
    $plan = Get-JettsAtlasPlan -Version $Version -IncludePrerelease:$IncludePrerelease -PatchBuild:$PatchBuild -Force:$Force
    if (-not $plan.CanInstall) { throw ("Atlas cannot be installed on this PC:`n- " + ($plan.Blockers -join "`n- ")) }
    $folder = Join-Path $DownloadPath $plan.Release
    $playbook = Save-JettsVerifiedDownload -Url $plan.PlaybookUrl -Path (Join-Path $folder $plan.Playbook) -Sha256 $plan.PlaybookSha256
    if ($plan.Patch) { $playbook = New-JettsPatchedPlaybook -Source $playbook -Build $plan.Build }
    $ame = Get-JettsAmeWizardAsset
    $wizard = Save-JettsVerifiedDownload -Url $ame.AssetUrl -Path (Join-Path (Join-Path $DownloadPath 'AME Wizard') $ame.AssetName) -Sha256 $ame.AssetSha256
    if (-not $NoLaunch) {
        Start-Process -FilePath $wizard -WorkingDirectory (Split-Path -Parent $wizard)
        Start-Process explorer.exe -ArgumentList "/select,`"$playbook`""
    }
    [pscustomobject]@{
        Id = 'atlas'; Result = 'Downloaded'; Reversible = $false
        Detail = "Atlas $($plan.Release) ($($plan.Match)) playbook: $playbook | AME Wizard $($ame.Tag): $wizard | Drag the .apbx into AME Wizard and follow its steps."
        Warnings = $plan.Warnings
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    $ErrorActionPreference = 'Stop'
    $plan = Get-JettsAtlasPlan -Version $Version -IncludePrerelease:$IncludePrerelease -PatchBuild:$PatchBuild -Force:$Force -SimulateBuild $SimulateBuild
    $plan | Select-Object Windows,InstalledAtlas,Release,Match,Playbook,SizeMB,SupportedBuilds,PlaybookSha256,ReleaseNotes,CanInstall | Format-List
    foreach ($b in $plan.Blockers) { Write-Host "BLOCKER: $b" -ForegroundColor Red }
    foreach ($w in $plan.Warnings) { Write-Host "WARNING: $w" -ForegroundColor Yellow }
    if ($PlanOnly -or $SimulateBuild) { return }
    if (-not $plan.CanInstall) { Write-Host 'Not downloading. Fix the blockers first.' -ForegroundColor Red; return }
    $answer = Read-Host "Download Atlas $($plan.Release) and AME Wizard, then open AME Wizard? Type YES to continue"
    if ($answer -cne 'YES') { Write-Host 'Cancelled.'; return }
    Install-JettsAtlas -Version $plan.Release -IncludePrerelease:$IncludePrerelease -Force:$Force -DownloadPath $DownloadPath -NoLaunch:$NoLaunch -PatchBuild:$PatchBuild | Format-List Result,Detail
}

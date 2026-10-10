# Local adapters for the pinned WinUtil and Sophia sources. This file is
# dot-sourced by Jetts.Core.psm1. Nothing in this file applies changes on import.

function Get-JettsNativeManifest {
    param([ValidateSet('WinUtil','Sophia')][string]$Source)
    if (-not $script:NativeManifests) { $script:NativeManifests = @{} }
    if ($script:NativeManifests.ContainsKey($Source)) { return $script:NativeManifests[$Source] }
    $file = if ($Source -eq 'WinUtil') { 'native-winutil.json' } else { 'native-sophia.json' }
    $path = Join-Path $PSScriptRoot "catalog\$file"
    if (-not (Test-Path -LiteralPath $path)) { throw "Native source package missing: $file" }
    $script:NativeManifests[$Source] = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
    return $script:NativeManifests[$Source]
}

function Get-JettsNativeSourceEntry {
    param([Parameter(Mandatory)][string]$Id)
    if ($Id -match '^jetts:system:.+$') {
        $source = 'WinUtil'
    } elseif ($Id -match '^jetts:settings:.+$') {
        $source = 'Sophia'
    } else { throw "Not a native source action: $Id" }
    $entry = Get-JettsNativeManifest -Source $source | Select-Object -ExpandProperty entries | Where-Object jettsId -eq $Id | Select-Object -First 1
    if (-not $entry) { throw "Native source action missing: $Id" }
    return $entry
}

function Get-JettsNativeRisk {
    param([string]$Source, [string]$Name)
    if ($Source -eq 'WinUtil') {
        if ($Name -match 'DisableBitLocker|RemoveEdge|RemoveOneDrive|DisableIPv6|WindowsAI|Telemetry|Services|DiskCleanup|DeleteTempFiles|BlockAdobeNet|DisableStoreSearch|ReservedStorage|RemoveHomeAndGallery|DisableBGapps|DisableExplorerAutoDiscovery|DisableWarningForUnsignedRdp|RazerBlock|LogiBlock|WPBT|S3Sleep|StandbyFix') { return 'High' }
        if ($Name -match 'Hiber|Location|Teredo|RevertStartMenu|RightClickMenu|DisableNotifications|DisableLockscreen|PreventDeviceMetadata|Ultimate|UltPerf|changedns') { return 'Medium' }
        return 'Low'
    }
    if ($Name -match 'AdminApprovalMode|DiagTrack|DiagnosticDataLevel|ScheduledTasks|Uninstall|OneDrive|WindowsAI|WindowsFeatures|WindowsCapabilities|WindowsSandbox|NetworkProtection|Defender|ReservedStorage|SoftwareDistribution|TempTask|CleanupTask|PowerPlan|Hibernation|DeliveryOptimization|Set-Association|Install-WSL|RegistryBackup|InputMethod|Set-UserShellFolderLocation|WinPrtScrFolder|SaveZoneInformation|AppsSmartScreen|LocalSecurityAuthority|PUAppsDetection') { return 'High' }
    if ($Name -match 'Install-|Remove|Disable|StorageSense|DNSoverHTTPS|NetworkAdapters|GPUScheduling|Autoplay|UpdateMicrosoftProducts|ActiveHours') { return 'Medium' }
    return 'Low'
}

function Get-JettsAdvancedCatalog {
    $catalogPath = Join-Path $PSScriptRoot 'catalog\actions.json'
    $metadata = (Get-Content -LiteralPath $catalogPath -Raw -Encoding UTF8 | ConvertFrom-Json).actions
    $lookup = @{}
    foreach ($row in $metadata) { $lookup[[string]$row.id] = $row }
    foreach ($source in @('WinUtil','Sophia')) {
        $manifest = Get-JettsNativeManifest -Source $source
        foreach ($entry in $manifest.entries) {
            $id = [string]$entry.jettsId
            $meta = $lookup[$id]
            if (-not $meta) { throw "Action metadata missing: $id" }
            $risk = Get-JettsNativeRisk -Source $source -Name $entry.id
            $description = [string]$meta.description
            $detail = if ($source -eq 'Sophia') {
                if ($entry.requiresArguments) { "Requires parameters as JSON. $description" }
                else { "Setting: $description" }
            } else {
                $regCount = @($entry.registry | Where-Object { $_ }).Count
                $serviceCount = @($entry.service | Where-Object { $_ }).Count
                $scriptCount = @($entry.invokeScript | Where-Object { $_ }).Count
                if ($entry.id -in @('WPFToggleDarkMode','WPFToggleShowExt','WPFToggleHiddenFiles','WPFToggleStartMenuRecommendations','WPFToggleTaskbarAlignment')) { $scriptCount = 0 }
                if ($regCount + $serviceCount + $scriptCount -eq 0) { $description }
                else { "$regCount registry, $serviceCount service, $scriptCount script step(s). $description" }
            }
            [pscustomobject]@{
                Id=$id; Name=$meta.name; Category=$meta.category; Risk=$risk;
                Admin=$true; Kind="${source}Native"; Detail=$detail; Path=''; Value=''; Data=0; Type=''; Target=$entry.id;
                Source='Jetts'; Entries=@(); Refresh=''
            }
        }
    }
}

function Get-JettsNativeState {
    param([object]$Item)
    if ($Item.Kind -eq 'SophiaNative') {
        $entry = Get-JettsNativeSourceEntry -Id $Item.Id
        if ($entry.requiresArguments) { return 'Needs input' }
    }
    return 'Ready to preview'
}

function Get-JettsRegistrySnapshot {
    param([object]$Entry)
    $exists = Test-Path -LiteralPath $Entry.Path
    $valueExists = $false; $oldValue = $null; $oldType = $null
    if ($exists) {
        $key = Get-Item -LiteralPath $Entry.Path
        $valueExists = $key.GetValueNames() -contains [string]$Entry.Name
        if ($valueExists) {
            $oldValue = $key.GetValue([string]$Entry.Name)
            $oldType = [string]$key.GetValueKind([string]$Entry.Name)
        }
    }
    return [pscustomobject]@{ Path=$Entry.Path; Name=$Entry.Name; KeyExisted=$exists; ValueExisted=$valueExists; OldValue=$oldValue; OldType=$oldType }
}

function Set-JettsSourceRegistry {
    param([object]$Entry, [ValidateSet('Apply','Reset')][string]$Variant)
    $desired = if ($Variant -eq 'Reset') {
        if ($Entry.PSObject.Properties['OriginalValue']) { $Entry.OriginalValue } else { $null }
    } else { $Entry.Value }
    if ($null -eq $desired) { $desired = '<RemoveEntry>' }
    if ([string]$desired -eq '<RemoveEntry>') {
        if (Test-Path -LiteralPath $Entry.Path) { Remove-ItemProperty -LiteralPath $Entry.Path -Name $Entry.Name -ErrorAction SilentlyContinue }
        return
    }
    if (-not (Test-Path -LiteralPath $Entry.Path)) { New-Item -Path $Entry.Path -Force | Out-Null }
    $value = switch ($Entry.Type) {
        'DWord' { [int]$desired }
        'QWord' { [long]$desired }
        default { [string]$desired }
    }
    New-ItemProperty -LiteralPath $Entry.Path -Name $Entry.Name -PropertyType $Entry.Type -Value $value -Force | Out-Null
}

function Invoke-JettsExplorerUpdate {
    param([string]$Action)
    # The matching upstream scripts use this helper after changing Explorer settings.
    Restart-JettsExplorer
}

function Invoke-JettsSourceScript {
    param([object[]]$Scripts)
    foreach ($code in $Scripts) {
        if (-not [string]::IsNullOrWhiteSpace([string]$code)) {
            & ([scriptblock]::Create([string]$code))
        }
    }
}

function Save-JettsNativeBackup {
    param([object]$Record)
    $folder = Join-Path $env:LOCALAPPDATA 'JettsOptimizer\backups'
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    $file = Join-Path $folder ((Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '-' + [guid]::NewGuid().ToString('N').Substring(0,8) + '.json')
    $Record | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $file -Encoding UTF8
    return $file
}

function Invoke-JettsWinUtilNative {
    param([string]$Id, [ValidateSet('Apply','Reset')][string]$Variant, [string]$ArgumentJson)
    $entry = Get-JettsNativeSourceEntry -Id $Id
    $reg = @($entry.registry | Where-Object { $_ })
    $services = @($entry.service | Where-Object { $_ })
    $scripts = if ($Variant -eq 'Reset') { @($entry.undoScript | Where-Object { $_ }) } else { @($entry.invokeScript | Where-Object { $_ }) }
    if ($entry.id -in @('WPFToggleDarkMode','WPFToggleShowExt','WPFToggleHiddenFiles','WPFToggleStartMenuRecommendations','WPFToggleTaskbarAlignment')) {
        # Their script steps only refresh Explorer or depend on WinUtil's WPF state.
        $scripts = @()
    }
    $backupFile = $null
    if ($reg.Count -or $services.Count) {
        $regBefore = @($reg | ForEach-Object { Get-JettsRegistrySnapshot -Entry $_ })
        $serviceBefore = @(foreach ($service in $services) {
            $current = Get-Service -Name $service.Name -ErrorAction SilentlyContinue
            if ($current) { [pscustomobject]@{ Name=$service.Name; StartType=[string]$current.StartType } }
        })
        $backupFile = Save-JettsNativeBackup ([pscustomobject]@{
            Id=$Id; Kind='WinUtilNative'; Timestamp=(Get-Date).ToString('o'); RegistryBefore=$regBefore;
            ServicesBefore=$serviceBefore; PartialUndo=($scripts.Count -gt 0); Undone=$false
        })
    }
    foreach ($item in $reg) { Set-JettsSourceRegistry -Entry $item -Variant $Variant }
    foreach ($service in $services) {
        $current = Get-Service -Name $service.Name -ErrorAction SilentlyContinue
        if (-not $current) { continue }
        $startup = if ($Variant -eq 'Reset') { $service.OriginalType } else { $service.StartupType }
        Set-Service -Name $service.Name -StartupType $startup -ErrorAction Stop
    }
    if ($scripts.Count) { Invoke-JettsSourceScript -Scripts $scripts }
    if (-not $reg.Count -and -not $services.Count -and -not $scripts.Count) {
        switch ($entry.id) {
            'WPFOOSUbutton' { Start-Process 'ms-settings:privacy'; return [pscustomobject]@{ Id=$Id; Result='Opened'; Detail='Windows privacy settings'; Reversible=$false } }
            'WPFchangedns' { $backupFile = Invoke-JettsNativeDns -Id $Id -ArgumentJson $ArgumentJson }
            'WPFAddUltPerf' { return Invoke-JettsAddUltimatePlan -Id $Id }
            'WPFRemoveUltPerf' { return Invoke-JettsRemoveUltimatePlan -Id $Id -ArgumentJson $ArgumentJson }
            default { throw "No implementation for $Id" }
        }
    }
    $detail = if ($backupFile) { "Backup: $backupFile" } else { 'No automatic undo for this action.' }
    return [pscustomobject]@{ Id=$Id; Result='Applied'; Detail=$detail; Reversible=($backupFile -and -not $scripts.Count) }
}

function ConvertFrom-JettsArgumentJson {
    param([string]$ArgumentJson)
    if ([string]::IsNullOrWhiteSpace($ArgumentJson)) { return @{} }
    $value = ConvertFrom-Json -InputObject $ArgumentJson -ErrorAction Stop
    if ($value -isnot [pscustomobject]) { throw 'Arguments must be a JSON object, for example {"Enable":true}.' }
    $result = @{}
    foreach ($property in $value.PSObject.Properties) {
        if ($property.Name -notmatch '^[A-Za-z][A-Za-z0-9_]*$') { throw "Invalid parameter name: $($property.Name)" }
        $result[$property.Name] = $property.Value
    }
    return $result
}

function Invoke-JettsNativeDns {
    param([string]$Id, [string]$ArgumentJson)
    $parameters = ConvertFrom-JettsArgumentJson -ArgumentJson $ArgumentJson
    $provider = if ($parameters.ContainsKey('Provider')) { [string]$parameters.Provider } else { 'Cloudflare' }
    $servers = switch ($provider) {
        'Cloudflare' { @('1.1.1.1','1.0.0.1') }
        'Quad9' { @('9.9.9.9','149.112.112.112') }
        'Google' { @('8.8.8.8','8.8.4.4') }
        default { throw 'Provider must be Cloudflare, Quad9, or Google.' }
    }
    $adapters = @(Get-NetAdapter -Physical | Where-Object Status -eq 'Up')
    if (-not $adapters.Count) { throw 'No active physical adapter found.' }
    $before = @(foreach ($adapter in $adapters) {
        $dns = Get-DnsClientServerAddress -InterfaceIndex $adapter.ifIndex -AddressFamily IPv4
        [pscustomobject]@{ InterfaceIndex=$adapter.ifIndex; Addresses=@($dns.ServerAddresses) }
    })
    $backup = Save-JettsNativeBackup ([pscustomobject]@{ Id=$Id; Kind='DnsNative'; Timestamp=(Get-Date).ToString('o'); DnsBefore=$before; Undone=$false })
    foreach ($adapter in $adapters) { Set-DnsClientServerAddress -InterfaceIndex $adapter.ifIndex -ServerAddresses $servers -ErrorAction Stop }
    return $backup
}

function Get-JettsActivePowerGuid {
    $output = & powercfg.exe /getactivescheme 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0 -or $output -notmatch '[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}') { throw 'Could not read active power plan.' }
    return $Matches[0]
}

function Invoke-JettsAddUltimatePlan {
    param([string]$Id)
    $oldGuid = Get-JettsActivePowerGuid
    $output = & powercfg.exe /duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0 -or $output -notmatch '[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}') { throw 'Could not create Ultimate Performance plan.' }
    $newGuid = $Matches[0]
    $backup = Save-JettsNativeBackup ([pscustomobject]@{ Id=$Id; Kind='UltimateAdd'; Timestamp=(Get-Date).ToString('o'); OldGuid=$oldGuid; NewGuid=$newGuid; Undone=$false })
    & powercfg.exe /setactive $newGuid | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Could not activate Ultimate Performance plan.' }
    return [pscustomobject]@{ Id=$Id; Result='Applied'; Detail="Backup: $backup"; Reversible=$true }
}

function Invoke-JettsRemoveUltimatePlan {
    param([string]$Id, [string]$ArgumentJson)
    $parameters = ConvertFrom-JettsArgumentJson -ArgumentJson $ArgumentJson
    $guids = @()
    if ($parameters.ContainsKey('Guid')) {
        if ([string]$parameters.Guid -notmatch '^[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$') { throw 'Guid must be a power plan GUID.' }
        $guids = @([string]$parameters.Guid)
    } else {
        $output = & powercfg.exe /list 2>&1 | Out-String
        $matches = [regex]::Matches($output, '(?im)^.*?([0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}).*(?:Ultimate Performance|Desempenho M[aá]ximo).*$')
        $guids = @($matches | ForEach-Object { $_.Groups[1].Value })
    }
    if (-not $guids.Count) { throw 'No Ultimate Performance plan found. Supply -ArgumentJson with a Guid if Windows displays a localized name.' }
    $oldGuid = Get-JettsActivePowerGuid
    $folder = Join-Path $env:LOCALAPPDATA 'JettsOptimizer\backups'
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    $exports = @(foreach ($guid in $guids) {
        $file = Join-Path $folder ("power-$guid-$([guid]::NewGuid().ToString('N').Substring(0,8)).pow")
        & powercfg.exe /export $file $guid | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Could not export plan $guid" }
        [pscustomobject]@{ Guid=$guid; File=$file }
    })
    $backup = Save-JettsNativeBackup ([pscustomobject]@{ Id=$Id; Kind='UltimateRemove'; Timestamp=(Get-Date).ToString('o'); OldGuid=$oldGuid; Exports=$exports; Undone=$false })
    if ($guids -contains $oldGuid) {
        & powercfg.exe /setactive SCHEME_BALANCED | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Could not switch from the active plan.' }
    }
    foreach ($guid in $guids) {
        & powercfg.exe /delete $guid | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Could not delete plan $guid" }
    }
    return [pscustomobject]@{ Id=$Id; Result='Applied'; Detail="Backup: $backup"; Reversible=$true }
}

function Import-JettsSophia {
    $moduleRoot = Join-Path $PSScriptRoot 'vendor\sophia\Module'
    $manifest = Join-Path $moduleRoot 'Manifest\SophiaScript.psd1'
    if (-not (Test-Path -LiteralPath $manifest)) { throw 'Vendored Sophia module is missing.' }
    Import-Module $manifest -Force -ErrorAction Stop
    Import-LocalizedData -BindingVariable Global:Localization -UICulture en-US -BaseDirectory (Join-Path $moduleRoot 'Localizations') -FileName Sophia -ErrorAction Stop
    & (Get-Module SophiaScript) {
        param($privateRoot)
        Get-ChildItem -LiteralPath $privateRoot -Filter '*.ps1' |
            Where-Object Name -NotIn @('InitialActions.ps1','PostActions.ps1','Add-Policy.ps1','Remove-Policy.ps1') |
            ForEach-Object { . $_.FullName }
        # The public functions write their policy registry values directly. Their
        # private helpers only stage LGPO.txt for Sophia's full-suite PostActions,
        # which requires an unbundled LGPO.exe and changes unrelated UI state.
        # Keep these calls local and inert when running one function at a time.
        Set-Item -Path Function:script:Add-Policy -Value { param($Scope, $Path, $Name, $Type, $Value) }
        Set-Item -Path Function:script:Remove-Policy -Value { param($Scope, $Path, $Name) }
    } (Join-Path $moduleRoot 'Private')
    # Get-Hash is the one private helper declared without Global: in upstream.
    # Make it available to the module's exported association functions.
    . (Join-Path $moduleRoot 'Private\Get-Hash.ps1')
    Set-Item -Path Function:\global:Get-Hash -Value (Get-Command Get-Hash).ScriptBlock
}

function Assert-JettsSophiaInvocation {
    param([string]$ExpectedName, [string]$Invocation)
    $tokens=$null; $errors=$null
    $ast=[System.Management.Automation.Language.Parser]::ParseInput($Invocation,[ref]$tokens,[ref]$errors)
    if ($errors.Count -or $ast.EndBlock.Statements.Count -ne 1) { throw 'The packaged Sophia invocation is invalid.' }
    $statement = $ast.EndBlock.Statements[0]
    if ($statement -isnot [System.Management.Automation.Language.PipelineAst] -or $statement.PipelineElements.Count -ne 1) { throw 'Only one Sophia command may run.' }
    $command = $statement.PipelineElements[0]
    if ($command -isnot [System.Management.Automation.Language.CommandAst] -or $command.GetCommandName() -ne $ExpectedName -or $command.Redirections.Count) { throw 'Sophia invocation does not match its action ID.' }
}

function Invoke-JettsSophiaNative {
    param([string]$Id, [string]$ArgumentJson, [ValidateSet('Apply','Reset')][string]$Variant='Apply')
    $entry = Get-JettsNativeSourceEntry -Id $Id
    if ($Variant -eq 'Reset' -and -not $ArgumentJson) { throw 'Sophia reset needs explicit parameters as -ArgumentJson; the default invocation may not restore your previous values.' }
    $os = Get-CimInstance Win32_OperatingSystem
    if ([int]$os.BuildNumber -lt 26200) { throw 'This setting requires Windows 11 25H2 or newer.' }
    Import-JettsSophia
    $command = Get-Command -Module SophiaScript -Name $entry.id -ErrorAction Stop
    if ($ArgumentJson) {
        $arguments = ConvertFrom-JettsArgumentJson -ArgumentJson $ArgumentJson
        & $command @arguments
    } elseif ($entry.defaultInvocation) {
        Assert-JettsSophiaInvocation -ExpectedName $entry.id -Invocation $entry.defaultInvocation
        & ([scriptblock]::Create([string]$entry.defaultInvocation))
    } else { throw "This action needs parameters. Pass -ArgumentJson with a JSON object." }
    return [pscustomobject]@{ Id=$Id; Result='Executed'; Detail='Action completed. Policy registry values were changed directly; the Group Policy editor database was not synchronized. No exact automatic undo.'; Reversible=$false }
}

function Undo-JettsNativeRecord {
    param([object]$Record)
    switch ($Record.Kind) {
        'WinUtilNative' {
            foreach ($item in @($Record.RegistryBefore)) {
                if ($item.ValueExisted) {
                    if (-not (Test-Path -LiteralPath $item.Path)) { New-Item -Path $item.Path -Force | Out-Null }
                    New-ItemProperty -LiteralPath $item.Path -Name $item.Name -PropertyType $item.OldType -Value $item.OldValue -Force | Out-Null
                } elseif (Test-Path -LiteralPath $item.Path) {
                    Remove-ItemProperty -LiteralPath $item.Path -Name $item.Name -ErrorAction SilentlyContinue
                }
            }
            foreach ($service in @($Record.ServicesBefore)) { Set-Service -Name $service.Name -StartupType $service.StartType -ErrorAction Stop }
            if ($Record.PartialUndo) { return 'Registry and service settings restored. Script effects may remain.' }
            return 'Registry and service settings restored.'
        }
        'DnsNative' {
            foreach ($dns in @($Record.DnsBefore)) {
                if (@($dns.Addresses).Count) { Set-DnsClientServerAddress -InterfaceIndex $dns.InterfaceIndex -ServerAddresses @($dns.Addresses) -ErrorAction Stop }
                else { Set-DnsClientServerAddress -InterfaceIndex $dns.InterfaceIndex -ResetServerAddresses -ErrorAction Stop }
            }
            return 'DNS server addresses restored.'
        }
        'UltimateAdd' {
            & powercfg.exe /setactive $Record.OldGuid | Out-Null
            if ($LASTEXITCODE -ne 0) { throw 'Could not restore previous power plan.' }
            & powercfg.exe /delete $Record.NewGuid | Out-Null
            if ($LASTEXITCODE -ne 0) { throw 'Could not remove added Ultimate Performance plan.' }
            return 'Previous power plan restored and created plan removed.'
        }
        'UltimateRemove' {
            foreach ($export in @($Record.Exports)) {
                & powercfg.exe /import $export.File $export.Guid | Out-Null
                if ($LASTEXITCODE -ne 0) { throw "Could not import plan $($export.Guid)" }
            }
            & powercfg.exe /setactive $Record.OldGuid | Out-Null
            if ($LASTEXITCODE -ne 0) { throw 'Could not restore previous active plan.' }
            return 'Deleted plans and prior active plan restored.'
        }
        default { throw "Unsupported native backup kind: $($Record.Kind)" }
    }
}

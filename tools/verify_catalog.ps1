$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..\Jetts.Core.psm1') -Force

$native = @(Get-JettsCatalog)
$actions = @((Get-Content (Join-Path $PSScriptRoot '..\catalog\actions.json') -Raw -Encoding UTF8 | ConvertFrom-Json).actions)
$builtInCount = @($native | Where-Object Kind -notin @('WinUtilNative','SophiaNative')).Count
if ($native.Count -ne 297 -or $builtInCount -ne 110) { throw "Expected 297 callable actions (110 built in); got $($native.Count) ($builtInCount built in)." }
foreach ($item in ($native | Where-Object Kind -eq Registry)) {
    if (-not @($item.Entries).Count) { throw "Registry action has no entries: $($item.Id)" }
    foreach ($entry in $item.Entries) {
        if ($null -eq $entry.Default) { throw "Registry action has no reset default: $($item.Id)" }
        if ($entry.Path -notmatch '^HK(CU|LM):\\') { throw "Unexpected registry hive: $($item.Id)" }
    }
    if ($item.Path -like 'HKLM:*' -and -not $item.Admin) { throw "HKLM action must require admin: $($item.Id)" }
}
foreach ($item in ($native | Where-Object Kind -notin @('WinUtilNative','SophiaNative'))) {
    $null = Get-JettsState -Id $item.Id
    $null = Invoke-JettsAction -Id $item.Id
    $null = Invoke-JettsAction -Id $item.Id -Variant Reset
}
if ($actions.Count -ne 187) { throw "Expected 187 packaged actions; got $($actions.Count)." }
if (@($native | Where-Object Kind -eq WinUtilNative).Count -ne 67) { throw 'WinUtil action count changed.' }
if (@($native | Where-Object Kind -eq SophiaNative).Count -ne 120) { throw 'Sophia action count changed.' }
if (@($native.Id | Sort-Object -Unique).Count -ne $native.Count) { throw 'Duplicate native action ID.' }
$nativeIds = @($native.Id)
foreach ($entry in $actions) {
    if ($nativeIds -notcontains $entry.id) { throw "Unknown Jetts action: $($entry.id)" }
    if ($entry.id -notmatch '^jetts:(system|settings):') { throw "Unbranded action ID: $($entry.id)" }
}
if (@($native | Where-Object { $_.Name -match 'WinUtil|Sophia|Bloatynosy|Titus' -or $_.Detail -match 'WinUtil|Sophia|Bloatynosy|Titus' }).Count) { throw 'Product catalog contains an upstream product name.' }

foreach ($item in ($native | Where-Object Kind -in @('WinUtilNative','SophiaNative'))) {
    $null = Get-JettsState -Id $item.Id
    $null = Invoke-JettsAction -Id $item.Id
}

$workspaceRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
& (Get-Module Jetts.Core) {
    param($root)
    $manifest = Get-JettsNativeManifest -Source Sophia
    foreach ($entry in $manifest.entries) {
        if ($entry.defaultInvocation) { Assert-JettsSophiaInvocation -ExpectedName $entry.id -Invocation $entry.defaultInvocation }
    }
    foreach ($file in $manifest.vendoredFiles) {
        $path = Join-Path $root ("vendor\sophia\" + $file.path.Replace('/','\'))
        if (-not (Test-Path -LiteralPath $path)) { throw "Missing vendored Sophia file: $($file.path)" }
        if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $file.sha256) { throw "Vendored Sophia file changed: $($file.path)" }
    }
    Import-JettsSophia | Out-Null
    foreach ($entry in $manifest.entries) {
        if (-not (Get-Command -Module SophiaScript -Name $entry.id -ErrorAction SilentlyContinue)) { throw "Sophia function not exported: $($entry.id)" }
    }
    & (Get-Module SophiaScript) {
        foreach ($helper in @('Add-Policy','Remove-Policy')) {
            if (-not (Get-Command $helper -ErrorAction SilentlyContinue)) { throw "Policy adapter missing: $helper" }
        }
    }
} $workspaceRoot

# Memory part-number decoder: rated speed from common kits, $null for unknown parts.
$ramCases = @{ 'F4-3200C16D-32GVK'=3200; 'F5-6000J3038F16GX2'=6000; 'CMK32GX4M2E3200C16'=3200; 'CMH32GX5M2B6000C30'=6000; 'KF432C16BB/16'=3200; 'HX426C19S8/16'=2666; 'KF560C36BBE-16'=6000; 'BL2K16G32C16U4B'=3200; 'CP2K16G60C30U5B'=6000; 'TF3D416G3200HC16F'=3200; 'M378A1K43EB2-CWE'=$null }
foreach ($case in $ramCases.GetEnumerator()) {
    $got = & (Get-Module Jetts.Core) { param($p) Get-JettsRamRating $p } $case.Key
    if ($got -ne $case.Value) { throw "RAM rating for $($case.Key): expected $($case.Value), got $got" }
}

"Verified $($native.Count) Jetts actions ($builtInCount built in), 187 embedded actions, and their packaged functions."

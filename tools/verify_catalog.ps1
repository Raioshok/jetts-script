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

# Memory part-number decoder: rated speed and CAS latency from common kits, $null for unknown parts.
$ramCases = @{ 'F4-3200C16D-32GVK'='3200/16'; 'F5-6000J3038F16GX2'='6000/30'; 'CMK32GX4M2E3200C16'='3200/16'; 'CMH32GX5M2B6000C30'='6000/30'; 'KF432C16BB/16'='3200/16'; 'HX426C19S8/16'='2666/19'; 'KF560C36BBE-16'='6000/36'; 'BL2K16G32C16U4B'='3200/16'; 'CP2K16G60C30U5B'='6000/30'; 'TF3D416G3200HC16F'='3200/16'; 'M378A1K43EB2-CWE'='' }
$core = Get-Module Jetts.Core
foreach ($case in $ramCases.GetEnumerator()) {
    $kit = & $core { param($p) Get-JettsRamKit $p } $case.Key
    $got = if ($kit) { "$($kit.Speed)/$($kit.CL)" } else { '' }
    if ($got -ne $case.Value) { throw "RAM kit for $($case.Key): expected '$($case.Value)', got '$got'" }
}

# BIOS guide: sample PCs must get the right stages and values.
function New-TestFacts($cpu, $memType, $speed, $parts, $gpu, $bar, $laptop=$false) {
    [pscustomobject]@{ Maker='Gigabyte Technology Co., Ltd.'; Board='B550M AORUS ELITE'; Laptop=$laptop; BiosVersion='F1'; BiosDate=(Get-Date).AddMonths(-3); BiosAgeMonths=3
        CpuName=$cpu; CpuVendor=$(if ($cpu -match 'AMD') { 'AMD' } else { 'Intel' }); Cores=8; Microcode=$null; MemType=$memType; MemSpeed=$speed; MemGb=32
        Sticks=@($parts | ForEach-Object { $k = & $core { param($p) Get-JettsRamKit $p } $_; [pscustomobject]@{ Part=$_; Speed=$(if ($k) { $k.Speed }); CL=$(if ($k) { $k.CL }) } })
        Gpus=@([pscustomobject]@{ Name=$gpu; BarMb=$bar; BarState=$(if ($bar -gt 256) { 'on' } else { 'off' }) }); Uefi=$true; SecureBoot=$true; Virtualization=$true; Oem=@() }
}
$guideCases = @(
    @{ Facts=(New-TestFacts 'AMD Ryzen 7 5700X 8-Core Processor' 'DDR4' 3200 @('HX426C19S8/16','KF432C16BB/16') 'NVIDIA GeForce RTX 3060' 256); Must=@('PPT','110 W','1600 MHz','CAS Latency','19','Resizable BAR','Faster memory'); MustNot=@('Update the BIOS') }
    @{ Facts=(New-TestFacts 'AMD Ryzen 7 7800X3D 8-Core Processor' 'DDR5' 4800 @('F5-6000J3038F16GX2','F5-6000J3038F16GX2') 'NVIDIA GeForce RTX 4070' 12288); Must=@('EXPO','Profile 1','UCLK=MEMCLK','2000 MHz','Curve Optimizer','10-20%'); MustNot=@('110 W','Resizable BAR (0-10%') }
    @{ Facts=(New-TestFacts 'Intel(R) Core(TM) i7-14700K' 'DDR5' 6000 @('CMH32GX5M2B6000C30') 'AMD Radeon RX 7800 XT' 16384); Must=@('Intel Default Settings','Update the BIOS','Smart Access Memory'); MustNot=@('PBO') }
    @{ Facts=(New-TestFacts 'AMD Ryzen 7 7840HS' 'DDR5' 5600 @('SAMSUNG') 'NVIDIA GeForce RTX 4060 Laptop GPU' 256 $true); Must=@('Laptop'); MustNot=@('Stage 1') }
)
foreach ($case in $guideCases) {
    $text = (& $core { param($f) Get-JettsBiosGuide -Facts $f } $case.Facts | ForEach-Object { $_.Title; $_.Lines }) -join "`n"
    foreach ($m in $case.Must) { if ($text -notlike "*$m*") { throw "BIOS guide for $($case.Facts.CpuName) lacks '$m'." } }
    foreach ($m in $case.MustNot) { if ($text -like "*$m*") { throw "BIOS guide for $($case.Facts.CpuName) should not contain '$m'." } }
}

"Verified $($native.Count) Jetts actions ($builtInCount built in), 187 embedded actions, and their packaged functions."

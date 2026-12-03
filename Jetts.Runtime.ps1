param(
    [switch]$List,
    [string[]]$Plan,
    [string[]]$Apply,
    [switch]$Undo,
    [string]$UndoFile,
    [switch]$History,
    [switch]$Gui,
    [ValidateSet('Balanced','Performance','QualityOfLife')][string]$Preset,
    [switch]$RunPreset,
    [string]$SelectionFile,
    [switch]$Execute,
    [switch]$Elevate,
    [switch]$Atlas,
    [ValidateSet('Apply','Reset')][string]$Variant='Apply',
    [string]$ArgumentJson
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Jetts.Core.psm1') -Force

$script:Presets = @{
    Balanced = @('transparency','tips','suggestions','tailored')
    Performance = @('transparency','animations','taskbar-animations','tips','suggestions','tailored','high-performance','startup-delay','windowed-games','power-throttling','menu-delay','mouse-hover-time','disable-fth')
    QualityOfLife = @('file-extensions','explorer-thispc','end-task','classic-context-menu','clipboard-history','title-full-path','alt-tab-tabs','snap-flyout','web-search','lockscreen-tips')
}

function Split-JettsIds([string[]]$Ids) { @($Ids | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }

function Read-JettsSelection([string]$Path) {
    $data = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    $ids = if ($data.PSObject.Properties['ids']) { @($data.ids) } else { @($data) }
    $variant = if ($data.PSObject.Properties['variant'] -and $data.variant -in @('Apply','Reset')) { [string]$data.variant } else { 'Apply' }
    $arguments = @{}
    if ($data.PSObject.Properties['arguments'] -and $data.arguments) { foreach ($p in $data.arguments.PSObject.Properties) { $arguments[$p.Name] = ($p.Value | ConvertTo-Json -Compress -Depth 5) } }
    [pscustomobject]@{ Ids=@($ids | ForEach-Object { [string]$_ }); Variant=$variant; Arguments=$arguments }
}

function Write-JettsRefreshHint([object[]]$Results) {
    $needs = @($Results | Where-Object { $_ -and $_.PSObject.Properties['Refresh'] -and $_.Refresh } | ForEach-Object { $_.Refresh } | Select-Object -Unique)
    if ($needs -contains 'Explorer') { Write-Host 'Some changes need an Explorer restart: .\Jetts.ps1 -Apply restart-explorer' -ForegroundColor Yellow }
    if ($needs -contains 'SignOut') { Write-Host 'Some changes take effect after you sign out.' -ForegroundColor Yellow }
    if ($needs -contains 'Restart') { Write-Host 'Some changes take effect after a restart.' -ForegroundColor Yellow }
}

function Invoke-JettsBatch([string[]]$Ids, [switch]$DoApply, [string]$BatchVariant, [hashtable]$ArgumentsById = @{}, [string]$SharedArguments) {
    $results = foreach ($id in $Ids) {
        $json = if ($ArgumentsById.ContainsKey($id)) { $ArgumentsById[$id] } else { $SharedArguments }
        try { Invoke-JettsAction -Id $id -Apply:$DoApply -Variant $BatchVariant -ArgumentJson $json }
        catch { [pscustomobject]@{ Id=$id; Result='Failed'; Detail=$_.Exception.Message } }
    }
    $results | Format-List
    if ($DoApply) { Write-JettsRefreshHint $results }
}

if ($Elevate -and -not (Get-JettsIsAdmin)) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',"`"$PSCommandPath`"")
    return
}
if ($Atlas) {
    $atlasOptions = @{}
    if ($ArgumentJson) { $o = $ArgumentJson | ConvertFrom-Json; foreach ($n in @('PatchBuild','Force','IncludePrerelease')) { if ($o.PSObject.Properties[$n]) { $atlasOptions[$n] = [bool]$o.$n } }; if ($o.PSObject.Properties['Version']) { $atlasOptions['Version'] = [string]$o.Version } }
    $atlasPlan = Get-JettsAtlasPlan @atlasOptions
    $atlasPlan | Select-Object Windows,InstalledAtlas,Release,Match,Playbook,SizeMB,SupportedBuilds,PlaybookSha256,ReleaseNotes,CanInstall | Format-List
    foreach ($b in $atlasPlan.Blockers) { Write-Host "BLOCKER: $b" -ForegroundColor Red }
    foreach ($w in $atlasPlan.Warnings) { Write-Host "WARNING: $w" -ForegroundColor Yellow }
    if ($Execute) { Invoke-JettsAction -Id atlas -Apply -ArgumentJson $ArgumentJson | Format-List Result,Detail }
    return
}
if ($List) {
    Get-JettsCatalog | Select-Object Id,Name,Category,Risk,Admin | Format-Table -AutoSize
    return
}
if ($History) {
    Get-JettsHistory -IncludeUndone | Select-Object Created,Id,Name,Undone,File | Format-Table -AutoSize
    return
}
if ($UndoFile) { Undo-JettsBackup -File $UndoFile | Format-List; return }
if ($Preset) {
    Invoke-JettsBatch -Ids $script:Presets[$Preset] -DoApply:$RunPreset -BatchVariant 'Apply'
    return
}
if ($SelectionFile) {
    $selection = Read-JettsSelection $SelectionFile
    Invoke-JettsBatch -Ids $selection.Ids -DoApply:$Execute -BatchVariant $selection.Variant -ArgumentsById $selection.Arguments
    return
}
if ($Plan) { Invoke-JettsBatch -Ids (Split-JettsIds $Plan) -BatchVariant $Variant -SharedArguments $ArgumentJson; return }
if ($Apply) { Invoke-JettsBatch -Ids (Split-JettsIds $Apply) -DoApply -BatchVariant $Variant -SharedArguments $ArgumentJson; return }
if ($Undo) { $result = Undo-JettsLatest; $result | Format-List; Write-JettsRefreshHint @($result); return }

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName Microsoft.VisualBasic
[System.Windows.Forms.Application]::EnableVisualStyles()

$isAdmin = Get-JettsIsAdmin
$colorText = [System.Drawing.Color]::FromArgb(180,192,205)
$form = New-Object System.Windows.Forms.Form
$form.Text = if ($isAdmin) { 'Jetts Optimizer (Administrator)' } else { 'Jetts Optimizer' }
$form.Size = New-Object System.Drawing.Size(1060,740)
$form.MinimumSize = New-Object System.Drawing.Size(900,640)
$form.StartPosition = 'CenterScreen'
$form.BackColor = [System.Drawing.Color]::FromArgb(20,25,34)
$form.ForeColor = [System.Drawing.Color]::White
$form.Font = New-Object System.Drawing.Font('Segoe UI',10)
$form.KeyPreview = $true

$header = New-Object System.Windows.Forms.Label
$header.Text = 'JETTS  /  WINDOWS OPTIMIZER'
$header.Font = New-Object System.Drawing.Font('Segoe UI Semibold',18)
$header.ForeColor = [System.Drawing.Color]::FromArgb(104,220,187)
$header.SetBounds(22,18,700,35)
$form.Controls.Add($header)

$sub = New-Object System.Windows.Forms.Label
$sub.Text = 'Choose changes, inspect their impact, then apply. Registry and power changes have local backups. Ctrl+F search, F5 refresh, double-click to pick.'
$sub.ForeColor = $colorText
$sub.SetBounds(24,57,990,26)
$sub.Anchor = 'Top,Left,Right'
$form.Controls.Add($sub)

$status = New-Object System.Windows.Forms.Label
$status.Text = if ($isAdmin) { 'Administrator session' } else { 'Standard session - system actions need Administrator. Use "Restart as admin".' }
$status.ForeColor = [System.Drawing.Color]::FromArgb(250,190,105)
$status.SetBounds(24,88,700,24)
$form.Controls.Add($status)

$countLabel = New-Object System.Windows.Forms.Label
$countLabel.ForeColor = $colorText
$countLabel.TextAlign = 'MiddleRight'
$countLabel.SetBounds(730,88,285,24)
$countLabel.Anchor = 'Top,Right'
$form.Controls.Add($countLabel)

$filter = New-Object System.Windows.Forms.ComboBox
$filter.DropDownStyle = 'DropDownList'
$filter.SetBounds(24,125,180,32)
[void]$filter.Items.Add('All categories')
foreach ($cat in (Get-JettsCatalog | Select-Object -ExpandProperty Category -Unique | Sort-Object)) { [void]$filter.Items.Add($cat) }
$filter.SelectedIndex = 0
$form.Controls.Add($filter)

$riskFilter = New-Object System.Windows.Forms.ComboBox
$riskFilter.DropDownStyle = 'DropDownList'
$riskFilter.SetBounds(214,125,150,32)
foreach ($r in @('Any risk','Up to Low','Up to Medium','Picked only','Not applied')) { [void]$riskFilter.Items.Add($r) }
$riskFilter.SelectedIndex = 0
$form.Controls.Add($riskFilter)

$search = New-Object System.Windows.Forms.TextBox
$search.SetBounds(374,125,300,32)
$form.Controls.Add($search)
$searchHint = New-Object System.Windows.Forms.Label
$searchHint.Text = 'Search actions'
$searchHint.ForeColor = $colorText
$searchHint.SetBounds(682,129,115,26)
$form.Controls.Add($searchHint)

$variantBox = New-Object System.Windows.Forms.ComboBox
$variantBox.DropDownStyle = 'DropDownList'
$variantBox.SetBounds(805,125,210,32)
$variantBox.Anchor = 'Top,Right'
[void]$variantBox.Items.Add('Apply setting')
[void]$variantBox.Items.Add('Reset setting')
$variantBox.SelectedIndex = 0
$form.Controls.Add($variantBox)

$grid = New-Object System.Windows.Forms.DataGridView
$grid.SetBounds(24,171,995,342)
$grid.Anchor = 'Top,Left,Right,Bottom'
$grid.BackgroundColor = [System.Drawing.Color]::FromArgb(29,35,46)
$grid.GridColor = [System.Drawing.Color]::FromArgb(55,65,78)
$grid.ForeColor = [System.Drawing.Color]::White
$grid.DefaultCellStyle.BackColor = [System.Drawing.Color]::FromArgb(29,35,46)
$grid.DefaultCellStyle.ForeColor = [System.Drawing.Color]::White
$grid.DefaultCellStyle.SelectionBackColor = [System.Drawing.Color]::FromArgb(34,115,105)
$grid.ColumnHeadersDefaultCellStyle.BackColor = [System.Drawing.Color]::FromArgb(42,51,65)
$grid.ColumnHeadersDefaultCellStyle.ForeColor = [System.Drawing.Color]::White
$grid.EnableHeadersVisualStyles = $false
$grid.RowHeadersVisible = $false
$grid.AllowUserToAddRows = $false
$grid.AllowUserToDeleteRows = $false
$grid.AllowUserToResizeRows = $false
$grid.SelectionMode = 'FullRowSelect'
$grid.MultiSelect = $false
$grid.AutoSizeColumnsMode = 'Fill'
$grid.ShowCellToolTips = $true
[void]$grid.Columns.Add((New-Object System.Windows.Forms.DataGridViewCheckBoxColumn -Property @{ Name='Pick'; HeaderText=''; FillWeight=28 }))
[void]$grid.Columns.Add('Id','ID')
[void]$grid.Columns.Add('Name','Action')
[void]$grid.Columns.Add('Category','Category')
[void]$grid.Columns.Add('Risk','Risk')
[void]$grid.Columns.Add('State','State')
$grid.Columns['Id'].Visible = $false
$grid.Columns['Name'].FillWeight = 220
$grid.Columns['Category'].FillWeight = 80
$grid.Columns['Risk'].FillWeight = 50
$grid.Columns['State'].FillWeight = 90
foreach ($column in @('Name','Category','Risk','State')) { $grid.Columns[$column].ReadOnly = $true }
$form.Controls.Add($grid)

$detail = New-Object System.Windows.Forms.Label
$detail.Text = 'Select an action to read its details.'
$detail.ForeColor = [System.Drawing.Color]::FromArgb(188,204,217)
$detail.SetBounds(24,520,995,62)
$detail.Anchor = 'Left,Right,Bottom'
$form.Controls.Add($detail)

function New-JettsButton([string]$Text, [int]$X, [int]$Y, [int]$Width) {
    $button = New-Object System.Windows.Forms.Button
    $button.Text = $Text
    $button.SetBounds($X,$Y,$Width,36)
    $button.Anchor = 'Left,Bottom'
    $form.Controls.Add($button)
    return $button
}
$preview = New-JettsButton 'Preview selected' 24 592 150
$applyButton = New-JettsButton 'Apply selected' 182 592 150
$applyButton.BackColor = [System.Drawing.Color]::FromArgb(47,155,132)
$undoButton = New-JettsButton 'Undo latest' 340 592 120
$historyButton = New-JettsButton 'Undo history...' 468 592 140
$refreshButton = New-JettsButton 'Refresh states' 616 592 135
$explorerButton = New-JettsButton 'Restart Explorer' 759 592 145

$selectVisible = New-JettsButton 'Pick visible' 24 636 120
$clearPicks = New-JettsButton 'Clear picks' 152 636 110
$presetBox = New-Object System.Windows.Forms.ComboBox
$presetBox.DropDownStyle = 'DropDownList'
$presetBox.SetBounds(270,641,150,32)
$presetBox.Anchor = 'Left,Bottom'
foreach ($p in @('Balanced','Performance','QualityOfLife')) { [void]$presetBox.Items.Add($p) }
$presetBox.SelectedIndex = 0
$form.Controls.Add($presetBox)
$presetButton = New-JettsButton 'Pick preset' 428 636 110
$saveButton = New-JettsButton 'Save picks...' 546 636 120
$loadButton = New-JettsButton 'Load picks...' 674 636 120
$elevateButton = New-JettsButton 'Restart as admin' 802 636 150
$elevateButton.Visible = -not $isAdmin

$script:catalog = Get-JettsCatalog
$script:catalogById = @{}
foreach ($item in $script:catalog) { $script:catalogById[$item.Id] = $item }
$script:states = @{}
$script:picked = New-Object 'System.Collections.Generic.HashSet[string]'
$riskRank = @{ 'None'=0; 'Low'=1; 'Medium'=2; 'High'=3 }

function Show-Info([string]$message) { [void][System.Windows.Forms.MessageBox]::Show($message,'Jetts Optimizer','OK','Information') }
function Show-Error([string]$message) { [void][System.Windows.Forms.MessageBox]::Show($message,'Jetts Optimizer','OK','Error') }
function Set-Busy([string]$message) {
    if ($message) { $status.Text = $message; $form.Cursor = 'WaitCursor' }
    else { $status.Text = if ($isAdmin) { 'Administrator session' } else { 'Standard session - system actions need Administrator. Use "Restart as admin".' }; $form.Cursor = 'Default' }
    [System.Windows.Forms.Application]::DoEvents()
}
function Update-States([string[]]$Ids) {
    if (-not $Ids) { $Ids = @($script:catalog.Id) }
    foreach ($id in $Ids) { try { $script:states[$id] = Get-JettsState -Id $id } catch { $script:states[$id] = 'Unavailable' } }
}
function Update-Count { $countLabel.Text = "$($grid.Rows.Count) shown, $($script:picked.Count) picked" }
function Refresh-Grid {
    $grid.SuspendLayout()
    $grid.Rows.Clear()
    $text = $search.Text.Trim()
    foreach ($item in $script:catalog) {
        if ($filter.SelectedIndex -gt 0 -and $item.Category -ne [string]$filter.SelectedItem) { continue }
        # A switch would capture 'continue', so compute the view filter first.
        $hidden = switch ($riskFilter.SelectedIndex) {
            1 { $riskRank[[string]$item.Risk] -gt 1 }
            2 { $riskRank[[string]$item.Risk] -gt 2 }
            3 { -not $script:picked.Contains($item.Id) }
            4 { $script:states[$item.Id] -eq 'Applied' }
            default { $false }
        }
        if ($hidden) { continue }
        if ($text -and ($item.Name + ' ' + $item.Detail + ' ' + $item.Id + ' ' + $item.Category) -notlike ('*' + $text + '*')) { continue }
        $index = $grid.Rows.Add()
        $row = $grid.Rows[$index]
        $row.Cells['Id'].Value = $item.Id
        $row.Cells['Pick'].Value = $script:picked.Contains($item.Id)
        $row.Cells['Name'].Value = $item.Name
        $row.Cells['Name'].ToolTipText = $item.Detail
        $row.Cells['Category'].Value = $item.Category
        $row.Cells['Risk'].Value = $item.Risk
        if ($item.Risk -eq 'High') { $row.Cells['Risk'].Style.ForeColor = [System.Drawing.Color]::FromArgb(255,120,110) }
        elseif ($item.Risk -eq 'Medium') { $row.Cells['Risk'].Style.ForeColor = [System.Drawing.Color]::FromArgb(250,190,105) }
        $state = $script:states[$item.Id]
        $row.Cells['State'].Value = $state
        if ($state -eq 'Applied') { $row.Cells['State'].Style.ForeColor = [System.Drawing.Color]::FromArgb(104,220,187) }
    }
    $grid.ResumeLayout()
    Update-Count
}
function Get-Picks { [void]$grid.EndEdit(); @($script:catalog | Where-Object { $script:picked.Contains($_.Id) } | ForEach-Object { $_.Id }) }
function Get-Variant { if ($variantBox.SelectedIndex -eq 1) { 'Reset' } else { 'Apply' } }
function Read-ActionArguments([object]$Item, [string]$Variant) {
    # Returns $null when no prompt is needed, '' when the user cancelled.
    $needs = ($Item.Kind -eq 'SophiaNative' -and ($Variant -eq 'Reset' -or $script:states[$Item.Id] -eq 'Needs input')) -or $Item.Target -in @('WPFchangedns','AtlasInstall')
    if (-not $needs) { return $null }
    $hints = @()
    try { Set-Busy "Reading parameters for $($Item.Name)..."; $hints = @(Get-JettsActionHelp -Id $Item.Id) } catch { } finally { Set-Busy $null }
    $default = @($hints | Where-Object { $_ -notmatch '[<|]' } | Select-Object -First 1)
    $default = if ($default) { [string]$default[0] } elseif ($Item.Target -eq 'WPFchangedns') { '{"Provider":"Cloudflare"}' } else { '{}' }
    $hintText = if ($hints) { "Accepted forms:`n" + (($hints | Select-Object -First 8) -join "`n") } else { 'Example: {"Enable":true}' }
    return [Microsoft.VisualBasic.Interaction]::InputBox("Parameters for $($Item.Name) ($Variant), as a JSON object.`n`n$hintText",'Jetts action parameters',$default)
}

$script:searchTimer = New-Object System.Windows.Forms.Timer
$script:searchTimer.Interval = 250
$script:searchTimer.Add_Tick({ $script:searchTimer.Stop(); Refresh-Grid })
$search.Add_TextChanged({ $searchHint.Visible = -not $search.Text; $script:searchTimer.Stop(); $script:searchTimer.Start() })
$filter.Add_SelectedIndexChanged({ Refresh-Grid })
$riskFilter.Add_SelectedIndexChanged({ Refresh-Grid })
$grid.Add_CurrentCellDirtyStateChanged({ if ($grid.IsCurrentCellDirty) { $grid.CommitEdit('CurrentCellChange') } })
$grid.Add_CellValueChanged({
    param($sender, $e)
    if ($e.RowIndex -lt 0 -or $grid.Columns[$e.ColumnIndex].Name -ne 'Pick') { return }
    $row = $grid.Rows[$e.RowIndex]
    $id = [string]$row.Cells['Id'].Value
    if (-not $id) { return }
    if ($row.Cells['Pick'].Value -eq $true) { [void]$script:picked.Add($id) } else { [void]$script:picked.Remove($id) }
    Update-Count
})
$grid.Add_CellDoubleClick({
    param($sender, $e)
    if ($e.RowIndex -lt 0 -or $grid.Columns[$e.ColumnIndex].Name -eq 'Pick') { return }
    $cell = $grid.Rows[$e.RowIndex].Cells['Pick']
    $cell.Value = -not ($cell.Value -eq $true)
})
$grid.Add_SelectionChanged({
    if ($grid.SelectedRows.Count -eq 0) { return }
    $item = $script:catalogById[[string]$grid.SelectedRows[0].Cells['Id'].Value]
    if ($item) {
        $admin = if ($item.Admin) { ' | needs admin' } else { '' }
        $after = switch ($item.Refresh) { 'Explorer' { ' | Explorer restart' } 'SignOut' { ' | sign-out' } 'Restart' { ' | PC restart' } default { '' } }
        $detail.Text = "$($item.Name) | $($item.Risk) risk$admin$after | $($item.Id)`n$($item.Detail)"
    }
})
$form.Add_KeyDown({
    param($sender, $e)
    if ($e.Control -and $e.KeyCode -eq 'F') { $search.Focus(); $search.SelectAll(); $e.SuppressKeyPress = $true }
    elseif ($e.KeyCode -eq 'F5') { $refreshButton.PerformClick(); $e.SuppressKeyPress = $true }
    elseif ($e.KeyCode -eq 'Escape' -and $search.Focused -and $search.Text) { $search.Clear(); $e.SuppressKeyPress = $true }
})

$preview.Add_Click({
    $ids = Get-Picks
    if ($ids.Count -eq 0) { Show-Info 'Select at least one checkbox.'; return }
    $variant = Get-Variant
    $lines = foreach ($id in $ids) {
        $item = $script:catalogById[$id]
        $plan = Invoke-JettsAction -Id $id -Variant $variant
        $undo = if ($plan.Reversible) { 'undo available' } else { 'no exact undo' }
        $admin = if ($item.Admin -and -not $isAdmin) { '; NEEDS ADMIN' } else { '' }
        $extra = ''
        if ($item.Target -eq 'AtlasInstall') {
            try {
                Set-Busy 'Checking Atlas releases on GitHub...'
                $atlasPlan = Get-JettsAtlasPlan
                $extra = "`n  This PC: $($atlasPlan.Windows); installed Atlas: $($atlasPlan.InstalledAtlas); match: $($atlasPlan.Match)`n  Would download: $($atlasPlan.Playbook) ($($atlasPlan.SizeMB) MB; builds $($atlasPlan.SupportedBuilds))"
                foreach ($b in $atlasPlan.Blockers) { $extra += "`n  BLOCKER: $b" }
                foreach ($w in $atlasPlan.Warnings) { $extra += "`n  Note: $w" }
            } catch { $extra = "`n  Could not check GitHub: $($_.Exception.Message)" } finally { Set-Busy $null }
        }
        "[$($item.Risk); $undo$admin] $($item.Name): $($plan.Detail)$extra"
    }
    Show-Info ($lines -join ([Environment]::NewLine + [Environment]::NewLine))
})

$applyButton.Add_Click({
    $ids = Get-Picks
    if ($ids.Count -eq 0) { Show-Info 'Select at least one checkbox.'; return }
    $variant = Get-Variant
    $items = @($ids | ForEach-Object { $script:catalogById[$_] })
    $blocked = @($items | Where-Object { $_.Admin -and -not $isAdmin })
    if ($blocked.Count) {
        $answer = [System.Windows.Forms.MessageBox]::Show("$($blocked.Count) picked action(s) need Administrator and will fail in this session:`n`n$(($blocked | ForEach-Object { $_.Name }) -join "`n")`n`nContinue with the others?",'Administrator needed','YesNo','Warning')
        if ($answer -ne 'Yes') { return }
        $items = @($items | Where-Object { -not ($_.Admin -and -not $isAdmin) })
        if (-not $items.Count) { return }
    }
    $names = @($items | ForEach-Object { "[$($_.Risk)] $($_.Name)" })
    $answer = [System.Windows.Forms.MessageBox]::Show("Run these actions ($variant)?`n`n$($names -join "`n")",'Confirm changes','YesNo','Warning')
    if ($answer -ne 'Yes') { return }
    if ($isAdmin -and @($items | Where-Object { $_.Risk -eq 'High' -or ($_.Risk -eq 'Medium' -and $_.Kind -ne 'Registry') }).Count) {
        $answer = [System.Windows.Forms.MessageBox]::Show('Some picked actions have no exact undo. Create a System Restore point first?','Restore point','YesNoCancel','Question')
        if ($answer -eq 'Cancel') { return }
        if ($answer -eq 'Yes') {
            Set-Busy 'Creating restore point...'
            try { New-JettsRestorePoint } catch {
                Set-Busy $null
                $continue = [System.Windows.Forms.MessageBox]::Show("Restore point failed: $($_.Exception.Message)`n`nContinue without it?",'Restore point','YesNo','Warning')
                if ($continue -ne 'Yes') { return }
            }
        }
    }
    $results = New-Object System.Collections.Generic.List[string]
    $refresh = New-Object 'System.Collections.Generic.HashSet[string]'
    $done = 0
    foreach ($item in $items) {
        $done++
        try {
            $argumentValue = Read-ActionArguments -Item $item -Variant $variant
            if ($null -ne $argumentValue -and $argumentValue -eq '') { $results.Add("$($item.Name) : skipped (no parameters)"); continue }
            Set-Busy "Running $done of $($items.Count): $($item.Name)..."
            $result = Invoke-JettsAction -Id $item.Id -Apply -Variant $variant -ArgumentJson $argumentValue
            if ($result.PSObject.Properties['Refresh'] -and $result.Refresh) { [void]$refresh.Add($result.Refresh) }
            $results.Add("$($item.Name) : $($result.Result) - $($result.Detail)")
        }
        catch { $results.Add("$($item.Name) : FAILED - $($_.Exception.Message)") }
    }
    Set-Busy 'Refreshing states...'
    Update-States -Ids @($items.Id)
    Set-Busy $null
    Refresh-Grid
    if ($refresh.Contains('SignOut')) { $results.Add(''); $results.Add('Some changes take effect after you sign out.') }
    if ($refresh.Contains('Restart')) { $results.Add(''); $results.Add('Some changes take effect after a restart.') }
    Show-Info ($results -join [Environment]::NewLine)
    if ($refresh.Contains('Explorer')) {
        $answer = [System.Windows.Forms.MessageBox]::Show('Some changes need File Explorer to restart. Restart it now? Open Explorer windows will close.','Restart Explorer','YesNo','Question')
        if ($answer -eq 'Yes') { Restart-JettsExplorer }
    }
})

function Invoke-GuiUndo([scriptblock]$Action) {
    try {
        $result = & $Action
        Update-States -Ids @([string]$result.Id)
        Refresh-Grid
        Show-Info "Restored $($result.Id).`n$($result.Detail)"
        if ($result.Refresh -eq 'Explorer') {
            $answer = [System.Windows.Forms.MessageBox]::Show('Restart File Explorer now so the restored setting shows?','Restart Explorer','YesNo','Question')
            if ($answer -eq 'Yes') { Restart-JettsExplorer }
        }
    }
    catch { Show-Error $_.Exception.Message }
}
$undoButton.Add_Click({ Invoke-GuiUndo { Undo-JettsLatest } })
$historyButton.Add_Click({
    $entries = @(Get-JettsHistory)
    if (-not $entries.Count) { Show-Info 'No changes to undo.'; return }
    $dialog = New-Object System.Windows.Forms.Form
    $dialog.Text = 'Undo history'
    $dialog.Size = New-Object System.Drawing.Size(640,420)
    $dialog.StartPosition = 'CenterParent'
    $dialog.Font = $form.Font
    $list = New-Object System.Windows.Forms.ListBox
    $list.SetBounds(12,12,600,310)
    $list.Anchor = 'Top,Left,Right,Bottom'
    foreach ($entry in $entries) { [void]$list.Items.Add(('{0:yyyy-MM-dd HH:mm}  {1}' -f $entry.Created, $entry.Name)) }
    $list.SelectedIndex = 0
    $dialog.Controls.Add($list)
    $go = New-Object System.Windows.Forms.Button
    $go.Text = 'Undo selected'
    $go.SetBounds(12,332,150,34)
    $go.Anchor = 'Left,Bottom'
    $go.DialogResult = 'OK'
    $dialog.Controls.Add($go)
    $dialog.AcceptButton = $go
    Set-JettsTheme $dialog
    Set-JettsButtonColor $go $true
    if ($dialog.ShowDialog($form) -eq 'OK' -and $list.SelectedIndex -ge 0) {
        $file = $entries[$list.SelectedIndex].File
        Invoke-GuiUndo { Undo-JettsBackup -File $file }
    }
    $dialog.Dispose()
})
$refreshButton.Add_Click({ Set-Busy 'Reading current states...'; Update-States; Set-Busy $null; Refresh-Grid })
$explorerButton.Add_Click({ Restart-JettsExplorer })
$selectVisible.Add_Click({ foreach ($row in $grid.Rows) { [void]$script:picked.Add([string]$row.Cells['Id'].Value) }; Refresh-Grid })
$clearPicks.Add_Click({ $script:picked.Clear(); Refresh-Grid })
$presetButton.Add_Click({
    $name = [string]$presetBox.SelectedItem
    foreach ($id in $script:Presets[$name]) { [void]$script:picked.Add($id) }
    $filter.SelectedIndex = 0
    $riskFilter.SelectedIndex = 3
    $search.Clear()
    Refresh-Grid
    Show-Info "$name preset picked and shown. Use Preview selected, then Apply selected."
})
$saveButton.Add_Click({
    $ids = Get-Picks
    if (-not $ids.Count) { Show-Info 'Pick at least one action to save.'; return }
    $dialog = New-Object System.Windows.Forms.SaveFileDialog
    $dialog.Filter = 'Jetts selection (*.json)|*.json'
    $dialog.FileName = 'jetts-selection.json'
    if ($dialog.ShowDialog($form) -eq 'OK') {
        [pscustomobject]@{ ids=$ids; variant=(Get-Variant) } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $dialog.FileName -Encoding UTF8
        Show-Info "Saved $($ids.Count) picks. Reapply on another PC with:`n.\Jetts.ps1 -SelectionFile `"$($dialog.FileName)`" -Execute"
    }
})
$loadButton.Add_Click({
    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Filter = 'Jetts selection (*.json)|*.json|All files (*.*)|*.*'
    if ($dialog.ShowDialog($form) -ne 'OK') { return }
    try {
        $selection = Read-JettsSelection $dialog.FileName
        $unknown = @($selection.Ids | Where-Object { -not $script:catalogById.ContainsKey($_) })
        $script:picked.Clear()
        foreach ($id in $selection.Ids) { if ($script:catalogById.ContainsKey($id)) { [void]$script:picked.Add($id) } }
        $variantBox.SelectedIndex = if ($selection.Variant -eq 'Reset') { 1 } else { 0 }
        $riskFilter.SelectedIndex = 3
        Refresh-Grid
        if ($unknown.Count) { Show-Info "Ignored unknown action IDs:`n$($unknown -join "`n")" }
    } catch { Show-Error "Could not read selection: $($_.Exception.Message)" }
})
$elevateButton.Add_Click({
    try {
        Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',"`"$PSCommandPath`"") -ErrorAction Stop
        $form.Close()
    } catch { Show-Error 'Elevation was cancelled.' }
})

# Hardware & BIOS tab: a panel over the actions area, switched by two tab buttons in the header.
$hwPanel = New-Object System.Windows.Forms.Panel
$hwPanel.SetBounds(24,120,995,560)
$hwPanel.Anchor = 'Top,Left,Right,Bottom'
$hwPanel.Visible = $false
$form.Controls.Add($hwPanel)
$scanButton = New-Object System.Windows.Forms.Button
$scanButton.Text = 'Scan hardware'
$scanButton.SetBounds(0,0,150,36)
$hwPanel.Controls.Add($scanButton)
$biosButton = New-Object System.Windows.Forms.Button
$biosButton.Text = 'Restart into BIOS'
$biosButton.SetBounds(158,0,170,36)
$hwPanel.Controls.Add($biosButton)
$hwHint = New-Object System.Windows.Forms.Label
$copyGuide = New-Object System.Windows.Forms.Button
$copyGuide.Text = 'Copy guide'
$copyGuide.SetBounds(336,0,120,36)
$hwPanel.Controls.Add($copyGuide)
$copyGuide.Add_Click({ if ($hwText.Text) { [System.Windows.Forms.Clipboard]::SetText($hwText.Text); Show-Info 'Guide copied to the clipboard.' } })
$hwHint.Text = 'A step-by-step BIOS guide for this PC. Jetts cannot change BIOS settings itself.'
$hwHint.ForeColor = $colorText
$hwHint.SetBounds(466,8,520,26)
$hwHint.Anchor = 'Top,Left,Right'
$hwPanel.Controls.Add($hwHint)
$hwText = New-Object System.Windows.Forms.TextBox
$hwText.Multiline = $true
$hwText.ReadOnly = $true
$hwText.ScrollBars = 'Vertical'
$hwText.BackColor = [System.Drawing.Color]::FromArgb(28,34,46)
$hwText.ForeColor = [System.Drawing.Color]::White
$hwText.SetBounds(0,46,995,514)
$hwText.Anchor = 'Top,Left,Right,Bottom'
$hwText.Text = 'Click "Scan hardware".'
$hwPanel.Controls.Add($hwText)

$actionsTab = New-Object System.Windows.Forms.Button
$actionsTab.Text = 'Actions'
$actionsTab.SetBounds(760,18,120,32)
$actionsTab.Anchor = 'Top,Right'
$form.Controls.Add($actionsTab)
$hardwareTab = New-Object System.Windows.Forms.Button
$hardwareTab.Text = 'Hardware && BIOS'
$hardwareTab.SetBounds(886,18,133,32)
$hardwareTab.Anchor = 'Top,Right'
$form.Controls.Add($hardwareTab)
# Theme: flat dark palette applied to every control, so new controls need no styling of their own.
$theme = @{
    Back=[System.Drawing.Color]::FromArgb(15,19,26); Surface=[System.Drawing.Color]::FromArgb(28,35,47); Hover=[System.Drawing.Color]::FromArgb(40,50,66)
    Border=[System.Drawing.Color]::FromArgb(50,61,78); Accent=[System.Drawing.Color]::FromArgb(38,166,136); AccentHover=[System.Drawing.Color]::FromArgb(52,190,157)
    Text=[System.Drawing.Color]::FromArgb(232,238,245); Muted=[System.Drawing.Color]::FromArgb(140,155,172); Row=[System.Drawing.Color]::FromArgb(21,26,35); RowAlt=[System.Drawing.Color]::FromArgb(25,31,41)
}
function Set-JettsButtonColor([System.Windows.Forms.Button]$Button, [bool]$Accent) {
    $Button.BackColor = if ($Accent) { $theme.Accent } else { $theme.Surface }
    $Button.FlatAppearance.MouseOverBackColor = if ($Accent) { $theme.AccentHover } else { $theme.Hover }
    $Button.FlatAppearance.BorderColor = if ($Accent) { $theme.Accent } else { $theme.Border }
    $Button.ForeColor = if ($Accent) { [System.Drawing.Color]::White } else { $theme.Text }
}
function Set-JettsTheme([System.Windows.Forms.Control]$Root) {
    $Root.BackColor = $theme.Back; $Root.ForeColor = $theme.Text
    foreach ($c in $Root.Controls) {
        switch ($c.GetType().Name) {
            'Button' { $c.FlatStyle = 'Flat'; $c.FlatAppearance.BorderSize = 1; $c.Cursor = 'Hand'; $c.Font = New-Object System.Drawing.Font('Segoe UI Semibold',9.5); Set-JettsButtonColor $c $false }
            'ComboBox' { $c.FlatStyle = 'Flat'; $c.BackColor = $theme.Surface; $c.ForeColor = $theme.Text }
            'TextBox' { $c.BorderStyle = 'FixedSingle'; $c.BackColor = $theme.Surface; $c.ForeColor = $theme.Text }
            'ListBox' { $c.BorderStyle = 'None'; $c.BackColor = $theme.Surface; $c.ForeColor = $theme.Text }
            'Panel' { Set-JettsTheme $c }
        }
    }
}
Set-JettsTheme $form
$header.ForeColor = $theme.Accent
$accentLine = New-Object System.Windows.Forms.Panel
$accentLine.SetBounds(24,112,995,2)
$accentLine.Anchor = 'Top,Left,Right'
$accentLine.BackColor = $theme.Border
$form.Controls.Add($accentLine)
$grid.BackgroundColor = $theme.Row
$grid.BorderStyle = 'None'
$grid.CellBorderStyle = 'SingleHorizontal'
$grid.GridColor = $theme.Border
$grid.DefaultCellStyle.BackColor = $theme.Row
$grid.DefaultCellStyle.ForeColor = $theme.Text
$grid.DefaultCellStyle.SelectionBackColor = [System.Drawing.Color]::FromArgb(30,84,76)
$grid.DefaultCellStyle.SelectionForeColor = [System.Drawing.Color]::White
$grid.DefaultCellStyle.Padding = New-Object System.Windows.Forms.Padding(6,0,6,0)
$grid.AlternatingRowsDefaultCellStyle.BackColor = $theme.RowAlt
$grid.RowTemplate.Height = 30
$grid.ColumnHeadersBorderStyle = 'None'
$grid.ColumnHeadersHeightSizeMode = 'DisableResizing'
$grid.ColumnHeadersHeight = 34
$grid.ColumnHeadersDefaultCellStyle.BackColor = $theme.Surface
$grid.ColumnHeadersDefaultCellStyle.ForeColor = $theme.Muted
$grid.ColumnHeadersDefaultCellStyle.SelectionBackColor = $theme.Surface
$grid.ColumnHeadersDefaultCellStyle.Font = New-Object System.Drawing.Font('Segoe UI Semibold',9)
$grid.ColumnHeadersDefaultCellStyle.Padding = New-Object System.Windows.Forms.Padding(6,0,6,0)
$hwText.BackColor = $theme.Row
$hwText.Font = New-Object System.Drawing.Font('Consolas',10)
$hwText.WordWrap = $true
$detail.ForeColor = $theme.Muted
Set-JettsButtonColor $applyButton $true
# Dark title bar and scrollbars through Windows' own dark mode themes (Windows 10 1809+; ignored elsewhere).
Add-Type -Namespace Jetts -Name Dark -MemberDefinition @'
[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);
[DllImport("uxtheme.dll", CharSet = CharSet.Unicode)] public static extern int SetWindowTheme(IntPtr hwnd, string app, string idList);
'@
function Set-JettsDarkChrome([System.Windows.Forms.Form]$Window) {
    try {
        $on = 1; [void][Jetts.Dark]::DwmSetWindowAttribute($Window.Handle, 20, [ref]$on, 4)
        foreach ($c in @($grid, $hwText)) { [void][Jetts.Dark]::SetWindowTheme($c.Handle, 'DarkMode_Explorer', $null) }
    } catch { }
}
$form.Add_HandleCreated({ Set-JettsDarkChrome $form })

function Show-JettsTab([bool]$Hardware) {
    $hwPanel.Visible = $Hardware
    if ($Hardware) { $hwPanel.BringToFront() }
    Set-JettsButtonColor $hardwareTab $Hardware
    Set-JettsButtonColor $actionsTab (-not $Hardware)
}
$actionsTab.Add_Click({ Show-JettsTab $false })
$hardwareTab.Add_Click({ Show-JettsTab $true; if ($hwText.Text -like 'Click*') { $scanButton.PerformClick() } })
$scanButton.Add_Click({
    try {
        Set-Busy 'Reading hardware...'
        $lines = foreach ($section in Get-JettsHardwareReport) {
            $section.Title.ToUpperInvariant()
            $section.Lines
            ''
        }
        $hwText.Text = $lines -join "`r`n"
    } catch { Show-Error "Hardware scan failed: $($_.Exception.Message)" } finally { Set-Busy $null }
})
$biosButton.Add_Click({
    if (-not $isAdmin) { Show-Error 'Restarting into the BIOS needs Administrator. Use "Restart as admin" first.'; return }
    $answer = [System.Windows.Forms.MessageBox]::Show('Save your work. The PC restarts now and opens the BIOS/UEFI setup. Continue?','Jetts Optimizer','YesNo','Warning')
    if ($answer -ne 'Yes') { return }
    & shutdown.exe /r /fw /t 0
    if ($LASTEXITCODE -ne 0) { Show-Error 'This PC cannot restart straight into its firmware (legacy BIOS). Restart and press Del, F2 or F10 during startup instead.' }
})
Show-JettsTab $false

$form.Add_Shown({ Set-Busy 'Reading current states...'; Update-States; Set-Busy $null; Refresh-Grid; $search.Focus() })
[void]$form.ShowDialog()

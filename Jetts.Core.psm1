Set-StrictMode -Version Latest

$script:DataRoot = Join-Path $env:LOCALAPPDATA 'JettsOptimizer'
$script:CatalogCache = $null
$script:CatalogIndex = @{}
$script:NativeManifests = @{}
. (Join-Path $PSScriptRoot 'Jetts.Upstream.ps1')
. (Join-Path $PSScriptRoot 'Install-Atlas.ps1')

function Get-JettsCatalog {
    if ($script:CatalogCache) { return $script:CatalogCache }
    $builtIn = @(
        [pscustomobject]@{ Id='transparency'; Name='Disable transparency effects'; Category='Appearance'; Risk='Low'; Admin=$false; Kind='Registry'; Detail='Reduce desktop compositing effects. Sign out may be needed.'; Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'; Value='EnableTransparency'; Data=0; Type='DWord'; Target='' }
        [pscustomobject]@{ Id='animations'; Name='Reduce window animations'; Category='Appearance'; Risk='Low'; Admin=$false; Kind='Registry'; Detail='Turn off minimize and maximize animation for the current user.'; Path='HKCU:\Control Panel\Desktop\WindowMetrics'; Value='MinAnimate'; Data='0'; Type='String'; Target='' }
        [pscustomobject]@{ Id='taskbar-animations'; Name='Reduce taskbar animations'; Category='Appearance'; Risk='Low'; Admin=$false; Kind='Registry'; Detail='Reduce taskbar animation effects for the current user.'; Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Value='TaskbarAnimations'; Data=0; Type='DWord'; Target='' }
        [pscustomobject]@{ Id='tips'; Name='Turn off Windows tips'; Category='Focus'; Risk='Low'; Admin=$false; Kind='Registry'; Detail='Stop Windows from showing welcome and suggestion content.'; Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Value='SoftLandingEnabled'; Data=0; Type='DWord'; Target='' }
        [pscustomobject]@{ Id='suggestions'; Name='Turn off suggested content'; Category='Focus'; Risk='Low'; Admin=$false; Kind='Registry'; Detail='Reduce suggested content in Settings and the shell.'; Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Value='SubscribedContent-338393Enabled'; Data=0; Type='DWord'; Target='' }
        [pscustomobject]@{ Id='tailored'; Name='Turn off tailored experiences'; Category='Privacy'; Risk='Low'; Admin=$false; Kind='Registry'; Detail='Disable personalized tips based on diagnostic data. Required diagnostics remain enabled.'; Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy'; Value='TailoredExperiencesWithDiagnosticDataEnabled'; Data=0; Type='DWord'; Target='' }
        [pscustomobject]@{ Id='game-capture'; Name='Disable background game capture'; Category='Gaming'; Risk='Medium'; Admin=$false; Kind='Registry'; Detail='Disable Game DVR capture. Do not use if you record game clips.'; Path='HKCU:\System\GameConfigStore'; Value='GameDVR_Enabled'; Data=0; Type='DWord'; Target='' }
        [pscustomobject]@{ Id='file-extensions'; Name='Show file extensions'; Category='Quality of life'; Risk='Low'; Admin=$false; Kind='Registry'; Detail='Show full file names in File Explorer, making file types easier to identify.'; Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Value='HideFileExt'; Data=0; Type='DWord'; Target='' }
        [pscustomobject]@{ Id='hidden-files'; Name='Show hidden files'; Category='Quality of life'; Risk='Low'; Admin=$false; Kind='Registry'; Detail='Show hidden files in File Explorer. Protected operating system files remain protected.'; Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Value='Hidden'; Data=1; Type='DWord'; Target='' }
        [pscustomobject]@{ Id='explorer-thispc'; Name='Open File Explorer to This PC'; Category='Quality of life'; Risk='Low'; Admin=$false; Kind='Registry'; Detail='Start File Explorer at drives and devices rather than Home.'; Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Value='LaunchTo'; Data=1; Type='DWord'; Target='' }
        [pscustomobject]@{ Id='explorer-recent'; Name='Hide recent files in Explorer Home'; Category='Privacy'; Risk='Low'; Admin=$false; Kind='Registry'; Detail='Keep recently opened files out of File Explorer Home.'; Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer'; Value='ShowRecent'; Data=0; Type='DWord'; Target='' }
        [pscustomobject]@{ Id='explorer-frequent'; Name='Hide frequent folders in Explorer Home'; Category='Privacy'; Risk='Low'; Admin=$false; Kind='Registry'; Detail='Keep frequently used folders out of File Explorer Home.'; Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer'; Value='ShowFrequent'; Data=0; Type='DWord'; Target='' }
        [pscustomobject]@{ Id='advertising-id'; Name='Turn off app advertising ID'; Category='Privacy'; Risk='Low'; Admin=$false; Kind='Registry'; Detail='Stop Windows apps from using the current user advertising ID. Other advertising controls are separate.'; Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo'; Value='Enabled'; Data=0; Type='DWord'; Target='' }
        [pscustomobject]@{ Id='dark-apps'; Name='Use dark mode in apps'; Category='Quality of life'; Risk='Low'; Admin=$false; Kind='Registry'; Detail='Use the dark app theme for the current user.'; Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'; Value='AppsUseLightTheme'; Data=0; Type='DWord'; Target='' }
        [pscustomobject]@{ Id='dark-system'; Name='Use dark mode in Windows'; Category='Quality of life'; Risk='Low'; Admin=$false; Kind='Registry'; Detail='Use the dark Windows shell theme for the current user.'; Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'; Value='SystemUsesLightTheme'; Data=0; Type='DWord'; Target='' }
        [pscustomobject]@{ Id='taskbar-left'; Name='Align taskbar to the left'; Category='Quality of life'; Risk='Low'; Admin=$false; Kind='Registry'; Detail='Move Start and pinned apps to the left on Windows 11.'; Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Value='TaskbarAl'; Data=0; Type='DWord'; Target='' }
        [pscustomobject]@{ Id='taskbar-search'; Name='Hide taskbar search icon'; Category='Quality of life'; Risk='Low'; Admin=$false; Kind='Registry'; Detail='Remove the Search control from the taskbar. Start menu search still works.'; Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'; Value='SearchboxTaskbarMode'; Data=0; Type='DWord'; Target='' }
        [pscustomobject]@{ Id='task-view'; Name='Hide Task View button'; Category='Quality of life'; Risk='Low'; Admin=$false; Kind='Registry'; Detail='Remove the Task View button from the taskbar. Keyboard shortcuts still work.'; Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Value='ShowTaskViewButton'; Data=0; Type='DWord'; Target='' }
        [pscustomobject]@{ Id='end-task'; Name='Enable End Task on taskbar'; Category='Quality of life'; Risk='Medium'; Admin=$false; Kind='Registry'; Detail='Allow closing an unresponsive app from its taskbar menu. Unsaved work in that app may be lost.'; Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\TaskbarDeveloperSettings'; Value='TaskbarEndTask'; Data=1; Type='DWord'; Target='' }
        [pscustomobject]@{ Id='scrollbars'; Name='Always show scrollbars'; Category='Accessibility'; Risk='Low'; Admin=$false; Kind='Registry'; Detail='Keep scrollbars visible rather than hiding them automatically.'; Path='HKCU:\Control Panel\Accessibility'; Value='DynamicScrollbars'; Data=0; Type='DWord'; Target='' }
        [pscustomobject]@{ Id='high-performance'; Name='Use high performance power plan'; Category='Power'; Risk='Medium'; Admin=$false; Kind='Power'; Detail='May use more energy and heat. The prior plan is saved for undo.'; Path=''; Value=''; Data=0; Type=''; Target='SCHEME_MIN' }
        [pscustomobject]@{ Id='optimize-drive'; Name='Optimize system drive'; Category='Maintenance'; Risk='Low'; Admin=$true; Kind='Command'; Detail='Let Windows choose TRIM for SSD or defragmentation for HDD. This can take time.'; Path=''; Value=''; Data=0; Type=''; Target='OptimizeVolume' }
        [pscustomobject]@{ Id='component-cleanup'; Name='Clean superseded Windows components'; Category='Maintenance'; Risk='Medium'; Admin=$true; Kind='Command'; Detail='DISM StartComponentCleanup reclaims superseded component files. Does not use ResetBase.'; Path=''; Value=''; Data=0; Type=''; Target='ComponentCleanup' }
        [pscustomobject]@{ Id='restore-point'; Name='Create Windows restore point'; Category='Maintenance'; Risk='Low'; Admin=$true; Kind='Command'; Detail='Create a System Restore checkpoint if protection is enabled for the system drive.'; Path=''; Value=''; Data=0; Type=''; Target='RestorePoint' }
        [pscustomobject]@{ Id='disk-cleanup'; Name='Open Disk Cleanup'; Category='Maintenance'; Risk='None'; Admin=$false; Kind='Command'; Detail='Select the Windows cleanup categories you want to remove.'; Path=''; Value=''; Data=0; Type=''; Target='DiskCleanup' }
        [pscustomobject]@{ Id='system-repair'; Name='Scan and repair Windows files'; Category='Repair'; Risk='Low'; Admin=$true; Kind='Command'; Detail='Run DISM RestoreHealth and then SFC. May take time and need internet.'; Path=''; Value=''; Data=0; Type=''; Target='SystemRepair' }
        [pscustomobject]@{ Id='battery-report'; Name='Create battery report'; Category='Diagnostics'; Risk='None'; Admin=$false; Kind='Command'; Detail='Save a battery usage HTML report in the reports folder.'; Path=''; Value=''; Data=0; Type=''; Target='BatteryReport' }
        [pscustomobject]@{ Id='energy-report'; Name='Create energy report'; Category='Diagnostics'; Risk='None'; Admin=$true; Kind='Command'; Detail='Measure power efficiency for 60 seconds while the PC is idle.'; Path=''; Value=''; Data=0; Type=''; Target='EnergyReport' }
        [pscustomobject]@{ Id='system-snapshot'; Name='Create system baseline'; Category='Diagnostics'; Risk='None'; Admin=$false; Kind='Command'; Detail='Save OS, memory, disk and startup inventory as local JSON before making changes.'; Path=''; Value=''; Data=0; Type=''; Target='SystemSnapshot' }
        [pscustomobject]@{ Id='startup'; Name='Review startup apps'; Category='Review'; Risk='None'; Admin=$false; Kind='Settings'; Detail='Choose individual startup apps in Windows Settings.'; Path=''; Value=''; Data=0; Type=''; Target='ms-settings:startupapps' }
        [pscustomobject]@{ Id='storage-sense'; Name='Configure Storage Sense'; Category='Review'; Risk='None'; Admin=$false; Kind='Settings'; Detail='Automate cleanup; review Downloads, Recycle Bin and cloud file retention before enabling.'; Path=''; Value=''; Data=0; Type=''; Target='ms-settings:storagepolicies' }
        [pscustomobject]@{ Id='installed-apps'; Name='Review installed apps'; Category='Review'; Risk='None'; Admin=$false; Kind='Settings'; Detail='Uninstall apps you recognize and no longer need.'; Path=''; Value=''; Data=0; Type=''; Target='ms-settings:appsfeatures' }
        [pscustomobject]@{ Id='delivery'; Name='Review update bandwidth'; Category='Review'; Risk='None'; Admin=$false; Kind='Settings'; Detail='Control Delivery Optimization peer sharing and bandwidth without disabling updates.'; Path=''; Value=''; Data=0; Type=''; Target='ms-settings:delivery-optimization' }
        [pscustomobject]@{ Id='graphics'; Name='Review graphics preferences'; Category='Review'; Risk='None'; Admin=$false; Kind='Settings'; Detail='Set per-app GPU preferences for demanding apps.'; Path=''; Value=''; Data=0; Type=''; Target='ms-settings:display-advancedgraphics' }
        [pscustomobject]@{ Id='privacy'; Name='Review diagnostics privacy'; Category='Review'; Risk='None'; Admin=$false; Kind='Settings'; Detail='Review optional diagnostic data and feedback settings.'; Path=''; Value=''; Data=0; Type=''; Target='ms-settings:privacy-feedback' }
        [pscustomobject]@{ Id='updates'; Name='Check Windows Update'; Category='Review'; Risk='None'; Admin=$false; Kind='Settings'; Detail='Install supported security and driver updates through Windows.'; Path=''; Value=''; Data=0; Type=''; Target='ms-settings:windowsupdate' }
        [pscustomobject]@{ Id='search-index'; Name='Review search indexing'; Category='Review'; Risk='None'; Admin=$false; Kind='Settings'; Detail='Narrow indexed folders if Search is using too much disk or CPU.'; Path=''; Value=''; Data=0; Type=''; Target='ms-settings:search-windows' }
        [pscustomobject]@{ Id='notifications'; Name='Review notification senders'; Category='Review'; Risk='None'; Admin=$false; Kind='Settings'; Detail='Turn off noisy app notifications individually.'; Path=''; Value=''; Data=0; Type=''; Target='ms-settings:notifications' }
        [pscustomobject]@{ Id='game-mode'; Name='Review Game Mode'; Category='Review'; Risk='None'; Admin=$false; Kind='Settings'; Detail='Check Game Mode for gaming workloads.'; Path=''; Value=''; Data=0; Type=''; Target='ms-settings:gaming-gamemode' }
        [pscustomobject]@{ Id='temporary-files'; Name='Review temporary files'; Category='Review'; Risk='None'; Admin=$false; Kind='Settings'; Detail='Choose which temporary file categories Windows should remove.'; Path=''; Value=''; Data=0; Type=''; Target='ms-settings:storagesense' }
        [pscustomobject]@{ Id='power-settings'; Name='Review power and battery'; Category='Review'; Risk='None'; Admin=$false; Kind='Settings'; Detail='Balance performance, heat and battery life for this device.'; Path=''; Value=''; Data=0; Type=''; Target='ms-settings:powersleep' }
        [pscustomobject]@{ Id='app-permissions'; Name='Review app permissions'; Category='Review'; Risk='None'; Admin=$false; Kind='Settings'; Detail='Review camera, microphone, location and other app access.'; Path=''; Value=''; Data=0; Type=''; Target='ms-settings:privacy' }
        [pscustomobject]@{ Id='firefox'; Name='Install Firefox'; Category='Apps'; Risk='Low'; Admin=$false; Kind='Package'; Detail='Install Mozilla Firefox with winget from its verified package ID.'; Path=''; Value=''; Data=0; Type=''; Target='Mozilla.Firefox' }
        [pscustomobject]@{ Id='7zip'; Name='Install 7-Zip'; Category='Apps'; Risk='Low'; Admin=$false; Kind='Package'; Detail='Install 7-Zip with winget from its verified package ID.'; Path=''; Value=''; Data=0; Type=''; Target='7zip.7zip' }
        [pscustomobject]@{ Id='vlc'; Name='Install VLC'; Category='Apps'; Risk='Low'; Admin=$false; Kind='Package'; Detail='Install VLC with winget from its verified package ID.'; Path=''; Value=''; Data=0; Type=''; Target='VideoLAN.VLC' }
        [pscustomobject]@{ Id='powertoys'; Name='Install PowerToys'; Category='Apps'; Risk='Low'; Admin=$false; Kind='Package'; Detail='Install Microsoft PowerToys with winget from its verified package ID.'; Path=''; Value=''; Data=0; Type=''; Target='Microsoft.PowerToys' }
        [pscustomobject]@{ Id='flush-dns'; Name='Flush DNS cache'; Category='Network'; Risk='None'; Admin=$false; Kind='Command'; Detail='Clear cached DNS lookups. Useful after changing DNS servers or when a site resolves to an old address.'; Path=''; Value=''; Data=0; Type=''; Target='FlushDns' }
        [pscustomobject]@{ Id='restart-explorer'; Name='Restart File Explorer'; Category='Maintenance'; Risk='Low'; Admin=$false; Kind='Command'; Detail='Restart the Windows shell so taskbar and Explorer changes take effect. Open Explorer windows close.'; Path=''; Value=''; Data=0; Type=''; Target='RestartExplorer' }
        [pscustomobject]@{ Id='upgrade-apps'; Name='Update all apps with winget'; Category='Apps'; Risk='Medium'; Admin=$false; Kind='Command'; Detail='Upgrade every app winget can update. Apps may close while they update.'; Path=''; Value=''; Data=0; Type=''; Target='UpgradeApps' }
        [pscustomobject]@{ Id='export-apps'; Name='Export installed app list'; Category='Apps'; Risk='None'; Admin=$false; Kind='Command'; Detail='Save a winget import file of installed apps to the reports folder, for reinstalling on another PC.'; Path=''; Value=''; Data=0; Type=''; Target='ExportApps' }
        [pscustomobject]@{ Id='atlas'; Name='Install Atlas (auto-select playbook)'; Category='Apps'; Risk='High'; Admin=$false; Kind='Command'; Detail='Detect this Windows build, download the matching Atlas playbook and AME Wizard from GitHub with SHA-256 checks, then open AME Wizard. Builds no release lists, such as Windows 11 22H2, can use {"PatchBuild":true}. Atlas expects a fresh Windows install and has no uninstall.'; Path=''; Value=''; Data=0; Type=''; Target='AtlasInstall' }
        [pscustomobject]@{ Id='driver-export'; Name='Back up installed drivers'; Category='Maintenance'; Risk='None'; Admin=$true; Kind='Command'; Detail='Export third-party drivers to the reports folder so you can reinstall them after a Windows reinstall.'; Path=''; Value=''; Data=0; Type=''; Target='DriverExport' }
        [pscustomobject]@{ Id='disk-health'; Name='Create disk health report'; Category='Diagnostics'; Risk='None'; Admin=$false; Kind='Command'; Detail='Save each physical disk''s health as JSON. As Administrator it also records wear, temperature and error counters.'; Path=''; Value=''; Data=0; Type=''; Target='DiskHealth' }
        [pscustomobject]@{ Id='reliability'; Name='Open Reliability Monitor'; Category='Diagnostics'; Risk='None'; Admin=$false; Kind='Command'; Detail='Show app crashes, failed updates and hardware errors on a timeline.'; Path=''; Value=''; Data=0; Type=''; Target='Reliability' }
        [pscustomobject]@{ Id='wifi-report'; Name='Create Wi-Fi report'; Category='Diagnostics'; Risk='None'; Admin=$true; Kind='Command'; Detail='Save the Windows wireless connection history report (last three days) as HTML.'; Path=''; Value=''; Data=0; Type=''; Target='WifiReport' }
        [pscustomobject]@{ Id='clear-update-cache'; Name='Clear Windows Update download cache'; Category='Maintenance'; Risk='Medium'; Admin=$true; Kind='Command'; Detail='Stop Windows Update, delete downloaded update files, then restart it. Fixes stuck downloads; updates download again.'; Path=''; Value=''; Data=0; Type=''; Target='ClearUpdateCache' }
        [pscustomobject]@{ Id='clear-do-cache'; Name='Clear Delivery Optimization cache'; Category='Maintenance'; Risk='Low'; Admin=$true; Kind='Command'; Detail='Delete cached update and Store files kept for peer sharing.'; Path=''; Value=''; Data=0; Type=''; Target='ClearDoCache' }
        [pscustomobject]@{ Id='network-reset'; Name='Reset Winsock and TCP/IP'; Category='Repair'; Risk='Medium'; Admin=$true; Kind='Command'; Detail='Repair a broken network stack. VPN and custom network settings may need setting up again. Restart required.'; Path=''; Value=''; Data=0; Type=''; Target='NetworkReset' }
        [pscustomobject]@{ Id='defender-scan'; Name='Run Microsoft Defender quick scan'; Category='Maintenance'; Risk='None'; Admin=$true; Kind='Command'; Detail='Scan common malware locations with Microsoft Defender.'; Path=''; Value=''; Data=0; Type=''; Target='DefenderScan' }
        [pscustomobject]@{ Id='sudo'; Name='Enable sudo for Windows'; Category='Quality of life'; Risk='Medium'; Admin=$true; Kind='Command'; Detail='Allow "sudo <command>" to elevate in the same console (inline mode). Requires Windows 11 24H2 or newer. Reset turns it off.'; Path=''; Value=''; Data=0; Type=''; Target='Sudo' }
    )
    $explorerAdvanced = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    $contentDelivery = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
    $registrySets = @(
        (New-JettsRegistryItem -Id 'classic-context-menu' -Name 'Use full right-click menu' -Category 'Quality of life' -Refresh Explorer -Detail 'Show the full classic context menu without "Show more options". Reset restores the Windows 11 menu.' -Entries @(
            @{ Path='HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32'; Name=''; Data=''; Type='String'; Default='<RemoveKey:HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}>' })),
        (New-JettsRegistryItem -Id 'snap-flyout' -Name 'Hide snap layouts on maximize hover' -Category 'Quality of life' -Detail 'Stop the snap layout flyout appearing when hovering the maximize button. Win+Z still opens it.' -Entries @(
            @{ Path=$explorerAdvanced; Name='EnableSnapAssistFlyout'; Data=0; Type='DWord'; Default=1 })),
        (New-JettsRegistryItem -Id 'copilot-button' -Name 'Hide Copilot taskbar button' -Category 'Quality of life' -Refresh Explorer -Detail 'Remove the Copilot button from the taskbar. Copilot itself stays installed.' -Entries @(
            @{ Path=$explorerAdvanced; Name='ShowCopilotButton'; Data=0; Type='DWord'; Default=1 })),
        (New-JettsRegistryItem -Id 'alt-tab-tabs' -Name 'Hide browser tabs in Alt+Tab' -Category 'Quality of life' -Detail 'Show only app windows in Alt+Tab and snap, not individual Edge tabs.' -Entries @(
            @{ Path=$explorerAdvanced; Name='MultiTaskingAltTabFilter'; Data=3; Type='DWord'; Default='<Remove>' })),
        (New-JettsRegistryItem -Id 'start-more-pins' -Name 'Show more pins on Start' -Category 'Quality of life' -Detail 'Use the "More pins" Start layout, with fewer recommendations.' -Entries @(
            @{ Path=$explorerAdvanced; Name='Start_Layout'; Data=1; Type='DWord'; Default='<Remove>' })),
        (New-JettsRegistryItem -Id 'show-desktop-corner' -Name 'Disable Show desktop taskbar corner' -Category 'Quality of life' -Refresh Explorer -Detail 'Stop the far right of the taskbar from minimizing all windows when clicked.' -Entries @(
            @{ Path=$explorerAdvanced; Name='TaskbarSd'; Data=0; Type='DWord'; Default=1 })),
        (New-JettsRegistryItem -Id 'title-full-path' -Name 'Show full path in Explorer title bar' -Category 'Quality of life' -Refresh Explorer -Detail 'Show the complete folder path in the File Explorer title bar and Alt+Tab.' -Entries @(
            @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\CabinetState'; Name='FullPath'; Data=1; Type='DWord'; Default=0 })),
        (New-JettsRegistryItem -Id 'clipboard-history' -Name 'Turn on clipboard history' -Category 'Quality of life' -Detail 'Keep multiple copied items and open them with Win+V. History stays on this PC unless sync is enabled.' -Entries @(
            @{ Path='HKCU:\Software\Microsoft\Clipboard'; Name='EnableClipboardHistory'; Data=1; Type='DWord'; Default=0 })),
        (New-JettsRegistryItem -Id 'menu-delay' -Name 'Open classic submenus faster' -Category 'Quality of life' -Refresh SignOut -Detail 'Reduce the hover delay for classic menus from 400 ms to 100 ms. Modern Windows 11 menus may ignore it.' -Entries @(
            @{ Path='HKCU:\Control Panel\Desktop'; Name='MenuShowDelay'; Data='100'; Type='String'; Default='400' })),
        (New-JettsRegistryItem -Id 'web-search' -Name 'Turn off web results in Start search' -Category 'Privacy' -Refresh Explorer -Detail 'Keep Start and taskbar search local, without Bing suggestions. Uses a per-user policy value.' -Entries @(
            @{ Path='HKCU:\Software\Policies\Microsoft\Windows\Explorer'; Name='DisableSearchBoxSuggestions'; Data=1; Type='DWord'; Default='<Remove>' })),
        (New-JettsRegistryItem -Id 'lockscreen-tips' -Name 'Turn off lock screen tips and facts' -Category 'Focus' -Detail 'Hide fun facts, tips and promotions on the lock screen. Has no effect with some Spotlight builds.' -Entries @(
            @{ Path=$contentDelivery; Name='RotatingLockScreenOverlayEnabled'; Data=0; Type='DWord'; Default=1 },
            @{ Path=$contentDelivery; Name='SubscribedContent-338387Enabled'; Data=0; Type='DWord'; Default=1 })),
        (New-JettsRegistryItem -Id 'lockscreen-toasts' -Name 'Hide notifications on lock screen' -Category 'Privacy' -Detail 'Keep notification content off the lock screen.' -Entries @(
            @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings'; Name='NOC_GLOBAL_SETTING_ALLOW_TOASTS_ABOVE_LOCK'; Data=0; Type='DWord'; Default='<Remove>' })),
        (New-JettsRegistryItem -Id 'startup-delay' -Name 'Remove startup apps delay' -Category 'Performance' -Refresh SignOut -Detail 'Start startup apps immediately after sign-in instead of waiting about 10 seconds.' -Entries @(
            @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize'; Name='StartupDelayInMSec'; Data=0; Type='DWord'; Default='<Remove>' },
            @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize'; Name='WaitForIdleState'; Data=0; Type='DWord'; Default='<Remove>' })),
        (New-JettsRegistryItem -Id 'windowed-games' -Name 'Turn on optimizations for windowed games' -Category 'Gaming' -Detail 'Use the flip presentation model for DirectX 10/11 games in windowed and borderless mode, lowering latency. Restart the game to apply.' -Entries @(
            @{ Path='HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'; Name='DirectXUserGlobalSettings'; Field='SwapEffectUpgradeEnable'; Data='1'; Type='String'; Default='0' })),
        (New-JettsRegistryItem -Id 'keyboard-repeat' -Name 'Fastest keyboard repeat' -Category 'Accessibility' -Refresh SignOut -Detail 'Use the shortest repeat delay and fastest repeat rate for held keys.' -Entries @(
            @{ Path='HKCU:\Control Panel\Keyboard'; Name='KeyboardDelay'; Data='0'; Type='String'; Default='1' },
            @{ Path='HKCU:\Control Panel\Keyboard'; Name='KeyboardSpeed'; Data='31'; Type='String'; Default='31' })),
        (New-JettsRegistryItem -Id 'track-progs' -Name 'Stop tracking app launches' -Category 'Privacy' -Refresh Explorer -Detail 'Stop Windows recording which apps you start. Most used apps on Start and in search stop updating.' -Entries @(
            @{ Path=$explorerAdvanced; Name='Start_TrackProgs'; Data=0; Type='DWord'; Default=1 })),
        (New-JettsRegistryItem -Id 'explorer-separate' -Name 'Open folders in a separate process' -Category 'Quality of life' -Refresh SignOut -Detail 'Run File Explorer windows apart from the taskbar, so a hung folder window does not freeze the desktop. Uses a little more memory.' -Entries @(
            @{ Path=$explorerAdvanced; Name='SeparateProcess'; Data=1; Type='DWord'; Default=0 })),
        (New-JettsRegistryItem -Id 'power-throttling' -Name 'Turn off power throttling' -Category 'Performance' -Risk 'Medium' -Admin -Refresh Restart -Detail 'Stop Windows putting background apps into efficiency mode. Helps background renders and downloads; laptops use more battery.' -Entries @(
            @{ Path='HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling'; Name='PowerThrottlingOff'; Data=1; Type='DWord'; Default='<Remove>' })),
        (New-JettsRegistryItem -Id 'fast-startup' -Name 'Disable Fast Startup' -Category 'Power' -Risk 'Medium' -Admin -Refresh Restart -Detail 'Make Shut down a full shutdown. Helps with dual boot, driver and update issues; cold boots get a little slower.' -Entries @(
            @{ Path='HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power'; Name='HiberbootEnabled'; Data=0; Type='DWord'; Default=1 })),
        (New-JettsRegistryItem -Id 'memory-integrity' -Name 'Turn off Memory Integrity' -Category 'Gaming' -Risk 'High' -Admin -Refresh Restart -Detail 'Microsoft-documented gaming tweak: stops Hypervisor-protected Code Integrity, which can cost frames on some PCs. Kernel memory loses protection against injected code and unsigned drivers. Has no effect if enabled with UEFI lock. Turn it back on when you are not gaming.' -Entries @(
            @{ Path='HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity'; Name='Enabled'; Data=0; Type='DWord'; Default=1 })),
        (New-JettsRegistryItem -Id 'disable-fth' -Name 'Turn off Fault Tolerant Heap' -Category 'Performance' -Admin -Refresh Restart -Detail 'Stop Windows slowing down apps that crashed before with heap mitigations. Same as Atlas. Buggy apps may crash more often instead of running slower.' -Entries @(
            @{ Path='HKLM:\SOFTWARE\Microsoft\FTH'; Name='Enabled'; Data=0; Type='DWord'; Default=1 })),
        (New-JettsRegistryItem -Id 'smb-throttling' -Name 'Turn off SMB bandwidth throttling' -Category 'Network' -Admin -Detail 'Let file copies to network shares use the full link on high-latency connections. Same as Atlas. No effect without network shares.' -Entries @(
            @{ Path='HKLM:\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters'; Name='DisableBandwidthThrottling'; Data=1; Type='DWord'; Default='<Remove>' })),
        (New-JettsRegistryItem -Id 'mouse-hover-time' -Name 'Show hover previews faster' -Category 'Quality of life' -Refresh SignOut -Detail 'Cut the mouse hover delay for taskbar previews and tooltips from 400 ms to 20 ms. Same as Atlas.' -Entries @(
            @{ Path='HKCU:\Control Panel\Mouse'; Name='MouseHoverTime'; Data='20'; Type='String'; Default='400' }))
    )
    # Windows defaults used by the Reset variant of the single-value registry actions.
    $defaults = @{
        'transparency'=1; 'animations'='1'; 'taskbar-animations'=1; 'tips'=1; 'suggestions'=1; 'tailored'=1; 'game-capture'=1
        'file-extensions'=1; 'hidden-files'=2; 'explorer-thispc'='<Remove>'; 'explorer-recent'=1; 'explorer-frequent'=1; 'advertising-id'=1
        'dark-apps'=1; 'dark-system'=1; 'taskbar-left'=1; 'taskbar-search'='<Remove>'; 'task-view'=1; 'end-task'=0; 'scrollbars'=1
    }
    $refresh = @{ 'animations'='SignOut'; 'taskbar-animations'='Explorer'; 'taskbar-left'='Explorer'; 'taskbar-search'='Explorer'; 'task-view'='Explorer'; 'end-task'='Explorer'; 'explorer-recent'='Explorer'; 'explorer-frequent'='Explorer'; 'game-capture'='SignOut' }
    foreach ($item in $builtIn) {
        $entries = if ($item.Kind -eq 'Registry') { @([pscustomobject]@{ Path=$item.Path; Name=$item.Value; Data=$item.Data; Type=$item.Type; Default=$defaults[$item.Id] }) } else { @() }
        $item | Add-Member -NotePropertyName Entries -NotePropertyValue $entries
        $item | Add-Member -NotePropertyName Refresh -NotePropertyValue ([string]$refresh[$item.Id])
    }
    $script:CatalogCache = @($builtIn) + @($registrySets) + @(Get-JettsAdvancedCatalog)
    $script:CatalogIndex = @{}
    foreach ($item in $script:CatalogCache) { $script:CatalogIndex[$item.Id] = $item }
    return $script:CatalogCache
}

function New-JettsRegistryItem {
    param([string]$Id, [string]$Name, [string]$Category, [string]$Risk='Low', [switch]$Admin, [string]$Detail, [ValidateSet('','Explorer','SignOut','Restart')][string]$Refresh='', [hashtable[]]$Entries)
    $first = $Entries[0]
    [pscustomobject]@{
        Id=$Id; Name=$Name; Category=$Category; Risk=$Risk; Admin=[bool]$Admin; Kind='Registry'; Detail=$Detail
        Path=$first.Path; Value=$first.Name; Data=$first.Data; Type=$first.Type; Target=''
        Entries=@($Entries | ForEach-Object { [pscustomobject]$_ }); Refresh=$Refresh
    }
}

function Get-JettsItem {
    param([Parameter(Mandatory)][string]$Id)
    $null = Get-JettsCatalog
    $item = $script:CatalogIndex[$Id]
    if (-not $item) { throw "Unknown action: $Id" }
    return $item
}

function Get-JettsRegistryCurrent {
    # Returns @{ Exists; Value; Kind } for a value, treating Name '' as the key's default value.
    param([string]$Path, [string]$Name)
    if (-not (Test-Path -LiteralPath $Path)) { return [pscustomobject]@{ KeyExists=$false; Exists=$false; Value=$null; Kind=$null } }
    $key = Get-Item -LiteralPath $Path
    if ($key.GetValueNames() -notcontains $Name) { return [pscustomobject]@{ KeyExists=$true; Exists=$false; Value=$null; Kind=$null } }
    return [pscustomobject]@{ KeyExists=$true; Exists=$true; Value=$key.GetValue($Name, $null, 'DoNotExpandEnvironmentNames'); Kind=[string]$key.GetValueKind($Name) }
}

function Get-JettsMissingKeyRoot {
    # The highest ancestor of Path that does not exist yet, so undo can remove keys Jetts created.
    param([string]$Path)
    $missing = $null
    $current = $Path
    while ($current -and -not (Test-Path -LiteralPath $current)) {
        $missing = $current
        $parent = Split-Path -Path $current -Parent
        if (-not $parent -or $parent -eq $current -or $parent -match '^[A-Za-z]+:\\?$') { break }
        $current = $parent
    }
    return $missing
}

function Set-JettsRegistryValue {
    param([string]$Path, [string]$Name, [object]$Data, [string]$Type)
    if (-not (Test-Path -LiteralPath $Path)) { New-Item -Path $Path -Force | Out-Null }
    if ($Name -eq '') { Set-Item -LiteralPath $Path -Value ([string]$Data); return }
    New-ItemProperty -LiteralPath $Path -Name $Name -PropertyType $Type -Value $Data -Force | Out-Null
}

function Remove-JettsRegistryValue {
    param([string]$Path, [string]$Name)
    if (-not (Test-Path -LiteralPath $Path)) { return }
    if ($Name -eq '') { $Name = '(default)' }
    Remove-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction SilentlyContinue
}

function ConvertFrom-JettsFieldString([string]$Text) {
    # Parses "Key=Value;Key2=Value2;" strings such as DirectXUserGlobalSettings, keeping their order.
    $fields = [ordered]@{}
    foreach ($part in ($Text -split ';')) { if ($part -match '^\s*([^=]+?)\s*=(.*)$') { $fields[$Matches[1]] = $Matches[2] } }
    return $fields
}

function Get-JettsEntryCurrent {
    # Like Get-JettsRegistryCurrent, but an entry with a Field reads one Key=Value part of a string value.
    param([object]$Entry)
    $current = Get-JettsRegistryCurrent -Path $Entry.Path -Name $Entry.Name
    if (-not $Entry.PSObject.Properties['Field'] -or -not $current.Exists) { return $current }
    $fields = ConvertFrom-JettsFieldString ([string]$current.Value)
    if (-not $fields.Contains($Entry.Field)) { return [pscustomobject]@{ KeyExists=$true; Exists=$false; Value=$null; Kind=$current.Kind } }
    return [pscustomobject]@{ KeyExists=$true; Exists=$true; Value=$fields[$Entry.Field]; Kind=$current.Kind }
}

function Set-JettsEntryData {
    param([object]$Entry, [object]$Data, [switch]$Remove)
    if (-not $Entry.PSObject.Properties['Field']) {
        if ($Remove) { Remove-JettsRegistryValue -Path $Entry.Path -Name $Entry.Name }
        else { Set-JettsRegistryValue -Path $Entry.Path -Name $Entry.Name -Data $Data -Type $Entry.Type }
        return
    }
    $current = Get-JettsRegistryCurrent -Path $Entry.Path -Name $Entry.Name
    $fields = if ($current.Exists) { ConvertFrom-JettsFieldString ([string]$current.Value) } else { [ordered]@{} }
    if ($Remove) { $fields.Remove($Entry.Field) } else { $fields[$Entry.Field] = [string]$Data }
    $text = (@($fields.Keys | ForEach-Object { "$_=$($fields[$_])" }) -join ';')
    if ($text) { $text += ';' }
    Set-JettsRegistryValue -Path $Entry.Path -Name $Entry.Name -Data $text -Type 'String'
}

function Write-JettsHistory {
    param([object]$Result, [string]$Variant)
    try {
        New-Item -ItemType Directory -Path $script:DataRoot -Force | Out-Null
        $line = [pscustomobject]@{ Time=(Get-Date).ToString('o'); Id=$Result.Id; Variant=$Variant; Result=$Result.Result; Detail=$Result.Detail; User=$env:USERNAME } | ConvertTo-Json -Compress
        Add-Content -LiteralPath (Join-Path $script:DataRoot 'history.jsonl') -Value $line -Encoding UTF8
    } catch { }
}

function Get-JettsIsAdmin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-JettsState {
    param([Parameter(Mandatory)][string]$Id)
    $item = Get-JettsItem -Id $Id
    if ($item.Kind -in @('WinUtilNative','SophiaNative')) { return Get-JettsNativeState -Item $item }
    if ($item.Kind -eq 'Registry') {
        $applied = 0; $first = $null
        foreach ($entry in $item.Entries) {
            $current = Get-JettsEntryCurrent -Entry $entry
            if ($current.Exists -and [string]$current.Value -eq [string]$entry.Data) { $applied++; continue }
            if ($current.Exists -and $null -eq $first) { $first = $current.Value }
        }
        if ($applied -eq @($item.Entries).Count) { return 'Applied' }
        if ($applied) { return 'Partly applied' }
        if ($null -ne $first) { return "Current: $first" }
        return 'Not set'
    }
    if ($item.Kind -eq 'Power') {
        $output = (& powercfg.exe /getactivescheme 2>&1 | Out-String)
        if ($output -match '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c') { return 'Applied' }
        return 'Other plan active'
    }
    if ($item.Kind -eq 'Settings') { return 'Opens Settings' }
    if ($item.Kind -eq 'Package') { return 'Install on demand' }
    if ($item.Target -eq 'Sudo') {
        $sudo = Get-JettsRegistryCurrent -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Sudo' -Name 'Enabled'
        if ($sudo.Exists -and [int]$sudo.Value -gt 0) { return 'Applied' }
        return 'Not set'
    }
    return 'Runs on demand'
}

function Save-JettsBackup {
    param([object]$Record)
    $backupDir = Join-Path $script:DataRoot 'backups'
    New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
    $path = Join-Path $backupDir ($Record.Timestamp + '-' + $Record.Id + '-' + [guid]::NewGuid().ToString('N').Substring(0,8) + '.json')
    $Record | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $path -Encoding UTF8
    return $path
}

function Get-JettsPreview {
    param([object]$Item, [string]$Variant)
    $id = $Item.Id
    $reversible = $Item.Kind -in @('Registry','Power')
    if ($Item.Kind -eq 'WinUtilNative') {
        $sourceEntry = Get-JettsNativeSourceEntry -Id $id
        $hasScript = @($sourceEntry.invokeScript | Where-Object { $_ }).Count -gt 0
        if ($sourceEntry.id -in @('WPFToggleDarkMode','WPFToggleShowExt','WPFToggleHiddenFiles','WPFToggleStartMenuRecommendations','WPFToggleTaskbarAlignment')) { $hasScript = $false }
        $reversible = -not $hasScript -and (@($sourceEntry.registry | Where-Object { $_ }).Count -gt 0 -or @($sourceEntry.service | Where-Object { $_ }).Count -gt 0)
        if ($sourceEntry.id -in @('WPFchangedns','WPFAddUltPerf','WPFRemoveUltPerf')) { $reversible = $true }
    }
    $detail = $Item.Detail
    if ($Item.Kind -eq 'Registry') {
        $changes = foreach ($entry in $Item.Entries) {
            $current = Get-JettsEntryCurrent -Entry $entry
            $now = if (-not $current.Exists) { '<not set>' } elseif ([string]$current.Value -eq '') { '<empty>' } else { [string]$current.Value }
            $target = if ($Variant -eq 'Reset') { [string]$entry.Default } else { [string]$entry.Data }
            if (-not $target) { $target = '<empty>' }
            if ($target -match '^<RemoveKey:(.+)>$') { $target = "<delete key $($Matches[1])>" }
            if ($target -eq '<Remove>') { $target = '<delete value>' }
            $label = if ($entry.Name) { $entry.Name } else { '(default)' }
            if ($entry.PSObject.Properties['Field']) { $label += " [$($entry.Field)]" }
            "$($entry.Path)\$label : $now -> $target"
        }
        $detail += ' Changes: ' + ($changes -join '; ')
    }
    if ($Variant -eq 'Reset' -and $Item.Kind -eq 'SophiaNative') { $detail += ' Reset needs explicit parameters in -ArgumentJson.' }
    if ($Variant -eq 'Reset' -and $Item.Kind -eq 'WinUtilNative') {
        $sourceEntry = Get-JettsNativeSourceEntry -Id $id
        if (@($sourceEntry.invokeScript | Where-Object { $_ }).Count -and -not @($sourceEntry.undoScript | Where-Object { $_ }).Count) { $detail += ' Reset may leave scripted effects in place.' }
    }
    if ($Variant -eq 'Reset' -and ($Item.Kind -in @('Package','Power') -or ($Item.Kind -eq 'Command' -and $Item.Target -ne 'Sudo'))) { $detail += ' This action has no reset; use Undo for reversible changes.' }
    if ($Item.Refresh) {
        $when = switch ($Item.Refresh) { 'Explorer' { 'an Explorer restart' } 'SignOut' { 'sign-out' } 'Restart' { 'a PC restart' } }
        $detail += " Takes effect after $when."
    }
    return [pscustomobject]@{ Id=$id; Result='Preview'; Detail=$detail; Risk=$Item.Risk; Reversible=$reversible; Variant=$Variant; Refresh=$Item.Refresh }
}

function Invoke-JettsAction {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Id, [switch]$Apply, [ValidateSet('Apply','Reset')][string]$Variant='Apply', [string]$ArgumentJson)
    $item = Get-JettsItem -Id $Id
    if (-not $Apply) { return Get-JettsPreview -Item $item -Variant $Variant }
    if ($item.Admin -and -not (Get-JettsIsAdmin)) { throw "$Id needs an elevated PowerShell session." }
    try {
        $result = Invoke-JettsApplyCore -Item $item -Variant $Variant -ArgumentJson $ArgumentJson
    } catch {
        Write-JettsHistory -Result ([pscustomobject]@{ Id=$Id; Result='Failed'; Detail=$_.Exception.Message }) -Variant $Variant
        throw
    }
    if ($result -and -not $result.PSObject.Properties['Refresh']) { $result | Add-Member -NotePropertyName Refresh -NotePropertyValue $item.Refresh }
    Write-JettsHistory -Result $result -Variant $Variant
    return $result
}

function Invoke-JettsApplyCore {
    param([object]$Item, [string]$Variant, [string]$ArgumentJson)
    $Id = $Item.Id
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    switch ($Item.Kind) {
        'WinUtilNative' { return Invoke-JettsWinUtilNative -Id $Id -Variant $Variant -ArgumentJson $ArgumentJson }
        'SophiaNative' { return Invoke-JettsSophiaNative -Id $Id -ArgumentJson $ArgumentJson -Variant $Variant }
        'Registry' {
            if ($Variant -eq 'Reset') {
                foreach ($entry in $Item.Entries) { if ($null -eq $entry.Default) { throw "$Id has no known Windows default; use Undo instead." } }
            }
            $before = @(foreach ($entry in $Item.Entries) {
                $current = Get-JettsRegistryCurrent -Path $entry.Path -Name $entry.Name
                [pscustomobject]@{ Path=$entry.Path; Name=$entry.Name; ValueExisted=$current.Exists; OldValue=$current.Value; OldType=$current.Kind; CreatedKey=(Get-JettsMissingKeyRoot -Path $entry.Path) }
            })
            $backup = Save-JettsBackup ([pscustomobject]@{ Id=$Id; Kind='RegistrySet'; Timestamp=$stamp; Variant=$Variant; Entries=$before; Undone=$false })
            foreach ($entry in $Item.Entries) {
                if ($Variant -eq 'Reset') {
                    $default = [string]$entry.Default
                    if ($default -eq '<Remove>') { Set-JettsEntryData -Entry $entry -Remove }
                    elseif ($default -match '^<RemoveKey:(.+)>$') { if (Test-Path -LiteralPath $Matches[1]) { Remove-Item -LiteralPath $Matches[1] -Recurse -Force } }
                    else { Set-JettsEntryData -Entry $entry -Data $entry.Default }
                } else {
                    Set-JettsEntryData -Entry $entry -Data $entry.Data
                }
            }
            $result = if ($Variant -eq 'Reset') { 'Reset' } else { 'Applied' }
            return [pscustomobject]@{ Id=$Id; Result=$result; Detail="Backup: $backup"; Reversible=$true }
        }
        'Power' {
            if ($Variant -eq 'Reset') { throw "$Id has no reset; use Undo to restore the previous plan." }
            $output = (& powercfg.exe /getactivescheme 2>&1 | Out-String)
            if ($LASTEXITCODE -ne 0 -or $output -notmatch '[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}') { throw 'Could not read the active power plan.' }
            $oldGuid = $Matches[0]
            $backup = Save-JettsBackup ([pscustomobject]@{ Id=$Id; Kind='Power'; Timestamp=$stamp; OldGuid=$oldGuid; Undone=$false })
            & powercfg.exe /setactive $Item.Target | Out-Null
            if ($LASTEXITCODE -ne 0) { throw 'Windows could not activate the high performance plan.' }
            return [pscustomobject]@{ Id=$Id; Result='Applied'; Detail="Backup: $backup"; Reversible=$true }
        }
        'Settings' {
            Start-Process $Item.Target
            return [pscustomobject]@{ Id=$Id; Result='Opened'; Detail=$Item.Target; Reversible=$false }
        }
        'Package' {
            if ($Variant -eq 'Reset') { throw "$Id has no reset; uninstall the app from Settings." }
            Assert-JettsWinget
            & winget.exe install --id $Item.Target --exact --source winget --accept-source-agreements --accept-package-agreements --disable-interactivity
            if ($LASTEXITCODE -ne 0) { throw "winget failed with code $LASTEXITCODE" }
            return [pscustomobject]@{ Id=$Id; Result='Installed'; Detail=$Item.Target; Reversible=$false }
        }
        'Command' {
            if ($Variant -eq 'Reset' -and $Item.Target -ne 'Sudo') { throw "$Id has no reset." }
            $reportDir = Join-Path $script:DataRoot 'reports'
            New-Item -ItemType Directory -Path $reportDir -Force | Out-Null
            switch ($Item.Target) {
                'OptimizeVolume' { $drive = $env:SystemDrive.TrimEnd(':','\'); Optimize-Volume -DriveLetter $drive -ErrorAction Stop -Verbose 4>&1 | Out-String | Out-Null }
                'ComponentCleanup' { & dism.exe /Online /Cleanup-Image /StartComponentCleanup; if ($LASTEXITCODE -ne 0) { throw "DISM failed: $LASTEXITCODE" } }
                'RestorePoint' { New-JettsRestorePoint -Description "Jetts Optimizer $stamp" }
                'DiskCleanup' { Start-Process cleanmgr.exe; return [pscustomobject]@{ Id=$Id; Result='Opened'; Detail='Disk Cleanup'; Reversible=$false } }
                'SystemRepair' { & dism.exe /Online /Cleanup-Image /RestoreHealth; if ($LASTEXITCODE -ne 0) { throw "DISM failed: $LASTEXITCODE" }; & sfc.exe /scannow; if ($LASTEXITCODE -ne 0) { throw "SFC finished with code $LASTEXITCODE; review its output" } }
                'BatteryReport' { $file = Join-Path $reportDir "battery-$stamp.html"; & powercfg.exe /batteryreport /output $file; if ($LASTEXITCODE -ne 0) { throw 'Battery report failed.' }; return [pscustomobject]@{ Id=$Id; Result='Created'; Detail=$file; Reversible=$false } }
                'EnergyReport' { $file = Join-Path $reportDir "energy-$stamp.html"; & powercfg.exe /energy /duration 60 /output $file; if ($LASTEXITCODE -ne 0) { throw 'Energy report failed.' }; return [pscustomobject]@{ Id=$Id; Result='Created'; Detail=$file; Reversible=$false } }
                'SystemSnapshot' {
                    $file = Join-Path $reportDir "system-$stamp.json"
                    $os = Get-CimInstance Win32_OperatingSystem
                    $computer = Get-CimInstance Win32_ComputerSystem
                    $snapshot = [ordered]@{
                        CapturedAt = (Get-Date).ToString('o')
                        OS = $os.Caption
                        Version = $os.Version
                        LastBoot = $os.LastBootUpTime
                        MemoryGiB = [math]::Round($computer.TotalPhysicalMemory / 1GB, 2)
                        FixedDisks = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | Select-Object DeviceID,VolumeName,@{Name='SizeGiB';Expression={[math]::Round($_.Size/1GB,2)}},@{Name='FreeGiB';Expression={[math]::Round($_.FreeSpace/1GB,2)}})
                        Startup = @(Get-CimInstance Win32_StartupCommand | Select-Object Name,Location,User)
                    }
                    $snapshot | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $file -Encoding UTF8
                    return [pscustomobject]@{ Id=$Id; Result='Created'; Detail=$file; Reversible=$false }
                }
                'AtlasInstall' {
                    $options = ConvertFrom-JettsArgumentJson -ArgumentJson $ArgumentJson
                    $atlasArgs = @{}
                    foreach ($name in @('PatchBuild','Force','IncludePrerelease')) { if ($options.ContainsKey($name)) { $atlasArgs[$name] = [bool]$options[$name] } }
                    if ($options.ContainsKey('Version')) { $atlasArgs['Version'] = [string]$options['Version'] }
                    return Install-JettsAtlas @atlasArgs
                }
                'DriverExport' {
                    $folder = Join-Path $reportDir "drivers-$stamp"
                    New-Item -ItemType Directory -Path $folder -Force | Out-Null
                    $count = @(Export-WindowsDriver -Online -Destination $folder -ErrorAction Stop).Count
                    return [pscustomobject]@{ Id=$Id; Result='Created'; Detail="$count driver package(s) in $folder (reinstall with: pnputil /add-driver `"$folder\*.inf`" /subdirs /install)"; Reversible=$false }
                }
                'DiskHealth' {
                    $file = Join-Path $reportDir "disks-$stamp.json"
                    $disks = @(foreach ($disk in Get-PhysicalDisk) {
                        $counters = $disk | Get-StorageReliabilityCounter -ErrorAction SilentlyContinue
                        [pscustomobject][ordered]@{
                            Name=$disk.FriendlyName; Media=[string]$disk.MediaType; Bus=[string]$disk.BusType; SizeGB=[math]::Round($disk.Size/1GB)
                            Health=[string]$disk.HealthStatus; Status=(@($disk.OperationalStatus | ForEach-Object { [string]$_ }) -join ', ')
                            WearPercent=$(if ($counters) { $counters.Wear }); TemperatureC=$(if ($counters) { $counters.Temperature }); PowerOnHours=$(if ($counters) { $counters.PowerOnHours })
                            ReadErrors=$(if ($counters) { $counters.ReadErrorsUncorrected }); WriteErrors=$(if ($counters) { $counters.WriteErrorsUncorrected })
                        }
                    })
                    ConvertTo-Json -InputObject $disks -Depth 4 | Set-Content -LiteralPath $file -Encoding UTF8
                    $bad = @($disks | Where-Object { $_.Health -ne 'Healthy' })
                    $summary = if ($bad.Count) { "WARNING: $(@($bad.Name) -join ', ') not healthy." } else { "All $($disks.Count) disk(s) report Healthy." }
                    return [pscustomobject]@{ Id=$Id; Result='Created'; Detail="$summary $file"; Reversible=$false }
                }
                'Reliability' { Start-Process perfmon.exe -ArgumentList '/rel'; return [pscustomobject]@{ Id=$Id; Result='Opened'; Detail='Reliability Monitor'; Reversible=$false } }
                'WifiReport' {
                    & netsh.exe wlan show wlanreport | Out-Null
                    $source = Join-Path $env:ProgramData 'Microsoft\Windows\WlanReport\wlan-report-latest.html'
                    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $source)) { throw 'Wi-Fi report failed. This PC may have no wireless adapter.' }
                    $file = Join-Path $reportDir "wifi-$stamp.html"
                    Copy-Item -LiteralPath $source -Destination $file -Force
                    return [pscustomobject]@{ Id=$Id; Result='Created'; Detail=$file; Reversible=$false }
                }
                'ClearUpdateCache' {
                    $download = Join-Path $env:SystemRoot 'SoftwareDistribution\Download'
                    $services = @('wuauserv','bits','dosvc')
                    $running = @($services | Where-Object { (Get-Service -Name $_ -ErrorAction SilentlyContinue).Status -eq 'Running' })
                    foreach ($name in $services) { Stop-Service -Name $name -Force -ErrorAction SilentlyContinue }
                    $size = 0
                    try {
                        $size = [double](Get-ChildItem -LiteralPath $download -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
                        Get-ChildItem -LiteralPath $download -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
                    } finally { foreach ($name in $running) { Start-Service -Name $name -ErrorAction SilentlyContinue } }
                    return [pscustomobject]@{ Id=$Id; Result='Completed'; Detail=('Removed {0:N0} MB of downloaded updates.' -f ($size / 1MB)); Reversible=$false }
                }
                'ClearDoCache' { Delete-DeliveryOptimizationCache -Force -ErrorAction Stop }
                'NetworkReset' {
                    & netsh.exe winsock reset | Out-Null; if ($LASTEXITCODE -ne 0) { throw "Winsock reset failed: $LASTEXITCODE" }
                    & netsh.exe int ip reset | Out-Null; if ($LASTEXITCODE -ne 0) { throw "TCP/IP reset failed: $LASTEXITCODE" }
                    return [pscustomobject]@{ Id=$Id; Result='Completed'; Detail='Network stack reset. Restart the PC to finish.'; Reversible=$false; Refresh='Restart' }
                }
                'DefenderScan' { Start-MpScan -ScanType QuickScan -ErrorAction Stop }
                'FlushDns' { & ipconfig.exe /flushdns | Out-Null; if ($LASTEXITCODE -ne 0) { throw "ipconfig failed: $LASTEXITCODE" } }
                'RestartExplorer' { Restart-JettsExplorer }
                'UpgradeApps' {
                    Assert-JettsWinget
                    & winget.exe upgrade --all --source winget --accept-source-agreements --accept-package-agreements --disable-interactivity
                    if ($LASTEXITCODE -ne 0) { throw "winget finished with code $LASTEXITCODE; some apps may not have updated." }
                }
                'ExportApps' {
                    Assert-JettsWinget
                    $file = Join-Path $reportDir "apps-$stamp.json"
                    & winget.exe export --output $file --source winget --accept-source-agreements --disable-interactivity | Out-Null
                    if (-not (Test-Path -LiteralPath $file)) { throw "winget export failed with code $LASTEXITCODE" }
                    return [pscustomobject]@{ Id=$Id; Result='Created'; Detail="$file (reinstall with: winget import -i `"$file`")"; Reversible=$false }
                }
                'Sudo' {
                    $sudo = Join-Path $env:SystemRoot 'System32\sudo.exe'
                    if (-not (Test-Path -LiteralPath $sudo)) { throw 'sudo for Windows needs Windows 11 24H2 or newer.' }
                    $mode = if ($Variant -eq 'Reset') { 'disable' } else { 'normal' }
                    & $sudo config --enable $mode | Out-Null
                    if ($LASTEXITCODE -ne 0) { throw "sudo config failed with code $LASTEXITCODE" }
                    $label = if ($Variant -eq 'Reset') { 'Reset' } else { 'Applied' }
                    return [pscustomobject]@{ Id=$Id; Result=$label; Detail="sudo mode: $mode"; Reversible=$false }
                }
                default { throw "Unsupported command: $($Item.Target)" }
            }
            return [pscustomobject]@{ Id=$Id; Result='Completed'; Detail=$Item.Detail; Reversible=$false }
        }
    }
}

function Assert-JettsWinget {
    if (-not (Get-Command winget.exe -ErrorAction SilentlyContinue)) { throw 'winget is unavailable. Install App Installer from the Microsoft Store.' }
}

function Restart-JettsExplorer {
    $session = [Diagnostics.Process]::GetCurrentProcess().SessionId
    Get-Process explorer -ErrorAction SilentlyContinue | Where-Object SessionId -eq $session | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 800
    # Windows usually relaunches the shell itself; start it only if it did not.
    if (-not (Get-Process explorer -ErrorAction SilentlyContinue | Where-Object SessionId -eq $session)) { Start-Process explorer.exe }
}

function New-JettsRestorePoint {
    param([string]$Description = ('Jetts Optimizer ' + (Get-Date -Format 'yyyyMMdd-HHmmss')))
    if (-not (Get-JettsIsAdmin)) { throw 'Creating a restore point needs an elevated PowerShell session.' }
    # Windows normally allows one restore point per 24 hours; lift that for this call only.
    $key = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
    $previous = Get-JettsRegistryCurrent -Path $key -Name 'SystemRestorePointCreationFrequency'
    Set-JettsRegistryValue -Path $key -Name 'SystemRestorePointCreationFrequency' -Data 0 -Type 'DWord'
    try { Checkpoint-Computer -Description $Description -RestorePointType MODIFY_SETTINGS -ErrorAction Stop }
    finally {
        if ($previous.Exists) { Set-JettsRegistryValue -Path $key -Name 'SystemRestorePointCreationFrequency' -Data $previous.Value -Type $previous.Kind }
        else { Remove-JettsRegistryValue -Path $key -Name 'SystemRestorePointCreationFrequency' }
    }
}

function Get-JettsHistory {
    # Backups newest first. Each File can be passed to Undo-JettsBackup.
    param([switch]$IncludeUndone)
    $null = Get-JettsCatalog
    $backupDir = Join-Path $script:DataRoot 'backups'
    if (-not (Test-Path -LiteralPath $backupDir)) { return }
    Get-ChildItem -LiteralPath $backupDir -Filter '*.json' | ForEach-Object {
        $record = $null
        try { $record = Get-Content -LiteralPath $_.FullName -Raw | ConvertFrom-Json } catch { }
        if ($record -and ($IncludeUndone -or -not $record.Undone)) {
            $known = $script:CatalogIndex[[string]$record.Id]
            $name = if ($known) { $known.Name } else { [string]$record.Id }
            [pscustomobject]@{ Created=$_.CreationTime; Id=[string]$record.Id; Name=$name; Kind=[string]$record.Kind; Undone=[bool]$record.Undone; File=$_.FullName }
        }
    } | Sort-Object Created -Descending
}

function Undo-JettsLatest {
    $candidate = Get-JettsHistory | Select-Object -First 1
    if (-not $candidate) { throw 'No active backup found.' }
    return Undo-JettsBackup -File $candidate.File
}

function Undo-JettsBackup {
    param([Parameter(Mandatory)][string]$File)
    $null = Get-JettsCatalog
    if (-not (Test-Path -LiteralPath $File)) { throw "Backup not found: $File" }
    $record = Get-Content -LiteralPath $File -Raw | ConvertFrom-Json
    if ($record.Undone) { throw "This change was already undone: $File" }
    $nativeDetail = $null
    switch ($record.Kind) {
        'Registry' {
            if ($record.ValueExisted) {
                if (-not (Test-Path -LiteralPath $record.Path)) { New-Item -Path $record.Path -Force | Out-Null }
                New-ItemProperty -LiteralPath $record.Path -Name $record.Value -PropertyType $record.OldType -Value $record.OldValue -Force | Out-Null
            } elseif (Test-Path -LiteralPath $record.Path) {
                Remove-ItemProperty -LiteralPath $record.Path -Name $record.Value -ErrorAction SilentlyContinue
            }
        }
        'RegistrySet' {
            $entries = @($record.Entries)
            [array]::Reverse($entries)
            foreach ($entry in $entries) {
                if ($entry.ValueExisted) {
                    $data = $entry.OldValue
                    if ($entry.OldType -eq 'Binary') { $data = [byte[]]@($data) }
                    if ($entry.OldType -eq 'MultiString') { $data = [string[]]@($data) }
                    Set-JettsRegistryValue -Path $entry.Path -Name $entry.Name -Data $data -Type $entry.OldType
                } elseif ($entry.CreatedKey -and (Test-Path -LiteralPath $entry.CreatedKey)) {
                    Remove-Item -LiteralPath $entry.CreatedKey -Recurse -Force
                } else {
                    Remove-JettsRegistryValue -Path $entry.Path -Name $entry.Name
                }
            }
        }
        'Power' { & powercfg.exe /setactive $record.OldGuid | Out-Null; if ($LASTEXITCODE -ne 0) { throw 'Could not restore the prior power plan.' } }
        { $_ -in @('WinUtilNative','DnsNative','UltimateAdd','UltimateRemove') } { $nativeDetail = Undo-JettsNativeRecord -Record $record }
        default { throw "Unsupported backup kind: $($record.Kind)" }
    }
    $record.Undone = $true
    $record | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $File -Encoding UTF8
    $detail = if ($nativeDetail) { "$nativeDetail Backup: $File" } else { $File }
    $known = $script:CatalogIndex[[string]$record.Id]
    $refresh = if ($known) { $known.Refresh } else { '' }
    $result = [pscustomobject]@{ Id=$record.Id; Result='Undone'; Detail=$detail; Refresh=$refresh }
    Write-JettsHistory -Result $result -Variant 'Undo'
    return $result
}

function Get-JettsActionHelp {
    # Example -ArgumentJson objects for actions that take parameters.
    param([Parameter(Mandatory)][string]$Id)
    $item = Get-JettsItem -Id $Id
    if ($item.Kind -eq 'SophiaNative') {
        $entry = Get-JettsNativeSourceEntry -Id $Id
        Import-JettsSophia | Out-Null
        $command = Get-Command -Module SophiaScript -Name $entry.id -ErrorAction Stop
        $common = @([System.Management.Automation.Cmdlet]::CommonParameters) + @([System.Management.Automation.Cmdlet]::OptionalCommonParameters)
        $sets = foreach ($set in $command.ParameterSets) {
            $parameters = foreach ($p in $set.Parameters) {
                if ($common -contains $p.Name) { continue }
                $values = @($p.Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] } | ForEach-Object { $_.ValidValues }) -join '|'
                $type = if ($p.ParameterType -eq [switch]) { 'true' } elseif ($values) { "`"$values`"" } else { "<$($p.ParameterType.Name)>" }
                "`"$($p.Name)`":$type"
            }
            if ($parameters) { '{' + ($parameters -join ',') + '}' }
        }
        return @($sets | Select-Object -Unique)
    }
    if ($item.Target -eq 'WPFchangedns') { return @('{"Provider":"Cloudflare|Quad9|Google"}') }
    if ($item.Target -eq 'AtlasInstall') { return @('{}', '{"PatchBuild":true}', '{"Version":"0.4.1"}', '{"PatchBuild":true,"Force":true}') }
    if ($item.Target -eq 'WPFRemoveUltPerf') { return @('{}', '{"Guid":"<power plan GUID>"}') }
    return @()
}

Export-ModuleMember -Function Get-JettsCatalog,Get-JettsState,Get-JettsIsAdmin,Invoke-JettsAction,Undo-JettsLatest,Undo-JettsBackup,Get-JettsHistory,Get-JettsActionHelp,New-JettsRestorePoint,Restart-JettsExplorer,Get-JettsAtlasPlan,Install-JettsAtlas

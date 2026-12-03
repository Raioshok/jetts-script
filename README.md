# Jetts Optimizer

Jetts is a self-contained Windows optimizer with 297 individual actions for quality of life, privacy, performance, power, maintenance, repair, diagnostics, and apps. Each action has a preview and risk label. Nothing changes until you apply an action.

## Quick start

**Option 1 – one line.** Open PowerShell (Win+X → Terminal) and paste:

```powershell
irm https://github.com/Raioshok/jetts-script/releases/latest/download/launch.ps1 | iex
```

It downloads the latest release, checks it against the SHA-256 that GitHub publishes, and opens Jetts as Administrator.

**Option 2 – download.** Get **Jetts-x.y.z.zip** from [Releases](https://github.com/Raioshok/jetts-script/releases/latest), extract it, and double-click **Run-Jetts.cmd**.

**Atlas installer.** To find and install the right [Atlas](https://atlasos.net) playbook for your Windows version, double-click **Install-Atlas.cmd** from the zip, or paste:

```powershell
& ([scriptblock]::Create((irm https://github.com/Raioshok/jetts-script/releases/latest/download/launch.ps1))) -Atlas
```

Add `-PatchBuild` to that line for Windows 11 22H2 or Windows 10 2004–21H2 (see [Atlas installer](#atlas-installer)).

Then: pick actions with the checkboxes (or a preset), click **Preview selected** to see exactly what changes, and **Apply selected**. **Undo latest** and **Undo history...** restore registry, service, DNS and power changes. The **Hardware & BIOS** tab reads your CPU, memory, graphics card and firmware and lists BIOS settings worth changing (XMP/EXPO, Resizable BAR, BIOS updates, PBO); Jetts cannot change firmware settings itself.

## Run manually

Copy **`Jetts.ps1`** to any folder and run it in Windows PowerShell 5.1:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Jetts.ps1
```

The script checks its embedded package, unpacks it to `%LOCALAPPDATA%\JettsOptimizer\runtime`, and opens the Jetts interface. It does not download code at runtime. Some chosen actions may download an app or other data as part of their work. Run PowerShell as Administrator for system-wide actions. The normal-user actions remain available without elevation.

## Command line

```powershell
.\Jetts.ps1 -List
.\Jetts.ps1 -Plan jetts:system:show-ext
.\Jetts.ps1 -Apply jetts:system:show-ext
.\Jetts.ps1 -Plan jetts:settings:file-extensions
.\Jetts.ps1 -Apply jetts:settings:file-extensions
.\Jetts.ps1 -Apply jetts:system:change-dns -ArgumentJson '{"Provider":"Quad9"}'
.\Jetts.ps1 -Apply classic-context-menu,restart-explorer
.\Jetts.ps1 -Undo
.\Jetts.ps1 -History
.\Jetts.ps1 -UndoFile "$env:LOCALAPPDATA\JettsOptimizer\backups\<file>.json"
.\Jetts.ps1 -Preset Balanced
.\Jetts.ps1 -Preset QualityOfLife -RunPreset
.\Jetts.ps1 -SelectionFile .\jetts-selection.json
.\Jetts.ps1 -SelectionFile .\jetts-selection.json -Execute
.\Jetts.ps1 -Elevate
.\Jetts.ps1 -Atlas
.\Jetts.ps1 -Atlas -Execute
```

Use `-Variant Reset` to apply an action's reset path. Built-in registry actions reset to the Windows default; use `-Undo` or `-UndoFile` to return to the exact value you had before. `-Preset` and `-SelectionFile` preview unless you add `-RunPreset` or `-Execute`. A selection file is `{"ids":[...],"variant":"Apply","arguments":{"<id>":{...}}}`; the GUI's **Save picks** writes one. `-Elevate` reopens the GUI as Administrator. Some settings need parameters as a JSON object through `-ArgumentJson`; the GUI prompts when one is required. The 120 settings-module actions require Windows 11 build 26200 or newer.

## Atlas installer

`Install-Atlas.ps1` (also bundled in Jetts as the `atlas` action and `-Atlas`) picks the right [Atlas](https://atlasos.net) playbook for this PC:

1. Reads the Windows build, edition, architecture, Insider enrollment, and any Atlas version AME Wizard has already applied.
2. Lists Atlas releases from GitHub and reads each tag's `playbook.conf` to find the newest release whose `SupportedBuilds` includes this build.
3. Blocks Home, LTSC, Server, 32-bit, and installs that cannot upgrade in place. It warns about pending restarts, battery power, and third-party antivirus.
4. Downloads the `.apbx` and the latest AME Wizard from their GitHub releases, verifies each against the SHA-256 digest GitHub publishes (releases before 0.4.1 have none), then opens AME Wizard and selects the playbook in Explorer. Drag it into AME Wizard to install.

| Windows | Build | Playbook | How |
|---|---|---|---|
| Windows 11 25H2 / 24H2 | 26200 / 26100 | 0.5.0-hotfix | Listed |
| Windows 11 23H2 | 22631 | 0.4.0 | Listed |
| Windows 11 22H2 | 22621 | 0.4.0 | Same codebase as 23H2: `-PatchBuild`, or update to 23H2 |
| Windows 10 22H2 | 19045 | 0.4.1 | Listed |
| Windows 10 2004-21H2 | 19041-19044 | 0.4.1 | Same codebase as 22H2: `-PatchBuild`, or update to 22H2 |
| Windows 11 21H2, Windows 10 1909 and older, Insider | other | closest release | Different codebase: `-PatchBuild -Force` only, at your own risk |

The table reflects releases as of October 2026; new Atlas releases are picked up automatically. `-PatchBuild` adds your build to the `SupportedBuilds` of a copy of the playbook and removes its verification product code, the same edits Atlas's own `local-build.ps1` makes for test builds. It needs 7-Zip or NanaZip (`winget install 7zip.7zip`). A patched playbook is unofficial, so Atlas support may not help with it. `-SimulateBuild <build>` previews the choice for any build.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Install-Atlas.ps1 -PlanOnly
powershell -NoProfile -ExecutionPolicy Bypass -File .\Install-Atlas.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\Install-Atlas.ps1 -PatchBuild
powershell -NoProfile -ExecutionPolicy Bypass -File .\Install-Atlas.ps1 -SimulateBuild 22621 -PatchBuild
.\Jetts.ps1 -Atlas -Execute -ArgumentJson '{"PatchBuild":true}'
```

Atlas expects a fresh Windows install and can only be removed by reinstalling Windows. Back up drivers first with the `driver-export` action.

## Interface

- Filter by category, by risk, to picked actions only, or to actions not yet applied. Search waits until you stop typing.
- Double-click a row to pick it. Ctrl+F jumps to search, F5 refreshes states, Esc clears search.
- Preview shows each registry value's current and target data.
- Apply skips actions that need Administrator when you aren't elevated, offers a restore point before changes without an exact undo, and offers to restart Explorer when a change needs it.
- **Undo history...** lets you undo any recorded change, not only the latest. **Save picks** and **Load picks** move a selection between PCs.
- Actions that take parameters show the accepted parameter names and values.

## Backups and limits

Jetts stores backups, reports, and an action log (`history.jsonl`) under `%LOCALAPPDATA%\JettsOptimizer`. `-Undo` restores the most recent reversible registry, service, DNS, or power change; `-History` lists every recorded backup. Undo also removes registry keys that Jetts created. An action that also runs a script may have effects that undo cannot restore. Settings-module actions have no exact automatic undo. The preview identifies reversibility before you apply anything.

Some actions can remove apps, change networking, or disable security features. Review the action's risk label and details before applying it. Windows may require a sign-out or restart for some changes. The individual settings functions write policy registry values directly; Jetts does not synchronize the Group Policy editor database.

## Build and verify

The editable runtime is `Jetts.Runtime.ps1`, `Jetts.Core.psm1`, `Jetts.Upstream.ps1`, and `Install-Atlas.ps1`. Its local action definitions are in `catalog/`. Build the one-file release after editing:

```powershell
python .\tools\build_standalone.py
powershell.exe -NoProfile -File .\tools\verify_catalog.ps1
```

To publish a new version (builds, verifies, zips, writes checksums, and creates the GitHub release that the one-line launcher downloads):

```powershell
powershell.exe -NoProfile -File .\tools\release.ps1 -Version 1.0.1 -Publish
```

The release bundles the runtime, action definitions, and required notices. Attribution and pinned source details are in [NOTICE.md](NOTICE.md). The interface and command line use Jetts branding throughout.

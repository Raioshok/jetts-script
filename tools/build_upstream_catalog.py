"""Build a metadata-only catalog from pinned MIT-licensed upstream sources.

No upstream PowerShell or batch code is imported or executed by Jetts.
Run: python tools/build_upstream_catalog.py
"""

from __future__ import annotations

import hashlib
import json
import re
import urllib.request
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "catalog" / "upstream-tweaks.json"
SOURCES = {
    "WinUtil": {
        "repo": "ChrisTitusTech/winutil",
        "revision": "07ccd8e2e755a706f31569808b31f5b77acad6a9",
        "path": "config/tweaks.json",
        "license": "MIT",
    },
    "Sophia Script": {
        "repo": "farag2/Sophia-Script-for-Windows",
        "revision": "b64cbda7a7f374348599f262278da29245b2be0e",
        "path": "src/Sophia_Script_for_Windows_11/Module/Sophia.psm1",
        "license": "MIT",
    },
    "Bloatynosy": {
        "repo": "builtbybel/Bloatynosy",
        "revision": "48d27896be3557e1878094b86362514b8ab6cbca",
        "path": "plugins/plugins_manifest.json",
        "license": "MIT",
    },
}

# Related local actions are deliberately mapped by hand after review. A match
# does not imply that Jetts implements every parameter of the upstream tweak.
RELATED_ACTIONS = {
    "WinUtil": {
        "WPFToggleShowExt": ["file-extensions"],
        "WPFToggleHiddenFiles": ["hidden-files"],
        "WPFToggleDarkMode": ["dark-apps", "dark-system"],
        "WPFToggleTaskbarAlignment": ["taskbar-left"],
        "WPFToggleTaskbarSearch": ["taskbar-search"],
        "WPFToggleTaskView": ["task-view"],
        "WPFTweaksEndTaskOnTaskbar": ["end-task"],
        "WPFTweaksRestorePoint": ["restore-point"],
        "WPFTweaksDiskCleanup": ["disk-cleanup"],
        "WPFToggleScrollbars": ["scrollbars"],
    },
    "Sophia Script": {
        "FileExtensions": ["file-extensions"],
        "HiddenItems": ["hidden-files"],
        "OpenFileExplorerTo": ["explorer-thispc"],
        "QuickAccessRecentFiles": ["explorer-recent"],
        "QuickAccessFrequentFolders": ["explorer-frequent"],
        "AdvertisingID": ["advertising-id"],
        "CreateRestorePoint": ["restore-point"],
        "WindowsColorMode": ["dark-system"],
        "AppColorMode": ["dark-apps"],
        "TaskbarAlignment": ["taskbar-left"],
        "TaskbarSearch": ["taskbar-search"],
        "TaskViewButton": ["task-view"],
        "TaskbarEndTask": ["end-task"],
        "TailoredExperiences": ["tailored"],
        "WindowsTips": ["tips"],
        "SettingsSuggestedContent": ["suggestions"],
    },
    "Bloatynosy": {
        "FileExtensionsVisibility": ["file-extensions"],
        "Create Restore Point.ps1": ["restore-point"],
        "File Extensions Visibility.json": ["file-extensions"],
        "TaskbarAlignment": ["taskbar-left"],
        "SearchboxTaskbarMode": ["taskbar-search"],
        "ShowTaskViewButton": ["task-view"],
        "TailoredExperiences": ["tailored"],
        "GameDVR": ["game-capture"],
        "TipsAndSuggestions": ["tips"],
    },
}


def fetch(repo: str, revision: str, path: str) -> bytes:
    url = f"https://raw.githubusercontent.com/{repo}/{revision}/{path}"
    request = urllib.request.Request(url, headers={"User-Agent": "JettsOptimizerCatalog/1.0"})
    with urllib.request.urlopen(request, timeout=30) as response:
        return response.read()


def jetts_action_id(source: str, name: str) -> str:
    namespace = "system" if source == "WinUtil" else "settings"
    if source == "WinUtil":
        name = {"WPFchangedns": "WPFChangeDNS", "WPFOOSUbutton": "WPFPrivacyReview"}.get(name, name)
        name = re.sub(r"^WPF(?:Tweaks|Toggle)?", "", name)
    name = re.sub(r"(?<=[A-Z])(?=[A-Z][a-z])", "-", name)
    name = re.sub(r"(?<=[a-z0-9])(?=[A-Z])", "-", name)
    slug = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")
    return f"jetts:{namespace}:{slug}"


def group_for(text: str) -> str:
    value = text.lower()
    patterns = [
        ("Privacy", r"privacy|telemetry|diagnostic|tracking|advertis|activity|location|feedback|consumer|bing|recommend|suggest|history"),
        ("Security", r"security|defender|bitlocker|firewall|antivirus|rdp|lockscreen|lsa|policy"),
        ("Performance", r"performance|power|hibernate|sleep|visual effect|animation|service|storage|disk|temp|cleanup|cache|background"),
        ("Network", r"network|dns|ipv[46]|teredo|proxy|internet|delivery optimization"),
        ("Gaming", r"game|xbox|gpu|capture"),
        ("Apps", r"appx|app install|onedrive|outlook|edge|brave|software|widget|feature|capabilit"),
        ("Quality of life", r"taskbar|explorer|context|file|folder|theme|color|menu|notification|mouse|keyboard|clock|search|snap|icon|window"),
    ]
    for name, pattern in patterns:
        if re.search(pattern, value):
            return name
    return "Other"


def winutil_entries(raw: bytes, source: dict) -> list[dict]:
    # WinUtil's current file contains literal newlines inside script strings.
    # Python's non-strict mode reads those strings; we retain metadata only.
    doc = json.loads(raw.decode("utf-8-sig"), strict=False)
    entries = []
    for upstream_id, item in doc.items():
        title = item.get("Content", upstream_id)
        desc = item.get("Description", "")
        entries.append(
            {
                "source": "WinUtil",
                "upstreamId": upstream_id,
                "title": title,
                "group": group_for(f"{title} {desc}"),
                "upstreamCategory": item.get("category", ""),
                "description": " ".join(desc.split()),
                "variants": [],
                "url": item.get("link") or f"https://github.com/{source['repo']}/blob/{source['revision']}/{source['path']}",
                "jettsIds": [jetts_action_id("WinUtil", upstream_id)],
                "status": "Native action",
            }
        )
    return entries


def synopsis_before(lines: list[str], index: int) -> str:
    # Sophia documents most public functions in a comment-help block.
    before = "\n".join(lines[max(0, index - 90) : index])
    blocks = list(re.finditer(r"<#(.*?)#>", before, re.DOTALL))
    if blocks and not before[blocks[-1].end() :].strip():
        match = re.search(r"(?m)^\s*\.SYNOPSIS\s*\n\s*([^\n]+)", blocks[-1].group(1))
        if match:
            return " ".join(match.group(1).split())
    for line in reversed(lines[max(0, index - 8) : index]):
        stripped = line.strip()
        if stripped.startswith("# ") and not stripped.startswith("#region"):
            return stripped[2:].strip()
    return ""


def sophia_entries(raw: bytes, source: dict) -> list[dict]:
    lines = raw.decode("utf-8-sig").splitlines()
    entries = []
    regions: list[str] = []
    for index, line in enumerate(lines):
        region = re.match(r"^#region\s+(.+)", line)
        if region:
            regions.append(region.group(1).strip())
            continue
        if re.match(r"^#endregion", line):
            if regions:
                regions.pop()
            continue
        match = re.match(r"^function\s+([A-Za-z][A-Za-z0-9_-]*)", line)
        if not match:
            continue
        name = match.group(1)
        desc = synopsis_before(lines, index)
        category = regions[-1] if regions else "Other"
        entries.append(
            {
                "source": "Sophia Script",
                "upstreamId": name,
                "title": desc or name,
                "group": group_for(f"{category} {name} {desc}"),
                "upstreamCategory": category,
                "description": desc,
                "variants": [],
                "url": f"https://github.com/{source['repo']}/blob/{source['revision']}/{source['path']}#L{index + 1}",
                "jettsIds": [jetts_action_id("Sophia Script", name)],
                "status": "Native action",
            }
        )
    return entries


def bloatynosy_entries(raw: bytes, source: dict) -> tuple[list[dict], str]:
    repo = source["repo"]
    revision = source["revision"]
    manifest = json.loads(raw.decode("utf-8-sig"))
    entries = []
    for filename, description in manifest.items():
        title = Path(filename).stem
        ids = RELATED_ACTIONS["Bloatynosy"].get(filename, [])
        entries.append(
            {
                "source": "Bloatynosy",
                "upstreamId": filename,
                "title": title,
                "group": group_for(f"{title} {description}"),
                "upstreamCategory": "Plugin",
                "description": " ".join(description.split()),
                "variants": [],
                "url": f"https://github.com/{repo}/blob/{revision}/plugins/{filename.replace(' ', '%20')}",
                "jettsIds": ids,
                "status": "Related Jetts action" if ids else "Reference only",
            }
        )

    tree_url = f"https://api.github.com/repos/{repo}/git/trees/{revision}?recursive=1"
    request = urllib.request.Request(tree_url, headers={"User-Agent": "JettsOptimizerCatalog/1.0"})
    with urllib.request.urlopen(request, timeout=30) as response:
        tree = json.load(response)["tree"]
    paths = sorted(
        node["path"] for node in tree
        if re.match(r"^src/Bloatynosy/Experience/.+\.cs$", node["path"])
    )
    source_hash = hashlib.sha256(raw)
    for path in paths:
        code = fetch(repo, revision, path)
        source_hash.update(path.encode("utf-8"))
        source_hash.update(code)
        text = code.decode("utf-8-sig")
        match = re.search(r"(?m)^\s*(?:internal|public)\s+class\s+(\w+)\s*:\s*FeatureBase\b", text)
        if not match:
            continue
        name = match.group(1)
        category = path.split("/")[3]
        title = re.sub(r"(?<=[a-z])(?=[A-Z])", " ", name)
        ids = RELATED_ACTIONS["Bloatynosy"].get(name, [])
        entries.append(
            {
                "source": "Bloatynosy",
                "upstreamId": path,
                "title": title,
                "group": group_for(f"{category} {title}"),
                "upstreamCategory": category,
                "description": f"Windows {category.lower()} feature from Bloatynosy.",
                "variants": [],
                "url": f"https://github.com/{repo}/blob/{revision}/{path}",
                "jettsIds": ids,
                "status": "Related Jetts action" if ids else "Reference only",
            }
        )
    return entries, source_hash.hexdigest()


def main() -> None:
    sources = []
    entries = []
    for name, source in SOURCES.items():
        raw = fetch(source["repo"], source["revision"], source["path"])
        source_entry = (
            {
                "name": name,
                "repository": f"https://github.com/{source['repo']}",
                "revision": source["revision"],
                "file": source["path"],
                "sha256": hashlib.sha256(raw).hexdigest(),
                "license": source["license"],
            }
        )
        sources.append(source_entry)
        if name == "WinUtil":
            entries.extend(winutil_entries(raw, source))
        elif name == "Sophia Script":
            entries.extend(sophia_entries(raw, source))
        else:
            found, full_hash = bloatynosy_entries(raw, source)
            entries.extend(found)
            source_entry["featureFilesSha256"] = full_hash
    OUTPUT.parent.mkdir(exist_ok=True)
    OUTPUT.write_text(
        json.dumps({"schemaVersion": 1, "sources": sources, "entries": entries}, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    action_rows = []
    jetts_overrides = {
        "WPFOOSUbutton": ("Review privacy settings", "Open Windows privacy settings."),
        "WPFchangedns": ("Set DNS servers", "Choose a DNS provider for active physical network adapters. Previous addresses are backed up."),
        "WPFAddUltPerf": ("Enable Ultimate Performance plan", "Create and activate an Ultimate Performance power plan. May increase energy use and heat."),
        "WPFRemoveUltPerf": ("Remove Ultimate Performance plan", "Export and remove Ultimate Performance power plans; keep a backup for undo."),
    }
    for entry in entries:
        if entry["source"] not in ("WinUtil", "Sophia Script"):
            continue
        title, description = jetts_overrides.get(
            entry["upstreamId"],
            (entry["title"], entry["description"].replace("WinUtil modifications", "Jetts changes")),
        )
        action_rows.append(
            {
                "id": entry["jettsIds"][0],
                "name": title,
                "category": entry["group"],
                "description": description,
            }
        )
    (OUTPUT.parent / "actions.json").write_text(
        json.dumps({"schemaVersion": 1, "actions": action_rows}, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"Wrote {len(entries)} entries to {OUTPUT}")


if __name__ == "__main__":
    main()

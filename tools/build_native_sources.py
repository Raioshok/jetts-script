"""Pin executable WinUtil definitions and Sophia's local PowerShell module.

This script downloads source code for packaging only. Jetts never downloads code
when a user previews or applies an action. Run after reviewing new revisions.
"""

from __future__ import annotations

import hashlib
import json
import re
import urllib.request
from pathlib import Path

from build_upstream_catalog import SOURCES, fetch, jetts_action_id


ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "catalog"
VENDOR = ROOT / "vendor" / "sophia"


def get_tree(repo: str, revision: str) -> list[dict]:
    url = f"https://api.github.com/repos/{repo}/git/trees/{revision}?recursive=1"
    request = urllib.request.Request(url, headers={"User-Agent": "JettsOptimizerCatalog/1.0"})
    with urllib.request.urlopen(request, timeout=30) as response:
        tree = json.load(response)
    if tree.get("truncated"):
        raise RuntimeError("GitHub returned a truncated tree")
    return tree["tree"]


def write_json(path: Path, obj: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(obj, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def build_winutil() -> int:
    source = SOURCES["WinUtil"]
    raw = fetch(source["repo"], source["revision"], source["path"])
    # The pinned upstream file has literal newlines in JSON script strings.
    doc = json.loads(raw.decode("utf-8-sig"), strict=False)
    entries = []
    for upstream_id, item in doc.items():
        def brand(value: str) -> str:
            return value.replace("WinUtil", "Jetts").replace("Winutil", "Jetts")

        entries.append(
            {
                "id": upstream_id,
                "jettsId": jetts_action_id("WinUtil", upstream_id),
                "title": item.get("Content", upstream_id),
                "description": brand(item.get("Description", "")),
                "category": item.get("category", ""),
                "type": item.get("Type", ""),
                "registry": item.get("registry", []),
                "service": item.get("service", []),
                "invokeScript": [brand(code) for code in item.get("InvokeScript", [])],
                "undoScript": [brand(code) for code in item.get("UndoScript", [])],
            }
        )
    write_json(
        CATALOG / "native-winutil.json",
        {
            "source": "Jetts",
            "revision": source["revision"],
            "sourceSha256": hashlib.sha256(raw).hexdigest(),
            "entries": entries,
        },
    )
    return len(entries)


def profile_defaults(text: str, function_names: set[str]) -> dict[str, str]:
    result = {}
    for line in text.splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        match = re.match(r"^([A-Za-z][A-Za-z0-9_-]*)(?:\s+.+)?$", stripped)
        if match and match.group(1) in function_names and match.group(1) not in result:
            result[match.group(1)] = stripped
    return result


def brand_packaged_text(relative: Path, raw: bytes) -> bytes:
    path = relative.as_posix()
    if path not in ("Module/Sophia.psm1", "Module/Localizations/en-US/Sophia.psd1"):
        return raw
    bom = raw.startswith(b"\xef\xbb\xbf")
    lines = raw.decode("utf-8-sig").splitlines(keepends=True)
    result = []
    in_help = False
    for line in lines:
        stripped = line.lstrip()
        if path.endswith("Sophia.psm1"):
            if stripped.startswith("<#"):
                in_help = True
            if not in_help and not stripped.startswith("#"):
                line = line.replace("Sophia", "Jetts")
            if "#>" in line:
                in_help = False
        elif "=" in line and not stripped.startswith("#"):
            key, value = line.split("=", 1)
            line = key + "=" + value.replace("Sophia Script for Windows", "Jetts Optimizer").replace("Sophia", "Jetts")
        result.append(line)
    return (b"\xef\xbb\xbf" if bom else b"") + "".join(result).encode("utf-8")


def build_sophia() -> int:
    source = SOURCES["Sophia Script"]
    repo, revision = source["repo"], source["revision"]
    tree = get_tree(repo, revision)
    prefix = "src/Sophia_Script_for_Windows_11/"
    paths = sorted(
        node["path"] for node in tree
        if node["type"] == "blob" and node["path"].startswith(prefix + "Module/")
    )
    paths.append(prefix + "Sophia.ps1")
    manifest = []
    for path in paths:
        raw = fetch(repo, revision, path)
        relative = Path(path[len(prefix) :])
        raw = brand_packaged_text(relative, raw)
        destination = VENDOR / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(raw)
        manifest.append({"path": str(relative).replace("\\", "/"), "sha256": hashlib.sha256(raw).hexdigest()})

    module_text = (VENDOR / "Module" / "Sophia.psm1").read_text(encoding="utf-8-sig")
    profile_text = (VENDOR / "Sophia.ps1").read_text(encoding="utf-8-sig")
    names = re.findall(r"(?m)^function\s+([A-Za-z][A-Za-z0-9_-]*)", module_text)
    defaults = profile_defaults(profile_text, set(names))
    # The preset uses an illustrative local path that is not generally present.
    defaults.pop("Set-Association", None)
    entries = []
    for name in names:
        entries.append(
            {
                "id": name,
                "jettsId": jetts_action_id("Sophia Script", name),
                "defaultInvocation": defaults.get(name, ""),
                "requiresArguments": name not in defaults,
            }
        )
    write_json(
        CATALOG / "native-sophia.json",
        {
            "source": "Sophia Script",
            "revision": revision,
            "entries": entries,
            "vendoredFiles": manifest,
        },
    )
    return len(entries)


def main() -> None:
    winutil_count = build_winutil()
    sophia_count = build_sophia()
    print(f"Packaged {winutil_count} WinUtil and {sophia_count} Sophia actions")


if __name__ == "__main__":
    main()

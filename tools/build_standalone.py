"""Build the single-file Jetts.ps1 from the reviewed local runtime files."""

from __future__ import annotations

import base64
import hashlib
import io
import textwrap
import zipfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "Jetts.ps1"
FILES = [
    ROOT / "Jetts.Runtime.ps1",
    ROOT / "Jetts.Core.psm1",
    ROOT / "Jetts.Upstream.ps1",
    ROOT / "Install-Atlas.ps1",
    ROOT / "NOTICE.md",
    *(ROOT / "catalog" / name for name in ("actions.json", "native-winutil.json", "native-sophia.json")),
    *(ROOT / "licenses" / name for name in ("WinUtil-MIT.txt", "Sophia-MIT.txt")),
    *(ROOT / "vendor" / "sophia").rglob("*"),
]


def build_zip() -> bytes:
    stream = io.BytesIO()
    with zipfile.ZipFile(stream, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        for path in sorted((path for path in FILES if path.is_file()), key=lambda p: p.as_posix()):
            relative = path.relative_to(ROOT).as_posix()
            info = zipfile.ZipInfo(relative, date_time=(2020, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o600 << 16
            archive.writestr(info, path.read_bytes(), compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
    return stream.getvalue()


def main() -> None:
    bundle = build_zip()
    digest = hashlib.sha256(bundle).hexdigest().upper()
    encoded = "\n".join(textwrap.wrap(base64.b64encode(bundle).decode("ascii"), 100))
    script = r'''# Jetts Optimizer - self-contained Windows action tool.
# The embedded payload includes source attribution and MIT license notices.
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
$expectedHash = '__HASH__'
$payload = @'
__PAYLOAD__
'@
$bytes = [Convert]::FromBase64String(($payload -replace '\s', ''))
$sha = [Security.Cryptography.SHA256]::Create()
try { $actualHash = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '') }
finally { $sha.Dispose() }
if ($actualHash -ne $expectedHash) { throw 'Jetts package integrity check failed.' }

$runtimeRoot = Join-Path $env:LOCALAPPDATA ('JettsOptimizer\runtime\' + $expectedHash.Substring(0, 16))
$readyFile = Join-Path $runtimeRoot '.ready'
$mutex = [Threading.Mutex]::new($false, ('Local\JettsRuntime-' + $expectedHash.Substring(0, 16)))
$acquired = $false
try {
    $acquired = $mutex.WaitOne()
    if (-not (Test-Path -LiteralPath $readyFile)) {
        Add-Type -AssemblyName System.IO.Compression
        New-Item -ItemType Directory -Path $runtimeRoot -Force | Out-Null
        $memory = [IO.MemoryStream]::new($bytes, $false)
        $archive = [IO.Compression.ZipArchive]::new($memory, [IO.Compression.ZipArchiveMode]::Read)
        try {
            $rootPath = [IO.Path]::GetFullPath($runtimeRoot).TrimEnd('\') + '\'
            foreach ($entry in $archive.Entries) {
                $relative = $entry.FullName.Replace('/', '\')
                if ($relative -notmatch '^[A-Za-z0-9_.\\-]+$' -or $relative -match '(^|\\)\.\.(\\|$)' -or $relative.StartsWith('\')) {
                    throw 'Jetts package contains an invalid path.'
                }
                $target = [IO.Path]::GetFullPath((Join-Path $runtimeRoot $relative))
                if (-not $target.StartsWith($rootPath, [StringComparison]::OrdinalIgnoreCase)) {
                    throw 'Jetts package path escaped its runtime directory.'
                }
                $directory = [IO.Path]::GetDirectoryName($target)
                New-Item -ItemType Directory -Path $directory -Force | Out-Null
                $sourceStream = $entry.Open()
                $targetStream = [IO.File]::Create($target)
                try { $sourceStream.CopyTo($targetStream) }
                finally { $targetStream.Dispose(); $sourceStream.Dispose() }
            }
        }
        finally { $archive.Dispose(); $memory.Dispose() }
        Set-Content -LiteralPath $readyFile -Value $expectedHash -Encoding ASCII
    }
}
finally {
    if ($acquired) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}

$forward = @{}
foreach ($key in $PSBoundParameters.Keys) { $forward[$key] = $PSBoundParameters[$key] }
& (Join-Path $runtimeRoot 'Jetts.Runtime.ps1') @forward
'''
    OUTPUT.write_text(script.replace("__HASH__", digest).replace("__PAYLOAD__", encoded), encoding="ascii")
    print(f"Wrote {OUTPUT} ({OUTPUT.stat().st_size:,} bytes; {len(bundle):,} bytes packed)")


if __name__ == "__main__":
    main()

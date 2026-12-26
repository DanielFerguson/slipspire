"""Check the identity, signatures and crash symbols of a Slipspire release."""

import plistlib
import re
import stat
import subprocess
import tempfile
import zipfile
import zlib
from pathlib import Path
from xml.parsers.expat import ExpatError


BUNDLE = "com.danielferguson.slipspire"
TEAM = "GZ7Q8532PQ"
APP = Path("Products/Applications/Slipspire.app")
DWARF = Path("dSYMs/Slipspire.app.dSYM/Contents/Resources/DWARF/Slipspire")


def _plist(path):
    try:
        data = plistlib.loads(path.read_bytes())
    except (OSError, ValueError, ExpatError) as exc:
        raise ValueError(f"Cannot read {path.name}") from exc
    if not isinstance(data, dict):
        raise ValueError(f"Invalid {path.name}")
    return data


def _run(*args):
    try:
        return subprocess.check_output(args, stderr=subprocess.STDOUT, text=True, timeout=60)
    except (OSError, subprocess.SubprocessError) as exc:
        raise ValueError(f"{args[0]} failed for {args[-1]}: {getattr(exc, 'output', '')}") from exc


def _uuid(binary):
    output = _run("/usr/bin/dwarfdump", "--uuid", binary)
    matches = re.findall(r"^UUID: ([a-fA-F0-9-]{36}) \(arm64\)", output, re.MULTILINE)
    if len(matches) != 1:
        raise ValueError(f"Missing or ambiguous arm64 UUID in {binary}")
    return matches[0].upper()


def _check_app(app, archive):
    props = _plist(archive / "Info.plist").get("ApplicationProperties")
    if (not isinstance(props, dict) or props.get("Team") != TEAM
            or props.get("CFBundleIdentifier") != BUNDLE
            or props.get("ApplicationPath") != "Applications/Slipspire.app"):
        raise ValueError("Archive does not belong to Slipspire")
    info = _plist(app / "Info.plist")
    if info.get("CFBundleIdentifier") != BUNDLE or info.get("CFBundleExecutable") != "Slipspire":
        raise ValueError("Unexpected app identifier or executable")
    for key in ("CFBundleShortVersionString", "CFBundleVersion"):
        if not isinstance(props.get(key), str) or not props[key] or props[key] != info.get(key):
            raise ValueError(f"{key} differs between archive and app")
    requirement = f'identifier "{BUNDLE}" and anchor apple generic and certificate leaf[subject.OU] = "{TEAM}"'
    _run("/usr/bin/codesign", "--verify", "--deep", "--strict", f"-R={requirement}", app)
    return _uuid(app / "Slipspire")


def validate_archive(path: Path) -> str:
    uuid = _check_app(path / APP, path)
    if _uuid(path / DWARF) != uuid:
        raise ValueError("dSYM UUID does not match the archived app")
    return uuid


def validate_ipa(path: Path, archive: Path) -> None:
    """Check every CRC and verify the exported, re-signed app against the archive."""
    try:
        with tempfile.TemporaryDirectory() as scratch, zipfile.ZipFile(path) as ipa:
            payload = "Payload/Slipspire.app/"
            seen = set()
            for entry in ipa.infolist():
                name = entry.filename
                if (entry.orig_filename != name or set(name.removesuffix("/").split("/")) & {"", ".", ".."}
                        or "\\" in name
                        or stat.S_ISLNK(entry.external_attr >> 16) or name.casefold() in seen):
                    raise ValueError("Unsafe or duplicate IPA entry")
                seen.add(name.casefold())
                if name.startswith("Payload/") and name != "Payload/" and not name.startswith(payload):
                    raise ValueError("Unexpected app in IPA")
            if ipa.testzip() is not None:
                raise ValueError("IPA checksum failed")
            for entry in ipa.infolist():
                if entry.filename.startswith(payload):
                    ipa.extract(entry, scratch)
            app = Path(scratch) / payload
            if _check_app(app, archive) != _uuid(archive / APP / "Slipspire"):
                raise ValueError("IPA UUID does not match the archived app")
    except (OSError, zipfile.BadZipFile, zlib.error, RuntimeError, EOFError) as exc:
        raise ValueError(f"Cannot verify {path.name}") from exc

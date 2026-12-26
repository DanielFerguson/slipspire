"""Publish a sealed job once and verify a fresh copy from iCloud Drive."""

import ctypes
import hashlib
import json
import os
import re
import shutil
import stat
import subprocess
import tempfile
import time
from pathlib import Path


NAME = re.compile(r"Slipspire-[0-9]+(?:\.[0-9]+)*-build-[0-9]+(?:\.[0-9]+)*(?:-[0-9a-f]{12})?\.zip")
SYNC_TIMEOUT = 600


class SyncError(RuntimeError):
    """FileProvider reported an error while transferring a trusted item."""


def _run(helper, command, *paths):
    result = subprocess.run([helper, command, *paths], capture_output=True, text=True, timeout=30)
    if result.returncode:
        raise RuntimeError(f"iCloud {command} failed: {result.stderr.strip()}")
    if command == "status":
        items = json.loads(result.stdout)
        if len(items) != len(paths):
            raise RuntimeError("Incomplete iCloud status")
        for path, item in zip(paths, items):
            if item["error"]:
                raise SyncError(f"iCloud sync failed for {path.name}: {item['error']}")
        return items


def _wait(helper, paths, *, evicting=False, timeout=SYNC_TIMEOUT):
    start = time.monotonic()
    deadline = start + timeout
    requested = set()
    while True:
        try:
            states = _run(helper, "status", *paths)
        except SyncError:
            # FileProvider can briefly report an unavailable server when a file
            # first appears. Privacy and integrity errors still fail immediately.
            if time.monotonic() >= min(deadline, start + 60):
                raise
            time.sleep(5)
            continue
        if all(item["uploaded"] and not item["uploading"] for item in states):
            if evicting:
                if states[0]["evicted"]:
                    return
            elif all(item["current"] and not item["downloading"] for item in states):
                return
            else:
                for path, item in zip(paths, states):
                    if (path != paths[0] and not item["current"] and not item["downloading"]
                            and path not in requested):
                        _run(helper, "download", path)
                        requested.add(path)
        if time.monotonic() >= deadline:
            raise TimeoutError(f"iCloud {'eviction' if evicting else 'sync'} pending for {paths[-1].name}")
        time.sleep(5)


def _regular(path):
    info = path.lstat()
    if not stat.S_ISREG(info.st_mode) or getattr(info, "st_flags", 0) & 0x40000000:  # macOS SF_DATALESS
        raise RuntimeError(f"Expected a local regular file for {path.name}")


def _digest(path):
    _regular(path)
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def _checksum(path):
    _regular(path)
    with path.open("rb") as stream:
        line = stream.read(512)
    digest = line[:64]
    if not re.fullmatch(b"[a-f0-9]{64}", digest) or line != digest + b"  " + path.stem.encode() + b"\n":
        raise RuntimeError(f"Invalid SHA-256 sidecar for {path.stem}")
    return digest.decode()


def _verify(path, expected):
    actual = _checksum(path) if path.suffix == ".sha256" else _digest(path)
    if actual != expected:
        raise RuntimeError(f"SHA-256 mismatch for {path.name}")


def _publish(source, target, expected):
    # renamex_np(RENAME_EXCL) atomically rejects collisions, including a racing
    # iCloud sync. A regular rename would silently overwrite another backup.
    with tempfile.NamedTemporaryFile(dir=target.parent, prefix=".Slipspire-", delete=False) as tmp:
        staged = Path(tmp.name)
    try:
        shutil.copyfile(source, staged)
        if target.suffix == ".sha256":
            expected = hashlib.sha256(f"{expected}  {target.stem}\n".encode()).hexdigest()
        if _digest(staged) != expected:
            raise RuntimeError(f"Invalid staged copy of {source.name}")
        rename = ctypes.CDLL(None, use_errno=True).renamex_np
        if rename(os.fsencode(staged), os.fsencode(target), 0x00000004):
            error = ctypes.get_errno()
            raise OSError(error, os.strerror(error), target)
    except BaseException:
        staged.unlink(missing_ok=True)
        raise


def check_existing(path: Path, expected: str, helper: Path) -> None:
    """Check the actual cloud pair, fetching dataless items without evicting."""
    if not NAME.fullmatch(path.name):
        raise ValueError("Invalid Slipspire ZIP name")
    sidecar = path.with_suffix(".zip.sha256")
    paths = [path.parent, path, sidecar]
    _wait(helper, paths)
    _verify(sidecar, expected)
    _verify(path, expected)
    _wait(helper, paths, timeout=0)


def deliver(job: Path, folder: Path, helper: Path) -> None:
    """Leave the job in place for the worker to acknowledge or retry."""
    archives = list(job.glob("*.zip"))
    if job.is_symlink() or len(archives) != 1 or not NAME.fullmatch(archives[0].name):
        raise ValueError("Expected a job with a single Slipspire ZIP")
    source = archives[0]
    sidecar = source.with_suffix(".zip.sha256")
    expected = _checksum(sidecar)
    _verify(source, expected)
    remote = folder / source.name
    evicted = job / f".evicted-{expected}"
    if not evicted.exists():
        targets = [remote, folder / sidecar.name]
        present = [path for path in targets if os.path.lexists(path)]
        _wait(helper, [folder, *present])
        # Inspect every collision before adding either missing file.
        for path in present:
            _verify(path, expected)
        for path in targets:
            if path not in present:
                _run(helper, "status", folder)
                _publish(job / path.name, path, expected)
        check_existing(remote, expected, helper)
        _verify(source, expected)
        _run(helper, "evict", remote)
        _wait(helper, [remote], evicting=True, timeout=90)
        # Persist this transition before requesting a download. Otherwise a
        # slow or interrupted fetch can lead to an endless eviction loop.
        evicted.touch(mode=0o600)
    check_existing(remote, expected, helper)

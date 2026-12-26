"""Per-user release backup worker. Never uploads to Apple or changes a release."""
import datetime
import fcntl
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import zipfile

import release

LIBRARY = Path.home() / "Library"
HOME = LIBRARY / "Application Support/Slipspire/Backup"
ORGANIZER = LIBRARY / "Developer/Xcode/Archives"
ICLOUD = LIBRARY / "Mobile Documents/com~apple~CloudDocs/Slipspire Backups"
LABEL = "com.danielferguson.slipspire.backup"
HELPER = HOME / "Slipspire Backups.app/Contents/MacOS/Slipspire Backups"


def timestamp():
    return datetime.datetime.now().astimezone().isoformat(timespec="seconds")


def save(path, value):
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")
    os.replace(tmp, path)


def notify(message):
    print(timestamp(), message, flush=True)
    try:
        subprocess.run(["/usr/bin/osascript", "-e", "on run argv",
                        "-e", 'display notification (item 1 of argv) with title "Slipspire backups"',
                        "-e", "end run", message[:240]], timeout=10, check=False)
    except (OSError, subprocess.TimeoutExpired):
        pass


def evidence(item, repo):
    """Watch for late exports or review receipts without rehashing old ZIPs every scan."""
    stamp = {name: [path.stat().st_size, path.stat().st_mtime_ns]
             for name, path in item.extras().items()}
    if release.snapshot_location(repo, item.binary).is_dir():
        stamp["snapshot"] = True
    return stamp


def adopt(item, checksum, path):
    """Import a previously verified backup only with an independent local checksum."""
    import cloud
    release.check_path(checksum)
    sha = checksum.read_text().split()[0]
    cloud.check_existing(path, sha, HELPER)
    uuid = release.validate_archive(item.archive)
    with zipfile.ZipFile(path) as z:
        prefix = path.stem + "/AppStore/"
        for rel in (release.BINARY, Path("dSYMs/Slipspire.app.dSYM/Contents/Resources/DWARF/Slipspire")):
            if hashlib.sha256(z.read(prefix + "Slipspire.xcarchive/" + str(rel))).hexdigest() != release.digest(item.archive / rel):
                raise ValueError(f"{path.name} does not match the archive")
        for rel, src in item.extras().items():
            if prefix + rel not in z.namelist() or hashlib.sha256(z.read(prefix + rel)).hexdigest() != release.digest(src):
                raise ValueError(f"Existing backup does not cover {rel}")
        if z.testzip() is not None:
            raise ValueError(f"Corrupt ZIP: {path.name}")
    return dict(sha256=sha, uuid=uuid, source="previously verified backup")


def enqueue(repo, item):
    jobs = HOME / "queue"
    verified = HOME / "verified"
    previous = [json.loads(p.read_text()) for p in verified.glob(item.name + "*.json")]
    previous += [json.loads(p.read_text()) for p in jobs.glob(item.name + "*/record.json")]
    previous = [x for x in previous if x["release"] == item.name]
    stamp = evidence(item, repo)
    for record in previous:
        if record["binary"] == item.binary and all(record["evidence"].get(k) == v for k, v in stamp.items()):
            return
    name = item.name
    if previous:
        # Keep the original immutable if supporting material arrives after the upload.
        key = item.binary + json.dumps(stamp, sort_keys=True)
        name += "-" + hashlib.sha256(key.encode()).hexdigest()[:12]
    record = dict(release=item.name, name=name, evidence=stamp, binary=item.binary)
    sidecar = repo / "artifacts/Backups" / (name + ".zip.sha256")
    if sidecar.is_file():
        record.update(adopt(item, sidecar, ICLOUD / (name + ".zip")))
        save(verified / (name + ".json"), dict(record, verified=timestamp()))
        print(timestamp(), "Rechecked existing backup", name, flush=True)
        return
    print(timestamp(), "Testing recovery for", name, flush=True)
    with tempfile.TemporaryDirectory(dir=HOME) as temp:
        stage = Path(temp) / name
        stage.mkdir()
        record.update(release.package(repo, item, stage, name))
        if stamp != evidence(item, repo):
            raise ValueError("Release files changed during backup. Will retry.")
        save(stage / "record.json", record)
        stage.rename(jobs / name)


def deliver(repo, job):
    import cloud
    record = json.loads((job / "record.json").read_text())
    if record["name"] != job.name:
        raise ValueError("Invalid backup queue record")
    receipt = HOME / "verified" / (job.name + ".json")
    archive = job / (job.name + ".zip")
    sidecar = job / (archive.name + ".sha256")
    if not receipt.exists():
        if release.digest(archive) != record["sha256"]:
            raise ValueError("Staged backup checksum changed")
        cloud.deliver(job, ICLOUD, HELPER)
        save(receipt, dict(record, verified=timestamp()))
        message = f"{job.name} verified from iCloud."
        if record["source"].startswith("WARNING"):
            message += " " + record["source"]
        notify(message)
    # Retain the verified receipt and an independent checksum after clearing the spool.
    target = repo / "artifacts/Backups" / sidecar.name
    target.parent.mkdir(parents=True, exist_ok=True)
    release.check_path(target)
    if target.exists() and target.read_bytes() != sidecar.read_bytes():
        raise ValueError("Conflicting local checksum")
    if not target.exists():
        with target.open("xb") as out:
            out.write(sidecar.read_bytes())
    shutil.rmtree(job)


def recheck_latest():
    """Test the installed app's iCloud access once after an upgrade."""
    import cloud
    flag = HOME / "check-after-install"
    if flag.exists():
        latest = max((HOME / "verified").glob("*.json"), key=lambda p: p.stat().st_mtime, default=None)
        if latest:
            record = json.loads(latest.read_text())
            cloud.check_existing(ICLOUD / (latest.stem + ".zip"), record["sha256"], HELPER)
            print(timestamp(), "Rechecked after installation", latest.stem, flush=True)
        flag.unlink()


def scan(repo):
    for directory in (HOME / "queue", HOME / "verified"):
        directory.mkdir(exist_ok=True)
    errors = []

    def attempt(label, operation, *args):
        try:
            return operation(*args)
        except Exception as exc:
            detail = exc.stderr if isinstance(exc, subprocess.CalledProcessError) and exc.stderr else str(exc)
            errors.append(f"{label}: {detail.strip()[:500]}")

    attempt("Checking installed iCloud access", recheck_latest)
    if not (repo / "project.yml").is_file():
        errors.append(f"Slipspire checkout unavailable at {repo}")
    else:
        for item in attempt("Scanning uploads", release.discover, repo, ORGANIZER, errors) or []:
            attempt(item.name, enqueue, repo, item)
    # Retry from the tested local copy, even if the original archive was moved.
    for job in sorted((HOME / "queue").glob("Slipspire-*")):
        attempt(job.name, deliver, repo, job)
    path = HOME / "status.json"
    old = json.loads(path.read_text()) if path.exists() else {}
    result = dict(checked=timestamp(), errors=errors,
                  pending=sorted(p.name for p in (HOME / "queue").glob("Slipspire-*")),
                  verified=sorted(p.stem for p in (HOME / "verified").glob("*.json")))
    save(path, result)
    if errors and errors != old.get("errors"):
        notify(f"Backup needs attention. Retrying automatically. {errors[0]}")
    elif errors:
        print(timestamp(), errors, flush=True)
    return int(bool(errors))


def main():
    os.umask(0o077)
    args = sys.argv[1:]
    if len(args) == 3 and args[0] == "capture":
        release.capture(Path(args[1]).resolve(), Path(args[2]).resolve())
        return 0
    if args == ["status"]:
        print((HOME / "status.json").read_text())
        return 0
    if len(args) == 2 and args[0] == "scan":
        with (HOME / "lock").open("a") as lock:
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                return 0
            return scan(Path(args[1]).resolve())
    raise SystemExit("Use install.py, or backup.py status")


if __name__ == "__main__":
    sys.exit(main())

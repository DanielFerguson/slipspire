"""Discover successful Slipspire uploads and make independently restorable backups."""
import hashlib
import plistlib
import re
import shutil
import subprocess
import tempfile
import zipfile
from dataclasses import dataclass
from pathlib import Path

from archive import BUNDLE, TEAM, validate_archive, validate_ipa

APPLE_ID = "6852276407"
BINARY = Path("Products/Applications/Slipspire.app/Slipspire")
PROJECT = ("App", "Core", "Release", "Slipspire.xcodeproj", "Tests", "Tools", "UITests",
           ".gitignore", "Package.swift", "README.md", "project.yml")
TYPES = set("swift ice icepack json md pbxproj plist png jpg xcprivacy xcscheme xcworkspacedata "
            "yml zsh sh py xcconfig strings xcstrings wav caf aiff mp3 m4a pdf entitlements".split())


def run(*args, cwd=None):
    return subprocess.run(args, cwd=cwd, check=True, capture_output=True,
                          text=True, timeout=300).stdout.strip()


def digest(path):
    result = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            result.update(block)
    return result.hexdigest()


def read_plist(path):
    with path.open("rb") as f:
        return plistlib.load(f)


def numeric(value):
    if not re.fullmatch(r"[0-9]+(?:\.[0-9]+){0,2}", str(value)):
        raise ValueError(f"Invalid version or build number: {value!r}")
    return str(value)


def check_path(path):
    if path.is_symlink() or path.resolve() != path.absolute():
        raise ValueError(f"Refusing a linked backup input: {path}")


def copy_file(source, target):
    check_path(source)
    if not source.is_file():
        raise ValueError(f"Expected a regular file: {source}")
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(source, target)


def snapshot_location(repo, binary_hash):
    return repo / "artifacts/Backups/Sources" / binary_hash


def copy_project(root, target, files):
    for rel in files:
        if rel.parts[0] not in PROJECT or "xcuserdata" in rel.parts:
            continue
        if rel.name == ".gitignore" or rel.suffix[1:].lower() in TYPES:
            if (root / rel).exists():
                copy_file(root / rel, target / rel)
    if not (target / "project.yml").is_file() or not (target / "App/Info.plist").is_file():
        raise ValueError("Incomplete Slipspire source snapshot")


def capture(repo, archive):
    """Scheme post-action. No iCloud access or change to the signed archive."""
    props = read_plist(archive / "Info.plist")["ApplicationProperties"]
    if props["CFBundleIdentifier"] != BUNDLE or props["Team"] != TEAM:
        raise ValueError("Not a Slipspire archive")
    destination = snapshot_location(repo, digest(archive / BINARY))
    if destination.is_dir():
        return
    destination.parent.mkdir(parents=True, exist_ok=True)
    check_path(destination.parent)
    with tempfile.TemporaryDirectory(dir=destination.parent) as temp:
        stage = Path(temp) / "snapshot"
        names = run("git", "ls-files", "-z", "--cached", "--others", "--exclude-standard",
                    "--", *PROJECT, cwd=repo)
        copy_project(repo, stage / "Source", (Path(n) for n in names.split("\0") if n))
        (stage / "commit").write_text(run("git", "rev-parse", "HEAD", cwd=repo) + "\n")
        stage.rename(destination)


def local_receipt(folder, version, build):
    # A plain IPA export is not an upload. Require the matching upload settings and
    # the successful end of the xcodebuild log, or a matching App Review receipt.
    note = folder / "Submission.md"
    if note.is_file():
        check_path(note)
        body = note.read_text()
        if (f"Slipspire {version} ({build})" in body and
                f"appstoreconnect.apple.com/apps/{APPLE_ID}/distribution/reviewsubmissions/details/" in body):
            return True
    log, plist = folder / "Upload.log", folder / "UploadOptions.plist"
    if log.is_file() and plist.is_file():
        check_path(log)
        check_path(plist)
        options = read_plist(plist)
        return (options.get("method") == "app-store-connect" and
                options.get("destination") == "upload" and
                options.get("teamID", TEAM) == TEAM and
                options.get("manageAppVersionAndBuildNumber") is False and
                log.stat().st_mtime_ns >= (folder / "Slipspire.xcarchive/Info.plist").stat().st_mtime_ns and
                log.read_text(errors="replace").rstrip().endswith("** EXPORT SUCCEEDED **"))
    return False


@dataclass
class Release:
    archive: Path
    version: str
    build: str
    binary: str
    folder: Path = None

    @property
    def name(self):
        return f"Slipspire-{self.version}-build-{self.build}"

    def extras(self):
        if not self.folder:
            return {}
        paths = ["Submission.md", "UploadOptions.plist", "Tests.log", "StoreUI.log", "Review.log",
                 "CourseAudit.txt", "Screenshots.jpg", "Screenshots-Medium.jpg",
                 f"Slipspire-{self.version}-Listing.zip"]
        for d in ("Distribution", "TestFlight"):
            if (self.folder / d / "Slipspire.ipa").is_file():
                paths += [f"{d}/{f}" for f in ("Slipspire.ipa", "ExportOptions.plist",
                                                "DistributionSummary.plist")]
                break
        for d in ("Screenshots", "Screenshots-Medium"):
            paths.extend(f"{d}/{p.name}" for p in (self.folder / d).glob("*.png"))
        result = {}
        for name in paths:
            path = self.folder / name
            if path.is_file():
                check_path(path)
                result[name] = path
        return result


def discover(repo, organizer, errors=None):
    """Pair Organizer's successful distribution with a matching local export, if any."""
    local, uploads = {}, {}
    artifacts = repo / "artifacts"
    project_archives = [*artifacts.glob("*/Slipspire.xcarchive"),
                        *artifacts.glob("Releases/*/Slipspire.xcarchive")]

    def inspect(path, project):
        if not (path / "Info.plist").is_file():
            return
        check_path(path / "Info.plist")
        info = read_plist(path / "Info.plist")
        props = info.get("ApplicationProperties", {})
        if props.get("CFBundleIdentifier") != BUNDLE or props.get("Team") != TEAM:
            return
        version, build = (numeric(props[k]) for k in ("CFBundleShortVersionString", "CFBundleVersion"))
        successful = [d for d in info.get("Distributions", [])
                      if d.get("destination") == "upload" and d.get("uploadDestination") == "App Store"
                      and str(d.get("adamId", APPLE_ID)) == APPLE_ID and d.get("teamID", TEAM) == TEAM
                      and d.get("uploadEvent", {}).get("state") == "success"]
        if not project and not successful:
            return
        check_path(path / BINARY)
        binary = digest(path / BINARY)
        if project:
            local[binary] = path.parent
            if local_receipt(path.parent, version, build):
                uploads[(binary, build)] = Release(path, version, build, binary)
        for d in successful:
            uploaded = numeric(d.get("uploadedBuildNumber", build))
            uploads[(binary, uploaded)] = Release(path, version, uploaded, binary)

    for path in project_archives + list(organizer.glob("*/*.xcarchive")):
        if path not in project_archives and not (path / BINARY.parent).exists():
            continue
        try:
            inspect(path, path in project_archives)
        except Exception as exc:
            if errors is None:
                raise
            errors.append(f"Inspecting {path}: {exc}")
    for item in uploads.values():
        item.folder = local.get(item.binary)
    return list(uploads.values())


def add_sources(repo, release, root):
    source = root / "AppStore/Source"
    snapshot = snapshot_location(repo, release.binary)
    tag = f"ios-{release.version}-build-{release.build}"
    if snapshot.is_dir():
        check_path(snapshot / "commit")
        commit = (snapshot / "commit").read_text().strip()
        if not re.fullmatch("[0-9a-f]{40}", commit):
            raise ValueError("Invalid source commit")
        src = snapshot / "Source"
        copy_project(src, source, (p.relative_to(src) for p in src.rglob("*") if p.is_file()))
        origin = "Xcode archive snapshot"
    elif run("git", "tag", "--list", tag, cwd=repo):
        commit = run("git", "rev-parse", f"{tag}^{{commit}}", cwd=repo)
        data = root / "tag.zip"
        run("git", "archive", "--format=zip", "-o", data, commit, "--", *PROJECT, cwd=repo)
        with zipfile.ZipFile(data) as z:
            z.extractall(source)
        data.unlink()
        origin = f"release tag {tag}"
    else:
        commit = run("git", "rev-parse", "HEAD", cwd=repo)
        names = run("git", "ls-files", "-z", "--", *PROJECT, cwd=repo)
        copy_project(repo, source, (Path(n) for n in names.split("\0") if n))
        origin = "WARNING: no archive snapshot or tag, tracked files at backup time only"
    run("git", "bundle", "create", root / "Slipspire.bundle", "HEAD", "--branches", "--tags", cwd=repo)
    # A release may use a separate simulator-only Xcode project for screenshots.
    if release.folder and (release.folder / "CaptureKit/project.yml").is_file():
        fixture = release.folder / "CaptureKit"
        files = []
        for part in PROJECT:
            path = fixture / part
            files.extend(path.rglob("*") if path.is_dir() else [path])
        copy_project(fixture, root / "ScreenshotFixture",
                     (p.relative_to(fixture) for p in files if p.is_file()))
    return commit, origin


def restore_test(zip_path, expected_uuid):
    """Exercise recovery offline without executing code from the project."""
    with tempfile.TemporaryDirectory(dir=zip_path.parent) as temp:
        dest = Path(temp)
        run("ditto", "-x", "-k", zip_path, dest)
        root = dest / zip_path.stem
        run("shasum", "-a", "256", "--check", "--quiet", "SHA256SUMS", cwd=root)
        clone = dest / "slipspire"
        run("git", "clone", "--no-checkout", str(root / "Slipspire.bundle"), clone)
        run("git", "fsck", "--full", cwd=clone)
        store = root / "AppStore"
        archive = store / "Slipspire.xcarchive"
        if validate_archive(archive) != expected_uuid:
            raise ValueError("Restored archive has a different UUID")
        for ipa in store.glob("*/Slipspire.ipa"):
            validate_ipa(ipa, archive)
        for listing in store.glob("*-Listing.zip"):
            run("unzip", "-tq", listing)


def package(repo, release, folder, name):
    """Return recovery metadata only once a local restore has succeeded."""
    uuid = validate_archive(release.archive)
    archive = release.archive
    if digest(archive / BINARY) != release.binary:
        raise ValueError("Archive changed during backup")
    zip_path = folder / f"{name}.zip"
    with tempfile.TemporaryDirectory(dir=folder) as temp:
        root = Path(temp) / name
        store = root / "AppStore"
        # Restrict the archive copy to the signed app, crash symbols and metadata.
        copy_file(archive / "Info.plist", store / "Slipspire.xcarchive/Info.plist")
        for part in ("Products", "dSYMs", "BCSymbolMaps"):
            for path in (archive / part).rglob("*"):
                check_path(path)
                if path.is_file() and path.name != ".DS_Store":
                    if path.suffix.lower() in (".p8", ".p12", ".pem", ".key"):
                        raise ValueError("Unexpected key material in the archive")
                    copy_file(path, store / "Slipspire.xcarchive" / path.relative_to(archive))
        for relative, path in release.extras().items():
            copy_file(path, store / relative)
        commit, origin = add_sources(repo, release, root)
        (root / "RESTORE.md").write_text(f"""# Slipspire {release.version} ({release.build})

Keep this backup private. The signed archive contains an embedded provisioning profile.
The archived app and dSYM share UUID {uuid}. Xcode may assign a different build number on upload.
Source provenance is {origin}. The Git base commit is {commit}.
AppStore/Source contains the standalone project, including Release materials.
AppStore also contains the archive and any matching export, screenshots and review notes available locally.
If present, ScreenshotFixture is a separate simulator-only project for recreating store captures.

Extract this ZIP on a Mac with Xcode. In Terminal, start beside this file with
no existing sibling folder named slipspire.

```sh
set -e
shasum -a 256 --check --quiet SHA256SUMS
git clone -b main ./Slipspire.bundle ../slipspire
git -C ../slipspire fsck --full
git -C ../slipspire remote set-url origin https://github.com/DanielFerguson/slipspire.git
mkdir -p ../slipspire/artifacts
ditto AppStore ../slipspire/artifacts/{name}
```

Use the restored main branch for future development. Compare it with current GitHub main.
For the archived project use AppStore/Source, which can include changes outside the Git commit.
Open Slipspire.xcodeproj and sign in to the authorised Apple Developer team for signing.
Keep the original archive and its symbols. Increment the build in project.yml and regenerate
with XcodeGen before the next release. Follow the project README to reinstall automatic backups.
""")
        files = sorted(p for p in root.rglob("*") if p.is_file())
        (root / "SHA256SUMS").write_text("".join(f"{digest(p)}  {p.relative_to(root)}\n" for p in files))
        run("ditto", "-c", "-k", "--norsrc", "--keepParent", root, zip_path)
    restore_test(zip_path, uuid)
    sha = digest(zip_path)
    (folder / (zip_path.name + ".sha256")).write_text(f"{sha}  {zip_path.name}\n")
    return dict(uuid=uuid, source=origin, commit=commit, sha256=sha)

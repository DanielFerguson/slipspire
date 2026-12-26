"""Install a per-user LaunchAgent with a fixed copy of the reviewed worker."""
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile

from backup import HELPER, HOME, ICLOUD, LABEL, LIBRARY
from release import check_path


def main():
    os.umask(0o077)
    source = Path(__file__).resolve().parent
    repo = source.parent.parent
    plist = LIBRARY / "LaunchAgents" / (LABEL + ".plist")
    domain = f"gui/{os.getuid()}"
    service = f"{domain}/{LABEL}"
    for path in (HOME, plist, ICLOUD):
        check_path(path)
    if sys.argv[1:] == ["--disable"]:
        subprocess.run(["launchctl", "bootout", service], check=True)
        plist.unlink()
        print("Disabled automatic backups. The local queue, receipts and iCloud files are intact.")
        return
    if sys.argv[1:]:
        raise SystemExit("Usage: install.py [--disable]")
    if not (repo / "Slipspire.xcodeproj").is_dir() or not ICLOUD.is_dir():
        raise SystemExit("Expected a Slipspire checkout and the private Slipspire Backups iCloud folder")
    HOME.mkdir(parents=True, exist_ok=True)
    plist.parent.mkdir(parents=True, exist_ok=True)
    agent = {
        "Label": LABEL,
        "ProgramArguments": [str(HELPER), "scan"],
        "EnvironmentVariables": {"PATH": "/usr/bin:/bin:/usr/sbin:/sbin"},
        "RunAtLoad": True, "StartInterval": 600,
        "StandardOutPath": str(HOME / "worker.log"), "StandardErrorPath": str(HOME / "worker.log"),
    }
    with tempfile.TemporaryDirectory(dir=HOME) as d:
        stage = Path(d)
        app = stage / "Slipspire Backups.app"
        contents = app / "Contents"
        binary = contents / "MacOS/Slipspire Backups"
        binary.parent.mkdir(parents=True)
        resources = contents / "Resources"
        resources.mkdir()
        usage = "Save and verify Slipspire releases in your private Slipspire Backups folder in iCloud Drive."
        info = dict(CFBundleIdentifier=LABEL, CFBundleName="Slipspire Backups",
                    CFBundleExecutable=binary.name, CFBundleVersion="1",
                    CFBundlePackageType="APPL", LSUIElement=True, SlipspireProject=str(repo),
                    NSFileProviderDomainUsageDescription=usage, NSDocumentsFolderUsageDescription=usage)
        (contents / "Info.plist").write_bytes(plistlib.dumps(info))
        for name in ("archive.py", "release.py", "cloud.py", "backup.py"):
            shutil.copyfile(source / name, resources / name)
        subprocess.run(["xcrun", "swiftc", source / "iCloud.swift", "-o", binary], check=True)
        subprocess.run(["codesign", "--force", "--sign", "-", app], check=True)
        subprocess.run([binary, "status", ICLOUD], check=True, stdout=subprocess.DEVNULL)
        if subprocess.run(["launchctl", "print", service], capture_output=True).returncode == 0:
            subprocess.run(["launchctl", "bootout", service], check=True)
        if (HOME / app.name).exists():
            (HOME / app.name).rename(stage / "previous.app")
        app.rename(HOME / app.name)
        temp = plist.with_suffix(".new")
        with temp.open("xb") as f:
            plistlib.dump(agent, f)
        os.replace(temp, plist)
        (HOME / "check-after-install").touch()
    subprocess.run(["launchctl", "bootstrap", domain, plist], check=True)
    print(f"Installed {LABEL} for {repo}. Status and logs are in {HOME}.")


if __name__ == "__main__":
    main()

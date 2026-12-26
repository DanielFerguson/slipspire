"""Use small fixtures and stub only the system signature and UUID tools."""

import plistlib
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch

if __package__:
    from . import archive
else:
    import archive


UUID = "11111111-2222-4333-8444-555555555555"
OTHER = "11111111-2222-4333-8444-666666666666"


def command(args, **kwargs):
    if args[0] == "/usr/bin/codesign":
        if not (args[-1] / "Slipspire").exists():
            raise subprocess.CalledProcessError(1, args)
        return ""
    if args[0] == "/usr/bin/dwarfdump":
        return f"UUID: {args[-1].read_text()} (arm64) {args[-1]}"
    raise AssertionError(args)


class ArchiveTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        tools = patch.object(subprocess, "check_output", side_effect=command)
        self.tools = tools.start()
        self.addCleanup(tools.stop)
        self.path = Path(temp.name) / "Slipspire.xcarchive"
        self.ipa = self.path.parent / "Slipspire.ipa"
        self.info = dict(CFBundleIdentifier=archive.BUNDLE, CFBundleExecutable="Slipspire",
                         CFBundleShortVersionString="1.0", CFBundleVersion="6")
        app = self.path / archive.APP
        app.mkdir(parents=True)
        props = dict(self.info, Team=archive.TEAM, ApplicationPath="Applications/Slipspire.app")
        (self.path / "Info.plist").write_bytes(plistlib.dumps(dict(ApplicationProperties=props)))
        (app / "Info.plist").write_bytes(plistlib.dumps(self.info))
        (app / "Slipspire").write_text(UUID)
        (self.path / archive.DWARF).parent.mkdir(parents=True)
        (self.path / archive.DWARF).write_text(UUID)

    def write_ipa(self, uuid=UUID, **changes):
        with zipfile.ZipFile(self.ipa, "w") as ipa:
            ipa.writestr("Payload/Slipspire.app/Info.plist", plistlib.dumps(dict(self.info, **changes)))
            ipa.writestr("Payload/Slipspire.app/Slipspire", uuid)
            ipa.writestr("Symbols/example", b"symbols")

    def test_release_pair(self):
        self.write_ipa()
        self.assertEqual(archive.validate_archive(self.path), UUID)
        archive.validate_ipa(self.ipa, self.path)

    def test_reject_mismatched_symbols(self):
        (self.path / archive.DWARF).write_text(OTHER)
        with self.assertRaisesRegex(ValueError, "dSYM"):
            archive.validate_archive(self.path)

    def test_reject_invalid_signature(self):
        self.tools.side_effect = subprocess.CalledProcessError(1, "codesign")
        with self.assertRaisesRegex(ValueError, "codesign"):
            archive.validate_archive(self.path)

    def test_reject_other_exports(self):
        for changes in (dict(CFBundleVersion="7"), dict(CFBundleShortVersionString="2.0"),
                        dict(CFBundleIdentifier="another.app"), dict(uuid=OTHER)):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                self.write_ipa(**changes)
                archive.validate_ipa(self.ipa, self.path)

    def test_reject_corruption_outside_app(self):
        self.write_ipa()
        self.ipa.write_bytes(self.ipa.read_bytes().replace(b"symbols", b"damaged"))
        with self.assertRaisesRegex(ValueError, "checksum"):
            archive.validate_ipa(self.ipa, self.path)

    def test_reject_traversal_before_extraction(self):
        self.write_ipa()
        with zipfile.ZipFile(self.ipa, "a") as ipa:
            ipa.writestr("Payload/Slipspire.app/../../outside", b"")
        with self.assertRaisesRegex(ValueError, "Unsafe"):
            archive.validate_ipa(self.ipa, self.path)


if __name__ == "__main__":
    unittest.main()

"""Work with disposable release directories. Never contact Apple or iCloud."""
import json
import plistlib
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import backup
import cloud
import release


class BackupTests(unittest.TestCase):
    def setUp(self):
        sandbox = tempfile.TemporaryDirectory()
        self.addCleanup(sandbox.cleanup)
        root = Path(sandbox.name).resolve()
        self.repo, self.organizer, self.home = root / "checkout", root / "Archives", root / "home"
        self.home.mkdir()
        self.info = dict(Team=release.TEAM, CFBundleIdentifier=release.BUNDLE,
                         CFBundleShortVersionString="1.1", CFBundleVersion="7")
        self.event = dict(destination="upload", uploadDestination="App Store",
                          adamId=release.APPLE_ID, uploadEvent=dict(state="success"))
        self.archive = self.organizer / "2027-01-01/Slipspire 01.00.xcarchive"
        self.local = self.repo / "artifacts/release.abcd"
        self.write(self.local / "Slipspire.xcarchive")
        (self.repo / "project.yml").touch()

    def write(self, path, *events, binary=b"app"):
        (path / release.BINARY.parent).mkdir(parents=True, exist_ok=True)
        (path / release.BINARY).write_bytes(binary)
        metadata = dict(ApplicationProperties=self.info, Distributions=list(events))
        (path / "Info.plist").write_bytes(plistlib.dumps(metadata))

    def discover(self):
        return release.discover(self.repo, self.organizer)

    def test_export_failure_wrong_app_and_wrong_team_are_not_uploads(self):
        for event in [dict(self.event, destination="export"), dict(self.event, teamID="other"),
                      dict(self.event, adamId="100"), dict(self.event, uploadEvent=dict(state="failed")),
                      dict(self.event, uploadEvent={})]:
            self.write(self.archive, event)
            self.assertEqual(self.discover(), [])
        self.info["CFBundleIdentifier"] = "other"
        self.write(self.archive, self.event)
        self.assertEqual(self.discover(), [])

    def test_use_uploaded_number_and_match_export_by_signed_binary(self):
        event = dict(self.event, uploadedBuildNumber="9")
        self.write(self.archive, event, event)
        item, = self.discover()
        self.assertEqual(item.folder, self.local)
        self.assertEqual(item.name, "Slipspire-1.1-build-9")
        self.write(self.archive, event, binary=b"other")
        self.assertIsNone(self.discover()[0].folder)

    def test_cli_needs_both_upload_configuration_and_success(self):
        log = self.local / "Upload.log"
        log.write_text("** EXPORT SUCCEEDED **\n")
        self.assertFalse(self.discover())
        options = dict(destination="upload", method="app-store-connect", manageAppVersionAndBuildNumber=False)
        (self.local / "UploadOptions.plist").write_bytes(plistlib.dumps(options))
        self.assertEqual(self.discover()[0].build, "7")
        log.write_text("** EXPORT SUCCEEDED **\n** EXPORT FAILED **\n")
        self.assertFalse(self.discover())

    def test_submission_receipt_and_organizer_deduplicate(self):
        note = self.local / "Submission.md"
        receipt = "https://appstoreconnect.apple.com/apps/6852276407/distribution/reviewsubmissions/details/abc"
        note.write_text("# Slipspire 1.1 (6)\n" + receipt)
        self.assertFalse(self.discover())
        note.write_text("# Slipspire 1.1 (7)\n" + receipt)
        self.assertEqual(len(self.discover()), 1)
        self.write(self.archive, self.event)
        item, = self.discover()
        self.assertEqual(item.archive, self.archive)
        self.assertEqual(item.extras()["Submission.md"], note)

    def test_bad_metadata_cannot_block_another_upload(self):
        self.write(self.archive, self.event)
        (self.local / "Slipspire.xcarchive/Info.plist").write_bytes(b"oops")
        errors = []
        items = release.discover(self.repo, self.organizer, errors)
        self.assertEqual(len(items), 1)
        self.assertEqual(len(errors), 1)

    def test_reject_linked_supplement(self):
        self.write(self.archive, self.event)
        (self.local / "Submission.md").symlink_to(self.repo / "project.yml")
        with self.assertRaisesRegex(ValueError, "linked"):
            self.discover()

    def test_snapshot_is_bound_to_binary_and_excludes_keys(self):
        self.write(self.archive, self.event)
        (self.repo / "App").mkdir()
        (self.repo / "App/Info.plist").write_text("original")
        (self.repo / "App/signing.p12").write_text("not for backup")
        with patch.object(release, "run", side_effect=[
                "App/Info.plist\0App/signing.p12\0project.yml\0", "1" * 40]):
            release.capture(self.repo, self.archive)
        source = release.snapshot_location(self.repo, self.discover()[0].binary) / "Source"
        (self.repo / "App/Info.plist").write_text("edited")
        self.assertEqual((source / "App/Info.plist").read_text(), "original")
        self.assertFalse((source / "App/signing.p12").exists())

    def test_failed_transfer_retries_once_and_later_receipt_is_a_new_revision(self):
        self.write(self.archive, self.event)

        def package(repo, item, folder, name):
            file = folder / (name + ".zip")
            file.write_bytes(b"sealed")
            sha = release.digest(file)
            file.with_suffix(".zip.sha256").write_text(f"{sha}  {file.name}\n")
            return dict(sha256=sha, source="Xcode archive snapshot")

        with patch.multiple(backup, HOME=self.home, ORGANIZER=self.organizer, ICLOUD=self.home / "mock"), \
             patch.object(release, "package", side_effect=package) as build, \
             patch.object(backup, "notify"), \
             patch.object(cloud, "deliver", side_effect=[RuntimeError("offline"), None, None]) as send:
            def status():
                return json.loads((self.home / "status.json").read_text())

            self.assertEqual(backup.scan(self.repo), 1)
            self.assertEqual(status()["verified"], [])
            self.assertEqual(status()["pending"], ["Slipspire-1.1-build-7"])
            self.assertEqual(backup.scan(self.repo), 0)
            self.assertEqual(backup.scan(self.repo), 0)
            self.assertEqual(build.call_count, 1)
            self.assertEqual(send.call_count, 2)
            self.assertEqual(status()["verified"], ["Slipspire-1.1-build-7"])
            self.assertFalse(status()["pending"])
            (self.local / "Submission.md").write_text("Review receipt arrived")
            self.assertEqual(backup.scan(self.repo), 0)
            self.assertEqual(backup.scan(self.repo), 0)
            self.assertEqual(send.call_count, 3)
            self.assertEqual(len(status()["verified"]), 2)
            self.assertIn("Slipspire-1.1-build-7", status()["verified"])


if __name__ == "__main__":
    unittest.main()

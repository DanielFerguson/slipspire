"""Exercise real filesystem publication with simulated iCloud metadata."""

import hashlib
import itertools
import json
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

if __package__:
    from . import cloud
else:
    import cloud


class CloudTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.job = Path(temp.name) / "queue"
        self.folder = Path(temp.name) / "Slipspire Backups"
        self.job.mkdir()
        self.folder.mkdir()
        self.zip = self.job / "Slipspire-1.0-build-7.zip"
        self.zip.write_bytes(b"sealed")
        self.sha = hashlib.sha256(b"sealed").hexdigest()
        self.sidecar = self.zip.with_suffix(".zip.sha256")
        self.sidecar.write_text(f"{self.sha}  {self.zip.name}\n")
        self.remote = self.folder / self.zip.name
        self.checksum = self.folder / self.sidecar.name
        self.events = []
        self.overrides = {}
        self.confirm_eviction = True
        self.download = b"sealed"
        for change in (patch.object(subprocess, "run", side_effect=self.icloud),
                       patch.object(cloud.time, "monotonic", side_effect=itertools.count(step=30)),
                       patch.object(cloud.time, "sleep")):
            change.start()
            self.addCleanup(change.stop)

    def icloud(self, args, **kwargs):
        _, command, *paths = args
        if command == "status":
            items = []
            for path in paths:
                if path.is_symlink() or not path.exists() or self.overrides.get(path) == "shared":
                    return subprocess.CompletedProcess(args, 1, "", "untrusted item")
                item = dict(uploaded=True, uploading=False, current=True, downloading=False,
                            evicted=False, error=None)
                item.update(self.overrides.get(path, {}))
                items.append(item)
            return subprocess.CompletedProcess(args, 0, json.dumps(items), "")
        self.assertEqual(paths, [self.remote])
        self.events.append(command)
        if command == "evict":
            if self.confirm_eviction:
                self.overrides[self.remote] = dict(current=False, evicted=True)
                self.remote.write_bytes(b"")
        elif command == "download":
            if self.download is not None:
                self.overrides.pop(self.remote)
                self.remote.write_bytes(self.download)
        else:
            self.fail(command)
        return subprocess.CompletedProcess(args, 0)

    def deliver(self):
        cloud.deliver(self.job, self.folder, Path("iCloud"))

    def test_fresh_download_then_idempotent_retry(self):
        self.deliver()
        self.deliver()
        self.assertEqual(self.events, ["evict", "download"])
        self.assertEqual(self.remote.read_bytes(), self.zip.read_bytes())
        self.assertEqual(self.checksum.read_bytes(), self.sidecar.read_bytes())
        self.assertEqual(set(self.folder.iterdir()), {self.remote, self.checksum})

    def test_interrupted_download_resumes_without_repeating_eviction(self):
        self.download = None
        with self.assertRaises(TimeoutError):
            self.deliver()
        self.download = b"sealed"
        self.deliver()
        self.assertEqual(self.events, ["evict", "download", "download"])

    def test_verify_actual_download(self):
        self.download = b"corrupt"
        with self.assertRaisesRegex(RuntimeError, "mismatch"):
            self.deliver()
        self.assertEqual(self.zip.read_bytes(), b"sealed")

    def test_must_observe_eviction(self):
        self.confirm_eviction = False
        with self.assertRaisesRegex(TimeoutError, "eviction"):
            self.deliver()
        self.assertEqual(self.events, ["evict"])

    def test_adopt_existing_without_eviction(self):
        self.remote.write_bytes(b"sealed")
        self.checksum.write_bytes(self.sidecar.read_bytes())
        cloud.check_existing(self.remote, self.sha, Path("iCloud"))
        self.assertEqual(self.events, [])
        self.checksum.write_text(f"{self.sha}  another.zip\n")
        with self.assertRaisesRegex(RuntimeError, "sidecar"):
            cloud.check_existing(self.remote, self.sha, Path("iCloud"))

    def test_never_overwrite_a_collision_or_publish_its_sidecar(self):
        self.remote.write_bytes(b"other build")
        with self.assertRaisesRegex(RuntimeError, "mismatch"):
            self.deliver()
        with self.assertRaises(FileExistsError):
            cloud._publish(self.zip, self.remote, self.sha)
        self.assertEqual(self.remote.read_bytes(), b"other build")
        self.assertEqual(list(self.folder.iterdir()), [self.remote])

    def test_bad_local_checksum_stops_before_writing(self):
        self.sidecar.write_text(f"{'0' * 64}  {self.zip.name}\n")
        with self.assertRaisesRegex(RuntimeError, "mismatch"):
            self.deliver()
        self.assertFalse(list(self.folder.iterdir()))

    def test_private_folder_required_before_upload(self):
        self.overrides[self.folder] = "shared"
        with self.assertRaisesRegex(RuntimeError, "untrusted"):
            self.deliver()
        self.assertFalse(list(self.folder.iterdir()))

    def test_require_confirmed_private_upload_of_both_files(self):
        for state, error in (("shared", RuntimeError), (dict(error="offline"), RuntimeError),
                             (dict(uploaded=False), TimeoutError), (dict(uploading=True), TimeoutError)):
            with self.subTest(state=state), self.assertRaises(error):
                self.overrides[self.checksum] = state
                self.deliver()
        self.assertEqual(self.events, [])
        self.overrides.clear()
        self.deliver()
        self.assertEqual(self.events, ["evict", "download"])

    def test_short_icloud_outage_recovers_in_the_same_attempt(self):
        self.overrides[self.folder] = dict(error="temporarily unavailable")
        cloud.time.sleep.side_effect = lambda _: self.overrides.clear()
        self.deliver()
        self.assertEqual(self.events, ["evict", "download"])


if __name__ == "__main__":
    unittest.main()

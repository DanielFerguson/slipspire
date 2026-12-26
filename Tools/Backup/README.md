# Slipspire release backups

Use Xcode Organizer on the release Mac to upload a build to App Store Connect. The worker uses Xcode’s local successful upload record, so it can protect a build before App Review, including a build uploaded for TestFlight. A local archive, IPA export or failed upload alone never triggers an iCloud backup.

## What runs

- Xcode’s archive post-action copies the source and release materials into `artifacts/Backups/Sources/`, identified by the SHA-256 of the signed executable. The snapshot includes recognised project files even if they have not been committed. Commit the release and tag it `ios-VERSION-build-NUMBER` for a second way to identify the source.
- A per-user LaunchAgent runs at login and every ten minutes. It scans Xcode Organizer and `artifacts/*/Slipspire.xcarchive` or `artifacts/Releases/*/Slipspire.xcarchive` in this checkout. Keep each build in a separate folder. Leave the archive in place until verification succeeds.
- The worker matches local exports by executable digest. Alongside the archive, keep the IPA and its export settings in `Distribution/` or `TestFlight/`. Optional inputs include `Screenshots/`, `Screenshots-Medium/`, `Slipspire-VERSION-Listing.zip`, a simulator project in `CaptureKit/`, test results, upload options and `Submission.md`. A later receipt or new export creates a separate revision with a suffix. Existing backups are never overwritten.
- The ZIP includes the archive, crash symbols, project source, Git bundle, matching release files, checksums and `RESTORE.md`. Without the scheme snapshot the worker tries the release tag, then clearly labels a fallback copy of tracked files at backup time. It never exports a Keychain identity or account credentials. Keep secrets out of Git history, release notes, test logs and project files. The archive contains its embedded provisioning profile.
- Before uploading, the worker extracts the ZIP into a temporary folder, verifies the manifest, clones the Git bundle offline, checks Git integrity and validates the signed app and matching dSYM. It also verifies any included IPA and listing ZIP. It does not execute project tests from a background job.
- Only the unshared **iCloud Drive → Slipspire Backups** folder is accepted. The worker waits for iCloud to confirm the ZIP and its checksum have uploaded. It keeps a tested copy locally, evicts only the ZIP’s iCloud cache, requests a fresh download and verifies the SHA-256 again. It saves a receipt only after these checks pass. Interrupted transfers retry from the local queue.

## Command-line and App Review workflows

For a command-line upload, keep `UploadOptions.plist` beside the archive with method `app-store-connect`, destination `upload` and `manageAppVersionAndBuildNumber` set to false. Capture the output from that archive’s upload in `Upload.log`. The worker requires the successful export footer, matching upload options and a log at least as new as the archive. The normal local export uses different options.

If you submit through a tool that leaves no Xcode upload record, keep the matching archive in the project’s release folder. Save the App Store Connect review submission link in `Submission.md` there, with a heading such as `# Slipspire 1.1 (7)`. The worker recognises Slipspire’s review submission details URL. The same file can also supplement an earlier Organizer backup. A browser-only submission on another machine is invisible without a local archive and receipt. The worker never signs in to App Store Connect, submits builds or changes release settings.

## Setup and checks

On a new release Mac, sign in to personal iCloud Drive and confirm the unshared `Slipspire Backups` folder has synced. Use a full Git checkout and Xcode. Run the installer from the repository root. Reinstall after moving the checkout or updating the worker. The installer copies the worker into a locally signed helper app so a future checkout change cannot silently replace the scheduled code.

```sh
/usr/bin/python3 -EsB Tools/Backup/install.py
/usr/bin/python3 -EsB Tools/Backup/backup.py status
```

Look for the build under `verified` with no errors. A macOS notification reports new verified backups and new errors when notifications are allowed. The last completed scan, worker log, verified receipts and retry queue are in `~/Library/Application Support/Slipspire/Backup/`. The independent checksums are in `artifacts/Backups/`. If iCloud is offline, full, shared or conflicted, retain the local archive and queue, resolve the issue and let the next scan retry. A checksum mismatch always stops publication of that file.

To request a scan now, run the following command and check status after it finishes.

```sh
launchctl kickstart "gui/$(id -u)/com.danielferguson.slipspire.backup"
```

To run the offline tests, use `/usr/bin/python3 -B -m unittest discover -s Tools/Backup`. To stop the scheduled job without deleting backups or receipts, run `/usr/bin/python3 -EsB Tools/Backup/install.py --disable`.

## Restore

Download the matching ZIP and `.zip.sha256` file from iCloud Drive into one folder. From that folder run `shasum -a 256 --check Slipspire-1.0-build-6.zip.sha256`, substituting the chosen filename. After a successful check, extract the ZIP and follow `RESTORE.md`. Use the authorised Apple Developer account in Xcode to sign future builds.

// iCloud resource values and explicit cache control for the release backup worker.
import Foundation

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

let files = FileManager.default
let folder = files.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Slipspire Backups")

// Keep the scheduled process and its children under the backup app's own
// privacy identity. Never request Full Disk Access for the system interpreter.
func scan() throws -> Int32 {
    guard let script = Bundle.main.url(forResource: "backup", withExtension: "py"),
          let repo = Bundle.main.infoDictionary?["SlipspireProject"] as? String else {
        throw Failure("Reinstall the Slipspire Backups app")
    }
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
    task.arguments = ["-EsB", script.path, "scan", repo]
    try task.run()
    task.waitUntilExit()
    return task.terminationStatus
}

func inspect(_ url: URL) throws -> URLResourceValues {
    let directory = url.path == folder.path
    guard (directory || url.deletingLastPathComponent().path == folder.path),
          url.resolvingSymlinksInPath().path == url.path else {
        throw Failure("Expected a direct path in Slipspire Backups")
    }
    let info = try url.resourceValues(forKeys: [
        .isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey, .isUbiquitousItemKey,
        .ubiquitousItemIsSharedKey, .ubiquitousItemHasUnresolvedConflictsKey,
        .ubiquitousItemIsUploadedKey, .ubiquitousItemIsUploadingKey,
        .ubiquitousItemIsDownloadingKey, .ubiquitousItemDownloadingStatusKey,
        .ubiquitousItemUploadingErrorKey, .ubiquitousItemDownloadingErrorKey
    ])
    guard info.isSymbolicLink == false, (directory ? info.isDirectory : info.isRegularFile) == true,
          info.isUbiquitousItem == true, info.ubiquitousItemIsShared == false,
          info.ubiquitousItemHasUnresolvedConflicts == false else {
        throw Failure("Cannot confirm a private, conflict-free iCloud item for \(url.lastPathComponent)")
    }
    return info
}

func status(_ info: URLResourceValues) -> [String: Any] {
    let error = info.ubiquitousItemUploadingError ?? info.ubiquitousItemDownloadingError
    return [
        "uploaded": info.ubiquitousItemIsUploaded == true,
        "uploading": info.ubiquitousItemIsUploading == true,
        "downloading": info.ubiquitousItemIsDownloading == true,
        "current": info.ubiquitousItemDownloadingStatus == .current,
        "evicted": info.ubiquitousItemDownloadingStatus == .notDownloaded,
        "error": error?.localizedDescription as Any? ?? NSNull()
    ]
}

do {
    let args = CommandLine.arguments
    if args.count == 2, args[1] == "scan" { exit(try scan()) }
    guard args.count >= 3, args[1] == "status" || (args.count == 3 && ["download", "evict"].contains(args[1])) else {
        throw Failure("Usage: iCloud status PATH ... | download FILE | evict FILE")
    }
    // Check the enclosing folder even when called with only a file.
    let parent = try inspect(folder)
    let urls = args.dropFirst(2).map { URL(fileURLWithPath: $0, isDirectory: false) }
    if args[1] == "status" {
        let result = try urls.map { status($0.path == folder.path ? parent : try inspect($0)) }
        FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: result))
    } else {
        let url = urls[0]
        let pattern = #"^Slipspire-[0-9]+(?:\.[0-9]+)*-build-[0-9]+(?:\.[0-9]+)*(?:-[a-f0-9]{12})?\.zip(?:\.sha256)?\z"#
        guard url.lastPathComponent.range(of: pattern, options: .regularExpression) != nil else {
            throw Failure("Expected a Slipspire release ZIP or checksum")
        }
        let info = try inspect(url)
        if args[1] == "evict" {
            guard info.ubiquitousItemIsUploaded == true, info.ubiquitousItemIsUploading == false,
                  info.ubiquitousItemIsDownloading == false, info.ubiquitousItemDownloadingStatus == .current,
                  info.ubiquitousItemUploadingError == nil, info.ubiquitousItemDownloadingError == nil else {
                throw Failure("Cannot evict until iCloud sync is complete")
            }
            try files.evictUbiquitousItem(at: url)
        } else {
            try files.startDownloadingUbiquitousItem(at: url)
        }
    }
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8))
    exit(1)
}

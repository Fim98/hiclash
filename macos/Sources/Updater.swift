import AppKit
import CryptoKit
import Foundation

struct ReleaseUpdateInfo: Equatable {
    let tag: String
    let version: String
    let notes: String
    let htmlURL: URL
    let assetName: String
    let downloadURL: URL
    let checksumsURL: URL?
    let publishedAt: String
}

enum UpdatePhase: Equatable {
    case idle
    case checking
    case upToDate
    case available(ReleaseUpdateInfo)
    case downloading(ReleaseUpdateInfo, progress: Double, received: UInt64, total: UInt64)
    case verifying(ReleaseUpdateInfo)
    case installing(ReleaseUpdateInfo)
    case failed(String)
}

enum AppUpdater {
    static let repo = "Fim98/hiclash"

    static var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
    }

    static var currentArch: String {
        #if arch(arm64)
        return "arm64"
        #else
        return "x86_64"
        #endif
    }

    static var releasesPageURL: URL {
        URL(string: "https://github.com/\(repo)/releases")!
    }

    /// SemVer comparison: returns true if `candidate` is strictly newer than `current`.
    static func isNewerVersion(_ candidate: String, than current: String) -> Bool {
        let parse: (String) -> [Int] = { raw in
            let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "^v", with: "", options: .regularExpression)
                .split(separator: "-", maxSplits: 1).first.map(String.init) ?? raw
            return cleaned.split(separator: ".").map { Int($0) ?? 0 }
        }
        let a = parse(candidate)
        let b = parse(current)
        let count = max(a.count, b.count)
        for i in 0..<count {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av != bv { return av > bv }
        }
        return false
    }

    static func checkLatestRelease(proxyPort: Int?) async throws -> ReleaseUpdateInfo? {
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else {
            throw CoreError("Invalid GitHub API URL")
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 20
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("hiclash/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let (data, resp) = try await fetchDataWithProxyFallback(for: req, proxyPort: proxyPort)
        guard let http = resp as? HTTPURLResponse else {
            throw CoreError("Invalid response from GitHub")
        }
        if http.statusCode == 404 {
            // Repository has no published releases yet -> treat as up-to-date
            return nil
        }
        guard (200...299).contains(http.statusCode) else {
            throw CoreError("GitHub API HTTP \(http.statusCode)")
        }

        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = obj["tag_name"] as? String else {
            throw CoreError("Invalid release payload")
        }

        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        guard isNewerVersion(version, than: currentVersion) else {
            return nil
        }

        let assets = obj["assets"] as? [[String: Any]] ?? []
        let expectedSuffix = "-macos-\(currentArch).zip"
        guard let matched = assets.first(where: { ($0["name"] as? String)?.hasSuffix(expectedSuffix) == true }),
              let assetName = matched["name"] as? String,
              let dlStr = matched["browser_download_url"] as? String,
              let dlURL = URL(string: dlStr) else {
            throw CoreError("No macOS \(currentArch) package found in release \(tag)")
        }

        let checksumsURL: URL? = assets
            .first(where: { ($0["name"] as? String) == "checksums.sha256" })
            .flatMap { $0["browser_download_url"] as? String }
            .flatMap(URL.init(string:))

        let htmlURL = (obj["html_url"] as? String).flatMap(URL.init(string:)) ?? releasesPageURL
        let notes = (obj["body"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let published = (obj["published_at"] as? String).map { String($0.prefix(10)) } ?? ""

        return ReleaseUpdateInfo(
            tag: tag,
            version: version,
            notes: notes,
            htmlURL: htmlURL,
            assetName: assetName,
            downloadURL: dlURL,
            checksumsURL: checksumsURL,
            publishedAt: published
        )
    }

    /// Downloads the release zip through hiclash's own local proxy (when running) with direct fallback,
    /// verifies SHA-256 if available, extracts `hiclash.app`, verifies codesign, and returns the staged `.app` URL.
    static func downloadAndStage(
        info: ReleaseUpdateInfo,
        proxyPort: Int?,
        onProgress: @escaping @Sendable (Double, UInt64, UInt64) -> Void,
        onVerifying: @escaping @Sendable () -> Void
    ) async throws -> URL {
        let stagingRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("hiclash-update-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: stagingRoot, withIntermediateDirectories: true)

        let zipURL = stagingRoot.appendingPathComponent(info.assetName)
        try await downloadFileWithProxyFallback(
            from: info.downloadURL,
            to: zipURL,
            proxyPort: proxyPort,
            onProgress: onProgress
        )

        onVerifying()

        // Verify SHA-256 against release checksums.sha256 if present
        if let shaURL = info.checksumsURL {
            var req = URLRequest(url: shaURL)
            req.timeoutInterval = 20
            req.setValue("hiclash/\(currentVersion)", forHTTPHeaderField: "User-Agent")
            if let (shaData, resp) = try? await fetchDataWithProxyFallback(for: req, proxyPort: proxyPort),
               let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
               let text = String(data: shaData, encoding: .utf8) {
                if let expected = parseChecksum(for: info.assetName, in: text) {
                    let actual = try sha256Hex(of: zipURL)
                    guard actual.caseInsensitiveCompare(expected) == .orderedSame else {
                        try? FileManager.default.removeItem(at: stagingRoot)
                        throw CoreError("SHA-256 checksum mismatch for \(info.assetName)")
                    }
                }
            }
        }

        // Extract with macOS ditto (preserves symlinks, permissions & code signatures)
        let extractDir = stagingRoot.appendingPathComponent("extracted", isDirectory: true)
        try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)
        try SystemTools.runCommand("/usr/bin/ditto", ["-x", "-k", zipURL.path, extractDir.path])

        let stagedApp = extractDir.appendingPathComponent("hiclash.app", isDirectory: true)
        let stagedBin = stagedApp.appendingPathComponent("Contents/MacOS/hiclash")
        guard FileManager.default.isExecutableFile(atPath: stagedBin.path) else {
            try? FileManager.default.removeItem(at: stagingRoot)
            throw CoreError("Downloaded archive does not contain a valid hiclash.app")
        }

        // Clear quarantine attribute so relaunch is smooth
        _ = try? SystemTools.runCommand("/usr/bin/xattr", ["-dr", "com.apple.quarantine", stagedApp.path])
        // Verify bundle signature integrity
        try SystemTools.runCommand("/usr/bin/codesign", ["--verify", "--deep", "--strict", stagedApp.path])

        return stagedApp
    }

    /// Replaces the currently running `.app` bundle safely after this process exits and relaunches it.
    static func installAndRelaunch(stagedApp: URL, stopCore: () -> Void) throws {
        let currentBundleURL = Bundle.main.bundleURL
        guard currentBundleURL.pathExtension == "app" else {
            throw CoreError("Auto-install is only supported when running from hiclash.app")
        }
        let parentDir = currentBundleURL.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: parentDir.path) else {
            throw CoreError("No write permission to \(parentDir.path); please update manually from GitHub Releases")
        }

        let stagingRoot = stagedApp.deletingLastPathComponent().deletingLastPathComponent()
        let scriptURL = stagingRoot.appendingPathComponent("apply_update.sh")
        let oldPid = ProcessInfo.processInfo.processIdentifier
        let targetPath = currentBundleURL.path
        let backupPath = "\(targetPath).backup-\(oldPid)"
        let newPath = stagedApp.path

        let script = """
        #!/bin/sh
        set -e
        OLD_PID=\(oldPid)
        TARGET=\(shellQuote(targetPath))
        BACKUP=\(shellQuote(backupPath))
        NEW_APP=\(shellQuote(newPath))
        STAGING=\(shellQuote(stagingRoot.path))

        # Wait up to 10s for the old app to exit cleanly
        i=0
        while kill -0 "$OLD_PID" 2>/dev/null && [ $i -lt 50 ]; do
          sleep 0.2
          i=$((i + 1))
        done

        # Atomic swap with rollback protection
        rm -rf "$BACKUP"
        mv "$TARGET" "$BACKUP"
        if mv "$NEW_APP" "$TARGET"; then
          rm -rf "$BACKUP"
        else
          mv "$BACKUP" "$TARGET"
          exit 1
        fi

        /usr/bin/open -n "$TARGET"
        rm -rf "$STAGING"
        """

        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        // Stop Mihomo cleanly before handing off to the swap script
        stopCore()

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = [scriptURL.path]
        proc.standardInput = FileHandle.nullDevice
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        try proc.run()

        DispatchQueue.main.async {
            NSApp.terminate(nil)
        }
    }

    // MARK: - Helpers

    private static func makeSession(
        proxyPort: Int?,
        requestTimeout: TimeInterval,
        resourceTimeout: TimeInterval
    ) -> URLSession {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = requestTimeout
        cfg.timeoutIntervalForResource = resourceTimeout
        if let port = proxyPort, (1...65535).contains(port) {
            cfg.connectionProxyDictionary = [
                "HTTPEnable": 1,
                "HTTPProxy": "127.0.0.1",
                "HTTPPort": port,
                "HTTPSEnable": 1,
                "HTTPSProxy": "127.0.0.1",
                "HTTPSPort": port,
            ]
        }
        return URLSession(configuration: cfg)
    }

    private static func fetchDataWithProxyFallback(
        for req: URLRequest,
        proxyPort: Int?
    ) async throws -> (Data, URLResponse) {
        if let port = proxyPort {
            let proxied = makeSession(proxyPort: port, requestTimeout: 20, resourceTimeout: 30)
            defer { proxied.finishTasksAndInvalidate() }
            do {
                return try await proxied.data(for: req)
            } catch {
                // Fall back to direct/system route if local proxy fails
            }
        }
        let direct = makeSession(proxyPort: nil, requestTimeout: 20, resourceTimeout: 30)
        defer { direct.finishTasksAndInvalidate() }
        return try await direct.data(for: req)
    }

    private static func downloadFileWithProxyFallback(
        from url: URL,
        to destination: URL,
        proxyPort: Int?,
        onProgress: @escaping @Sendable (Double, UInt64, UInt64) -> Void
    ) async throws {
        if let port = proxyPort {
            do {
                try await downloadFile(from: url, to: destination, proxyPort: port, onProgress: onProgress)
                return
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // Remove partial file and fall back to direct route
                try? FileManager.default.removeItem(at: destination)
            }
        }
        try await downloadFile(from: url, to: destination, proxyPort: nil, onProgress: onProgress)
    }

    private static func downloadFile(
        from url: URL,
        to destination: URL,
        proxyPort: Int?,
        onProgress: @escaping @Sendable (Double, UInt64, UInt64) -> Void
    ) async throws {
        var req = URLRequest(url: url)
        req.timeoutInterval = 300
        req.setValue("hiclash/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let session = makeSession(proxyPort: proxyPort, requestTimeout: 30, resourceTimeout: 600)
        defer { session.finishTasksAndInvalidate() }

        let (bytes, response) = try await session.bytes(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw CoreError("Failed to download update package")
        }

        let expected = response.expectedContentLength > 0 ? UInt64(response.expectedContentLength) : 0
        FileManager.default.createFile(atPath: destination.path, contents: nil)
        let handle = try FileHandle(forWritingTo: destination)
        defer { try? handle.close() }

        var buffer = Data()
        buffer.reserveCapacity(65_536)
        var received: UInt64 = 0
        var lastReport = Date.distantPast

        for try await byte in bytes {
            if Task.isCancelled {
                throw CancellationError()
            }
            buffer.append(byte)
            received += 1
            if buffer.count >= 65_536 {
                try handle.write(contentsOf: buffer)
                buffer.removeAll(keepingCapacity: true)
                let now = Date()
                if now.timeIntervalSince(lastReport) >= 0.12 {
                    lastReport = now
                    let prog = expected > 0 ? min(1.0, Double(received) / Double(expected)) : 0
                    onProgress(prog, received, expected)
                }
            }
        }
        if !buffer.isEmpty {
            try handle.write(contentsOf: buffer)
        }
        onProgress(1.0, received, max(expected, received))
    }

    private static func parseChecksum(for filename: String, in text: String) -> String? {
        for line in text.components(separatedBy: .newlines) {
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            if parts.count >= 2 {
                let name = String(parts[1]).trimmingCharacters(in: CharacterSet(charactersIn: "* "))
                if name == filename {
                    return String(parts[0])
                }
            }
        }
        return nil
    }

    private static func sha256Hex(of fileURL: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 256 * 1024) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

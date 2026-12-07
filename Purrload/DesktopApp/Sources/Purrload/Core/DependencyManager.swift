import Foundation

/// Downloads and maintains the `yt-dlp` and `ffmpeg` binaries so the user never
/// needs a Terminal. Binaries live in `~/Library/Application Support/Purrload/bin`.
actor DependencyManager {
    static let shared = DependencyManager()

    enum Status: Equatable, Sendable {
        case unknown
        case installing(String)      // human-readable step
        case ready
        case failed(String)
    }

    private(set) var status: Status = .unknown

    // Official static-binary sources.
    private let ytdlpURL = URL(string:
        "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_macos")!
    // ffmpeg static builds (evermeet.cx provides notarized macOS binaries).
    private let ffmpegURL = URL(string:
        "https://evermeet.cx/ffmpeg/getrelease/zip")!

    /// Ensure both tools exist; download any that are missing.
    /// `onStatus` is called on the main actor for UI updates.
    func ensureInstalled(onStatus: @Sendable @escaping (Status) -> Void) async {
        Constants.ensureDirectories()
        let fm = FileManager.default

        func update(_ s: Status) { status = s; onStatus(s) }

        do {
            if !fm.isExecutableFile(atPath: Constants.ytdlpPath.path) {
                update(.installing(L("dep.installing_ytdlp")))
                try await download(from: ytdlpURL, to: Constants.ytdlpPath)
                try makeExecutable(Constants.ytdlpPath)
            }
            if !fm.isExecutableFile(atPath: Constants.ffmpegPath.path) {
                update(.installing(L("dep.installing_ffmpeg")))
                try await downloadFFmpeg()
            }
            // Best-effort self-update of yt-dlp (it changes often).
            if await SettingsStore.shared.autoUpdate {
                update(.installing(L("dep.updating")))
                _ = try? await runSelfUpdate()
            }
            update(.ready)
        } catch {
            update(.failed(error.localizedDescription))
        }
    }

    private func download(from url: URL, to dest: URL) async throws {
        let (tmp, response) = try await URLSession.shared.download(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw AppError.dependency("HTTP error fetching \(url.lastPathComponent)")
        }
        let fm = FileManager.default
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        try fm.moveItem(at: tmp, to: dest)
    }

    private func downloadFFmpeg() async throws {
        let tmpZip = Constants.binDir.appendingPathComponent("ffmpeg.zip")
        try await download(from: ffmpegURL, to: tmpZip)
        // Unzip using the system `unzip` (present on macOS).
        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        unzip.arguments = ["-o", tmpZip.path, "-d", Constants.binDir.path]
        try unzip.run()
        unzip.waitUntilExit()
        try? FileManager.default.removeItem(at: tmpZip)
        guard FileManager.default.fileExists(atPath: Constants.ffmpegPath.path) else {
            throw AppError.dependency("ffmpeg not found after unzip")
        }
        try makeExecutable(Constants.ffmpegPath)
    }

    private func makeExecutable(_ url: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o755],
                                              ofItemAtPath: url.path)
        // Remove the quarantine flag so Gatekeeper doesn't block first launch.
        let xattr = Process()
        xattr.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
        xattr.arguments = ["-d", "com.apple.quarantine", url.path]
        try? xattr.run()
        xattr.waitUntilExit()
    }

    private func runSelfUpdate() async throws -> Int32 {
        let p = Process()
        p.executableURL = Constants.ytdlpPath
        p.arguments = ["-U"]
        try p.run()
        p.waitUntilExit()
        return p.terminationStatus
    }
}

enum AppError: LocalizedError {
    case dependency(String)
    case engine(String)
    case badRequest(String)

    var errorDescription: String? {
        switch self {
        case .dependency(let m): return m
        case .engine(let m): return m
        case .badRequest(let m): return m
        }
    }
}

import Foundation

/// App-wide constants and well-known paths.
enum Constants {
    static let appName = "Purrload"
    static let version = "1.0.0"

    /// Loopback port shared with the browser extensions.
    /// If you change this, also change `PURRLOAD_PORT` in
    /// `Extensions/shared/config.js`.
    static let port: UInt16 = 47828
    static let host = "127.0.0.1"

    /// Max simultaneous active downloads (rest are queued).
    static let defaultMaxConcurrent = 3

    /// Application Support root: ~/Library/Application Support/Purrload
    static var supportDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask)[0]
        return base.appendingPathComponent(appName, isDirectory: true)
    }

    static var binDir: URL { supportDir.appendingPathComponent("bin", isDirectory: true) }
    static var logsDir: URL { supportDir.appendingPathComponent("logs", isDirectory: true) }
    static var stateFile: URL { supportDir.appendingPathComponent("state.json") }
    static var historyFile: URL { supportDir.appendingPathComponent("history.json") }

    static var ytdlpPath: URL { binDir.appendingPathComponent("yt-dlp") }
    static var ffmpegPath: URL { binDir.appendingPathComponent("ffmpeg") }

    /// Default downloads directory.
    static var defaultDownloadsDir: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Downloads")
    }

    /// Origins allowed to talk to the local server.
    static let allowedOriginPrefixes = [
        "safari-web-extension://",
        "chrome-extension://"
    ]

    /// Ensure the support directory tree exists.
    static func ensureDirectories() {
        let fm = FileManager.default
        for dir in [supportDir, binDir, logsDir] {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }
}

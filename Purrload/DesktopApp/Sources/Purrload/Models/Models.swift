import Foundation

/// Quality presets exposed to the UI and the extension menu.
enum Quality: String, Codable, CaseIterable, Sendable {
    case p360 = "360p"
    case p480 = "480p"
    case p720 = "720p"
    case p1080 = "1080p"
    case p1440 = "1440p"
    case k4 = "4k"
    case best = "best"
    case audio = "audio"

    /// Target height for `yt-dlp` format selection (nil = best / audio).
    var maxHeight: Int? {
        switch self {
        case .p360: return 360
        case .p480: return 480
        case .p720: return 720
        case .p1080: return 1080
        case .p1440: return 1440
        case .k4: return 2160
        case .best, .audio: return nil
        }
    }

    var isAudioOnly: Bool { self == .audio }
}

enum AudioFormat: String, Codable, Sendable {
    case mp3, m4a
}

enum DownloadState: String, Codable, Sendable {
    case queued, downloading, paused, completed, failed, canceled
}

/// The canonical download record shared over the local API
/// (see docs/LOCAL_API.md → "The Download object").
struct Download: Codable, Identifiable, Sendable, Equatable {
    let id: UUID
    var url: String
    var pageUrl: String?
    var title: String
    var filename: String?
    var quality: Quality
    var audioFormat: AudioFormat?
    var subtitles: Bool
    var thumbnail: String?
    var wantThumbnailFile: Bool
    var headers: [String: String]
    var isDirectMediaUrl: Bool

    var state: DownloadState
    var progress: Double            // 0...1
    var speedBytesPerSec: Double
    var etaSeconds: Int?
    var downloadedBytes: Int64
    var totalBytes: Int64?
    var filePath: String?
    var error: String?
    var durationSeconds: Int?

    let createdAt: Date
    var completedAt: Date?

    init(request: DownloadRequest) {
        self.id = UUID()
        self.url = request.url
        self.pageUrl = request.pageUrl
        self.title = request.title ?? Self.titleFromURL(request.url)
        self.filename = nil
        self.quality = request.quality
        self.audioFormat = request.audioFormat
        self.subtitles = request.subtitles ?? false
        self.thumbnail = request.thumbnail
        self.wantThumbnailFile = request.thumbnailFile ?? false
        self.headers = request.headers ?? [:]
        self.isDirectMediaUrl = request.isDirectMediaUrl ?? false
        self.state = .queued
        self.progress = 0
        self.speedBytesPerSec = 0
        self.etaSeconds = nil
        self.downloadedBytes = 0
        self.totalBytes = nil
        self.filePath = nil
        self.error = nil
        self.durationSeconds = nil
        self.createdAt = Date()
        self.completedAt = nil
    }

    /// Fingerprint used for duplicate detection.
    var fingerprint: String { "\(url)|\(quality.rawValue)|\(audioFormat?.rawValue ?? "")" }

    static func titleFromURL(_ url: String) -> String {
        guard let u = URL(string: url) else { return "video" }
        let last = u.lastPathComponent
        return last.isEmpty || last == "/" ? (u.host ?? "video") : last
    }
}

// MARK: - Request / response DTOs

struct DownloadRequest: Codable, Sendable {
    var url: String
    var pageUrl: String?
    var quality: Quality
    var audioFormat: AudioFormat?
    var title: String?
    var subtitles: Bool?
    var thumbnail: String?        // remote thumbnail URL (metadata)
    var thumbnailFile: Bool?      // also save thumbnail as a file
    var headers: [String: String]?
    var isDirectMediaUrl: Bool?
}

struct FormatsRequest: Codable, Sendable {
    var url: String
}

struct MediaFormat: Codable, Sendable {
    var id: String
    var label: String
    var height: Int?
    var ext: String
    var hasAudio: Bool
    var filesize: Int64?
}

struct FormatsResponse: Codable, Sendable {
    var title: String
    var durationSeconds: Int?
    var thumbnail: String?
    var isPlaylist: Bool
    var formats: [MediaFormat]
}

struct PingResponse: Codable, Sendable {
    var app: String
    var version: String
    var status: String
    var token: String
    var downloadsDir: String
}

struct APIError: Codable, Sendable {
    struct Body: Codable, Sendable { var code: String; var message: String }
    var error: Body
    init(_ code: String, _ message: String) { self.error = .init(code: code, message: message) }
}

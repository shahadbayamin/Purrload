import Foundation

/// Thin wrapper around the `yt-dlp` binary: builds argument lists, spawns
/// processes, and parses progress output. Stateless — `DownloadManager` owns
/// process lifetimes.
enum YTDLPRunner {

    // MARK: Progress parsing

    /// One parsed progress tick emitted by yt-dlp via `--progress-template`.
    struct Progress: Sendable {
        var downloadedBytes: Int64?
        var totalBytes: Int64?
        var speed: Double?          // bytes/sec
        var eta: Int?               // seconds
    }

    /// Marker prefix we ask yt-dlp to print so progress lines are unambiguous.
    static let progressMarker = "PURRPROG"

    private static func progressTemplate() -> String {
        // Fields are '|'-separated. NA values print as "NA".
        "\(progressMarker)|%(progress.downloaded_bytes)s|%(progress.total_bytes)s|"
        + "%(progress.total_bytes_estimate)s|%(progress.speed)s|%(progress.eta)s"
    }

    static func parseProgress(line: String) -> Progress? {
        guard line.hasPrefix(progressMarker) else { return nil }
        let parts = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 6 else { return nil }
        func i(_ s: String) -> Int64? { s == "NA" ? nil : Int64(Double(s) ?? 0) }
        func d(_ s: String) -> Double? { s == "NA" ? nil : Double(s) }
        let total = i(parts[2]) ?? i(parts[3])
        return Progress(downloadedBytes: i(parts[1]),
                        totalBytes: total,
                        speed: d(parts[4]),
                        eta: d(parts[5]).map { Int($0) })
    }

    // MARK: Argument building

    static func formatSelector(for d: Download) -> [String] {
        if d.quality.isAudioOnly {
            let fmt = d.audioFormat?.rawValue ?? "m4a"
            return ["-f", "bestaudio/best", "-x", "--audio-format", fmt, "--audio-quality", "0"]
        }
        // Prefer MP4 (H.264/AAC) so downloads play in QuickTime; fall back to best.
        guard let h = d.quality.maxHeight else {
            return ["-f", "bv*[ext=mp4]+ba[ext=m4a]/bv*+ba/b", "--merge-output-format", "mp4"]   // best
        }
        return ["-f", "bv*[height<=\(h)][ext=mp4]+ba[ext=m4a]/bv*[height<=\(h)]+ba/b[height<=\(h)]/bv*+ba/b", "--merge-output-format", "mp4"]
    }

    static func buildDownloadArgs(for d: Download, downloadsDir: URL,
                                  downloadPlaylists: Bool) -> [String] {
        var args: [String] = []

        // Direct sniffed media (mp4/m3u8) — skip extractor, treat as generic.
        if d.isDirectMediaUrl {
            args += ["--no-playlist"]
        } else {
            args += downloadPlaylists ? ["--yes-playlist"] : ["--no-playlist"]
        }

        args += formatSelector(for: d)

        // Output template into the chosen folder.
        let template = downloadsDir.appendingPathComponent("%(title)s.%(ext)s").path
        args += ["-o", template]

        // Resume partial downloads; write logs; predictable progress.
        args += ["--continue", "--no-overwrites",
                 "--newline", "--progress",
                 "--progress-template", progressTemplate(),
                 "--print", "after_move:PURRFILE|%(filepath)s",
                 "--ffmpeg-location", Constants.ffmpegPath.path,
                 "--embed-metadata"]

        if d.subtitles {
            args += ["--write-subs", "--write-auto-subs", "--sub-langs", "en,ar", "--embed-subs"]
        }
        if d.wantThumbnailFile {
            args += ["--write-thumbnail"]
        }
        // Pass through page headers (Referer/User-Agent) for gated media.
        for (k, v) in d.headers {
            args += ["--add-header", "\(k):\(v)"]
        }
        args.append(d.url)
        return args
    }

    // MARK: Spawning

    /// Start a download process. Returns the running `Process`. Progress and
    /// final file path are delivered via callbacks. Caller retains the process
    /// to terminate (pause/cancel).
    static func startDownload(_ d: Download,
                              downloadsDir: URL,
                              downloadPlaylists: Bool,
                              onProgress: @escaping @Sendable (Progress) -> Void,
                              onFilePath: @escaping @Sendable (String) -> Void,
                              onLine: @escaping @Sendable (String) -> Void,
                              onExit: @escaping @Sendable (Int32) -> Void) -> Process {
        let process = Process()
        process.executableURL = Constants.ytdlpPath
        process.arguments = buildDownloadArgs(for: d, downloadsDir: downloadsDir,
                                              downloadPlaylists: downloadPlaylists)

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        let logURL = Constants.logsDir.appendingPathComponent("\(d.id.uuidString).log")
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        let logHandle = try? FileHandle(forWritingTo: logURL)

        let handler: @Sendable (FileHandle) -> Void = { fh in
            let data = fh.availableData
            guard !data.isEmpty else { return }
            logHandle?.write(data)
            guard let chunk = String(data: data, encoding: .utf8) else { return }
            for raw in chunk.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
                let line = String(raw)
                if let p = parseProgress(line: line) {
                    onProgress(p)
                } else if line.hasPrefix("PURRFILE|") {
                    onFilePath(String(line.dropFirst("PURRFILE|".count)))
                } else {
                    onLine(line)
                }
            }
        }
        stdout.fileHandleForReading.readabilityHandler = handler
        stderr.fileHandleForReading.readabilityHandler = handler

        process.terminationHandler = { proc in
            stdout.fileHandleForReading.readabilityHandler = nil
            stderr.fileHandleForReading.readabilityHandler = nil
            try? logHandle?.close()
            onExit(proc.terminationStatus)
        }

        do {
            try process.run()
        } catch {
            onLine("Failed to launch yt-dlp: \(error.localizedDescription)")
            onExit(-1)
        }
        return process
    }

    // MARK: Metadata / formats

    /// Run `yt-dlp -J` and map to the API's `FormatsResponse`.
    static func fetchInfo(url: String) async throws -> FormatsResponse {
        let (data, status) = try await runCapturing(args: [
            "-J", "--no-warnings", "--no-playlist", url
        ])
        guard status == 0 else {
            throw AppError.engine("yt-dlp could not read this URL")
        }
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        let title = json["title"] as? String ?? Download.titleFromURL(url)
        let duration = (json["duration"] as? NSNumber)?.intValue
        let thumb = json["thumbnail"] as? String
        let isPlaylist = (json["_type"] as? String) == "playlist"

        var formats = mapFormats(json["formats"] as? [[String: Any]] ?? [])
        // Always offer the preset ladder even when exact heights aren't listed.
        formats = mergePresets(into: formats)
        return FormatsResponse(title: title, durationSeconds: duration,
                               thumbnail: thumb, isPlaylist: isPlaylist,
                               formats: formats)
    }

    private static func mapFormats(_ raw: [[String: Any]]) -> [MediaFormat] {
        var out: [MediaFormat] = []
        for f in raw {
            guard let id = f["format_id"] as? String else { continue }
            let height = (f["height"] as? NSNumber)?.intValue
            let ext = f["ext"] as? String ?? "mp4"
            let acodec = f["acodec"] as? String ?? "none"
            let hasAudio = acodec != "none"
            let size = (f["filesize"] as? NSNumber)?.int64Value
                ?? (f["filesize_approx"] as? NSNumber)?.int64Value
            let label = height.map { "\($0)p" } ?? (hasAudio ? "Audio (\(ext))" : ext)
            out.append(MediaFormat(id: id, label: label, height: height,
                                   ext: ext, hasAudio: hasAudio, filesize: size))
        }
        return out
    }

    /// Ensure the standard preset ladder is present for the menu.
    private static func mergePresets(into formats: [MediaFormat]) -> [MediaFormat] {
        let heights = Set(formats.compactMap { $0.height })
        var result = formats
        for q in Quality.allCases where q.maxHeight != nil {
            let h = q.maxHeight!
            if !heights.contains(h) {
                result.append(MediaFormat(id: "preset-\(q.rawValue)", label: q.rawValue,
                                          height: h, ext: "mp4", hasAudio: true, filesize: nil))
            }
        }
        result.append(MediaFormat(id: "bestaudio", label: "Audio only",
                                  height: nil, ext: "m4a", hasAudio: true, filesize: nil))
        return result.sorted { ($0.height ?? -1) > ($1.height ?? -1) }
    }

    private static func runCapturing(args: [String]) async throws -> (Data, Int32) {
        try await withCheckedThrowingContinuation { cont in
            let p = Process()
            p.executableURL = Constants.ytdlpPath
            p.arguments = args
            let out = Pipe()
            p.standardOutput = out
            p.standardError = Pipe()
            var buffer = Data()
            out.fileHandleForReading.readabilityHandler = { fh in
                buffer.append(fh.availableData)
            }
            p.terminationHandler = { proc in
                out.fileHandleForReading.readabilityHandler = nil
                cont.resume(returning: (buffer, proc.terminationStatus))
            }
            do { try p.run() } catch { cont.resume(throwing: error) }
        }
    }
}

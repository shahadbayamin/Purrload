import Foundation

/// Owns the download queue and all running `yt-dlp` processes. An `actor` so
/// every mutation is serialized — no locks, no data races. UI and SSE clients
/// observe changes through `EventBus`.
actor DownloadManager {
    static let shared = DownloadManager()

    private var downloads: [UUID: Download] = [:]
    private var order: [UUID] = []                 // display order (newest first)
    private var processes: [UUID: Process] = [:]   // active yt-dlp processes
    private var lastEmit: [UUID: Date] = [:]       // progress throttle

    private var maxConcurrent = Constants.defaultMaxConcurrent

    // MARK: Lifecycle

    func bootstrap() async {
        maxConcurrent = await SettingsStore.shared.maxConcurrent
        restoreState()
    }

    func setMaxConcurrent(_ n: Int) {
        maxConcurrent = max(1, n)
        pumpQueue()
    }

    // MARK: Queries

    func snapshot() -> [Download] { order.compactMap { downloads[$0] } }
    func get(_ id: UUID) -> Download? { downloads[id] }

    // MARK: Enqueue

    enum EnqueueResult: Sendable { case created(Download), duplicate(Download) }

    func enqueue(_ request: DownloadRequest, warnDuplicates: Bool) async -> EnqueueResult {
        let download = Download(request: request)

        if warnDuplicates {
            if let existing = order.compactMap({ downloads[$0] })
                .first(where: { $0.fingerprint == download.fingerprint
                              && $0.state != .failed && $0.state != .canceled }) {
                return .duplicate(existing)
            }
            if await HistoryStore.shared.containsCompleted(fingerprint: download.fingerprint) {
                return .duplicate(download)
            }
        }

        downloads[download.id] = download
        order.insert(download.id, at: 0)
        EventBus.shared.publish(.added(download))
        persistState()
        pumpQueue()
        return .created(download)
    }

    // MARK: Controls

    func pause(_ id: UUID) -> Download? {
        guard var d = downloads[id], d.state == .downloading || d.state == .queued else {
            return downloads[id]
        }
        processes[id]?.terminate()      // leaves .part files for --continue
        processes[id] = nil
        d.state = .paused
        d.speedBytesPerSec = 0
        commit(d, event: .stateChanged(d))
        pumpQueue()
        return d
    }

    func resume(_ id: UUID) -> Download? {
        guard var d = downloads[id], d.state == .paused || d.state == .failed else {
            return downloads[id]
        }
        d.state = .queued
        d.error = nil
        commit(d, event: .stateChanged(d))
        pumpQueue()
        return d
    }

    func retry(_ id: UUID) -> Download? {
        guard var d = downloads[id] else { return nil }
        d.state = .queued
        d.error = nil
        d.progress = 0
        commit(d, event: .stateChanged(d))
        pumpQueue()
        return d
    }

    func cancel(_ id: UUID) -> Download? {
        guard var d = downloads[id] else { return nil }
        processes[id]?.terminate()
        processes[id] = nil
        d.state = .canceled
        d.speedBytesPerSec = 0
        commit(d, event: .stateChanged(d))
        pumpQueue()
        return d
    }

    func remove(_ id: UUID) {
        processes[id]?.terminate()
        processes[id] = nil
        downloads[id] = nil
        order.removeAll { $0 == id }
        EventBus.shared.publish(.removed(id))
        persistState()
    }

    func filePath(_ id: UUID) -> String? { downloads[id]?.filePath }

    // MARK: Queue engine

    private var activeCount: Int {
        downloads.values.filter { $0.state == .downloading }.count
    }

    private func pumpQueue() {
        guard activeCount < maxConcurrent else { return }
        let waiting = order.compactMap { downloads[$0] }
            .filter { $0.state == .queued }
        for d in waiting {
            guard activeCount < maxConcurrent else { break }
            start(d)
        }
    }

    private func start(_ download: Download) {
        var d = download
        d.state = .downloading
        commit(d, event: .stateChanged(d))

        let id = d.id
        Task {
            let dir = await SettingsStore.shared.downloadsDir
            let playlists = await SettingsStore.shared.downloadPlaylists
            let process = YTDLPRunner.startDownload(
                d, downloadsDir: dir, downloadPlaylists: playlists,
                onProgress: { p in Task { await self.applyProgress(id, p) } },
                onFilePath: { path in Task { await self.applyFilePath(id, path) } },
                onLine: { line in Task { await self.applyLogLine(id, line) } },
                onExit: { code in Task { await self.finish(id, exitCode: code) } }
            )
            await self.register(process: process, for: id)
        }
    }

    private func register(process: Process, for id: UUID) {
        // If the task was canceled/paused before the process spun up, kill it.
        guard let d = downloads[id], d.state == .downloading else {
            process.terminate(); return
        }
        processes[id] = process
    }

    private func applyProgress(_ id: UUID, _ p: YTDLPRunner.Progress) {
        guard var d = downloads[id], d.state == .downloading else { return }
        if let dl = p.downloadedBytes { d.downloadedBytes = dl }
        if let total = p.totalBytes { d.totalBytes = total }
        if let s = p.speed { d.speedBytesPerSec = s }
        d.etaSeconds = p.eta
        if let total = d.totalBytes, total > 0 {
            d.progress = min(1, Double(d.downloadedBytes) / Double(total))
        }
        downloads[id] = d
        // Throttle SSE/UI updates to ~4/sec per task.
        let now = Date()
        if now.timeIntervalSince(lastEmit[id] ?? .distantPast) > 0.25 {
            lastEmit[id] = now
            EventBus.shared.publish(.progress(d))
        }
    }

    private func applyFilePath(_ id: UUID, _ path: String) {
        guard var d = downloads[id] else { return }
        d.filePath = path
        d.filename = URL(fileURLWithPath: path).lastPathComponent
        downloads[id] = d
    }

    private func applyLogLine(_ id: UUID, _ line: String) {
        // Surface hard errors early (yt-dlp prints "ERROR: ...").
        guard var d = downloads[id], line.hasPrefix("ERROR:") else { return }
        d.error = String(line.dropFirst("ERROR:".count)).trimmingCharacters(in: .whitespaces)
        downloads[id] = d
    }

    private func finish(_ id: UUID, exitCode: Int32) {
        processes[id] = nil
        guard var d = downloads[id] else { return }
        // Paused/canceled states were set intentionally; don't override them.
        if d.state == .paused || d.state == .canceled {
            pumpQueue(); return
        }
        if exitCode == 0 {
            d.state = .completed
            d.progress = 1
            d.speedBytesPerSec = 0
            d.etaSeconds = 0
            d.completedAt = Date()
            downloads[id] = d
            EventBus.shared.publish(.completed(d))
            Task { await HistoryStore.shared.add(d) }
            NotificationCenter.postDownloadDone(title: d.title, success: true)
        } else {
            d.state = .failed
            d.speedBytesPerSec = 0
            if d.error == nil { d.error = "yt-dlp exited with code \(exitCode)" }
            downloads[id] = d
            EventBus.shared.publish(.failed(d))
            Task { await HistoryStore.shared.add(d) }
            NotificationCenter.postDownloadDone(title: d.title, success: false)
        }
        persistState()
        pumpQueue()
    }

    // MARK: Helpers

    private func commit(_ d: Download, event: AppEvent) {
        downloads[d.id] = d
        EventBus.shared.publish(event)
        persistState()
    }

    // MARK: Crash-recovery persistence

    private func persistState() {
        let active = order.compactMap { downloads[$0] }
            .filter { $0.state != .completed }
        guard let data = try? JSONCoding.encoder.encode(active) else { return }
        try? data.write(to: Constants.stateFile, options: .atomic)
    }

    private func restoreState() {
        guard let data = try? Data(contentsOf: Constants.stateFile),
              let saved = try? JSONCoding.decoder.decode([Download].self, from: data)
        else { return }
        for var d in saved {
            // Anything mid-flight before the crash becomes resumable.
            if d.state == .downloading { d.state = .paused }
            downloads[d.id] = d
            order.append(d.id)
        }
    }
}

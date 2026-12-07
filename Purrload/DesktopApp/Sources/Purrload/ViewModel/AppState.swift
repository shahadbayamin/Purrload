import Foundation
import SwiftUI
import AppKit

/// Main-actor view-model that mirrors `DownloadManager`/`HistoryStore` state
/// into `@Published` properties the SwiftUI views observe. It listens to
/// `EventBus` for live updates.
@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var downloads: [Download] = []
    @Published var history: [Download] = []
    @Published var dependencyStatus: DependencyManager.Status = .unknown
    @Published var serverRunning = false

    private var listening = false

    // MARK: Startup

    func start() {
        guard !listening else { return }
        listening = true

        Constants.ensureDirectories()
        NotificationCenter.requestNotificationAuthorization()

        // Install engine, then start server + restore queue.
        Task {
            await DependencyManager.shared.ensureInstalled { [weak self] status in
                Task { @MainActor in self?.dependencyStatus = status }
            }
            await DownloadManager.shared.bootstrap()
            LocalServer.shared.start()
            self.serverRunning = true
            await self.refresh()
        }

        // Live updates.
        Task { await self.consumeEvents() }
    }

    private func consumeEvents() async {
        let (_, stream) = EventBus.shared.subscribe()
        for await event in stream {
            switch event {
            case .added, .progress, .stateChanged, .completed, .failed:
                await refresh()
            case .removed(let id):
                downloads.removeAll { $0.id == id }
            }
        }
    }

    func refresh() async {
        downloads = await DownloadManager.shared.snapshot()
        history = await HistoryStore.shared.all()
    }

    // MARK: Actions (from the UI)

    func addFromPasteboardURL(_ url: String) {
        let req = DownloadRequest(url: url, pageUrl: nil,
                                  quality: SettingsStore.shared.defaultQuality,
                                  audioFormat: SettingsStore.shared.defaultAudioFormat,
                                  title: nil, subtitles: false, thumbnail: nil,
                                  thumbnailFile: false, headers: nil, isDirectMediaUrl: nil)
        Task {
            _ = await DownloadManager.shared.enqueue(req, warnDuplicates: SettingsStore.shared.warnDuplicates)
            await refresh()
        }
    }

    func pause(_ id: UUID)  { Task { _ = await DownloadManager.shared.pause(id);  await refresh() } }
    func resume(_ id: UUID) { Task { _ = await DownloadManager.shared.resume(id); await refresh() } }
    func retry(_ id: UUID)  { Task { _ = await DownloadManager.shared.retry(id);  await refresh() } }
    func cancel(_ id: UUID) { Task { _ = await DownloadManager.shared.cancel(id); await refresh() } }
    func remove(_ id: UUID) { Task { await DownloadManager.shared.remove(id);     await refresh() } }

    func reveal(_ d: Download) {
        guard let path = d.filePath else {
            NSWorkspace.shared.open(SettingsStore.shared.downloadsDir); return
        }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    func clearHistory() {
        Task { await HistoryStore.shared.clear(); await refresh() }
    }

    /// Delete a single item from the history.
    func deleteHistoryItem(_ id: UUID) {
        Task { await HistoryStore.shared.remove(id: id); await refresh() }
    }

    // MARK: Derived

    var activeCount: Int {
        downloads.filter { $0.state == .downloading || $0.state == .queued }.count
    }
}

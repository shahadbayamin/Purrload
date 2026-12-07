import Foundation

/// Persists completed/failed downloads to `history.json`.
actor HistoryStore {
    static let shared = HistoryStore()

    private var items: [Download] = []
    private let maxItems = 1000

    init() {
        load()
    }

    private func load() {
        guard let data = try? Data(contentsOf: Constants.historyFile) else { return }
        items = (try? JSONCoding.decoder.decode([Download].self, from: data)) ?? []
    }

    private func persist() {
        guard let data = try? JSONCoding.encoder.encode(items) else { return }
        try? data.write(to: Constants.historyFile, options: .atomic)
    }

    func all() -> [Download] { items }

    func add(_ download: Download) {
        items.removeAll { $0.id == download.id }
        items.insert(download, at: 0)
        if items.count > maxItems { items.removeLast(items.count - maxItems) }
        persist()
    }

    func remove(id: UUID) {
        items.removeAll { $0.id == id }
        persist()
    }

    func clear() {
        items.removeAll()
        persist()
    }

    /// Duplicate check across history (completed items).
    func containsCompleted(fingerprint: String) -> Bool {
        items.contains { $0.state == .completed && $0.fingerprint == fingerprint }
    }
}

/// Shared JSON coders with ISO-8601 dates (matches the local API spec).
enum JSONCoding {
    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.withoutEscapingSlashes]
        return e
    }()
    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}

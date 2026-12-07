import Foundation

/// Events broadcast to SSE clients (the browser extension) and the SwiftUI UI.
enum AppEvent: Sendable {
    case added(Download)
    case progress(Download)
    case stateChanged(Download)
    case completed(Download)
    case failed(Download)
    case removed(UUID)

    /// SSE event name used on the wire (see docs/LOCAL_API.md).
    var name: String {
        switch self {
        case .added: return "added"
        case .progress: return "progress"
        case .stateChanged: return "stateChanged"
        case .completed: return "completed"
        case .failed: return "failed"
        case .removed: return "removed"
        }
    }

    /// JSON payload for the `data:` line.
    func payloadData() -> Data {
        switch self {
        case .added(let d), .progress(let d), .stateChanged(let d),
             .completed(let d), .failed(let d):
            return (try? JSONCoding.encoder.encode(d)) ?? Data("{}".utf8)
        case .removed(let id):
            return Data("{\"id\":\"\(id.uuidString)\"}".utf8)
        }
    }
}

/// Fan-out broadcaster. Any number of listeners can subscribe and receive an
/// `AsyncStream<AppEvent>`. Used by SSE connections and by `AppState`.
final class EventBus: @unchecked Sendable {
    static let shared = EventBus()

    private let lock = NSLock()
    private var continuations: [UUID: AsyncStream<AppEvent>.Continuation] = [:]

    func subscribe() -> (id: UUID, stream: AsyncStream<AppEvent>) {
        let id = UUID()
        let stream = AsyncStream<AppEvent> { continuation in
            lock.lock()
            continuations[id] = continuation
            lock.unlock()
            continuation.onTermination = { [weak self] _ in
                self?.unsubscribe(id)
            }
        }
        return (id, stream)
    }

    func unsubscribe(_ id: UUID) {
        lock.lock()
        continuations[id] = nil
        lock.unlock()
    }

    func publish(_ event: AppEvent) {
        lock.lock()
        let conts = Array(continuations.values)
        lock.unlock()
        for c in conts { c.yield(event) }
    }
}

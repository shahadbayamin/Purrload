import Foundation
import Network
import AppKit

/// Loopback HTTP + SSE server implementing `docs/LOCAL_API.md`. Built on the
/// `Network` framework so there are no third-party dependencies.
final class LocalServer: @unchecked Sendable {
    static let shared = LocalServer()

    /// Per-launch pairing token exposed via `GET /ping`.
    let token = UUID().uuidString

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.purrload.server", attributes: .concurrent)

    // MARK: Lifecycle

    func start() {
        guard listener == nil else { return }
        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            // Bind to the loopback interface only (127.0.0.1 / ::1). This both
            // keeps the server off the network AND lets local clients connect.
            params.requiredInterfaceType = .loopback

            let listener = try NWListener(
                using: params,
                on: NWEndpoint.Port(rawValue: Constants.port)!)
            listener.newConnectionHandler = { [weak self] conn in
                self?.accept(conn)
            }
            listener.stateUpdateHandler = { state in
                if case .failed(let err) = state {
                    NSLog("Purrload server failed: \(err)")
                }
            }
            listener.start(queue: queue)
            self.listener = listener
            NSLog("Purrload server listening on \(Constants.host):\(Constants.port)")
        } catch {
            NSLog("Purrload could not start server: \(error)")
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    // MARK: Connection handling

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        readRequest(on: connection, buffer: Data())
    }

    private func readRequest(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) {
            [weak self] data, _, isComplete, error in
            guard let self else { return }
            var buffer = buffer
            if let data { buffer.append(data) }

            if let request = HTTPParser.parse(buffer) {
                self.handle(request, on: connection)
            } else if isComplete || error != nil {
                connection.cancel()
            } else {
                self.readRequest(on: connection, buffer: buffer)   // need more bytes
            }
        }
    }

    // MARK: CORS / auth

    private func corsHeaders(for request: HTTPRequest) -> [String: String] {
        let origin = request.header("Origin") ?? ""
        let allowed = origin.isEmpty || origin == "null"
            || Constants.allowedOriginPrefixes.contains { origin.hasPrefix($0) }
        var headers: [String: String] = [
            "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
            "Access-Control-Allow-Headers": "Content-Type, X-Purrload-Token",
            "Vary": "Origin"
        ]
        if allowed { headers["Access-Control-Allow-Origin"] = origin.isEmpty ? "*" : origin }
        return headers
    }

    private func originAllowed(_ request: HTTPRequest) -> Bool {
        guard let origin = request.header("Origin"), !origin.isEmpty else { return true }
        if origin == "null" { return true }
        return Constants.allowedOriginPrefixes.contains { origin.hasPrefix($0) }
    }

    private func tokenValid(_ request: HTTPRequest) -> Bool {
        request.header("X-Purrload-Token") == token
    }

    // MARK: Routing

    private func handle(_ request: HTTPRequest, on connection: NWConnection) {
        let cors = corsHeaders(for: request)

        // Preflight
        if request.method == "OPTIONS" {
            send(HTTPResponse(status: 204, headers: cors), on: connection)
            return
        }
        // Reject non-extension web origins outright.
        guard originAllowed(request) else {
            send(.error("forbidden_origin", "Origin not allowed", status: 403)
                    .merging(cors), on: connection)
            return
        }
        // /ping is unauthenticated (it hands out the token).
        if request.path == "/ping" {
            let resp = HTTPResponse.json(PingResponse(
                app: Constants.appName, version: Constants.version, status: "ok",
                token: token, downloadsDir: MainActor.assumeIsolatedDownloadsDir()))
            send(resp.merging(cors), on: connection)
            return
        }
        // SSE progress stream: EventSource can't send custom headers, so it is
        // guarded by the Origin allowlist only (it's read-only progress data).
        if request.path == "/events" {
            Task { [weak self] in await self?.startSSE(on: connection, cors: cors) }
            return
        }
        // Everything else needs the token.
        guard tokenValid(request) else {
            send(.error("unauthorized", "Missing or invalid token", status: 401)
                    .merging(cors), on: connection)
            return
        }

        Task { [weak self] in
            guard let self else { return }
            let response = await self.route(request, cors: cors, connection: connection)
            if let response { self.send(response, on: connection) }
            // SSE routes return nil and manage the connection themselves.
        }
    }

    /// Returns a response to send, or nil if the route streams (SSE).
    private func route(_ request: HTTPRequest, cors: [String: String],
                       connection: NWConnection) async -> HTTPResponse? {
        let path = request.path
        let manager = DownloadManager.shared

        switch (request.method, path) {

        case ("POST", "/formats"):
            guard let body = try? JSONCoding.decoder.decode(FormatsRequest.self, from: request.body) else {
                return .error("bad_request", "Invalid JSON", status: 400).merging(cors)
            }
            do {
                let info = try await YTDLPRunner.fetchInfo(url: body.url)
                return HTTPResponse.json(info).merging(cors)
            } catch {
                return .error("formats_failed", error.localizedDescription, status: 500).merging(cors)
            }

        case ("POST", "/download"):
            guard let req = try? JSONCoding.decoder.decode(DownloadRequest.self, from: request.body) else {
                return .error("bad_request", "Invalid JSON", status: 400).merging(cors)
            }
            let warn = await SettingsStore.shared.warnDuplicates
            switch await manager.enqueue(req, warnDuplicates: warn) {
            case .created(let d):
                return HTTPResponse.json(d, status: 201).merging(cors)
            case .duplicate(let d):
                return HTTPResponse.json(d, status: 200,
                    extraHeaders: ["X-Purrload-Duplicate": "true"]).merging(cors)
            }

        case ("GET", "/downloads"):
            let list = await manager.snapshot()
            return HTTPResponse.json(["downloads": list]).merging(cors)

        case ("GET", "/history"):
            let list = await HistoryStore.shared.all()
            return HTTPResponse.json(["history": list]).merging(cors)

        case ("POST", "/history/clear"):
            await HistoryStore.shared.clear()
            return HTTPResponse.json(["ok": true]).merging(cors)

        case ("GET", "/events"):
            await startSSE(on: connection, cors: cors)
            return nil

        default:
            // /history/{id}/delete — remove a single history record (keeps the file)
            if request.method == "POST", path.hasPrefix("/history/"), path.hasSuffix("/delete") {
                let mid = path.dropFirst("/history/".count).dropLast("/delete".count)
                if let id = UUID(uuidString: String(mid)) {
                    await HistoryStore.shared.remove(id: id)
                    return HTTPResponse.json(["ok": true]).merging(cors)
                }
            }
            // /downloads/{id}/{action}
            if let (id, action) = parseDownloadPath(path) {
                return await handleTaskControl(id: id, action: action,
                                                method: request.method,
                                                manager: manager, cors: cors)
            }
            return .error("not_found", "Unknown endpoint", status: 404).merging(cors)
        }
    }

    private func parseDownloadPath(_ path: String) -> (UUID, String)? {
        let parts = path.split(separator: "/").map(String.init)  // ["downloads","<id>","<action>"?]
        guard parts.count >= 2, parts[0] == "downloads", let id = UUID(uuidString: parts[1]) else {
            return nil
        }
        let action = parts.count >= 3 ? parts[2] : ""
        return (id, action)
    }

    private func handleTaskControl(id: UUID, action: String, method: String,
                                   manager: DownloadManager, cors: [String: String]) async -> HTTPResponse {
        if method == "GET", action.isEmpty {
            guard let d = await manager.get(id) else {
                return .error("not_found", "No such download", status: 404).merging(cors)
            }
            return HTTPResponse.json(d).merging(cors)
        }
        guard method == "POST" else {
            return .error("method_not_allowed", "Use POST", status: 405).merging(cors)
        }
        if action == "remove" {
            await manager.remove(id)
            return HTTPResponse.json(["removed": true]).merging(cors)
        }
        let updated: Download?
        switch action {
        case "pause":  updated = await manager.pause(id)
        case "resume": updated = await manager.resume(id)
        case "retry":  updated = await manager.retry(id)
        case "cancel": updated = await manager.cancel(id)
        case "reveal":
            if let path = await manager.filePath(id) { await Finder.reveal(path: path) }
            updated = await manager.get(id)
        default:
            return .error("not_found", "Unknown action", status: 404).merging(cors)
        }
        guard let d = updated else {
            return .error("not_found", "No such download", status: 404).merging(cors)
        }
        return HTTPResponse.json(d).merging(cors)
    }

    // MARK: SSE

    private func startSSE(on connection: NWConnection, cors: [String: String]) async {
        var headers = cors
        headers["Content-Type"] = "text/event-stream"
        headers["Cache-Control"] = "no-cache"
        headers["Connection"] = "keep-alive"
        var head = "HTTP/1.1 200 OK\r\n"
        for (k, v) in headers { head += "\(k): \(v)\r\n" }
        head += "\r\n"
        connection.send(content: Data(head.utf8), completion: .contentProcessed { _ in })

        // Send a comment immediately so the client knows we're live.
        connection.send(content: Data(": connected\n\n".utf8), completion: .contentProcessed { _ in })

        let (subId, stream) = EventBus.shared.subscribe()
        connection.stateUpdateHandler = { state in
            if case .cancelled = state { EventBus.shared.unsubscribe(subId) }
            if case .failed = state { EventBus.shared.unsubscribe(subId) }
        }

        for await event in stream {
            let payload = String(data: event.payloadData(), encoding: .utf8) ?? "{}"
            let frame = "event: \(event.name)\ndata: \(payload)\n\n"
            let semaphore = DispatchSemaphore(value: 0)
            var failed = false
            connection.send(content: Data(frame.utf8), completion: .contentProcessed { error in
                if error != nil { failed = true }
                semaphore.signal()
            })
            semaphore.wait()
            if failed { break }
        }
        EventBus.shared.unsubscribe(subId)
        connection.cancel()
    }

    // MARK: Send

    private func send(_ response: HTTPResponse, on connection: NWConnection) {
        connection.send(content: response.serialized(), completion: .contentProcessed { _ in
            connection.cancel()
        })
    }
}

// MARK: - Small helpers

extension HTTPResponse {
    /// Merge extra headers (e.g. CORS) into an existing response.
    func merging(_ extra: [String: String]) -> HTTPResponse {
        var copy = self
        for (k, v) in extra { copy.headers[k] = v }
        return copy
    }
}

extension MainActor {
    /// Safe read of the downloads dir from a non-isolated context for /ping.
    static func assumeIsolatedDownloadsDir() -> String {
        // Reading UserDefaults is thread-safe; construct the path directly.
        let stored = UserDefaults.standard.string(forKey: "downloadsDir")
        return stored ?? Constants.defaultDownloadsDir.path
    }
}

/// Reveal a file in Finder.
enum Finder {
    @MainActor static func reveal(path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }
}

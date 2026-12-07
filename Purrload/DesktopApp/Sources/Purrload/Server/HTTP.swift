import Foundation

/// Minimal HTTP request/response value types used by `LocalServer`.
struct HTTPRequest {
    var method: String
    var path: String
    var query: [String: String]
    var headers: [String: String]
    var body: Data

    func header(_ name: String) -> String? {
        headers[name.lowercased()]
    }
}

struct HTTPResponse {
    var status: Int = 200
    var headers: [String: String] = [:]
    var body: Data = Data()
    var isSSE: Bool = false

    static func json<T: Encodable>(_ value: T, status: Int = 200,
                                   extraHeaders: [String: String] = [:]) -> HTTPResponse {
        let data = (try? JSONCoding.encoder.encode(value)) ?? Data("{}".utf8)
        var headers = extraHeaders
        headers["Content-Type"] = "application/json; charset=utf-8"
        return HTTPResponse(status: status, headers: headers, body: data)
    }

    static func error(_ code: String, _ message: String, status: Int) -> HTTPResponse {
        json(APIError(code, message), status: status)
    }

    static func empty(status: Int = 204) -> HTTPResponse {
        HTTPResponse(status: status)
    }

    var statusLine: String {
        "HTTP/1.1 \(status) \(HTTPResponse.reason(status))"
    }

    static func reason(_ code: Int) -> String {
        switch code {
        case 200: return "OK"
        case 201: return "Created"
        case 204: return "No Content"
        case 400: return "Bad Request"
        case 401: return "Unauthorized"
        case 403: return "Forbidden"
        case 404: return "Not Found"
        case 405: return "Method Not Allowed"
        case 500: return "Internal Server Error"
        default:  return "OK"
        }
    }

    /// Serialize headers + body into the wire bytes for a normal response.
    func serialized() -> Data {
        var head = "\(statusLine)\r\n"
        var h = headers
        h["Content-Length"] = String(body.count)
        h["Connection"] = "close"
        for (k, v) in h { head += "\(k): \(v)\r\n" }
        head += "\r\n"
        var data = Data(head.utf8)
        data.append(body)
        return data
    }
}

/// Very small HTTP/1.1 request parser (headers + optional Content-Length body).
enum HTTPParser {
    /// Parse a full request from a byte buffer. Returns nil if the buffer does
    /// not yet contain the complete request (caller should read more).
    static func parse(_ buffer: Data) -> HTTPRequest? {
        guard let headerEnd = buffer.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let headerData = buffer.subdata(in: buffer.startIndex..<headerEnd.lowerBound)
        guard let headerText = String(data: headerData, encoding: .utf8) else { return nil }
        var lines = headerText.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { return nil }
        let comps = requestLine.split(separator: " ")
        guard comps.count >= 2 else { return nil }
        let method = String(comps[0])
        let rawPath = String(comps[1])

        var path = rawPath
        var query: [String: String] = [:]
        if let qmark = rawPath.firstIndex(of: "?") {
            path = String(rawPath[..<qmark])
            let qs = String(rawPath[rawPath.index(after: qmark)...])
            for pair in qs.split(separator: "&") {
                let kv = pair.split(separator: "=", maxSplits: 1)
                let k = String(kv[0]).removingPercentEncoding ?? String(kv[0])
                let v = kv.count > 1 ? (String(kv[1]).removingPercentEncoding ?? "") : ""
                query[k] = v
            }
        }

        lines.removeFirst()
        var headers: [String: String] = [:]
        for line in lines where !line.isEmpty {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            headers[key] = value
        }

        let bodyStart = headerEnd.upperBound
        let available = buffer.subdata(in: bodyStart..<buffer.endIndex)
        let contentLength = Int(headers["content-length"] ?? "0") ?? 0
        guard available.count >= contentLength else { return nil }   // need more bytes
        let body = available.prefix(contentLength)
        return HTTPRequest(method: method, path: path, query: query,
                           headers: headers, body: Data(body))
    }
}

import Foundation
import Network

// MARK: - Minimal HTTP request

struct MCPHTTPRequest {
    let method: String
    let path: String
    let headers: [String: String]
    let body: Data

    static func parse(_ data: Data) -> MCPHTTPRequest? {
        guard let range = data.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let headData = data.subdata(in: 0..<range.lowerBound)
        guard let head = String(data: headData, encoding: .utf8) else { return nil }
        let lines = head.components(separatedBy: "\r\n")
        guard let first = lines.first else { return nil }
        let parts = first.components(separatedBy: " ")
        guard parts.count >= 2 else { return nil }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            if let i = line.firstIndex(of: ":") {
                let k = line[..<i].trimmingCharacters(in: .whitespaces).lowercased()
                let v = line[line.index(after: i)...].trimmingCharacters(in: .whitespaces)
                headers[k] = v
            }
        }
        let cl = Int(headers["content-length"] ?? "0") ?? 0
        let bodyStart = range.upperBound
        if data.count - bodyStart < cl { return nil }
        let body = data.subdata(in: bodyStart..<(bodyStart + cl))
        return MCPHTTPRequest(method: parts[0], path: parts[1], headers: headers, body: body)
    }
}

// MARK: - JSON-RPC 2.0 / MCP router

final class MCPRouter {
    static let shared = MCPRouter()
    private let protocolVersion = "2025-03-26"
    private let serverName = "pocketfiles"
    private let serverVersion = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "0.3.1"

    func handle(_ req: MCPHTTPRequest) -> (status: Int, body: String?) {
        if req.method == "OPTIONS" { return (204, nil) }
        if req.method == "GET" {
            return (405, errorBody(nil, -32000, "Use POST /mcp (Streamable HTTP)"))
        }
        if req.method == "DELETE" { return (200, "{\"ok\":true}") }
        if req.method != "POST" { return (405, errorBody(nil, -32000, "Method not allowed")) }

        guard let obj = try? JSONSerialization.jsonObject(with: req.body) as? [String: Any],
              let method = obj["method"] as? String else {
            return (400, errorBody(nil, -32700, "Parse error"))
        }
        let id = obj["id"]
        let params = obj["params"] as? [String: Any] ?? [:]

        // notifications (no id) get an empty 202 response
        if method.hasPrefix("notifications/") { return (202, nil) }

        switch method {
        case "initialize":
            let result: [String: Any] = [
                "protocolVersion": protocolVersion,
                "capabilities": ["tools": [String: Any]()],
                "serverInfo": ["name": serverName, "version": serverVersion]
            ]
            return (200, okBody(id, result))
        case "ping":
            return (200, okBody(id, [String: Any]()))
        case "tools/list":
            return (200, okBody(id, ["tools": MCPTools.shared.definitions()]))
        case "tools/call":
            guard let name = params["name"] as? String else {
                return (200, errorBody(id, -32602, "Missing tool name"))
            }
            let args = params["arguments"] as? [String: Any] ?? [:]
            let result = MCPTools.shared.call(name: name, args: args)
            return (200, okBody(id, result))
        default:
            if id == nil { return (202, nil) }
            return (200, errorBody(id, -32601, "Method not found: \(method)"))
        }
    }

    private func okBody(_ id: Any?, _ result: Any) -> String {
        let resp: [String: Any] = ["jsonrpc": "2.0", "id": id ?? NSNull(), "result": result]
        return stringify(resp)
    }

    private func errorBody(_ id: Any?, _ code: Int, _ message: String) -> String {
        let resp: [String: Any] = ["jsonrpc": "2.0", "id": id ?? NSNull(),
                                   "error": ["code": code, "message": message]]
        return stringify(resp)
    }

    private func stringify(_ obj: Any) -> String {
        if let d = try? JSONSerialization.data(withJSONObject: obj, options: []),
           let s = String(data: d, encoding: .utf8) {
            return s
        }
        return "{}"
    }
}

// MARK: - Tiny HTTP server on Network.framework

final class MCPHTTPServer {
    static let shared = MCPHTTPServer()
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "PocketFiles.mcp.http")
    private(set) var port: UInt16 = 8765
    private(set) var lastError: String?

    var isRunning: Bool { listener != nil }

    func start(port: UInt16 = 8765) throws {
        stop()
        lastError = nil
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw NSError(domain: "PocketFiles.MCP", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "端口无效"])
        }
        let l = try NWListener(using: params, on: nwPort)
        l.newConnectionHandler = { [weak self] conn in
            self?.accept(conn)
        }
        l.stateUpdateHandler = { [weak self] state in
            if case .failed(let err) = state {
                self?.lastError = err.localizedDescription
                self?.listener = nil
            }
        }
        l.start(queue: queue)
        listener = l
        self.port = port
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func accept(_ conn: NWConnection) {
        conn.start(queue: queue)
        receive(conn, buffer: Data())
    }

    private func receive(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self = self else { conn.cancel(); return }
            if error != nil { conn.cancel(); return }
            var buf = buffer
            if let d = data { buf.append(d) }
            if let req = MCPHTTPRequest.parse(buf) {
                self.respond(conn, req)
                return
            }
            if isComplete || buf.count > 4 * 1024 * 1024 {
                conn.cancel()
                return
            }
            self.receive(conn, buffer: buf)
        }
    }

    private func respond(_ conn: NWConnection, _ req: MCPHTTPRequest) {
        let (status, body) = MCPRouter.shared.handle(req)
        var payload = Data()
        if let b = body { payload = Data(b.utf8) }
        var head = "HTTP/1.1 \(status) \(MCPHTTPServer.reason(status))\r\n"
        if payload.count > 0 {
            head += "Content-Type: application/json; charset=utf-8\r\n"
        }
        head += "Content-Length: \(payload.count)\r\n"
        head += "Connection: close\r\n"
        head += "Access-Control-Allow-Origin: *\r\n"
        head += "Access-Control-Allow-Headers: Content-Type, Accept, Mcp-Session-Id, MCP-Protocol-Version\r\n"
        head += "Access-Control-Allow-Methods: POST, GET, DELETE, OPTIONS\r\n\r\n"
        var out = Data(head.utf8)
        out.append(payload)
        conn.send(content: out, completion: .contentProcessed { _ in conn.cancel() })
    }

    private static func reason(_ code: Int) -> String {
        switch code {
        case 200: return "OK"
        case 202: return "Accepted"
        case 204: return "No Content"
        case 400: return "Bad Request"
        case 405: return "Method Not Allowed"
        default: return "Error"
        }
    }
}

// MARK: - Local IP helper

func mcpLocalIPAddress() -> String? {
    var address: String?
    var ifaddr: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
    defer { freeifaddrs(ifaddr) }
    var ptr: UnsafeMutablePointer<ifaddrs>? = first
    while let p = ptr {
        let interface = p.pointee
        if let addr = interface.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) {
            let name = String(cString: interface.ifa_name)
            if name == "en0" || name == "en1" {
                var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let s = String(cString: hostname)
                    if !s.isEmpty { address = s }
                }
            }
        }
        ptr = interface.ifa_next
    }
    return address
}

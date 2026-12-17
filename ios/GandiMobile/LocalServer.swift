import Foundation
import Network

/// 极简本地 HTTP 服务：只服务应用包内的静态文件，给 WKWebView 里的编辑器一个真正的 http://127.0.0.1 来源
/// （file:// 下 ES module、fetch、worker 都会受限，所以不用 loadFileURL）。
final class LocalServer {
    private let root: URL
    private let queue = DispatchQueue(label: "gandi.mobile.local-server")
    private var listener: NWListener?
    private(set) var port: UInt16 = 0

    init(root: URL) {
        self.root = root.standardizedFileURL
    }

    func start() throws {
        let l = try NWListener(using: .tcp, on: .any)
        listener = l
        let sem = DispatchSemaphore(value: 0)
        let box = PortBox()
        l.stateUpdateHandler = { state in
            switch state {
            case .ready:
                box.value = l.port?.rawValue ?? 0
                sem.signal()
            case .failed:
                sem.signal()
            default:
                break
            }
        }
        l.newConnectionHandler = { [weak self] conn in
            self?.serve(conn)
        }
        l.start(queue: queue)
        _ = sem.wait(timeout: .now() + 5)
        port = box.value
    }

    private func serve(_ conn: NWConnection) {
        conn.start(queue: queue)
        read(conn, buffer: Data())
    }

    private func read(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 32 * 1024) { [weak self] data, _, complete, _ in
            guard let self else { conn.cancel(); return }
            var buf = buffer
            if let data { buf.append(data) }
            if let range = buf.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(decoding: buf.subdata(in: 0..<range.lowerBound), as: UTF8.self)
                self.respond(conn, head: head)
            } else if complete || buf.count > 96 * 1024 {
                conn.cancel()
            } else {
                self.read(conn, buffer: buf)
            }
        }
    }

    private func respond(_ conn: NWConnection, head: String) {
        let firstLine = head.split(separator: "\r\n").first.map(String.init) ?? ""
        let parts = firstLine.split(separator: " ")
        let method = parts.count > 0 ? String(parts[0]) : "GET"
        var rawPath = parts.count > 1 ? String(parts[1]) : "/"
        if let q = rawPath.firstIndex(of: "?") { rawPath = String(rawPath[..<q]) }
        rawPath = rawPath.removingPercentEncoding ?? rawPath
        if rawPath == "/" { rawPath = "/index.html" }
        if method != "GET" && method != "HEAD" {
            respondStatus(conn, 405, "Method Not Allowed")
            return
        }
        let relative = rawPath.drop(while: { $0 == "/" })
        let target = root.appendingPathComponent(String(relative)).standardizedFileURL
        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: target.path, isDirectory: &isDir)
        guard target.path.hasPrefix(root.path + "/"), exists, !isDir.boolValue,
              let data = try? Data(contentsOf: target) else {
            respondStatus(conn, 404, "Not Found")
            return
        }
        let header = "HTTP/1.1 200 OK\r\nContent-Type: \(mime(for: target.pathExtension))\r\nContent-Length: \(data.count)\r\nCache-Control: no-cache\r\nConnection: close\r\n\r\n"
        var out = Data(header.utf8)
        if method == "GET" { out.append(data) }
        conn.send(content: out, completion: .contentProcessed { _ in conn.cancel() })
    }

    private func respondStatus(_ conn: NWConnection, _ code: Int, _ text: String) {
        let body = Data(text.utf8)
        let header = "HTTP/1.1 \(code) \(text)\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        var out = Data(header.utf8)
        out.append(body)
        conn.send(content: out, completion: .contentProcessed { _ in conn.cancel() })
    }

    private func mime(for ext: String) -> String {
        switch ext.lowercased() {
        case "html": return "text/html; charset=utf-8"
        case "js", "mjs": return "text/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json": return "application/json; charset=utf-8"
        case "webmanifest": return "application/manifest+json"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "svg": return "image/svg+xml"
        case "ico": return "image/x-icon"
        case "wasm": return "application/wasm"
        case "woff": return "font/woff"
        case "woff2": return "font/woff2"
        case "ttf": return "font/ttf"
        case "mp3": return "audio/mpeg"
        case "wav": return "audio/wav"
        case "ogg": return "audio/ogg"
        case "txt": return "text/plain; charset=utf-8"
        default: return "application/octet-stream"
        }
    }
}

private final class PortBox {
    var value: UInt16 = 0
}
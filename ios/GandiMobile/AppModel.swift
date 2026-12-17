import Foundation
import SwiftUI

struct ExecResult: Decodable {
    let ok: Bool
    let code: Int?
    let stdout: String?
    let stderr: String?
    let error: String?
}

@MainActor
final class AppModel: ObservableObject {
    static let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    @Published var bridgeBase: String { didSet { UserDefaults.standard.set(bridgeBase, forKey: "bridgeBase") } }
    @Published var bridgeToken: String { didSet { UserDefaults.standard.set(bridgeToken, forKey: "bridgeToken") } }
    @Published var useBridgeForEditor: Bool { didSet { UserDefaults.standard.set(useBridgeForEditor, forKey: "useBridgeForEditor") } }
    @Published var bridgeStatus: String = "未检查"
    @Published var localEditorURL: URL?
    @Published var serverError: String?
    @Published var files: [URL] = []

    private var server: LocalServer?

    init() {
        let d = UserDefaults.standard
        bridgeBase = d.string(forKey: "bridgeBase") ?? "http://192.168.1.100:8787"
        bridgeToken = d.string(forKey: "bridgeToken") ?? ""
        useBridgeForEditor = d.bool(forKey: "useBridgeForEditor")
        refreshFiles()
    }

    var trimmedBase: String {
        var s = bridgeBase.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        if !s.lowercased().hasPrefix("http") { s = "http://" + s }
        return s
    }

    /// 启动内置的本地 HTTP 服务，把应用包里的 www/ 编辑器目录喂给 WKWebView。
    func ensureLocalServer() -> URL? {
        if let url = localEditorURL { return url }
        guard let root = Bundle.main.url(forResource: "www", withExtension: nil) else {
            serverError = "应用包里缺少编辑器资源（www）"
            return nil
        }
        do {
            let s = LocalServer(root: root)
            try s.start()
            server = s
            let port = s.port
            if port != 0, let url = URL(string: "http://127.0.0.1:\(port)/index.html") {
                localEditorURL = url
                return url
            }
            serverError = "本地服务启动失败"
        } catch {
            serverError = "本地服务启动失败：\(error.localizedDescription)"
        }
        return nil
    }

    var editorURL: URL? {
        if useBridgeForEditor, let url = URL(string: trimmedBase + "/") { return url }
        return ensureLocalServer()
    }

    func checkBridge() async {
        guard let url = URL(string: trimmedBase + "/__bridge/health") else {
            bridgeStatus = "地址无效"
            return
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 4
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, http.statusCode == 200,
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               obj["ok"] as? Bool == true {
                bridgeStatus = "已连接 · " + trimmedBase
                return
            }
            bridgeStatus = "桥响应异常"
        } catch {
            bridgeStatus = "连不上桥：确认电脑已启动桥、手机与电脑同一 Wi-Fi"
        }
    }

    func runGandi(_ args: [String]) async -> ExecResult {
        guard let url = URL(string: trimmedBase + "/__cli/exec") else {
            return ExecResult(ok: false, code: nil, stdout: nil, stderr: nil, error: "地址无效")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 150
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(bridgeToken, forHTTPHeaderField: "X-Bridge-Token")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["args": args])
        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            if let r = try? JSONDecoder().decode(ExecResult.self, from: data) { return r }
            return ExecResult(ok: false, code: nil, stdout: nil, stderr: String(decoding: data, as: UTF8.self), error: nil)
        } catch {
            return ExecResult(ok: false, code: nil, stdout: nil, stderr: nil, error: error.localizedDescription)
        }
    }

    func refreshFiles() {
        let fm = FileManager.default
        let items = (try? fm.contentsOfDirectory(at: Self.docs, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])) ?? []
        files = items
            .filter { $0.pathExtension.lowercased() == "sb3" }
            .sorted { a, b in
                let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return da > db
            }
    }
}
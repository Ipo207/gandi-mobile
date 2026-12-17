import SwiftUI
import WebKit

/// 把编辑器（Gandi 3 的 Web 引擎）放进 WKWebView。除了这一块编辑器画布，其它界面全部是原生 SwiftUI。
struct WebView: UIViewRepresentable {
    let url: URL
    @Binding var isLoading: Bool
    @Binding var progress: Double

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.allowsBackForwardNavigationGestures = true
        web.isOpaque = false
        web.backgroundColor = UIColor(red: 0.086, green: 0.098, blue: 0.122, alpha: 1)
        context.coordinator.loadedURL = url.absoluteString
        context.coordinator.observe(web)
        web.load(URLRequest(url: url))
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        if context.coordinator.loadedURL != url.absoluteString {
            context.coordinator.loadedURL = url.absoluteString
            web.load(URLRequest(url: url))
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var parent: WebView
        var loadedURL: String?
        private var observations: [NSKeyValueObservation] = []

        init(_ parent: WebView) {
            self.parent = parent
        }

        func observe(_ web: WKWebView) {
            observations.append(web.observe(\.estimatedProgress, options: [.new]) { [weak self] web, _ in
                let value = web.estimatedProgress
                DispatchQueue.main.async { self?.parent.progress = value }
            })
            observations.append(web.observe(\.isLoading, options: [.new]) { [weak self] web, _ in
                let value = web.isLoading
                DispatchQueue.main.async { self?.parent.isLoading = value }
            })
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async { self.parent.isLoading = false }
        }

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            completionHandler()
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            completionHandler(true)
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let target = navigationAction.request.url {
                webView.load(URLRequest(url: target))
            }
            return nil
        }
    }
}

/// 内置编辑器的 WebView：在普通 WebView 基础上接收网页里「发布」按钮发来的作品快照。
struct EditorWebView: UIViewRepresentable {
    let url: URL
    @Binding var isLoading: Bool
    @Binding var progress: Double
    let onPublish: (PublishPrefill) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.userContentController.add(WeakScriptHandler(context.coordinator), name: "gandiPublish")
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.allowsBackForwardNavigationGestures = true
        web.isOpaque = false
        web.backgroundColor = UIColor(red: 0.086, green: 0.098, blue: 0.122, alpha: 1)
        context.coordinator.loadedURL = url.absoluteString
        context.coordinator.observe(web)
        web.load(URLRequest(url: url))
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.loadedURL != url.absoluteString {
            context.coordinator.loadedURL = url.absoluteString
            web.load(URLRequest(url: url))
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        var parent: EditorWebView
        var loadedURL: String?
        private var observations: [NSKeyValueObservation] = []

        init(_ parent: EditorWebView) {
            self.parent = parent
        }

        func observe(_ web: WKWebView) {
            observations.append(web.observe(\.estimatedProgress, options: [.new]) { [weak self] web, _ in
                let value = web.estimatedProgress
                DispatchQueue.main.async { self?.parent.progress = value }
            })
            observations.append(web.observe(\.isLoading, options: [.new]) { [weak self] web, _ in
                let value = web.isLoading
                DispatchQueue.main.async { self?.parent.isLoading = value }
            })
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async { self.parent.isLoading = false }
        }

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            completionHandler()
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            completionHandler(true)
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let target = navigationAction.request.url {
                webView.load(URLRequest(url: target))
            }
            return nil
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "gandiPublish", let body = message.body as? [String: Any] else { return }
            let title = (body["title"] as? String) ?? ""
            guard let sb3Base64 = body["sb3"] as? String, let sb3 = Data(base64Encoded: sb3Base64), !sb3.isEmpty else { return }
            var coverData: Data?
            if let cover = body["cover"] as? String, !cover.isEmpty {
                let b64 = cover.contains(",") ? String(cover.split(separator: ",", maxSplits: 1).last ?? "") : cover
                coverData = Data(base64Encoded: b64)
            }
            let prefill = PublishPrefill(title: title, sb3Data: sb3, coverData: coverData)
            DispatchQueue.main.async { [weak self] in
                self?.parent.onPublish(prefill)
            }
        }
    }
}

/// 避免 WKUserContentController 强持有 Coordinator 造成循环引用
final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}

struct EditorScreen: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var community: CommunityStore
    @Environment(\.dismiss) private var dismiss
    @State private var isLoading = true
    @State private var progress = 0.0
    @State private var url: URL?
    @State private var publishPrefill: PublishPrefill?

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(red: 0.086, green: 0.098, blue: 0.122).ignoresSafeArea()
            if let url {
                EditorWebView(url: url, isLoading: $isLoading, progress: $progress) { prefill in
                    publishPrefill = prefill
                }
                .ignoresSafeArea()
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.largeTitle)
                        .foregroundStyle(.yellow)
                    Text(model.serverError ?? "编辑器还没准备好")
                        .foregroundStyle(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if isLoading && url != nil {
                ProgressView(value: max(progress, 0.03))
                    .tint(.yellow)
                    .padding(.horizontal, 72)
                    .padding(.top, 72)
            }
        }
        .overlay(alignment: .topLeading) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 42, height: 42)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel("关闭编辑器")
            .padding(.leading, 14)
            .padding(.top, 4)
        }
        .onAppear { url = model.editorURL }
        .sheet(item: $publishPrefill) { prefill in
            NavigationStack {
                PublishCreationView(prefill: prefill) { _ in
                    Task {
                        await community.reload()
                        await community.loadTags()
                    }
                }
                .environmentObject(community)
            }
        }
    }
}
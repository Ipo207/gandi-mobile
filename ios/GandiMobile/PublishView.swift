import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import CryptoKit
import UIKit

// 发布作品：完全原生实现 CCW 网页版的发布事务——
// 1. /creation/create 建草稿拿到 oid
// 2. COS 直传封面（WORK_RELEASE_COVER）与 sb3（PROJECT_SB3），走 /storage/post-policy 拿策略
// 3. /creation/submit 提交审核/发布

enum CCWPublishError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self {
        case .message(let m): return m
        }
    }
}

struct CCWPublishOutcome {
    let oid: String
    let title: String
}

enum CCWPublishService {

    // MARK: 小工具

    static func md5Hex(_ data: Data) -> String {
        Insecure.MD5.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func asDict(_ any: Any?) -> [String: Any] {
        if let d = any as? [String: Any] { return d }
        if let s = any as? String, let data = s.data(using: .utf8),
           let d = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { return d }
        return [:]
    }

    private static func policy(_ token: String, purpose: String, fileName: String, contentType: String, data: Data, projectOid: String) async throws -> [String: Any] {
        let body: [String: Any] = [
            "purpose": purpose,
            "fileName": fileName,
            "contentType": contentType,
            "fileSize": data.count,
            "contentHash": md5Hex(data),
            "projectOid": projectOid
        ]
        let raw = try await CCWAPI.raw("/storage/post-policy", body: body, token: token)
        let dict = asDict(raw)
        if dict["url"] == nil || dict["resourceUrl"] == nil || dict["fields"] == nil {
            throw CCWPublishError.message("存储策略返回异常")
        }
        return dict
    }

    private static func headExists(_ urlString: String) async -> Bool {
        guard let url = URL(string: urlString) else { return false }
        var req = URLRequest(url: url)
        req.httpMethod = "HEAD"
        req.timeoutInterval = 12
        if let result = try? await URLSession.shared.data(for: req), let http = result.1 as? HTTPURLResponse {
            return (200..<300).contains(http.statusCode)
        }
        return false
    }

    private static func multipartBody(fields: [String: String], fileName: String, mime: String, fileData: Data, boundary: String) -> Data {
        var body = Data()
        func append(_ s: String) { if let d = s.data(using: .utf8) { body.append(d) } }
        for (k, v) in fields {
            append("--\(boundary)\r\n")
            append("Content-Disposition: form-data; name=\"\(k)\"\r\n\r\n")
            append("\(v)\r\n")
        }
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"\(fileName)\"\r\n")
        append("Content-Type: \(mime)\r\n\r\n")
        body.append(fileData)
        append("\r\n--\(boundary)--\r\n")
        return body
    }

    private static func uploadToPolicy(_ policy: [String: Any], fileName: String, mime: String, data: Data) async throws {
        guard let urlString = policy["url"] as? String, let url = URL(string: urlString),
              let resource = policy["resourceUrl"] as? String else {
            throw CCWPublishError.message("存储策略缺少上传地址")
        }
        // 已存在就直接复用（服务端 forbidOverwrite 时尤其重要）
        if await headExists(resource) { return }
        let fields = (policy["fields"] as? [String: String]) ?? (policy["fields"] as? [String: Any])?.reduce(into: [String: String]()) { $0[$1.key] = "\($1.value)" } ?? [:]
        let boundary = "----GandiMobile\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
        let body = multipartBody(fields: fields, fileName: fileName, mime: mime, fileData: data, boundary: boundary)
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 120
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        let respData: Data
        let resp: URLResponse
        do {
            (respData, resp) = try await URLSession.shared.data(for: req)
        } catch {
            throw CCWPublishError.message("上传失败：\(error.localizedDescription)")
        }
        if let http = resp as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            // 可能是 forbidOverwrite 引发的 409：HEAD 确认存在即视为成功
            if await headExists(resource) { return }
            let text = String(decoding: respData.prefix(160), as: UTF8.self)
            throw CCWPublishError.message("上传失败（HTTP \(http.statusCode)）：\(text)")
        }
    }

    // MARK: 主流程

    static func publish(token: String, title: String, description: String, version: String,
                        releaseTag: String?, tagCodes: [String], coverData: Data, sb3Data: Data,
                        sb3Name: String, onStep: @escaping (String) -> Void) async throws -> CCWPublishOutcome {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { throw CCWPublishError.message("请填写作品名称") }
        guard !sb3Data.isEmpty else { throw CCWPublishError.message("请选择 .sb3 作品文件") }
        guard !coverData.isEmpty else { throw CCWPublishError.message("封面生成失败，请重新选择封面") }

        // 1. 创建草稿
        onStep("创建作品草稿…")
        let createBody: [String: Any] = [
            "artifactType": "STANDARD",
            "latestCoverLink": "",
            "latestProjectLink": "",
            "screenMode": "LANDSCAPE",
            "sourceOpenLevel": "PRIVATE",
            "title": cleanTitle,
            "type": "ORIGINAL",
            "editor": "GANDI3"
        ]
        let createdRaw = try await CCWAPI.raw("/creation/create", body: createBody, token: token)
        let created = asDict(createdRaw)
        guard let oid = (created["oid"] as? String) ?? (asDict(created["creation"])["oid"] as? String), !oid.isEmpty else {
            throw CCWPublishError.message("创建作品失败：未返回作品 ID")
        }

        // 2. 上传发布封面（不可变地址 works-covers/releases/...）
        onStep("上传封面…")
        let coverHash = md5Hex(coverData)
        let coverPolicy = try await policy(token, purpose: "WORK_RELEASE_COVER", fileName: "\(coverHash).png",
                                           contentType: "image/png", data: coverData, projectOid: oid)
        try await uploadToPolicy(coverPolicy, fileName: "\(coverHash).png", mime: "image/png", data: coverData)
        guard let coverLink = coverPolicy["resourceUrl"] as? String, !coverLink.isEmpty else {
            throw CCWPublishError.message("封面上传失败")
        }

        // 3. 上传 sb3
        onStep("上传作品文件（\(max(1, sb3Data.count / 1024)) KB）…")
        let sb3Hash = md5Hex(sb3Data)
        let sb3Policy = try await policy(token, purpose: "PROJECT_SB3", fileName: "\(sb3Hash).sb3",
                                         contentType: "application/zip", data: sb3Data, projectOid: oid)
        try await uploadToPolicy(sb3Policy, fileName: "\(sb3Hash).sb3", mime: "application/zip", data: sb3Data)
        guard let projectLink = sb3Policy["resourceUrl"] as? String, !projectLink.isEmpty else {
            throw CCWPublishError.message("作品文件上传失败")
        }

        // 4. 提交发布
        onStep("提交发布…")
        let submitBody: [String: Any] = [
            "audioSize": 0,
            "costumeSize": 0,
            "coverLink": coverLink,
            "customVersion": version.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "1.0.0" : version,
            "description": description,
            "extensions": [String](),
            "featuredCoverLink": coverLink,
            "hasCloudVariables": false,
            "hashTags": tagCodes,
            "isContribute": false,
            "isOpenSource": false,
            "keyboardLayout": "CUSTOM",
            "oid": oid,
            "operatingInstruction": "",
            "projectLink": projectLink,
            "projectSize": sb3Data.count,
            "publishedFeedSwitch": true,
            "releaseDescription": "",
            "releaseTags": releaseTag.map { [$0] } ?? [String](),
            "remixCreationOid": NSNull(),
            "repostedSource": "",
            "requireLogin": false,
            "sourceOpenLevel": "PRIVATE",
            "tags": [String](),
            "title": cleanTitle,
            "type": "ORIGINAL",
            "videoLink": NSNull()
        ]
        let result = try await CCWAPI.raw("/creation/submit", body: submitBody, token: token)
        var ok = false
        if let b = result as? Bool { ok = b }
        else if let n = result as? NSNumber { ok = n.boolValue }
        else if let s = result as? String { ok = (s == "true" || s == "1") }
        if !ok {
            throw CCWPublishError.message("提交失败：服务端未通过（请检查作品文件或稍后重试）")
        }
        onStep("发布成功")
        return CCWPublishOutcome(oid: oid, title: cleanTitle)
    }

    // MARK: 默认封面（渐变 + 标题）

    static func generateCover(title: String) -> Data {
        let size = CGSize(width: 1280, height: 720)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        let renderer = UIGraphicsImageRenderer(size: size, format: fmt)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let colors = [
                UIColor(red: 0.09, green: 0.10, blue: 0.22, alpha: 1).cgColor,
                UIColor(red: 0.36, green: 0.19, blue: 0.62, alpha: 1).cgColor,
                UIColor(red: 0.95, green: 0.72, blue: 0.20, alpha: 1).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.55, 1]) {
                cg.drawLinearGradient(grad, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
            let para = NSMutableParagraphStyle()
            para.alignment = .center
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 92, weight: .heavy),
                .foregroundColor: UIColor.white,
                .paragraphStyle: para
            ]
            let text = (title.isEmpty ? "我的共创世界作品" : title) as NSString
            text.draw(in: CGRect(x: 90, y: 250, width: size.width - 180, height: 220), withAttributes: attrs)
        }
        return img.pngData() ?? Data()
    }
}

// MARK: - 发布页面

/// 从内置编辑器点「发布」时带过来的作品快照
struct PublishPrefill: Identifiable {
    let id = UUID()
    let title: String
    let sb3Data: Data
    let coverData: Data?
}

struct PublishCreationView: View {
    @EnvironmentObject var community: CommunityStore
    @Environment(\.dismiss) private var dismiss
    var prefill: PublishPrefill? = nil
    var onPublished: (CCWPublishOutcome) -> Void

    @State private var title = ""
    @State private var desc = ""
    @State private var version = "1.0.0"
    @State private var releaseTag = "Release"
    @State private var selectedTags: Set<String> = []
    @State private var coverItem: PhotosPickerItem?
    @State private var coverPreview: UIImage?
    @State private var sb3Name = ""
    @State private var sb3Data = Data()
    @State private var showFileImporter = false
    @State private var isPublishing = false
    @State private var stepText = ""
    @State private var errorText: String?
    @State private var outcome: CCWPublishOutcome?

    private let releaseTags = ["Alpha", "Beta", "RC", "Release"]

    var body: some View {
        ZStack {
            Backdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    field("作品名称") {
                        TextField("给作品起个名字", text: $title)
                            .textFieldStyle(.plain)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .glassEffect(.regular, in: .rect(cornerRadius: 16))
                    }

                    field("作品简介") {
                        TextField("介绍一下这个作品（可选）", text: $desc, axis: .vertical)
                            .lineLimit(3...6)
                            .textFieldStyle(.plain)
                            .foregroundStyle(.white)
                            .padding(14)
                            .glassEffect(.regular, in: .rect(cornerRadius: 16))
                    }

                    field("封面") {
                        VStack(alignment: .leading, spacing: 10) {
                            Group {
                                if let img = coverPreview {
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFill()
                                } else {
                                    ZStack {
                                        LinearGradient(colors: [Color(red: 0.09, green: 0.10, blue: 0.22), Color(red: 0.36, green: 0.19, blue: 0.62), Color(red: 0.95, green: 0.72, blue: 0.20)], startPoint: .topLeading, endPoint: .bottomTrailing)
                                        Text(title.isEmpty ? "留空会自动用标题生成封面" : title)
                                            .font(.title2.weight(.heavy))
                                            .foregroundStyle(.white)
                                            .multilineTextAlignment(.center)
                                            .padding(.horizontal, 20)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 170)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            PhotosPicker(selection: $coverItem, matching: .images) {
                                Label(coverPreview == nil ? "从相册选择封面（可选）" : "更换封面", systemImage: "photo.on.rectangle")
                                    .font(.footnote.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                            }
                            .buttonStyle(.glass)
                        }
                    }

                    field("作品文件（.sb3）") {
                        Button {
                            showFileImporter = true
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: sb3Data.isEmpty ? "doc.badge.plus" : "doc.zipper")
                                    .font(.title3)
                                    .foregroundStyle(.yellow)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(sb3Data.isEmpty ? "选择 .sb3 文件" : sb3Name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text(sb3Data.isEmpty ? "从「文件」中选择 Gandi 导出的 sb3" : "\(max(1, sb3Data.count / 1024)) KB")
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.55))
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.4))
                            }
                            .padding(14)
                            .glassEffect(.regular, in: .rect(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                    }

                    field("版本") {
                        HStack(spacing: 10) {
                            TextField("1.0.0", text: $version)
                                .textFieldStyle(.plain)
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .frame(width: 110)
                                .glassEffect(.regular, in: .rect(cornerRadius: 14))
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(releaseTags, id: \.self) { tag in
                                        Button {
                                            releaseTag = (releaseTag == tag) ? "" : tag
                                        } label: {
                                            Text(tag)
                                                .font(.footnote.weight(.semibold))
                                                .foregroundStyle(releaseTag == tag ? .black : .white.opacity(0.85))
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 8)
                                                .background(releaseTag == tag ? Color.yellow : Color.white.opacity(0.08), in: Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }

                    if !community.tags.isEmpty {
                        field("选择星球（标签，可多选）") {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(community.tags) { tag in
                                        Button {
                                            if selectedTags.contains(tag.code) { selectedTags.remove(tag.code) }
                                            else if selectedTags.count < 5 { selectedTags.insert(tag.code) }
                                        } label: {
                                            Text(tag.title)
                                                .font(.footnote.weight(.semibold))
                                                .foregroundStyle(selectedTags.contains(tag.code) ? .black : .white.opacity(0.85))
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 8)
                                                .background(selectedTags.contains(tag.code) ? Color.yellow : Color.white.opacity(0.08), in: Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }

                    if let errorText {
                        Text(errorText)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    }

                    Button {
                        Task { await publish() }
                    } label: {
                        HStack(spacing: 8) {
                            if isPublishing { ProgressView().tint(.black) }
                            Text(isPublishing ? (stepText.isEmpty ? "发布中…" : stepText) : "发布到共创世界")
                                .font(.headline.weight(.bold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.yellow)
                    .foregroundStyle(.black)
                    .buttonBorderShape(.capsule)
                    .disabled(isPublishing)

                    Text("作品会以「原创作品」提交到共创世界社区；审核通过后公开展示。")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.5))
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle("发布作品")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("关闭") { dismiss() }
                    .disabled(isPublishing)
            }
        }
        .task {
            if let p = prefill, sb3Data.isEmpty {
                if title.isEmpty { title = p.title }
                sb3Data = p.sb3Data
                sb3Name = "project.sb3"
                if let c = p.coverData, let img = UIImage(data: c) { coverPreview = img }
            }
        }
        .task(id: coverItem) {
            if let item = coverItem, let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                coverPreview = img
            }
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: allowedTypes) { result in
            handleFile(result)
        }
        .alert("发布成功", isPresented: Binding<Bool>(get: { outcome != nil }, set: { if !$0 { outcome = nil } })) {
            Button("好的") {
                if let o = outcome {
                    outcome = nil
                    onPublished(o)
                    dismiss()
                }
            }
        } message: {
            if let o = outcome {
                Text("《\(o.title)》已提交，作品编号 \(o.oid)")
            }
        }
    }

    private var allowedTypes: [UTType] {
        var types: [UTType] = [.zip, .data]
        if let sb3 = UTType(filenameExtension: "sb3") { types.insert(sb3, at: 0) }
        return types
    }

    @ViewBuilder
    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white.opacity(0.7))
            content()
        }
    }

    private func handleFile(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                guard data.count > 4 else { errorText = "文件是空的"; return }
                sb3Data = data
                sb3Name = url.lastPathComponent
                errorText = nil
            } catch {
                errorText = "读取文件失败：\(error.localizedDescription)"
            }
        case .failure(let error):
            errorText = "选择文件失败：\(error.localizedDescription)"
        }
    }

    private func publish() async {
        errorText = nil
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanTitle.isEmpty { errorText = "请填写作品名称"; return }
        if sb3Data.isEmpty { errorText = "请选择 .sb3 作品文件"; return }
        guard community.hasToken else { errorText = "请先登录共创世界账号"; return }
        isPublishing = true
        stepText = "准备中…"
        defer { isPublishing = false; stepText = "" }
        // 封面：用户选了就用，没选就按标题生成
        var coverData: Data
        if let img = coverPreview {
            coverData = downscaleCover(img)
        } else {
            coverData = CCWPublishService.generateCover(title: cleanTitle)
        }
        if coverData.isEmpty { coverData = CCWPublishService.generateCover(title: cleanTitle) }
        let tagCodes = Array(selectedTags)
        do {
            let outcome = try await CCWPublishService.publish(
                token: community.token,
                title: cleanTitle,
                description: desc,
                version: version,
                releaseTag: releaseTag.isEmpty ? nil : releaseTag,
                tagCodes: tagCodes,
                coverData: coverData,
                sb3Data: sb3Data,
                sb3Name: sb3Name.ifEmpty("project.sb3"),
                onStep: { s in Task { @MainActor in stepText = s } }
            )
            self.outcome = outcome
        } catch {
            errorText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func downscaleCover(_ img: UIImage) -> Data {
        let target = CGSize(width: 1280, height: 720)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        let renderer = UIGraphicsImageRenderer(size: target, format: fmt)
        let out = renderer.image { _ in
            let scale = max(target.width / max(img.size.width, 1), target.height / max(img.size.height, 1))
            let w = img.size.width * scale
            let h = img.size.height * scale
            img.draw(in: CGRect(x: (target.width - w) / 2, y: (target.height - h) / 2, width: w, height: h))
        }
        return out.pngData() ?? Data()
    }
}

private extension String {
    func ifEmpty(_ fallback: String) -> String {
        trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? fallback : self
    }
}
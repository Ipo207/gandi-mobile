import SwiftUI
import UniformTypeIdentifiers

struct FilesView: View {
    @EnvironmentObject var model: AppModel
    @State private var importing = false

    var body: some View {
        NavigationStack {
            ZStack {
                Backdrop()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("放在「文件 › 我的 iPhone › Gandi 3」里的 .sb3 作品会出现在这里。在编辑器的「文件 › 打开」里也能直接导入。")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.62))
                        if model.files.isEmpty {
                            emptyCard
                        } else {
                            ForEach(model.files, id: \.self) { url in
                                fileRow(url)
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 110)
                }
            }
            .navigationTitle("作品")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        importing = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .bold))
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("导入 sb3 文件")
                }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.data], allowsMultipleSelection: true) { result in
            handleImport(result)
        }
    }

    private var emptyCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "tray.and.arrow.down.fill")
                .font(.system(size: 36))
                .foregroundStyle(.yellow)
            Text("还没有作品文件")
                .font(.headline)
                .foregroundStyle(.white)
            Text("点右上角 + 导入 .sb3，或在编辑器里导出后保存到本应用。")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(28)
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
    }

    private func fileRow(_ url: URL) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "doc.zipper")
                .font(.title2)
                .foregroundStyle(.yellow)
            VStack(alignment: .leading, spacing: 2) {
                Text(url.deletingPathExtension().lastPathComponent)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(fileInfo(url))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
            }
            Spacer(minLength: 6)
            ShareLink(item: url) {
                Image(systemName: "square.and.arrow.up")
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            Button(role: .destructive) {
                try? FileManager.default.removeItem(at: url)
                model.refreshFiles()
            } label: {
                Image(systemName: "trash")
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private func fileInfo(_ url: URL) -> String {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let size = ByteCountFormatter.string(fromByteCount: Int64(values?.fileSize ?? 0), countStyle: .file)
        let formatter = DateFormatter()
        formatter.dateFormat = "M月d日 HH:mm"
        let date = formatter.string(from: values?.contentModificationDate ?? Date())
        return "\(size) · \(date)"
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result else { return }
        for url in urls {
            let access = url.startAccessingSecurityScopedResource()
            let dst = AppModel.docs.appendingPathComponent(url.lastPathComponent)
            if dst.standardizedFileURL != url.standardizedFileURL {
                try? FileManager.default.removeItem(at: dst)
                try? FileManager.default.copyItem(at: url, to: dst)
            }
            if access { url.stopAccessingSecurityScopedResource() }
        }
        model.refreshFiles()
    }
}
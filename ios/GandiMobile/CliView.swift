import SwiftUI

struct CliView: View {
    @EnvironmentObject var model: AppModel
    @State private var command = ""
    @State private var log: [String] = []
    @State private var running = false
    private let presets = ["up", "editors", "state", "run --frames 60", "files", "guide game", "pull game", "push game"]

    var body: some View {
        ZStack {
            Backdrop()
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Circle()
                        .fill(model.bridgeStatus.hasPrefix("已连接") ? Color.green : Color.orange)
                        .frame(width: 10, height: 10)
                    Text(model.bridgeStatus)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                    Spacer()
                    Button {
                        Task { @MainActor in await model.checkBridge() }
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            if log.isEmpty {
                                Text("点下面的快捷命令，或在输入框敲 gandi 子命令（不用带 gandi 前缀）。命令在电脑上执行，结果显示在这里。")
                                    .font(.footnote)
                                    .foregroundStyle(.white.opacity(0.55))
                            }
                            ForEach(log.indices, id: \.self) { index in
                                Text(log[index])
                                    .font(.system(.footnote, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.92))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            Color.clear.frame(height: 1).id("bottom")
                        }
                        .padding(14)
                    }
                    .glassEffect(.regular.tint(Color.black.opacity(0.3)), in: .rect(cornerRadius: 26))
                    .padding(.horizontal, 16)
                    .onChange(of: log.count) { _, _ in
                        withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo("bottom", anchor: .bottom) }
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(presets, id: \.self) { preset in
                            Button(preset) {
                                command = preset
                                submit()
                            }
                            .buttonStyle(.glass)
                            .font(.footnote.monospaced())
                            .disabled(running)
                        }
                    }
                    .padding(.horizontal, 16)
                }

                HStack(spacing: 8) {
                    TextField("gandi 子命令，如 state", text: $command)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(.callout, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                        .onSubmit { submit() }
                    Button {
                        submit()
                    } label: {
                        Text(running ? "运行中" : "运行")
                            .font(.subheadline.weight(.bold))
                            .padding(.horizontal, 6)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.yellow)
                    .foregroundStyle(.black)
                    .disabled(running)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 86)
            }
        }
        .task { await model.checkBridge() }
    }

    private func submit() {
        let raw = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, !running else { return }
        running = true
        let args = splitArgs(raw)
        log.append("$ gandi " + args.joined(separator: " "))
        command = ""
        Task { @MainActor in
            let result = await model.runGandi(args)
            if let out = result.stdout, !out.isEmpty { log.append(out) }
            if let err = result.stderr, !err.isEmpty { log.append("[stderr] " + err) }
            if let e = result.error { log.append("[错误] " + e) }
            log.append("[exit \(result.code ?? -1)]")
            running = false
        }
    }
}

private func splitArgs(_ text: String) -> [String] {
    var out: [String] = []
    var current = ""
    var quote: Character?
    for ch in text {
        if let q = quote {
            if ch == q { quote = nil } else { current.append(ch) }
        } else if ch == "\"" || ch == "'" {
            quote = ch
        } else if ch.isWhitespace {
            if !current.isEmpty {
                out.append(current)
                current = ""
            }
        } else {
            current.append(ch)
        }
    }
    if !current.isEmpty { out.append(current) }
    return out
}
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        NavigationStack {
            ZStack {
                Backdrop()
                ScrollView {
                    VStack(spacing: 16) {
                        bridgeCard
                        aboutCard
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 110)
                }
            }
            .navigationTitle("设置")
        }
    }

    private var bridgeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("CLI 桥", systemImage: "antenna.radiowaves.left.and.right")
                .font(.headline)
                .foregroundStyle(.white)
            Text("在电脑上运行 bridge/gandi-mobile-bridge.mjs，手机和电脑连同一个 Wi-Fi，把电脑终端打印的地址和令牌填到这里。")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.6))
            TextField("桥地址，如 http://192.168.1.10:8787", text: $model.bridgeBase)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(.white)
                .padding(12)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
            SecureField("控制台令牌（bridge 启动时打印）", text: $model.bridgeToken)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(.white)
                .padding(12)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
            Toggle(isOn: $model.useBridgeForEditor) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("编辑器改从电脑桥加载")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Text("开启后编辑器里可连 gandi CLI；关闭则用内置离线编辑器")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            .tint(.yellow)
            Button {
                Task { @MainActor in await model.checkBridge() }
            } label: {
                Label("测试连接", systemImage: "bolt.horizontal.circle")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 3)
            }
            .buttonStyle(.glass)
            Text(model.bridgeStatus)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.66))
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("关于", systemImage: "info.circle")
                .font(.headline)
                .foregroundStyle(.white)
            Text("Gandi 3 · 共创世界手机版")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
            Text("原生 SwiftUI 界面（iOS 26 Liquid Glass）+ 内置 Gandi 3 开源编辑器引擎（kukemc/gandi3，MIT）。\n作品文件保存在「文件 › 我的 iPhone › Gandi 3」。")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.62))
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
    }
}
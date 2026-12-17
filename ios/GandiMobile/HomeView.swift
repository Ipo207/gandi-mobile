import SwiftUI

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        TabView {
            Tab("主页", systemImage: "house.fill") { HomeView() }
            Tab("社区", systemImage: "globe.asia.australia.fill") { CommunityView() }
            Tab("作品", systemImage: "square.stack.3d.up.fill") { FilesView() }
            Tab("终端", systemImage: "terminal.fill") { CliView() }
            Tab("设置", systemImage: "gearshape.fill") { SettingsView() }
        }
        .tint(.yellow)
        .tabBarMinimizeBehavior(.onScrollDown)
    }
}

/// 全屏底色：深色 + 流动态的 MeshGradient，让 Liquid Glass 面板有东西可以折射。
struct Backdrop: View {
    var body: some View {
        ZStack {
            Color(red: 0.055, green: 0.062, blue: 0.082)
            MeshGradient(
                width: 3,
                height: 3,
                points: [
                    .init(0, 0), .init(0.5, 0), .init(1, 0),
                    .init(0, 0.5), .init(0.62, 0.42), .init(1, 0.55),
                    .init(0, 1), .init(0.5, 1), .init(1, 1)
                ],
                colors: [
                    Color(red: 0.08, green: 0.10, blue: 0.17), Color(red: 0.05, green: 0.15, blue: 0.22), Color(red: 0.08, green: 0.09, blue: 0.16),
                    Color(red: 0.13, green: 0.16, blue: 0.25), Color(red: 0.10, green: 0.22, blue: 0.23), Color(red: 0.09, green: 0.11, blue: 0.18),
                    Color(red: 0.05, green: 0.07, blue: 0.12), Color(red: 0.08, green: 0.14, blue: 0.19), Color(red: 0.07, green: 0.08, blue: 0.14)
                ]
            )
            .blur(radius: 36)
        }
        .ignoresSafeArea()
    }
}

struct HomeView: View {
    @EnvironmentObject var model: AppModel
    @State private var showEditor = false
    @Namespace private var glassNamespace

    var body: some View {
        ZStack {
            Backdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    heroCard
                    GlassEffectContainer(spacing: 14) {
                        HStack(spacing: 14) {
                            statCard(title: "编辑器内核", value: "Gandi 3.0", icon: "cube.transparent.fill", tint: .cyan)
                            statCard(title: "作品文件", value: "\(model.files.count) 个", icon: "square.stack.3d.up.fill", tint: .yellow)
                        }
                    }
                    bridgeCard
                    Text("Gandi 3 编辑器基于开源项目 kukemc/gandi3（MIT）构建。")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.45))
                        .padding(.top, 4)
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 110)
            }
        }
        .fullScreenCover(isPresented: $showEditor) {
            EditorScreen().environmentObject(model)
        }
        .task { await model.checkBridge() }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Gandi 3")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("共创世界 · 手机版")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            Image(systemName: "sparkles")
                .font(.title2)
                .foregroundStyle(.yellow)
                .frame(width: 44, height: 44)
                .glassEffect(.regular.tint(.yellow.opacity(0.25)), in: .circle)
        }
        .padding(.top, 6)
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(systemName: "play.square.stack.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(.yellow)
                VStack(alignment: .leading, spacing: 4) {
                    Text("开始创作")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                    Text(model.useBridgeForEditor ? "从电脑 CLI 桥加载编辑器" : "内置完整编辑器 · 离线可用")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.62))
                }
                Spacer(minLength: 0)
            }
            Button {
                showEditor = true
            } label: {
                Label("打开编辑器", systemImage: "play.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.glassProminent)
            .tint(.yellow)
            .foregroundStyle(.black)
            .controlSize(.large)
        }
        .padding(22)
        .glassEffect(.regular.tint(Color.white.opacity(0.06)).interactive(), in: .rect(cornerRadius: 30))
        .glassEffectID("hero", in: glassNamespace)
    }

    private func statCard(title: String, value: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(tint)
            Text(value)
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private var bridgeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Circle()
                    .fill(model.bridgeStatus.hasPrefix("已连接") ? Color.green : Color.orange)
                    .frame(width: 10, height: 10)
                Text("CLI 桥")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                Text(model.bridgeStatus.hasPrefix("已连接") ? "在线" : "未连接")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(model.bridgeStatus.hasPrefix("已连接") ? .green : .orange)
            }
            Text(model.bridgeStatus)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.66))
                .lineLimit(2)
            Button {
                Task { @MainActor in await model.checkBridge() }
            } label: {
                Label("检查连接", systemImage: "arrow.triangle.2.circlepath")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 3)
            }
            .buttonStyle(.glass)
        }
        .padding(18)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
    }
}
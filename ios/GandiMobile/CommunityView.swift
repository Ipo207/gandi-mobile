import SwiftUI
import WebKit

struct CommunityView: View {
    @EnvironmentObject var community: CommunityStore
    @State private var keyword = ""
    @State private var showLogin = false
    @State private var selected: CCWCreation?
    @State private var mine: [CCWCreation] = []
    @State private var showMineSelf = false

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ZStack {
                Backdrop()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        header
                        searchBar
                        sourceChips
                        if !community.tags.isEmpty { tagChips }
                        content
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 110)
                }
                .scrollDismissesKeyboard(.immediately)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $selected) { item in
                CreationDetailView(initial: item)
            }
            .fullScreenCover(isPresented: $showLogin) {
                CCWLoginSheet()
                    .environmentObject(community)
            }
            .task {
                if community.hasToken && community.feed.isEmpty {
                    _ = await community.verify()
                    await community.reload()
                    await community.loadTags()
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("社区")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("共创世界作品广场")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
            }
            Spacer(minLength: 0)
            if community.hasToken {
                Button {
                    Task {
                        if community.me == nil { _ = await community.verify() }
                        mine = (try? await community.myCreations()) ?? []
                        showMineSelf = true
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "person.crop.circle.fill")
                        Text(community.me?.name ?? "我的")
                            .font(.footnote.weight(.semibold))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .sheet(isPresented: $showMineSelf) {
                    NavigationStack {
                        MyCreationsSheet(items: mine) { item in
                            showMineSelf = false
                            selected = item
                        }
                    }
                    .environmentObject(community)
                }
            } else {
                Button {
                    showLogin = true
                } label: {
                    Label("登录", systemImage: "person.crop.circle")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.glassProminent)
                .tint(.yellow)
                .foregroundStyle(.black)
                .buttonBorderShape(.capsule)
            }
        }
        .padding(.top, 6)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.white.opacity(0.55))
            TextField("搜索作品名", text: $keyword)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .foregroundStyle(.white)
                .onSubmit { runSearch() }
            if !keyword.isEmpty {
                Button {
                    keyword = ""
                    community.query = ""
                    Task { await community.reload() }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.white.opacity(0.45))
                }
                .buttonStyle(.plain)
            } else {
                Button("搜索") { runSearch() }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.yellow)
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }

    private func runSearch() {
        community.query = keyword
        community.activeTag = nil
        Task { await community.reload() }
    }

    private var sourceChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(FeedSource.allCases) { s in
                    let active = community.activeTag == nil && community.query.isEmpty && community.source == s
                    Button {
                        community.query = ""
                        keyword = ""
                        community.activeTag = nil
                        community.source = s
                        Task { await community.reload() }
                    } label: {
                        Text(s.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(active ? .black : .white.opacity(0.85))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .glassEffect(active ? .regular.tint(.yellow.opacity(0.9)) : .regular, in: .capsule)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var tagChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(community.tags.prefix(24)) { t in
                    let active = community.activeTag == t.title
                    Button {
                        keyword = ""
                        community.query = ""
                        community.activeTag = active ? nil : t.title
                        Task { await community.reload() }
                    } label: {
                        Text(t.title)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(active ? .black : .white.opacity(0.78))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .glassEffect(active ? .regular.tint(.cyan.opacity(0.85)) : .regular, in: .capsule)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 1)
        }
    }

    @ViewBuilder private var content: some View {
        if !community.hasToken {
            loginPrompt
        } else if community.loading && community.feed.isEmpty {
            VStack(spacing: 12) {
                ProgressView().tint(.yellow)
                Text("正在加载作品…")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.6))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 60)
        } else if let err = community.error, community.feed.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(.yellow)
                Text(err)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    Button("重试") { Task { await community.reload() } }
                        .buttonStyle(.glassProminent)
                        .tint(.yellow)
                        .foregroundStyle(.black)
                    Button("重新登录") { showLogin = true }
                        .buttonStyle(.glass)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 48)
        } else if community.feed.isEmpty {
            Text("没有找到作品")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.55))
                .frame(maxWidth: .infinity)
                .padding(.top, 60)
        } else {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(community.feed) { item in
                    Button {
                        selected = item
                    } label: {
                        CreationCard(item: item)
                    }
                    .buttonStyle(.plain)
                    .onAppear {
                        if item.oid == community.feed.last?.oid {
                            Task { await community.loadMore() }
                        }
                    }
                }
            }
            if community.loadingMore {
                ProgressView().tint(.yellow).padding(.top, 6)
            } else if community.hasMore {
                Button {
                    Task { await community.loadMore() }
                } label: {
                    Text("加载更多")
                        .font(.footnote.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glass)
                .padding(.top, 4)
            }
        }
    }

    private var loginPrompt: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "person.2.wave.2.fill")
                    .font(.title2)
                    .foregroundStyle(.yellow)
                VStack(alignment: .leading, spacing: 3) {
                    Text("登录后浏览社区作品")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("使用共创世界账号授权，令牌只保存在本机")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            Button {
                showLogin = true
            } label: {
                Label("登录共创世界", systemImage: "person.crop.circle.badge.checkmark")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.glassProminent)
            .tint(.yellow)
            .foregroundStyle(.black)
            .controlSize(.large)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.tint(Color.white.opacity(0.06)), in: .rect(cornerRadius: 28))
        .padding(.top, 8)
    }
}

struct CreationCard: View {
    let item: CCWCreation

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(0.07))
                AsyncImage(url: item.coverURL) { phase in
                    if let img = phase.image {
                        img.resizable().scaledToFill()
                    } else if phase.error != nil {
                        Image(systemName: "photo")
                            .font(.title2)
                            .foregroundStyle(.white.opacity(0.3))
                    } else {
                        ProgressView().tint(.white.opacity(0.5))
                    }
                }
            }
            .frame(height: 108)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

            Text(item.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 5) {
                AsyncImage(url: item.avatarURL) { phase in
                    if let img = phase.image {
                        img.resizable().scaledToFill()
                    } else {
                        Circle().fill(Color.white.opacity(0.15))
                    }
                }
                .frame(width: 16, height: 16)
                .clipShape(Circle())
                Text(item.authorName)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1)
                Spacer(minLength: 2)
                Image(systemName: "heart.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.pink.opacity(0.9))
                Text(ccwCount(item.likeCount))
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.62))
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.tint(Color.white.opacity(0.04)), in: .rect(cornerRadius: 24))
    }
}

struct CreationDetailView: View {
    @EnvironmentObject var community: CommunityStore
    let initial: CCWCreation
    @State private var creation: CCWCreation
    @State private var playing = false
    @State private var loadingDetail = true
    @State private var detailError: String?

    init(initial: CCWCreation) {
        self.initial = initial
        _creation = State(initialValue: initial)
    }

    var body: some View {
        ZStack {
            Backdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    cover
                    titleBlock
                    statsRow
                    if !creation.desc.isEmpty { descriptionCard }
                    if !creation.tags.isEmpty { tagsRow }
                    playButton
                    if let e = detailError {
                        Text(e)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 110)
            }
        }
        .navigationTitle(creation.title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            defer { loadingDetail = false }
            if let d = try? await community.detail(oid: initial.oid) {
                creation = d
            } else {
                detailError = "详情加载失败，显示的是列表概要"
            }
        }
        .fullScreenCover(isPresented: $playing) {
            CCWPlayerScreen(creation: creation)
        }
    }

    private var cover: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color.white.opacity(0.06))
            AsyncImage(url: creation.coverURL) { phase in
                if let img = phase.image {
                    img.resizable().scaledToFill()
                } else if phase.error != nil {
                    Image(systemName: "photo")
                        .font(.largeTitle)
                        .foregroundStyle(.white.opacity(0.3))
                } else {
                    ProgressView().tint(.white.opacity(0.5))
                }
            }
        }
        .frame(height: 210)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(creation.title)
                .font(.title2.weight(.bold))
                .foregroundStyle(.white)
            HStack(spacing: 8) {
                AsyncImage(url: creation.avatarURL) { phase in
                    if let img = phase.image {
                        img.resizable().scaledToFill()
                    } else {
                        Circle().fill(Color.white.opacity(0.15))
                    }
                }
                .frame(width: 26, height: 26)
                .clipShape(Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(creation.authorName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    if let bio = creation.authorBio, !bio.isEmpty {
                        Text(bio)
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.5))
                            .lineLimit(1)
                    }
                }
                Spacer()
                Text(ccwDate(creation.createdAt))
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
    }

    private var statsRow: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                stat("播放", ccwCount(creation.viewCount), "play.fill", .cyan)
                stat("点赞", ccwCount(creation.likeCount), "heart.fill", .pink)
                stat("收藏", ccwCount(creation.favoriteCount), "bookmark.fill", .yellow)
                stat("评论", ccwCount(creation.commentCount), "bubble.left.fill", .green)
            }
        }
    }

    private func stat(_ title: String, _ value: String, _ icon: String, _ tint: Color) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon)
                .font(.footnote)
                .foregroundStyle(tint)
            Text(value)
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.55))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
    }

    private var descriptionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("作品介绍", systemImage: "text.alignleft")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
            Text(creation.desc)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.72))
                .lineSpacing(3)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }

    private var tagsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(creation.tags, id: \.self) { t in
                    Text("#" + t)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.cyan.opacity(0.9))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .glassEffect(.regular, in: .capsule)
                }
            }
        }
    }

    private var playButton: some View {
        Button {
            playing = true
        } label: {
            Label("开始游玩", systemImage: "play.fill")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.glassProminent)
        .tint(.yellow)
        .foregroundStyle(.black)
        .controlSize(.large)
    }
}

struct CCWPlayerScreen: View {
    let creation: CCWCreation
    @Environment(\.dismiss) private var dismiss
    @State private var isLoading = true
    @State private var progress = 0.0

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(red: 0.086, green: 0.098, blue: 0.122).ignoresSafeArea()
            if let url = creation.playURL {
                WebView(url: url, isLoading: $isLoading, progress: $progress)
                    .ignoresSafeArea()
            }
            if isLoading {
                ProgressView(value: max(progress, 0.03))
                    .tint(.yellow)
                    .padding(.horizontal, 64)
                    .padding(.top, 64)
            }
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 42, height: 42)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel("退出游玩")
            .padding(.leading, 14)
            .padding(.top, 8)
        }
        .statusBarHidden(true)
    }
}

struct CCWLoginSheet: View {
    @EnvironmentObject var community: CommunityStore
    @Environment(\.dismiss) private var dismiss
    @State private var isLoading = true
    @State private var progress = 0.0
    @State private var message = "在下面登录你的共创世界账号，登录成功后会自动完成授权"

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                Color(red: 0.086, green: 0.098, blue: 0.122).ignoresSafeArea()
                VStack(spacing: 0) {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.06))
                    if let url = URL(string: "https://www.ccw.site/login") {
                        WebView(url: url, isLoading: $isLoading, progress: $progress)
                    }
                }
                if isLoading {
                    ProgressView(value: max(progress, 0.03))
                        .tint(.yellow)
                        .padding(.horizontal, 60)
                        .padding(.top, 8)
                }
            }
            .navigationTitle("登录共创世界")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .task { await pollCookie() }
    }

    private func readCookies() async -> [HTTPCookie] {
        await withCheckedContinuation { cont in
            WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
                cont.resume(returning: cookies)
            }
        }
    }

    private func pollCookie() async {
        for _ in 0..<300 {
            if Task.isCancelled { return }
            let cookies = await readCookies()
            if let c = cookies.first(where: { $0.name == "token" && $0.domain.contains("ccw.site") && $0.value.count > 12 }) {
                message = "已获取登录令牌，正在验证…"
                community.setToken(c.value)
                let ok = await community.verify()
                if ok {
                    await community.reload()
                    await community.loadTags()
                    dismiss()
                } else {
                    message = community.error ?? "验证失败，请重新登录"
                }
                return
            }
            try? await Task.sleep(nanoseconds: 700_000_000)
        }
    }
}

struct MyCreationsSheet: View {
    let items: [CCWCreation]
    let onSelect: (CCWCreation) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Backdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if items.isEmpty {
                        Text("还没有已发布的作品")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.6))
                            .frame(maxWidth: .infinity)
                            .padding(.top, 60)
                    } else {
                        ForEach(items) { item in
                            Button {
                                onSelect(item)
                            } label: {
                                HStack(spacing: 12) {
                                    AsyncImage(url: item.coverURL) { phase in
                                        if let img = phase.image {
                                            img.resizable().scaledToFill()
                                        } else {
                                            Color.white.opacity(0.08)
                                        }
                                    }
                                    .frame(width: 84, height: 56)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.title)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.white)
                                            .lineLimit(2)
                                        Text("播放 \(ccwCount(item.viewCount)) · 点赞 \(ccwCount(item.likeCount))")
                                            .font(.caption2)
                                            .foregroundStyle(.white.opacity(0.55))
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.4))
                                }
                                .padding(10)
                                .glassEffect(.regular, in: .rect(cornerRadius: 20))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
            }
        }
        .navigationTitle("我的作品")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
        }
    }
}
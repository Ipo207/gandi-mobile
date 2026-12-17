import SwiftUI
import WebKit

struct CommunityView: View {
    @EnvironmentObject var community: CommunityStore
    @State private var keyword = ""
    @State private var showLogin = false
    @State private var selected: CCWCreation?
    @State private var mine: [CCWCreation] = []
    @State private var showMineSelf = false
    @State private var showFavorites = false
    @State private var showFollowing = false
    @State private var showNotifications = false
    @State private var showPublish = false
    @State private var unread = 0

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
            .sheet(isPresented: $showFavorites) {
                NavigationStack { FavoritesView().environmentObject(community) }
            }
            .sheet(isPresented: $showFollowing) {
                NavigationStack { FollowingView().environmentObject(community) }
            }
            .sheet(isPresented: $showNotifications) {
                NotificationsView().environmentObject(community)
            }
            .sheet(isPresented: $showPublish) {
                NavigationStack {
                    PublishCreationView { outcome in
                        Task {
                            await community.reload()
                            await refreshUnread()
                        }
                    }
                    .environmentObject(community)
                }
            }
            .task {
                if community.hasToken {
                    if community.feed.isEmpty {
                        _ = await community.verify()
                        await community.reload()
                        await community.loadTags()
                    }
                    await refreshUnread()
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
                    showPublish = true
                } label: {
                    Label("发布", systemImage: "plus")
                        .font(.footnote.weight(.bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.glassProminent)
                .tint(.yellow)
                .foregroundStyle(.black)
                .buttonBorderShape(.capsule)
                Button {
                    showNotifications = true
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: unread > 0 ? "bell.fill" : "bell")
                            .font(.footnote.weight(.semibold))
                            .frame(width: 34, height: 34)
                            .glassEffect(.regular, in: .circle)
                        if unread > 0 {
                            Text(unread > 99 ? "99+" : "\(unread)")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(Color.red, in: Capsule())
                                .offset(x: 4, y: -4)
                        }
                    }
                }
                .buttonStyle(.plain)
                Menu {
                    Button {
                        Task {
                            if community.me == nil { _ = await community.verify() }
                            mine = (try? await community.myCreations()) ?? []
                            showMineSelf = true
                        }
                    } label: { Label("我的作品", systemImage: "square.stack.3d.up.fill") }
                    Button { showFavorites = true } label: { Label("我的收藏", systemImage: "bookmark.fill") }
                    Button { showFollowing = true } label: { Label("我的关注", systemImage: "person.2.fill") }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "person.crop.circle.fill")
                        Text(community.me?.name ?? "我的")
                            .font(.footnote.weight(.semibold))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .glassEffect(.regular, in: .capsule)
                }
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

    private func refreshUnread() async {
        if let s = try? await community.notificationSummary() {
            unread = s.totalUnread
        }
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
    @State private var detailError: String?
    @State private var creatorOid: String?
    @State private var activeTagName: String?

    // 互动状态
    @State private var likeAction: String?
    @State private var isFavorited = false
    @State private var isFollowing = false
    @State private var actionError: String?
    @State private var busy = false

    // 评论
    @State private var comments: [CCWComment] = []
    @State private var commentTotal = 0
    @State private var commentsLoading = false
    @State private var commentText = ""
    @State private var replyTarget: CCWComment?
    @State private var sending = false
    @State private var commentsError: String?
    @State private var repliesMap: [Int: [CCWComment]] = [:]
    @State private var expanded: Set<Int> = []
    @FocusState private var inputFocused: Bool

    init(initial: CCWCreation) {
        self.initial = initial
        _creation = State(initialValue: initial)
    }

    private var myOid: String? { community.me?.oid }

    var body: some View {
        ZStack {
            Backdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    cover
                    titleBlock
                    actionBar
                    if let e = actionError {
                        Text(e).font(.caption).foregroundStyle(.orange)
                    }
                    statsRow
                    if !creation.desc.isEmpty { descriptionCard }
                    if !creation.tags.isEmpty { tagsRow }
                    playButton
                    commentsSection
                    if let e = detailError {
                        Text(e).font(.caption).foregroundStyle(.orange)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 4)
                .padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom) {
            if community.hasToken { commentInputBar }
        }
        .navigationTitle(creation.title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $creatorOid) { oid in
            CreatorView(oid: oid)
        }
        .task {
            await loadAll()
        }
        .fullScreenCover(isPresented: $playing) {
            CCWPlayerScreen(creation: creation)
        }
    }

    // MARK: 加载

    private func loadAll() async {
        if let d = try? await community.detail(oid: initial.oid) {
            creation = d
        } else if community.hasToken {
            detailError = "详情加载失败，显示的是列表概要"
        }
        guard community.hasToken else { return }
        if community.me == nil { _ = await community.verify() }
        isFollowing = creation.authorFollowing == "FOLLOWED" || creation.authorFollowing == "BOTH_FOLLOWED"
        likeAction = await community.likeDetail(creationOid: creation.oid)
        isFavorited = await community.favoriteDetail(creationOid: creation.oid)
        await loadComments()
        await community.view(creationOid: creation.oid)
        if let a = creation.authorOid, a != myOid, !isFollowing {
            if let card = try? await community.userCard(oid: a) {
                if card.isFollowing { isFollowing = true }
            }
        }
    }

    private func loadComments() async {
        commentsLoading = true
        commentsError = nil
        do {
            let p = try await community.comments(creationOid: creation.oid, page: 1)
            comments = p.data
            commentTotal = max(p.totalNum ?? p.data.count, p.data.count)
        } catch {
            commentsError = (error as? CCWError)?.errorDescription ?? error.localizedDescription
        }
        commentsLoading = false
    }

    // MARK: 互动

    private func like(_ action: String) async {
        guard !busy else { return }
        busy = true; actionError = nil
        defer { busy = false }
        do {
            try await community.like(creationOid: creation.oid, action: action)
            if likeAction == nil {
                creation = creation.withLike(creation.likeCount + 1)
            }
            likeAction = action
        } catch {
            actionError = (error as? CCWError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func toggleFavorite() async {
        guard !busy else { return }
        busy = true; actionError = nil
        defer { busy = false }
        let target = !isFavorited
        do {
            try await community.setFavorite(creationOid: creation.oid, favorite: target)
            isFavorited = target
            creation = creation.withFavorite(max(0, creation.favoriteCount + (target ? 1 : -1)))
        } catch {
            actionError = (error as? CCWError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func toggleFollow() async {
        guard let a = creation.authorOid, !a.isEmpty, !busy else { return }
        busy = true; actionError = nil
        defer { busy = false }
        let target = !isFollowing
        do {
            try await community.setFollowing(userOid: a, follow: target)
            isFollowing = target
        } catch {
            actionError = (error as? CCWError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func sendComment() async {
        let text = commentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !sending else { return }
        sending = true; commentsError = nil
        defer { sending = false }
        do {
            if let target = replyTarget {
                let c = try await community.replyComment(commentId: target.id, content: text)
                let floorId = target.parentId ?? target.id
                if c.id != 0 {
                    var list = repliesMap[floorId] ?? []
                    list.append(c)
                    repliesMap[floorId] = list
                    if let idx = comments.firstIndex(where: { $0.id == floorId }) {
                        comments[idx] = comments[idx].withReplyCount(comments[idx].replyCount + 1)
                    }
                }
                expanded.insert(floorId)
                replyTarget = nil
            } else {
                let c = try await community.postComment(creationOid: creation.oid, content: text)
                if c.id != 0 { comments.insert(c, at: 0) }
                commentTotal += 1
                creation = creation.withCommentCount(creation.commentCount + 1)
                if community.me == nil { _ = await community.verify() }
                await loadComments()
            }
            commentText = ""
            inputFocused = false
        } catch {
            commentsError = (error as? CCWError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func toggleReplies(_ c: CCWComment) async {
        if expanded.contains(c.id) {
            expanded.remove(c.id)
            return
        }
        expanded.insert(c.id)
        if repliesMap[c.id] != nil { return }
        do {
            let p = try await community.replies(topicId: c.topicId ?? c.id, parentId: c.id)
            repliesMap[c.id] = p.data
        } catch {
            commentsError = (error as? CCWError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func toggleCommentLike(_ c: CCWComment) async {
        let target = !c.liked
        do {
            try await community.setCommentLike(commentId: c.id, like: target)
            replaceComment(c.withLike(max(0, c.likeCount + (target ? 1 : -1)), target))
        } catch {
            commentsError = (error as? CCWError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func replaceComment(_ c: CCWComment) {
        if let i = comments.firstIndex(where: { $0.id == c.id }) {
            comments[i] = c
            return
        }
        for (k, v) in repliesMap {
            if let i = v.firstIndex(where: { $0.id == c.id }) {
                var list = v
                list[i] = c
                repliesMap[k] = list
                return
            }
        }
    }

    // MARK: 顶部信息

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
        VStack(alignment: .leading, spacing: 10) {
            Text(creation.title)
                .font(.title2.weight(.bold))
                .foregroundStyle(.white)
            HStack(spacing: 8) {
                Button {
                    if let oid = creation.authorOid, !oid.isEmpty { creatorOid = oid }
                } label: {
                    HStack(spacing: 8) {
                        AsyncImage(url: creation.avatarURL) { phase in
                            if let img = phase.image {
                                img.resizable().scaledToFill()
                            } else {
                                Circle().fill(Color.white.opacity(0.15))
                            }
                        }
                        .frame(width: 30, height: 30)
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
                    }
                }
                .buttonStyle(.plain)
                Spacer(minLength: 4)
                if community.hasToken, let a = creation.authorOid, !a.isEmpty, a != myOid {
                    Button {
                        Task { await toggleFollow() }
                    } label: {
                        Label(isFollowing ? "已关注" : "关注", systemImage: isFollowing ? "checkmark" : "plus")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
                    .disabled(busy)
                }
                Text(ccwDate(creation.createdAt))
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
    }

    private var actionBar: some View {
        HStack(spacing: 10) {
            if community.hasToken {
                Menu {
                    ForEach(Array(CommunityStore.reactions.enumerated()), id: \.offset) { pair in
                        let r = pair.element
                        Button {
                            Task { await like(r.0) }
                        } label: {
                            Text("\(r.1) \(reactionName(r.0))\(likeAction == r.0 ? "（当前）" : "")")
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(CommunityStore.reactionEmoji(likeAction))
                        Text(likeAction == nil ? "点赞" : "已赞")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        Text(ccwCount(creation.likeCount))
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .glassEffect(likeAction != nil ? .regular.tint(.pink.opacity(0.25)) : .regular, in: .capsule)
                }
                .disabled(busy)

                Button {
                    Task { await toggleFavorite() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isFavorited ? "bookmark.fill" : "bookmark")
                        Text(isFavorited ? "已收藏" : "收藏")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        Text(ccwCount(creation.favoriteCount))
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .glassEffect(isFavorited ? .regular.tint(.yellow.opacity(0.28)) : .regular, in: .capsule)
                }
                .buttonStyle(.plain)
                .disabled(busy)
            }
            ShareLink(item: URL(string: "https://www.ccw.site/detail/\(creation.oid)") ?? URL(string: "https://www.ccw.site")!) {
                Image(systemName: "square.and.arrow.up")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 38)
                    .glassEffect(.regular, in: .capsule)
            }
        }
    }

    private func reactionName(_ a: String) -> String {
        switch a {
        case "LIKE": return "点赞"
        case "HEART": return "爱心"
        case "SMILE": return "笑脸"
        case "SIX": return "666"
        case "HANDSHAKE": return "握手"
        case "FLOWER": return "鲜花"
        case "WATERMELON": return "西瓜"
        default: return a
        }
    }

    private var statsRow: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                stat("播放", ccwCount(creation.viewCount), "play.fill", .cyan)
                stat("点赞", ccwCount(creation.likeCount), "heart.fill", .pink)
                stat("收藏", ccwCount(creation.favoriteCount), "bookmark.fill", .yellow)
                stat("评论", ccwCount(commentTotal), "bubble.left.fill", .green)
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
                    Button {
                        activeTagName = t
                    } label: {
                        Text("#" + t)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.cyan.opacity(0.9))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .glassEffect(.regular, in: .capsule)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .navigationDestination(item: $activeTagName) { tag in
            TagCreationsView(tag: tag)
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

    // MARK: 评论区

    private var commentsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("评论 \(commentTotal)", systemImage: "bubble.left.and.bubble.right.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                if commentsLoading { ProgressView().tint(.yellow) }
            }
            if let e = commentsError {
                Text(e).font(.caption).foregroundStyle(.orange)
            }
            if !community.hasToken {
                Text("登录后可查看和发表评论")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.55))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .glassEffect(.regular, in: .rect(cornerRadius: 20))
            } else if comments.isEmpty && !commentsLoading {
                Text("还没有评论，来抢沙发")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.55))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .glassEffect(.regular, in: .rect(cornerRadius: 20))
            } else {
                ForEach(comments) { c in
                    commentRow(c, isReply: lenientIsReply(c))
                    if c.replyCount > 0 || repliesMap[c.id] != nil {
                        Button {
                            Task { await toggleReplies(c) }
                        } label: {
                            Text(expanded.contains(c.id) ? "收起回复" : "查看 \(c.replyCount) 条回复")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.cyan.opacity(0.9))
                                .padding(.leading, 44)
                        }
                        .buttonStyle(.plain)
                    }
                    if expanded.contains(c.id), let list = repliesMap[c.id] {
                        ForEach(list) { r in
                            commentRow(r, isReply: true)
                        }
                    }
                }
            }
        }
        .padding(.top, 6)
    }

    private func lenientIsReply(_ c: CCWComment) -> Bool {
        if let p = c.parentId, p != 0 { return true }
        return false
    }

    private func commentRow(_ c: CCWComment, isReply: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            AsyncImage(url: c.avatarURL) { phase in
                if let img = phase.image {
                    img.resizable().scaledToFill()
                } else {
                    Circle().fill(Color.white.opacity(0.15))
                }
            }
            .frame(width: isReply ? 28 : 36, height: isReply ? 28 : 36)
            .clipShape(Circle())
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(c.commenterName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                    Text(ccwDate(c.createdAt))
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.4))
                    Spacer(minLength: 0)
                }
                Text(c.content)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 16) {
                    Button {
                        Task { await toggleCommentLike(c) }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: c.liked ? "heart.fill" : "heart")
                                .foregroundStyle(c.liked ? .pink : .white.opacity(0.55))
                            Text(c.likeCount > 0 ? "\(c.likeCount)" : "赞")
                                .foregroundStyle(.white.opacity(0.55))
                        }
                        .font(.caption2)
                    }
                    .buttonStyle(.plain)
                    Button {
                        replyTarget = c
                        inputFocused = true
                    } label: {
                        Text("回复")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(isReply ? 10 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
        .padding(.leading, isReply ? 38 : 0)
    }

    private var commentInputBar: some View {
        VStack(spacing: 6) {
            if let target = replyTarget {
                HStack {
                    Text("回复 @\(target.commenterName)")
                        .font(.caption)
                        .foregroundStyle(.yellow)
                    Spacer()
                    Button("取消") { replyTarget = nil; inputFocused = false }
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            HStack(spacing: 8) {
                TextField(replyTarget == nil ? "写下你的评论…" : "回复 @\(replyTarget?.commenterName ?? "")", text: $commentText, axis: .vertical)
                    .focused($inputFocused)
                    .lineLimit(1...4)
                    .foregroundStyle(.white)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                Button {
                    Task { await sendComment() }
                } label: {
                    Image(systemName: sending ? "hourglass" : "paperplane.fill")
                        .font(.footnote.weight(.bold))
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.glassProminent)
                .tint(.yellow)
                .foregroundStyle(.black)
                .buttonBorderShape(.circle)
                .disabled(commentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || sending)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .glassEffect(.regular.tint(Color.white.opacity(0.06)), in: .rect(cornerRadius: 24))
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
    }
}

// MARK: - 按标签浏览作品

struct TagCreationsView: View {
    @EnvironmentObject var community: CommunityStore
    let tag: String
    @State private var items: [CCWCreation] = []
    @State private var loading = true
    @State private var error: String?
    @State private var selected: CCWCreation?

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ZStack {
            Backdrop()
            ScrollView {
                if loading {
                    ProgressView().tint(.yellow).frame(maxWidth: .infinity).padding(.top, 50)
                } else if let e = error, items.isEmpty {
                    Text(e).font(.footnote).foregroundStyle(.orange).padding(.top, 40)
                } else if items.isEmpty {
                    Text("这个标签下暂时没有作品").font(.subheadline).foregroundStyle(.white.opacity(0.55)).frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(items) { w in
                            Button { selected = w } label: { CreationCard(item: w) }
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                }
            }
        }
        .navigationTitle("#" + tag)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $selected) { item in CreationDetailView(initial: item) }
        .task { await load() }
    }

    private func load() async {
        loading = true; error = nil
        do {
            let q = ["page": "1", "perPage": "30", "sortField": "createdAt", "sortType": "DESC"]
            let body: [String: Any] = ["forEveryone": true, "tag": tag]
            let p: CCWPage<CCWCreation> = try await CCWAPI.call("/creation/search/page", query: q, body: body, token: community.token, as: CCWPage<CCWCreation>.self)
            items = p.data
        } catch {
            self.error = (error as? CCWError)?.errorDescription ?? error.localizedDescription
        }
        loading = false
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
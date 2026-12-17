import Foundation
import SwiftUI

// MARK: - 社区扩展模型（评论、创作者、通知）

struct CCWComment: Decodable, Identifiable {
    let id: Int
    let content: String
    let createdAt: Double?
    let likeCount: Int
    let liked: Bool
    let replyCount: Int
    let commenterName: String
    let commenterAvatar: String?
    let commenterOid: String?
    let replyToName: String?
    let topicId: Int?
    let parentId: Int?

    var avatarURL: URL? { ccwURL(commenterAvatar) }

    enum CodingKeys: String, CodingKey {
        case id, content, createdAt, likeCount, liked, replyCount, commenter, replyToId, topicId, parentId, receiver, replyTo
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = ccwFlexInt(c, .id) ?? 0
        content = (try? c.decode(String.self, forKey: .content)) ?? ""
        createdAt = try? c.decode(Double.self, forKey: .createdAt)
        likeCount = ccwFlexInt(c, .likeCount) ?? 0
        liked = (try? c.decode(Bool.self, forKey: .liked)) ?? false
        replyCount = ccwFlexInt(c, .replyCount) ?? 0
        topicId = ccwFlexInt(c, .topicId)
        parentId = ccwFlexInt(c, .parentId)
        var nm = "共创世界用户"
        var av: String?
        var oid: String?
        if let u = try? c.nestedContainer(keyedBy: UserKeys.self, forKey: .commenter) {
            nm = (try? u.decode(String.self, forKey: .name)) ?? nm
            av = try? u.decode(String.self, forKey: .avatar)
            oid = try? u.decode(String.self, forKey: .oid)
        }
        commenterName = nm
        commenterAvatar = av
        commenterOid = oid
        replyToName = nil
    }

    init(id: Int, content: String, createdAt: Double?, likeCount: Int, liked: Bool, replyCount: Int,
         commenterName: String, commenterAvatar: String?, commenterOid: String?, replyToName: String?,
         topicId: Int?, parentId: Int?) {
        self.id = id; self.content = content; self.createdAt = createdAt; self.likeCount = likeCount
        self.liked = liked; self.replyCount = replyCount; self.commenterName = commenterName
        self.commenterAvatar = commenterAvatar; self.commenterOid = commenterOid
        self.replyToName = replyToName; self.topicId = topicId; self.parentId = parentId
    }

    func withReplyCount(_ n: Int) -> CCWComment {
        CCWComment(id: id, content: content, createdAt: createdAt, likeCount: likeCount, liked: liked,
                   replyCount: n, commenterName: commenterName, commenterAvatar: commenterAvatar,
                   commenterOid: commenterOid, replyToName: replyToName, topicId: topicId, parentId: parentId)
    }

    func withLike(_ n: Int, _ likedValue: Bool) -> CCWComment {
        CCWComment(id: id, content: content, createdAt: createdAt, likeCount: n, liked: likedValue,
                   replyCount: replyCount, commenterName: commenterName, commenterAvatar: commenterAvatar,
                   commenterOid: commenterOid, replyToName: replyToName, topicId: topicId, parentId: parentId)
    }

    private enum UserKeys: String, CodingKey { case name, avatar, oid }
}

func ccwFlexInt<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K) -> Int? {
    if let n = try? c.decode(Int.self, forKey: key) { return n }
    if let s = try? c.decode(String.self, forKey: key) { return Int(s) }
    return nil
}

struct CCWUserCard: Decodable {
    let oid: String
    let name: String
    let avatar: String?
    let bio: String?
    let followingStatus: String?
    let creationCount: Int
    let followerCount: Int
    let followingCount: Int
    let likeCount: Int

    var avatarURL: URL? { ccwURL(avatar) }
    var isFollowing: Bool {
        guard let s = followingStatus else { return false }
        return s == "FOLLOWED" || s == "BOTH_FOLLOWED"
    }

    struct Envelope: Decodable { let user: CCWUserCard }

    enum CodingKeys: String, CodingKey { case oid, name, avatar, bio, followingStatus, statistics }
    enum StatKeys: String, CodingKey { case creationCount, followerCount, followingCount, likeCount }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        oid = (try? c.decode(String.self, forKey: .oid)) ?? ""
        name = (try? c.decode(String.self, forKey: .name)) ?? "共创世界用户"
        avatar = try? c.decode(String.self, forKey: .avatar)
        bio = try? c.decode(String.self, forKey: .bio)
        followingStatus = try? c.decode(String.self, forKey: .followingStatus)
        var cc = 0, fc = 0, fg = 0, lc = 0
        if let s = try? c.nestedContainer(keyedBy: StatKeys.self, forKey: .statistics) {
            cc = (try? s.decode(Int.self, forKey: .creationCount)) ?? 0
            fc = (try? s.decode(Int.self, forKey: .followerCount)) ?? 0
            fg = (try? s.decode(Int.self, forKey: .followingCount)) ?? 0
            lc = (try? s.decode(Int.self, forKey: .likeCount)) ?? 0
        }
        creationCount = cc; followerCount = fc; followingCount = fg; likeCount = lc
    }

    init(oid: String, name: String, avatar: String?, bio: String?, followingStatus: String?, creationCount: Int, followerCount: Int, followingCount: Int, likeCount: Int) {
        self.oid = oid; self.name = name; self.avatar = avatar; self.bio = bio
        self.followingStatus = followingStatus; self.creationCount = creationCount
        self.followerCount = followerCount; self.followingCount = followingCount; self.likeCount = likeCount
    }

    func withFollowing(_ f: Bool) -> CCWUserCard {
        CCWUserCard(oid: oid, name: name, avatar: avatar, bio: bio,
                    followingStatus: f ? "FOLLOWED" : "UNFOLLOWED", creationCount: creationCount,
                    followerCount: max(0, followerCount + ((f != isFollowing) ? (f ? 1 : -1) : 0)),
                    followingCount: followingCount, likeCount: likeCount)
    }
}

struct CCWUserSimple: Decodable, Identifiable {
    let oid: String
    let name: String
    let avatar: String?
    let bio: String?
    var id: String { oid }
    var avatarURL: URL? { ccwURL(avatar) }

    enum CodingKeys: String, CodingKey { case oid, name, avatar, bio, studentOid }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        oid = (try? c.decode(String.self, forKey: .oid)) ?? (try? c.decode(String.self, forKey: .studentOid)) ?? ""
        name = (try? c.decode(String.self, forKey: .name)) ?? "共创世界用户"
        avatar = try? c.decode(String.self, forKey: .avatar)
        bio = try? c.decode(String.self, forKey: .bio)
    }
}

struct CCWNotifySummary: Decodable {
    let totalUnread: Int
    let groups: [Group]
    struct Group: Decodable, Identifiable {
        let group: String
        let unreadCount: Int
        let preview: Preview?
        var id: String { group }
        struct Preview: Decodable {
            let text: String?
            let createdAt: String?
        }
    }
    enum CodingKeys: String, CodingKey { case totalUnread, groups }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        totalUnread = (try? c.decode(Int.self, forKey: .totalUnread)) ?? 0
        groups = (try? c.decode([Group].self, forKey: .groups)) ?? []
    }
}

struct CCWNotifyPage: Decodable {
    let items: [CCWNotifyItem]
    let hasMore: Bool
    let nextCursor: String?
    let readToken: String?
    enum CodingKeys: String, CodingKey { case items, hasMore, nextCursor, readToken }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        items = (try? c.decode([CCWNotifyItem].self, forKey: .items)) ?? []
        hasMore = (try? c.decode(Bool.self, forKey: .hasMore)) ?? false
        nextCursor = try? c.decode(String.self, forKey: .nextCursor)
        readToken = try? c.decode(String.self, forKey: .readToken)
    }
}

struct CCWNotifyItem: Decodable, Identifiable {
    let id: String
    let title: String
    let message: String
    let createdAt: String
    let readState: String
    let group: String
    let senderName: String?
    let subjectOid: String?
    let contentCategory: String

    var isUnread: Bool { readState == "UNREAD" }

    enum CodingKeys: String, CodingKey {
        case id, title, message, createdAt, readState, group, senderName, subjectOid, contentCategory, content, senderOid
    }
    enum ContentKeys: String, CodingKey { case message, comments, sender }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let s = try? c.decode(String.self, forKey: .id) { id = s } else { id = String((try? c.decode(Int.self, forKey: .id)) ?? 0) }
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        var msg = (try? c.decode(String.self, forKey: .message)) ?? ""
        if let content = try? c.nestedContainer(keyedBy: ContentKeys.self, forKey: .content) {
            if msg.isEmpty { msg = (try? content.decode(String.self, forKey: .message)) ?? "" }
            if msg.isEmpty { msg = (try? content.decode(String.self, forKey: .comments)) ?? "" }
        }
        message = msg
        createdAt = (try? c.decode(String.self, forKey: .createdAt)) ?? ""
        readState = (try? c.decode(String.self, forKey: .readState)) ?? "READ"
        group = (try? c.decode(String.self, forKey: .group)) ?? ""
        senderName = try? c.decode(String.self, forKey: .senderName)
        subjectOid = try? c.decode(String.self, forKey: .subjectOid)
        contentCategory = (try? c.decode(String.self, forKey: .contentCategory)) ?? ""
    }
}

// MARK: - 互动接口

extension CommunityStore {
    static let reactions: [(String, String)] = [
        ("LIKE", "👍"), ("HEART", "❤️"), ("SMILE", "😄"), ("SIX", "🤙"),
        ("HANDSHAKE", "🤝"), ("FLOWER", "🌹"), ("WATERMELON", "🍉")
    ]

    static func reactionEmoji(_ action: String?) -> String {
        guard let action else { return "🤍" }
        return reactions.first(where: { $0.0 == action })?.1 ?? "❤️"
    }

    /// 作品点赞状态（当前账号给该作品点的表情）
    func likeDetail(creationOid: String) async -> String? {
        guard hasToken else { return nil }
        guard let any = try? await CCWAPI.raw("/creation/like/detail", body: ["creationOid": creationOid], token: token) else { return nil }
        if let d = any as? [String: Any], let a = d["action"] as? String, !a.isEmpty { return a }
        return nil
    }

    func like(creationOid: String, action: String) async throws {
        _ = try await CCWAPI.raw("/creation_stats/like", body: ["oid": creationOid, "action": action], token: token)
    }

    func favoriteDetail(creationOid: String) async -> Bool {
        guard hasToken else { return false }
        guard let any = try? await CCWAPI.raw("/creation_favorite/detail", body: ["creationOid": creationOid], token: token) else { return false }
        if any is NSNull { return false }
        if let b = any as? Bool { return b }
        if let d = any as? [String: Any] { return !d.isEmpty }
        return false
    }

    func setFavorite(creationOid: String, favorite: Bool) async throws {
        let path = favorite ? "/creation_favorite/favorite" : "/creation_favorite/unfavorite"
        _ = try await CCWAPI.raw(path, body: ["creationOid": creationOid], token: token)
    }

    func setFollowing(userOid: String, follow: Bool) async throws {
        let path = follow ? "/study-community/following/follow" : "/study-community/following/unfollow"
        _ = try await CCWAPI.raw(path, body: ["followingOid": userOid], token: token)
    }

    func view(creationOid: String) async {
        guard hasToken else { return }
        _ = try? await CCWAPI.raw("/creation_stats/view", body: ["oid": creationOid, "inviteCode": ""], token: token)
    }

    func comments(creationOid: String, page: Int = 1, perPage: Int = 20) async throws -> CCWPage<CCWComment> {
        let q = ["page": "\(page)", "perPage": "\(perPage)", "sortField": "createdAt", "sortType": "DESC"]
        let body: [String: Any] = ["sectionType": "COMMENT", "subjectOid": creationOid, "subjectType": "CREATION"]
        return try await CCWAPI.call("/comment/page_by_topic", query: q, body: body, token: token, as: CCWPage<CCWComment>.self)
    }

    func replies(topicId: Int, parentId: Int, page: Int = 1, perPage: Int = 50) async throws -> CCWPage<CCWComment> {
        let q = ["page": "\(page)", "perPage": "\(perPage)", "sortField": "createdAt", "sortType": "ASC"]
        let body: [String: Any] = ["topicId": topicId, "parentId": parentId, "statuses": ["PUBLISHED", "FOLDED"]]
        return try await CCWAPI.call("/comment/page", query: q, body: body, token: token, as: CCWPage<CCWComment>.self)
    }

    @discardableResult
    func postComment(creationOid: String, content: String) async throws -> CCWComment {
        let body: [String: Any] = [
            "content": content,
            "sectionType": "COMMENT",
            "topic": ["subjectOid": creationOid, "subjectType": "CREATION"]
        ]
        let any = try await CCWAPI.raw("/comment/create", body: body, token: token)
        if let c = try? CCWAPI.decode(CCWComment.self, from: any) { return c }
        // 有些返回不带 commenter，退化成刷新列表
        return CCWComment(id: 0, content: content, createdAt: Date().timeIntervalSince1970 * 1000,
                          likeCount: 0, liked: false, replyCount: 0,
                          commenterName: me?.name ?? "我", commenterAvatar: me?.avatar, commenterOid: me?.oid,
                          replyToName: nil, topicId: nil, parentId: nil)
    }

    @discardableResult
    func replyComment(commentId: Int, content: String) async throws -> CCWComment {
        let any = try await CCWAPI.raw("/comment/reply", body: ["content": content, "replyToId": "\(commentId)"], token: token)
        if let c = try? CCWAPI.decode(CCWComment.self, from: any) { return c }
        return CCWComment(id: 0, content: content, createdAt: Date().timeIntervalSince1970 * 1000,
                          likeCount: 0, liked: false, replyCount: 0,
                          commenterName: me?.name ?? "我", commenterAvatar: me?.avatar, commenterOid: me?.oid,
                          replyToName: nil, topicId: nil, parentId: commentId)
    }

    func setCommentLike(commentId: Int, like: Bool) async throws {
        let path = like ? "/comment/like_record/create" : "/comment/like_record/delete"
        _ = try await CCWAPI.raw(path, body: ["commentId": commentId], token: token)
    }

    func userCard(oid: String) async throws -> CCWUserCard {
        let env: CCWUserCard.Envelope = try await CCWAPI.call("/user-card/detail", body: ["oid": oid], token: token, as: CCWUserCard.Envelope.self)
        return env.user
    }

    func creationsByStudent(oid: String, page: Int = 1, perPage: Int = 20) async throws -> CCWPage<CCWCreation> {
        let q = ["page": "\(page)", "perPage": "\(perPage)", "sortField": "createdAt", "sortType": "DESC"]
        return try await CCWAPI.call("/creation/page_by_student", query: q, body: ["studentOids": [oid]], token: token, as: CCWPage<CCWCreation>.self)
    }

    func myFavorites(page: Int = 1, perPage: Int = 20) async throws -> CCWPage<CCWCreation> {
        if me == nil { _ = await verify() }
        let q = ["page": "\(page)", "perPage": "\(perPage)", "sortField": "createdAt", "sortType": "DESC"]
        var body: [String: Any] = [:]
        if let oid = me?.oid, !oid.isEmpty { body["studentOid"] = oid }
        return try await CCWAPI.call("/creation_favorite/page", query: q, body: body, token: token, as: CCWPage<CCWCreation>.self)
    }

    func myFollowing(page: Int = 1, perPage: Int = 20) async throws -> CCWPage<CCWUserSimple> {
        if me == nil { _ = await verify() }
        let q = ["page": "\(page)", "perPage": "\(perPage)", "sortField": "createdAt", "sortType": "DESC"]
        let body: [String: Any] = ["studentOid": me?.oid ?? ""]
        return try await CCWAPI.call("/student/following/page", query: q, body: body, token: token, as: CCWPage<CCWUserSimple>.self)
    }

    func notificationSummary() async throws -> CCWNotifySummary {
        try await CCWAPI.call("/notification/v3/summary", body: ["includePreview": true], token: token, as: CCWNotifySummary.self)
    }

    func notifications(group: String, cursor: String? = nil, pageSize: Int = 20) async throws -> CCWNotifyPage {
        var body: [String: Any] = ["group": group, "filter": "ALL", "pageSize": min(pageSize, 20)]
        body["cursor"] = cursor ?? NSNull()
        return try await CCWAPI.call("/notification/v3/page", body: body, token: token, as: CCWNotifyPage.self)
    }

    func markAllRead(readToken: String) async throws {
        _ = try await CCWAPI.raw("/notification/v3/mark_read", body: ["group": "ALL", "readToken": readToken], token: token)
    }
}

// MARK: - 创作者主页

struct CreatorView: View {
    @EnvironmentObject var community: CommunityStore
    let oid: String
    @State private var card: CCWUserCard?
    @State private var works: [CCWCreation] = []
    @State private var loading = true
    @State private var error: String?
    @State private var selected: CCWCreation?
    @State private var followBusy = false

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ZStack {
            Backdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let c = card { profile(c) }
                    if loading && works.isEmpty {
                        ProgressView().tint(.yellow).frame(maxWidth: .infinity).padding(.top, 40)
                    } else if let e = error, works.isEmpty {
                        Text(e).font(.footnote).foregroundStyle(.orange).frame(maxWidth: .infinity).padding(.top, 30)
                    } else if works.isEmpty {
                        Text("还没有公开作品").font(.footnote).foregroundStyle(.white.opacity(0.55)).frame(maxWidth: .infinity).padding(.top, 30)
                    } else {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(works) { w in
                                Button { selected = w } label: { CreationCard(item: w) }
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 110)
                .padding(.top, 8)
            }
        }
        .navigationTitle(card?.name ?? "创作者")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $selected) { item in
            CreationDetailView(initial: item)
        }
        .task { await load() }
    }

    private func profile(_ c: CCWUserCard) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                AsyncImage(url: c.avatarURL) { phase in
                    if let img = phase.image { img.resizable().scaledToFill() } else { Circle().fill(Color.white.opacity(0.15)) }
                }
                .frame(width: 64, height: 64)
                .clipShape(Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text(c.name).font(.title3.weight(.bold)).foregroundStyle(.white)
                    if let bio = c.bio, !bio.isEmpty {
                        Text(bio).font(.caption).foregroundStyle(.white.opacity(0.62)).lineLimit(3)
                    }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                stat("\(c.creationCount)", "作品")
                stat("\(c.followerCount)", "粉丝")
                stat("\(c.followingCount)", "关注")
                stat(ccwCount(c.likeCount), "获赞")
            }
            if community.me?.oid != c.oid {
                Button {
                    Task { await toggleFollow(c) }
                } label: {
                    Label(c.isFollowing ? "已关注" : "关注", systemImage: c.isFollowing ? "checkmark" : "plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.glass)
                .disabled(followBusy)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
    }

    private func stat(_ v: String, _ t: String) -> some View {
        VStack(spacing: 3) {
            Text(v).font(.subheadline.weight(.bold)).foregroundStyle(.white)
            Text(t).font(.caption2).foregroundStyle(.white.opacity(0.55))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
    }

    private func toggleFollow(_ c: CCWUserCard) async {
        followBusy = true
        defer { followBusy = false }
        do {
            try await community.setFollowing(userOid: c.oid, follow: !c.isFollowing)
            card = c.withFollowing(!c.isFollowing)
        } catch {
            self.error = (error as? CCWError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func load() async {
        loading = true; error = nil
        do {
            async let cardTask = community.userCard(oid: oid)
            async let worksTask = community.creationsByStudent(oid: oid, page: 1)
            card = try await cardTask
            works = try await worksTask.data
        } catch {
            self.error = (error as? CCWError)?.errorDescription ?? error.localizedDescription
        }
        loading = false
    }
}

// MARK: - 我的收藏 / 我的关注

struct FavoritesView: View {
    @EnvironmentObject var community: CommunityStore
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
                    Text("还没有收藏作品").font(.subheadline).foregroundStyle(.white.opacity(0.55)).frame(maxWidth: .infinity).padding(.top, 60)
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
        .navigationTitle("我的收藏")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $selected) { item in CreationDetailView(initial: item) }
        .task {
            loading = true
            do { items = try await community.myFavorites(page: 1).data }
            catch { self.error = (error as? CCWError)?.errorDescription ?? error.localizedDescription }
            loading = false
        }
    }
}

struct FollowingView: View {
    @EnvironmentObject var community: CommunityStore
    @State private var users: [CCWUserSimple] = []
    @State private var loading = true
    @State private var error: String?
    @State private var selectedOid: String?

    var body: some View {
        ZStack {
            Backdrop()
            ScrollView {
                VStack(spacing: 10) {
                    if loading {
                        ProgressView().tint(.yellow).padding(.top, 50)
                    } else if let e = error, users.isEmpty {
                        Text(e).font(.footnote).foregroundStyle(.orange).padding(.top, 40)
                    } else if users.isEmpty {
                        Text("还没有关注任何人").font(.subheadline).foregroundStyle(.white.opacity(0.55)).padding(.top, 60)
                    } else {
                        ForEach(users) { u in
                            Button { selectedOid = u.oid } label: {
                                HStack(spacing: 12) {
                                    AsyncImage(url: u.avatarURL) { phase in
                                        if let img = phase.image { img.resizable().scaledToFill() } else { Circle().fill(Color.white.opacity(0.15)) }
                                    }
                                    .frame(width: 46, height: 46)
                                    .clipShape(Circle())
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(u.name).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                                        if let b = u.bio, !b.isEmpty {
                                            Text(b).font(.caption2).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                                        }
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.white.opacity(0.4))
                                }
                                .padding(12)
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
        .navigationTitle("我的关注")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $selectedOid) { oid in CreatorView(oid: oid) }
        .task {
            loading = true
            do { users = try await community.myFollowing(page: 1).data }
            catch { self.error = (error as? CCWError)?.errorDescription ?? error.localizedDescription }
            loading = false
        }
    }
}

// MARK: - 消息通知

struct NotificationsView: View {
    @EnvironmentObject var community: CommunityStore
    @Environment(\.dismiss) private var dismiss
    @State private var summary: CCWNotifySummary?
    @State private var items: [CCWNotifyItem] = []
    @State private var group = "CONTENT_INTERACTION"
    @State private var cursor: String?
    @State private var hasMore = false
    @State private var readToken: String?
    @State private var loading = true
    @State private var error: String?

    private let groups: [(String, String)] = [
        ("CONTENT_INTERACTION", "互动"), ("REPLY", "回复"), ("FRIEND_SHARE", "分享"),
        ("COMMUNITY", "社区"), ("SYSTEM", "系统")
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                Backdrop()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Picker("分组", selection: $group) {
                            ForEach(groups, id: \.0) { g in Text(g.1).tag(g.0) }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: group) { _, _ in Task { await load(reset: true) } }

                        if let s = summary, s.totalUnread > 0, let t = readToken {
                            Button {
                                Task {
                                    try? await community.markAllRead(readToken: t)
                                    await load(reset: true)
                                    await refreshSummary()
                                }
                            } label: {
                                Label("全部标为已读（\(s.totalUnread)）", systemImage: "envelope.open")
                                    .font(.footnote.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 3)
                            }
                            .buttonStyle(.glass)
                        }

                        if loading && items.isEmpty {
                            ProgressView().tint(.yellow).frame(maxWidth: .infinity).padding(.top, 40)
                        } else if let e = error, items.isEmpty {
                            Text(e).font(.footnote).foregroundStyle(.orange).padding(.top, 30)
                        } else if items.isEmpty {
                            Text("暂时没有消息").font(.subheadline).foregroundStyle(.white.opacity(0.55)).frame(maxWidth: .infinity).padding(.top, 50)
                        } else {
                            ForEach(items) { item in row(item) }
                            if hasMore {
                                Button {
                                    Task { await load(reset: false) }
                                } label: {
                                    Text("加载更多").font(.footnote.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 4)
                                }
                                .buttonStyle(.glass)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 30)
                }
            }
            .navigationTitle("消息")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
        }
        .task {
            await refreshSummary()
            await load(reset: true)
        }
    }

    private func refreshSummary() async {
        summary = try? await community.notificationSummary()
    }

    private func row(_ item: CCWNotifyItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                if item.isUnread {
                    Circle().fill(Color.yellow).frame(width: 8, height: 8)
                }
                Text(item.title.isEmpty ? categoryTitle(item.contentCategory) : item.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
                Text(item.createdAt.prefix(16).replacingOccurrences(of: "T", with: " "))
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.45))
            }
            if !item.message.isEmpty {
                Text(item.message).font(.footnote).foregroundStyle(.white.opacity(0.72)).lineLimit(3)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
    }

    private func categoryTitle(_ c: String) -> String {
        switch c {
        case "CREATION_LIKED": return "有人赞了你的作品"
        case "CREATION_FAVORITE": return "有人收藏了你的作品"
        case "CREATION_COMMENTED": return "有人评论了你的作品"
        case "CREATION_COMMENT_REPLIED": return "有人回复了你的评论"
        case "FOLLOWED": return "有新粉丝关注你"
        case "CREATION_AUDIT_PASSED": return "作品审核通过"
        case "CREATION_BANNED": return "作品未通过审核"
        default: return "通知"
        }
    }

    private func load(reset: Bool) async {
        if reset { loading = true; items = []; cursor = nil }
        error = nil
        do {
            let page = try await community.notifications(group: group, cursor: reset ? nil : cursor)
            items = reset ? page.items : items + page.items
            cursor = page.nextCursor
            hasMore = page.hasMore
            if let t = page.readToken { readToken = t }
        } catch {
            self.error = (error as? CCWError)?.errorDescription ?? error.localizedDescription
        }
        loading = false
    }
}
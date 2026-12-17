import Foundation
import SwiftUI

// 共创世界（CCW）社区接口客户端。
// 接口来自 CCW 网页版实际调用的 https://community-web.ccw.site：
// 全部为 POST JSON，登录令牌放在请求头 token 里（与 ccw.site 的 cookie token 相同）。
// 成功返回 {status:200, body:...}，失败返回 {status:4xx, code, msg}。

enum CCWError: LocalizedError {
    case noToken
    case tokenExpired
    case server(String)
    case network(String)
    case decode(String)

    var errorDescription: String? {
        switch self {
        case .noToken: return "还没有登录共创世界账号"
        case .tokenExpired: return "登录已过期，请重新登录"
        case .server(let m): return m
        case .network(let m): return "网络错误：\(m)"
        case .decode(let m): return "数据解析失败：\(m)"
        }
    }
}

struct CCWTag: Decodable, Identifiable {
    let title: String
    let code: String
    var id: String { code }

    enum CodingKeys: String, CodingKey { case title, code }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        code = (try? c.decode(String.self, forKey: .code)) ?? ""
    }
}

struct CCWStudent: Decodable {
    let oid: String?
    let name: String?
    let avatar: String?
    let bio: String?
    let creationCount: Int?
    let likeCount: Int?
    let followerCount: Int?

    enum CodingKeys: String, CodingKey { case oid, name, avatar, bio, creationCount, likeCount, followerCount }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        oid = try? c.decode(String.self, forKey: .oid)
        name = try? c.decode(String.self, forKey: .name)
        avatar = try? c.decode(String.self, forKey: .avatar)
        bio = try? c.decode(String.self, forKey: .bio)
        creationCount = try? c.decode(Int.self, forKey: .creationCount)
        likeCount = try? c.decode(Int.self, forKey: .likeCount)
        followerCount = try? c.decode(Int.self, forKey: .followerCount)
    }
}

struct CCWCreation: Decodable, Identifiable, Hashable {
    let oid: String
    let title: String
    let desc: String
    let cover: String?
    let authorName: String
    let authorAvatar: String?
    let authorOid: String?
    let authorBio: String?
    let likeCount: Int
    let viewCount: Int
    let favoriteCount: Int
    let commentCount: Int
    let tags: [String]
    let createdAt: Double?
    let projectLink: String?
    let screenMode: String?
    let authorFollowing: String?

    var id: String { oid }
    var coverURL: URL? { ccwURL(cover) }
    var avatarURL: URL? { ccwURL(authorAvatar) }
    var playURL: URL? { URL(string: "https://www.ccw.site/detail/\(oid)") }

    enum CodingKeys: String, CodingKey {
        case oid, title, description, featuredCoverLink, latestCoverLink, creationRelease
        case student, likeCount, viewCount, favoriteCount, commentCount, tags, createdAt, screenMode
    }
    struct FollowKeys: CodingKey {
        var stringValue: String
        var intValue: Int?
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { return nil }
    }
    struct ReleaseKeys: CodingKey {
        var stringValue: String
        var intValue: Int?
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { return nil }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        oid = (try? c.decode(String.self, forKey: .oid)) ?? ""
        title = (try? c.decode(String.self, forKey: .title)) ?? "未命名作品"
        likeCount = (try? c.decode(Int.self, forKey: .likeCount)) ?? 0
        viewCount = (try? c.decode(Int.self, forKey: .viewCount)) ?? 0
        favoriteCount = (try? c.decode(Int.self, forKey: .favoriteCount)) ?? 0
        commentCount = (try? c.decode(Int.self, forKey: .commentCount)) ?? 0
        tags = (try? c.decode([String].self, forKey: .tags)) ?? []
        createdAt = try? c.decode(Double.self, forKey: .createdAt)
        screenMode = try? c.decode(String.self, forKey: .screenMode)
        var followStatus: String?
        if let s2 = try? c.nestedContainer(keyedBy: FollowKeys.self, forKey: .student) {
            followStatus = try? s2.decode(String.self, forKey: FollowKeys(stringValue: "followingStatus")!)
        }
        authorFollowing = followStatus

        var descText = (try? c.decode(String.self, forKey: .description)) ?? ""
        var releaseCover: String?
        var releaseLink: String?
        var releaseDesc: String?
        if let r = try? c.nestedContainer(keyedBy: ReleaseKeys.self, forKey: .creationRelease) {
            let k1 = ReleaseKeys(stringValue: "coverLink")!
            let k2 = ReleaseKeys(stringValue: "projectLink")!
            let k3 = ReleaseKeys(stringValue: "description")!
            releaseCover = try? r.decode(String.self, forKey: k1)
            releaseLink = try? r.decode(String.self, forKey: k2)
            releaseDesc = try? r.decode(String.self, forKey: k3)
        }
        if descText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { descText = releaseDesc ?? "" }
        desc = descText
        projectLink = releaseLink

        let featured = (try? c.decode(String.self, forKey: .featuredCoverLink)) ?? ""
        let latest = (try? c.decode(String.self, forKey: .latestCoverLink)) ?? ""
        if !featured.isEmpty { cover = featured }
        else if !latest.isEmpty { cover = latest }
        else if let rc = releaseCover, !rc.isEmpty { cover = rc }
        else { cover = nil }

        if let s = try? c.decode(CCWStudent.self, forKey: .student) {
            authorName = (s.name?.isEmpty == false) ? s.name! : "共创世界用户"
            authorAvatar = s.avatar
            authorOid = s.oid
            authorBio = s.bio
        } else {
            authorName = "共创世界用户"
            authorAvatar = nil
            authorOid = nil
            authorBio = nil
        }
    }

    func withFavorite(_ n: Int) -> CCWCreation {
        CCWCreation(oid: oid, title: title, desc: desc, cover: cover, authorName: authorName,
                    authorAvatar: authorAvatar, authorOid: authorOid, authorBio: authorBio,
                    likeCount: likeCount, viewCount: viewCount, favoriteCount: n,
                    commentCount: commentCount, tags: tags, createdAt: createdAt,
                    projectLink: projectLink, screenMode: screenMode, authorFollowing: authorFollowing)
    }

    func withCommentCount(_ n: Int) -> CCWCreation {
        CCWCreation(oid: oid, title: title, desc: desc, cover: cover, authorName: authorName,
                    authorAvatar: authorAvatar, authorOid: authorOid, authorBio: authorBio,
                    likeCount: likeCount, viewCount: viewCount, favoriteCount: favoriteCount,
                    commentCount: n, tags: tags, createdAt: createdAt,
                    projectLink: projectLink, screenMode: screenMode, authorFollowing: authorFollowing)
    }

    /// 本地即时修改点赞数用（详情页展示用副本）
    func withLike(_ n: Int) -> CCWCreation {
        CCWCreation(oid: oid, title: title, desc: desc, cover: cover, authorName: authorName,
                    authorAvatar: authorAvatar, authorOid: authorOid, authorBio: authorBio,
                    likeCount: n, viewCount: viewCount, favoriteCount: favoriteCount,
                    commentCount: commentCount, tags: tags, createdAt: createdAt,
                    projectLink: projectLink, screenMode: screenMode, authorFollowing: authorFollowing)
    }

    init(oid: String, title: String, desc: String, cover: String?, authorName: String,
         authorAvatar: String?, authorOid: String?, authorBio: String?, likeCount: Int,
         viewCount: Int, favoriteCount: Int, commentCount: Int, tags: [String],
         createdAt: Double?, projectLink: String?, screenMode: String?, authorFollowing: String? = nil) {
        self.oid = oid; self.title = title; self.desc = desc; self.cover = cover
        self.authorName = authorName; self.authorAvatar = authorAvatar; self.authorOid = authorOid
        self.authorBio = authorBio; self.likeCount = likeCount; self.viewCount = viewCount
        self.favoriteCount = favoriteCount; self.commentCount = commentCount; self.tags = tags
        self.createdAt = createdAt; self.projectLink = projectLink; self.screenMode = screenMode
        self.authorFollowing = authorFollowing
    }
}

struct CCWPage<T: Decodable>: Decodable {
    let data: [T]
    let totalPages: Int?
    let totalNum: Int?
    let page: Int?
}

func ccwURL(_ raw: String?) -> URL? {
    guard var v = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty else { return nil }
    if v.hasPrefix("//") { v = "https:" + v }
    if v.lowercased().hasPrefix("http") { return URL(string: v) }
    if v.hasPrefix("/") { return URL(string: "https://m.ccw.site" + v) }
    return URL(string: "https://m.ccw.site/" + v)
}

struct CCWAPI {
    static let base = "https://community-web.ccw.site"

    static func raw(_ path: String, query: [String: String] = [:], body: [String: Any] = [:], token: String) async throws -> Any {
        let t = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { throw CCWError.noToken }
        var comps = URLComponents(string: base + path)
        if !query.isEmpty {
            comps?.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = comps?.url else { throw CCWError.network("地址无效") }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(t, forHTTPHeaderField: "token")
        req.setValue("https://www.ccw.site", forHTTPHeaderField: "Origin")
        req.setValue("https://www.ccw.site/", forHTTPHeaderField: "Referer")
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        req.httpBody = try JSONSerialization.data(withJSONObject: body.isEmpty ? [String: Any]() : body)
        let data: Data
        let resp: URLResponse
        do {
            (data, resp) = try await URLSession.shared.data(for: req)
        } catch {
            throw CCWError.network(error.localizedDescription)
        }
        _ = resp
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CCWError.decode(String(decoding: data.prefix(120), as: UTF8.self))
        }
        let status = (obj["status"] as? NSNumber)?.intValue ?? (obj["status"] as? String).flatMap { Int($0) } ?? 0
        if status != 200 {
            let code = String(describing: obj["code"] ?? "")
            let msg = (obj["msg"] as? String) ?? "请求失败（status \(status)）"
            if code == "1092401" || status == 401 { throw CCWError.tokenExpired }
            throw CCWError.server(msg)
        }
        return obj["body"] ?? NSNull()
    }

    static func decode<T: Decodable>(_ type: T.Type, from any: Any) throws -> T {
        guard JSONSerialization.isValidJSONObject(any) || any is [Any] else {
            throw CCWError.decode("返回内容为空")
        }
        do {
            let d = try JSONSerialization.data(withJSONObject: any, options: [.fragmentsAllowed])
            return try JSONDecoder().decode(T.self, from: d)
        } catch {
            throw CCWError.decode(error.localizedDescription)
        }
    }

    static func call<T: Decodable>(_ path: String, query: [String: String] = [:], body: [String: Any] = [:], token: String, as type: T.Type) async throws -> T {
        let any = try await raw(path, query: query, body: body, token: token)
        return try decode(type, from: any)
    }
}

enum FeedSource: String, CaseIterable, Identifiable {
    case recommend, excellent, potential, popular, latest
    var id: String { rawValue }
    var title: String {
        switch self {
        case .recommend: return "推荐"
        case .excellent: return "精选"
        case .potential: return "潜力"
        case .popular: return "热门"
        case .latest: return "最新"
        }
    }
}

@MainActor
final class CommunityStore: ObservableObject {
    @Published var token: String { didSet { UserDefaults.standard.set(token, forKey: "ccwToken") } }
    @Published var me: CCWStudent?
    @Published var feed: [CCWCreation] = []
    @Published var tags: [CCWTag] = []
    @Published var loading = false
    @Published var loadingMore = false
    @Published var error: String?
    @Published var source: FeedSource = .recommend
    @Published var query: String = ""
    @Published var activeTag: String?
    @Published var hasMore = false
    @Published var loggedIn = false

    private var page = 1
    private var totalPages = 1

    init() {
        token = UserDefaults.standard.string(forKey: "ccwToken") ?? ""
    }

    var hasToken: Bool { !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func setToken(_ t: String) {
        token = t.trimmingCharacters(in: .whitespacesAndNewlines)
        error = nil
        loggedIn = false
        feed = []
    }

    func logout() {
        token = ""
        me = nil
        loggedIn = false
        feed = []
        error = nil
    }

    /// 校验当前令牌，返回昵称
    func verify() async -> Bool {
        guard hasToken else { error = CCWError.noToken.localizedDescription; return false }
        loading = true; error = nil
        defer { loading = false }
        do {
            let fields = ["name", "avatar", "bio", "creationCount", "likeCount", "followerCount"]
            let s: CCWStudent = try await CCWAPI.call("/students/self/detail",
                body: ["fields": fields, "needExtraInfo": false, "needGrade": false],
                token: token, as: CCWStudent.self)
            me = s
            loggedIn = true
            return true
        } catch {
            self.error = (error as? CCWError)?.errorDescription ?? error.localizedDescription
            loggedIn = false
            return false
        }
    }

    func loadTags() async {
        guard hasToken else { return }
        if let list = try? await CCWAPI.call("/creation/tag/list", body: ["visibility": "PUBLIC"], token: token, as: [CCWTag].self) {
            tags = list.filter { !$0.title.isEmpty && !$0.code.isEmpty }
        }
    }

    func reload() async {
        guard hasToken else { error = CCWError.noToken.localizedDescription; return }
        loading = true; error = nil
        page = 1
        do {
            let (items, total) = try await fetch(page: 1)
            feed = items
            if let total { totalPages = total } else { totalPages = 1 }
            hasMore = 1 < totalPages
            if !loggedIn { _ = await verify() }
        } catch {
            self.error = (error as? CCWError)?.errorDescription ?? error.localizedDescription
            feed = []
        }
        loading = false
    }

    func loadMore() async {
        guard hasToken, !loading, !loadingMore, hasMore else { return }
        loadingMore = true
        defer { loadingMore = false }
        do {
            let next = page + 1
            let (items, total) = try await fetch(page: next)
            page = next
            if let total { totalPages = total }
            hasMore = page < totalPages
            let existing = Set(feed.map { $0.oid })
            feed.append(contentsOf: items.filter { !existing.contains($0.oid) })
        } catch {
            self.error = (error as? CCWError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func fetch(page: Int) async throws -> ([CCWCreation], Int?) {
        let kw = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let tag = activeTag ?? ""

        // 搜索 / 标签 / 热门 / 最新都走 /creation/search/page
        if !kw.isEmpty || !tag.isEmpty || source == .popular || source == .latest {
            let sortField: String
            switch source {
            case .popular: sortField = "viewCount"
            case .latest: sortField = "createdAt"
            default: sortField = kw.isEmpty ? "createdAt" : "likeCount"
            }
            var body: [String: Any] = ["forEveryone": true]
            if !kw.isEmpty { body["keyword"] = kw }
            if !tag.isEmpty { body["tag"] = tag }
            let q = ["page": "\(page)", "perPage": "20", "sortField": sortField, "sortType": "DESC"]
            let pageRes: CCWPage<CCWCreation> = try await CCWAPI.call("/creation/search/page", query: q, body: body, token: token, as: CCWPage<CCWCreation>.self)
            return (pageRes.data, pageRes.totalPages)
        }

        if source == .recommend {
            let q = ["page": "\(page)", "perPage": "20", "sortField": "createdAt", "sortType": "DESC"]
            let any = try await CCWAPI.raw("/creation/recommend", query: q, body: ["num": 20, "subjectType": "POTENTIAL"], token: token)
            if let p = try? CCWAPI.decode(CCWPage<CCWCreation>.self, from: any) {
                return (p.data, p.totalPages ?? 1)
            }
            if let arr = try? CCWAPI.decode([CCWCreation].self, from: any) {
                return (arr, 1)
            }
            throw CCWError.decode("推荐列表格式不符")
        }

        // 精选 / 潜力：一次返回固定数量
        let path = source == .excellent ? "/creation/excellent/list" : "/creation/potential/list"
        let arr: [CCWCreation] = try await CCWAPI.call(path, body: ["num": 30], token: token, as: [CCWCreation].self)
        return (arr, 1)
    }

    func detail(oid: String) async throws -> CCWCreation {
        return try await CCWAPI.call("/creation/detail", body: ["oid": oid, "accessKey": "", "mode": ""], token: token, as: CCWCreation.self)
    }

    func myCreations() async throws -> [CCWCreation] {
        let q = ["page": "1", "perPage": "20", "sortField": "updatedAt", "sortType": "DESC"]
        let body: [String: Any] = ["statuses": ["PUBLISHED", "SUBMITTED", "REJECTED", "BANNED"], "ignoreTypicalProject": false]
        let p: CCWPage<CCWCreation> = try await CCWAPI.call("/creation/own/page", query: q, body: body, token: token, as: CCWPage<CCWCreation>.self)
        return p.data
    }
}

func ccwCount(_ n: Int) -> String {
    if n >= 10000 { return String(format: "%.1f万", Double(n) / 10000) }
    return "\(n)"
}

func ccwDate(_ ts: Double?) -> String {
    guard let ts else { return "" }
    let sec = ts > 1_000_000_000_000 ? ts / 1000 : ts
    let f = DateFormatter()
    f.locale = Locale(identifier: "zh_CN")
    f.dateFormat = "yyyy-MM-dd"
    return f.string(from: Date(timeIntervalSince1970: sec))
}
# Gandi 3 手机版（共创世界）· iOS 原生 App + CLI 桥

在 iPhone 上使用完整的 **Gandi 3（共创世界）** 编辑器，并通过局域网接入电脑上的 `gandi` CLI。

- **原生 iOS App（SwiftUI，iOS 26+）**：主页、作品、终端、设置全部是原生界面，适配 **Liquid Glass**（`glassEffect`、`GlassEffectContainer`、`.buttonStyle(.glass)`、`.tabBarMinimizeBehavior`）。只有编辑器画布本身是内置的 Gandi 3 Web 引擎（WKWebView + 本地 HTTP 服务，离线可用）。
- **完整编辑器**：由 GitHub Actions 拉取开源上游 [kukemc/gandi3](https://github.com/kukemc/gandi3)（MIT）现场编译：积木页、造型、音乐工作台、物理 / 光照 / 粒子 / 瓦片地图、动画状态机、调试器、AI 面板。
- **接入共创世界 CLI（`@kukemc/gandi-cli`）**：`bridge/` 里的零依赖 Node 小服务把「电脑本机 127.0.0.1:17396 的 gandi CLI hub」桥接给同一 Wi-Fi 下的手机，既能让手机上的编辑器连上 CLI（`gandi pull / push / run / state` 直接操作手机上的作品），也提供原生终端页远程执行 gandi 子命令。

## 目录

| 路径 | 作用 |
| --- | --- |
| `ios/` | 原生 SwiftUI App（XcodeGen 工程描述在 `ios/project.yml`） |
| `patch/apply-mobile.mjs` | 构建时给上游 Gandi 3 编辑器打的补丁：可注入的 CLI 桥模式（`window.__GANDI_MOBILE_BRIDGE__`）+ PWA 元数据 |
| `app/pwa/` | PWA 清单、Service Worker、图标（Pages 站点也会用到） |
| `bridge/gandi-mobile-bridge.mjs` | 局域网 CLI 桥（零依赖，Node ≥ 20） |
| `.github/workflows/build.yml` | 编译编辑器 → 部署 GitHub Pages → macOS 26 Runner 编译 iOS App → 发布未签名 IPA |

## 安装 iOS App

1. 打开 [Releases › ios-latest](https://github.com/Ipo207/gandi-mobile/releases/tag/ios-latest)，下载 `GandiMobile-unsigned.ipa`（或在 Actions 的 `GandiMobile-unsigned-ipa` artifact 里下载）。
2. App 未签名，需要用你自己的 Apple ID 自签：
   - 电脑上打开 **爱思助手** →「工具箱 › IPA签名」→ 添加 IPA → 用自己的 Apple ID 签名 → 安装到手机（手机需信任描述文件：设置 › 通用 › VPN与设备管理）；
   - 或使用 Sideloadly / AltStore。
   - 免费 Apple ID 签名 7 天过期，到期重新签名即可；自签 App 的本地数据会保留（应用商店以外的重签覆盖安装通常不丢 Documents/WebView 数据，建议重要作品及时导出 `.sb3`）。
3. 系统要求：iOS 26 及以上（Liquid Glass API）。

## 接入 gandi CLI

电脑上（以 Windows 为例，需 Node.js ≥ 20）：

```sh
npm install -g @kukemc/gandi-cli
gandi start                     # 启动本机 CLI hub（127.0.0.1:17396）
node bridge/gandi-mobile-bridge.mjs
```

桥启动后终端会打印：

- `手机打开编辑器： http://<电脑IP>:8787/`
- `手机 CLI 终端： http://<电脑IP>:8787/__console?token=...`（在原生 App 的「设置」里填桥地址和这个 token）

手机 App 里：

1. 设置 → 填「桥地址」（如 `http://192.168.1.10:8787`）和「控制台令牌」；
2. 打开「编辑器改从电脑桥加载」→ 主页「打开编辑器」；编辑器里 设置 → CLI → 连接 CLI → 在弹出的本机授权页确认一次；
3. 之后在电脑终端（或 App 的「终端」页）跑：

```sh
gandi up                        # 绑定手机上的编辑器/作品
gandi pull game                 # 把手机里的作品拉到本地
gandi run --frames 60
gandi view --output shot.png
```

> 手机与电脑需在同一 Wi-Fi。桥的作用是把本机 loopback 的 CLI hub 用同源反代方式暴露给手机页面，并保持 device hub 原有的 Host/Origin/一次性授权校验。

## 编辑器改了什么

上游代码只改 `packages/editor/src/agent/deviceConnection.ts` 与 `index.html`（补丁逐条精确匹配，上游改动会直接报错）。只有页面被注入了 `window.__GANDI_MOBILE_BRIDGE__`（由桥或 App 注入）时才启用桥模式，官方站点 / 桌面版行为不变：

- `DEVICE_HUB_URL` 支持运行时同源相对路径；
- `wsEndpoint` 额外接受 `<wsBase>/<port>` 这一种形状（端口仍校验）；
- 跳过非 loopback 来源拦截（信任由桥注入的标记保证）。

## 社区（CCW 社区接口）

App 新增原生「社区」标签页，直接接入 CCW 网页版所用的社区接口（`https://community-web.ccw.site`，全部 POST JSON，请求头 `token` 鉴权，响应 `{status:200, body}`）。接口路径与参数参照开源的 CCW 接口逆向文档 [open-ccw/ccw-api-api](https://github.com/open-ccw/ccw-api-api) 并用真实请求核对。

| 功能 | 接口 |
| --- | --- |
| 推荐 | `POST /creation/recommend?page=&perPage=&sortField=createdAt&sortType=DESC`，body `{num, subjectType:"POTENTIAL"}` |
| 精选 / 潜力 | `POST /creation/excellent/list`、`POST /creation/potential/list`，body `{num}` |
| 热门 / 最新 / 搜索 / 标签 | `POST /creation/search/page?page=&perPage=&sortField=viewCount\|createdAt\|likeCount&sortType=DESC`，body `{forEveryone:true, keyword?, tag?}` |
| 标签列表 | `POST /creation/tag/list`，body `{visibility:"PUBLIC"}` |
| 作品详情 | `POST /creation/detail`，body `{oid, accessKey:"", mode:""}` |
| 我的作品 | `POST /creation/own/page`，body `{statuses:[...], ignoreTypicalProject:false}` |
| 当前用户 | `POST /students/self/detail`，body `{fields:[...], needExtraInfo:false, needGrade:false}` |

> `gandi` CLI 本身只有编辑器/工程类命令，没有社区命令，所以社区是 App 直接调 CCW 社区 REST 接口；CLI 桥保持不变。

登录方式：App 内「登录共创世界」会打开官方登录页，登录成功后自动读取 `ccw.site` 的 HttpOnly `token` cookie 保存到本机并校验（不会上传到任何第三方）；也可以在设置里手动粘贴令牌。作品详情页的「开始游玩」用 WKWebView 打开 `https://www.ccw.site/detail/<oid>` 官方播放器——游戏运行时必须用网页引擎，其余界面均为原生 SwiftUI。

互动能力（全部原生界面）：

| 功能 | 接口 |
| --- | --- |
| 7 种表情点赞 / 查询点赞状态 | `POST /creation_stats/like` `{oid, action}`、`POST /creation/like/detail` `{creationOid}` |
| 收藏 / 取消收藏 / 状态 | `POST /creation_favorite/favorite\|unfavorite` `{creationOid}`、`POST /creation_favorite/detail` |
| 关注 / 取关创作者 | `POST /study-community/following/follow\|unfollow` `{followingOid}` |
| 评论列表 | `POST /comment/page_by_topic?page=&perPage=&sortField=createdAt&sortType=DESC` `{subjectOid,subjectType:"CREATION",sectionType:"COMMENT"}` |
| 发评论 / 回复评论 | `POST /comment/create` `{content, sectionType:"COMMENT", topic:{subjectOid,subjectType:"CREATION"}}`、`POST /comment/reply` `{content, replyToId}` |
| 回复列表 | `POST /comment/page` `{topicId, parentId, statuses}` |
| 评论点赞 / 取消 | `POST /comment/like_record/create\|delete` `{commentId}` |
| 浏览计数 | `POST /creation_stats/view` `{oid, inviteCode:""}` |
| 创作者主页 | `POST /user-card/detail` `{oid}`、`POST /creation/page_by_student?page=&perPage=&sortField=&sortType=` `{studentOids:[oid]}` |
| 我的收藏 / 我的关注 | `POST /creation_favorite/page` `{studentOid}`、`POST /student/following/page` `{studentOid}` |
| 消息中心 | `POST /notification/v3/summary`、`POST /notification/v3/page` `{group,filter,cursor,pageSize}`、`POST /notification/v3/mark_read` `{group:"ALL", readToken}` |
| 按标签浏览 | `POST /creation/search/page` `{forEveryone:true, tag}` |
| 发布作品 | `POST /creation/create` → `POST /storage/post-policy`（`WORK_RELEASE_COVER` / `PROJECT_SB3`）+ COS 表单直传 → `POST /creation/submit` |

发布作品（原生页面）：社区页右上角「＋ 发布」或内置编辑器点「发布」都会打开原生发布页。可填写标题、简介、版本、标签，封面可选相册图片或按标题自动生成，选择 `.sb3` 文件后依次执行：创建草稿 → 上传发布封面 → 上传 sb3 → 提交发布。内置编辑器通过注入 `window.GandiEditorHost.openPublishDialog` 把当前作品快照（sb3 + 舞台截图）交给原生发布页预填。

## 已知边界

- 社区功能需要 CCW 账号登录（社区接口全部要求 token，未登录只返回 401）；已支持登录、浏览、搜索、标签筛选、详情与游玩、表情点赞、收藏、关注、评论/回复/评论点赞、创作者主页、我的作品/收藏/关注、消息通知、发布作品；
- 发布接口按 CCW 网页版的事务顺序实现（建草稿 → 封面上传 `WORK_RELEASE_COVER` → sb3 上传 `PROJECT_SB3` → `creation/submit`），作品会以原创作品提交到社区，审核通过后公开展示；
- 发布页不做多文件资源拆分（网页版会把 sb3 内素材拆到 `user_projects_assets`），App 直接上传完整 sb3（标准 sb3 压缩包自带素材）；如官方接口对素材有额外校验，以官方提示为准；
- 内置离线模式下不带多人协作（需要官方站点服务与构建期配置），编辑器本地功能完整；
- Swift 工程在 GitHub Actions 的 `macos-26` Runner 上编译，本地不需要 Mac；
- 免费 Apple ID 自签周期 7 天，这是苹果限制。

## 许可

- 本仓库代码 MIT。
- Gandi 3 编辑器 © kukemc and the Gandi 3 contributors，MIT，见上游仓库。
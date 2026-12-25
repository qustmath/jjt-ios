import Foundation
import ImSDK_Plus

// MARK: - 消息模型（对齐安卓 ChatMessage）

enum ChatMsgKind {
    case text
    case image
    case voice
    case gift
    case sticker
    case redPacket
    case postShare
    case activity
    case wish
}

struct ChatMessage: Identifiable {
    /// 列表项唯一 ID（实例创建即生成；防止同秒同内容 key 冲突）
    let localId = UUID().uuidString
    var id: String { localId }
    /// IM 消息 ID（去重/历史合并用；本地乐观消息为 nil）
    var msgId: String?
    var isMine: Bool
    var senderId: String
    var senderName: String = ""
    var senderAvatar: String?
    let text: String
    let timestamp: Int64
    var kind: ChatMsgKind = .text
    /// 群系统提示消息（腾讯 IM GROUP_TIPS）：聊天页居中灰色展示，不参与头像/气泡/引用/发送者补全
    var isSystem = false
    // 图片
    var imageUrl: String?
    var imageThumbUrl: String?
    var imageWidth = 0
    var imageHeight = 0
    // 语音（soundPath 为本机录音路径或已下载的本地缓存路径；duration 秒）
    var soundPath: String?
    var soundDuration = 0
    /// 语音正在后台下载（点击气泡时的反馈/去重用）
    var soundDownloading = false
    /// 语音下载失败（点击气泡提示重试）
    var soundDownloadFailed = false
    // 礼物
    var giftName: String?
    var giftIcon: String?
    var giftCount = 1
    var giftScale = 100
    var giftToName: String?
    // 表情包（pack: white/black，资源在 Resources/stickers/）
    var stickerPack: String?
    var stickerName: String?
    // 红包
    var redPacketId: Int64?
    var redPacketGreeting: String?
    var redPacketWalletType: String?
    var redPacketToName: String?
    // 帖子分享卡片
    var postId: Int64?
    var postTitle: String?
    var postCover: String?
    // 活动卡片（type=activity：pageant 选美 / group_event 组局）
    var activityType: String?
    var activityId: Int64?
    var activityTitle: String?
    var activityCover: String?
    // 心愿卡片（type=wish：{"type":"wish","wishId":12}；nil 为非法占位消息）
    var wishId: Int64?
    // 引用
    var quoteText: String?
    var quoteSenderName: String?
    var isAtMe = false
    // 发送者头像框/段位（后端批量补全）
    var senderAvatarFrame: String?
    var senderAvatarFrameScale: Double = 1.0
    var senderLevelName: String?
    var senderLevelNum: Int?
}

// MARK: - ViewModel（对齐安卓 ChatViewModel）

@MainActor
final class ChatViewModel: ObservableObject {

    @Published var messages: [ChatMessage] = []
    @Published var isLoading = false
    @Published var isImReady = false
    @Published var peerName: String?
    @Published var peerAvatar: String?
    @Published var myAvatar: String?
    @Published var error: String?
    @Published var hasMoreHistory = false
    @Published var isLoadingMore = false
    // 对方资料（单聊顶栏）
    @Published var peerAvatarFrame: String?
    @Published var peerAvatarFrameScale: Double = 1.0
    @Published var peerLevelName: String?
    @Published var peerLevelNum: Int?
    @Published var peerLevelColor: String?
    // 自己资料（气泡渲染）
    @Published var myAvatarFrame: String?
    @Published var myAvatarFrameScale: Double = 1.0
    @Published var myLevelName: String?
    @Published var myLevelNum: Int?
    // 群聊资料（公告横幅 / @ 选择器 / 群送礼收礼人）
    @Published var groupNotice: String?
    @Published var groupMembers: [GroupMember] = []
    /// 群标签（聊天页头部副标题 chips，最多展示 3 个）
    @Published var groupTags: [String] = []
    /// 当前会话已置顶：标题旁显示角标
    @Published var isPinned = false
    /// 打开时发现群在 IM 侧已不存在 / 群状态异常
    @Published var groupDeleted = false
    /// 我在群里的角色（1=群主 2=管理员 3=普通），管理员/群主可 @所有人
    @Published var myGroupRole: Int?
    /// 当前待发送的 @ 目标（IM ID 集合；@所有人 = ImManager.atAll）
    @Published var atUserIds: Set<String> = []
    /// 彩蛋「墙角的耳语」：私聊连续发送计数（对齐安卓 consecutivePrivateSent）
    private var consecutivePrivateSent = 0

    /// 群送礼候选收礼人（排除自己）
    var giftReceivers: [GiftReceiver] {
        let myId = TokenManager.shared.userId ?? 0
        return groupMembers.filter { $0.userId != myId }
            .map { GiftReceiver(id: $0.userId, name: $0.nickname ?? "用户\($0.userId)", avatar: $0.avatar) }
    }

    func addAtMention(userId: Int64) { atUserIds.insert(String(userId)) }

    /// @所有人（群主/管理员）：用 SDK 的 @all 目标，不展开成员列表
    func addAtAll() { atUserIds = [ImManager.atAll] }

    private(set) var peerId = ""
    private(set) var isGroup = false

    /// 历史消息游标（SDK 以最旧一条为锚点向前翻页；必须用未过滤原始消息）
    private var oldestRawMsg: V2TIMMessage?
    private var observer: NSObjectProtocol?
    private var refreshObserver: NSObjectProtocol?
    /// 已发过的红包 packetId（同一红包只允许发一条 IM 消息）
    private var sentRedPacketIds = Set<Int64>()
    /// 收到的语音 elem 暂存（msgId -> elem），点气泡时地址未就绪用于现场重试下载
    private var soundElems: [String: V2TIMSoundElem] = [:]

    /// 语音消息时长边界（秒，对齐录音器 1~60s）
    static let minVoiceSeconds = 1
    static let maxVoiceSeconds = 60

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        if let refreshObserver { NotificationCenter.default.removeObserver(refreshObserver) }
    }

    /// 初始化 IM 并加载历史（对齐安卓 initIm）
    func initIm(peerId: String, isGroup: Bool) {
        self.peerId = peerId
        self.isGroup = isGroup

        // 单聊：拉对方资料
        if !isGroup, let peerIdLong = Int64(peerId) {
            // 缓存立即填充：顶栏头像框/段位即时显示（对齐安卓 UserDisplayCache）
            if let d = UserDisplayCache.getMap([peerIdLong])[peerIdLong] {
                peerName = d.nickname ?? peerName
                peerAvatar = d.avatar ?? peerAvatar
                peerAvatarFrame = d.avatarFrame
                peerAvatarFrameScale = d.avatarFrameScale
                peerLevelName = d.levelName
                peerLevelNum = d.levelNum
                peerLevelColor = d.levelColor
            }
            Task {
                if let users = try? await UserAPI.getUserInfoList(ids: [peerIdLong]),
                   let user = users.first {
                    peerName = user.nickname ?? "用户\(user.id)"
                    peerAvatar = user.avatar
                    peerAvatarFrame = user.avatarFrame
                    peerAvatarFrameScale = user.avatarFrameScale ?? 1.0
                    UserDisplayCache.putAll([user.toCachedDisplay()])
                }
                if let profile = try? await UserAPI.getProfile(userId: peerIdLong) {
                    peerLevelName = profile.level?.name
                    peerLevelNum = profile.level?.levelInTier
                    peerLevelColor = profile.level?.color
                }
            }
        }

        // 群聊：拉群资料（公告/成员/我的角色/群头像/标签），并校验群未删除
        if isGroup {
            Task { await loadGroupMeta(peerId) }
        }
        // 进入会话即清未读：群聊从「群聊总览」进入不经过消息首页，不在这里清会一直挂着
        if ImManager.shared.isLoggedIn {
            markRead()
        }

        // 新消息监听（按当前会话过滤）
        observer = NotificationCenter.default.addObserver(
            forName: .jjtIMNewMessage, object: nil, queue: .main
        ) { [weak self] note in
            guard let msg = note.object as? V2TIMMessage else { return }
            Task { @MainActor in self?.addMessage(msg) }
        }
        // 断线重连/回前台 → 重拉历史
        refreshObserver = NotificationCenter.default.addObserver(
            forName: .jjtIMDataRefresh, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isImReady, !self.peerId.isEmpty else { return }
                await self.loadHistory()
            }
        }

        isLoading = true
        Task {
            do {
                if !ImManager.shared.isLoggedIn {
                    let sig = try await ImAPI.userSig(userId: TokenManager.shared.userId ?? 0)
                    try await ImManager.shared.initAndLogin(userSig: sig)
                }
                isImReady = true
                syncImProfile()
                markRead()
                await loadHistory()
                await loadConversationFlags()
            } catch {
                self.error = error.localizedDescription
            }
            isLoading = false
        }
    }

    func markRead() {
        let convId = isGroup ? "group_\(peerId)" : "c2c_\(peerId)"
        ImManager.shared.markRead(conversationID: convId)
        // 群聊总览 / 通知路由 / 圈友进会话不经过消息首页 markRead：
        // 本地「标为未读」覆盖一并清掉，否则回消息首页角标复活（对齐安卓 ChatViewModel）
        MessageHomeStore.clearManualUnread(convId)
    }

    /// 刷新会话置顶状态（聊天信息页切换置顶后回到聊天页同步头部角标）
    func refreshConversationFlags() {
        Task { await loadConversationFlags() }
    }

    private func loadConversationFlags() async {
        try? await ImManager.shared.ensureLoggedIn()
        let convId = isGroup ? "group_\(peerId)" : "c2c_\(peerId)"
        let flags = await ImManager.shared.conversationFlags(conversationID: convId)
        isPinned = flags.pinned
    }

    /// 刷新群资料（群信息页保存资料后回到聊天页同步群头像/标签）
    func refreshGroupMeta() {
        guard isGroup, !peerId.isEmpty else { return }
        Task { await loadGroupMeta(peerId) }
    }

    /// 群聊资料加载（对齐安卓 ChatViewModel.loadGroupMembers + checkGroupDeletedInIm）：
    /// 封面优先其次群头像写入 peerAvatar；后台无记录时以 IM 群是否存在为准。
    private func loadGroupMeta(_ imGroupId: String) async {
        do {
            let info = try await GroupAPI.get(imGroupId: imGroupId)
            if let status = info.status, status != 0 {
                error = "该群聊已删除"
                groupDeleted = true
                return
            }
            if let name = info.name, !name.isEmpty { peerName = name }
            let cover = info.coverImage?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            peerAvatar = cover.isEmpty ? info.avatar : info.coverImage
            groupTags = info.tags ?? []
            groupNotice = (info.notice?.isEmpty == false) ? info.notice : nil
            let ms = (try? await GroupAPI.members(groupId: info.id)) ?? []
            groupMembers = ms
            myGroupRole = ms.first { $0.userId == TokenManager.shared.userId }?.role
        } catch {
            if Self.isGroupNotFound(error) {
                let result = await ImManager.shared.checkGroupExists(groupId: imGroupId)
                if !result.exists && (result.errorCode == nil || result.errorCode == 10010) {
                    self.error = "该群聊已删除"
                    self.groupDeleted = true
                }
            }
        }
    }

    private static func isGroupNotFound(_ error: Error) -> Bool {
        guard let apiError = error as? APIError,
              case let .business(code, message) = apiError else { return false }
        return code == 404 || (code == -1 && message == "数据为空")
    }

    /// 同步自己的昵称/头像到 IM 名片
    private func syncImProfile() {
        Task {
            guard let user = try? await UserAPI.getUserInfo() else { return }
            myAvatar = user.avatar
            myAvatarFrame = user.avatarFrame
            myAvatarFrameScale = user.avatarFrameScale ?? 1.0
            myLevelName = user.level?.name
            myLevelNum = user.level?.levelInTier
            ImManager.shared.updateSelfInfo(nickname: user.nickname ?? "用户\(user.id)", avatar: user.avatar ?? "")
        }
    }

    // MARK: - 历史消息

    /// 加载历史（合并而非覆盖：快照返回期间监听器可能已追加新消息）
    func loadHistory() async {
        let raws = isGroup
            ? await ImManager.shared.groupHistory(groupId: peerId)
            : await ImManager.shared.c2cHistory(peerId: peerId)
        oldestRawMsg = raws.last ?? oldestRawMsg
        let parsed = parseMessages(raws)
        let existingIds = Set(messages.compactMap(\.msgId))
        let historyOnly = parsed.filter { $0.msgId == nil || !existingIds.contains($0.msgId!) }
        // 历史快照里可能含刚发的消息（本地乐观副本 msgId=nil）：先认领盖章，避免一上一下双条
        let merged = historyOnly.filter { !claimOptimistic($0) }
        messages = merged + messages
        hasMoreHistory = raws.count >= 20
        // 语音消息：历史里接收方的语音没有本机录音文件，入列后补下载本地缓存
        backfillSoundUrls(raws)
        await enrichSenders()
    }

    /// 滚动到顶加载更早（前插去重，不打扰阅读位置）
    func loadMoreHistory() {
        guard !isLoadingMore, hasMoreHistory else { return }
        Task { await loadOlderPage() }
    }

    /// 拉取一页更早历史；返回是否可能还有更早消息
    @discardableResult
    private func loadOlderPage() async -> Bool {
        guard !isLoadingMore, hasMoreHistory else { return false }
        isLoadingMore = true
        let raws = isGroup
            ? await ImManager.shared.groupHistory(groupId: peerId, lastMsg: oldestRawMsg)
            : await ImManager.shared.c2cHistory(peerId: peerId, lastMsg: oldestRawMsg)
        oldestRawMsg = raws.last ?? oldestRawMsg
        let parsed = parseMessages(raws)
        let existingIds = Set(messages.compactMap(\.msgId))
        let olderOnly = parsed.filter { $0.msgId == nil || !existingIds.contains($0.msgId!) }
        messages = olderOnly + messages
        hasMoreHistory = raws.count >= 20
        isLoadingMore = false
        // 语音消息：更早历史里的语音同样需要补下载本地缓存
        backfillSoundUrls(raws)
        await enrichSenders()
        return hasMoreHistory
    }

    /// 查找聊天内容点击结果后定位：若目标消息还在更早历史里，按页加载直到找到（上限 15 页 / 300 条）
    /// 返回该消息在本页的 localId（可直接 scrollTo）
    func ensureMessageLoaded(msgId: String) async -> String? {
        if let m = messages.first(where: { $0.msgId == msgId }) { return m.localId }
        // 等首屏历史加载完成（极端情况下刚进聊天就打开查找）
        var waited = 0
        while isLoading && waited < 20 {
            try? await Task.sleep(nanoseconds: 100_000_000)
            waited += 1
        }
        if let m = messages.first(where: { $0.msgId == msgId }) { return m.localId }
        var pages = 0
        var waitTicks = 0
        while hasMoreHistory && pages < 15 {
            if isLoadingMore {
                waitTicks += 1
                if waitTicks > 50 { break }
                try? await Task.sleep(nanoseconds: 100_000_000)
                continue
            }
            waitTicks = 0
            let more = await loadOlderPage()
            pages += 1
            if let m = messages.first(where: { $0.msgId == msgId }) { return m.localId }
            if !more { break }
        }
        return messages.first(where: { $0.msgId == msgId })?.localId
    }

    // MARK: - 消息解析

    private func parseMessages(_ raws: [V2TIMMessage]) -> [ChatMessage] {
        // 过滤发送失败/已撤回（对齐安卓），SDK 历史新→旧，reverse 成旧→新
        let swiftArr = raws as [V2TIMMessage]
        return swiftArr.filter { $0.status != .MSG_STATUS_SEND_FAIL && $0.status != .MSG_STATUS_LOCAL_REVOKED }
            .reversed()
            .compactMap { v2ToChat($0) }
    }

    private func v2ToChat(_ msg: V2TIMMessage) -> ChatMessage? {
        let myId = String(TokenManager.shared.userId ?? 0)
        let isMine = msg.sender == myId
        let quote = parseQuote(msg.cloudCustomData.flatMap { String(data: $0, encoding: .utf8) })
        let atList = msg.groupAtUserList as? [String] ?? []
        let atMe = atList.contains(myId) || atList.contains(ImManager.atAll)

        func base(_ text: String) -> ChatMessage {
            ChatMessage(
                msgId: msg.msgID,
                isMine: isMine,
                senderId: msg.sender ?? "",
                senderName: msg.nickName ?? msg.sender ?? "",
                senderAvatar: msg.faceURL,
                text: text,
                timestamp: Int64(msg.timestamp?.timeIntervalSince1970 ?? 0),
                quoteText: quote?.text,
                quoteSenderName: quote?.senderName,
                isAtMe: atMe
            )
        }

        switch msg.elemType {
        case .ELEM_TYPE_TEXT:
            guard let text = msg.textElem?.text, !text.isEmpty else { return nil }
            return base(text)
        case .ELEM_TYPE_IMAGE:
            guard let img = msg.imageElem, let imgList = img.imageList as? [V2TIMImage] else { return nil }
            let large = imgList.first { $0.type == .IMAGE_TYPE_LARGE }
            let thumb = imgList.first { $0.type == .IMAGE_TYPE_THUMB }
            var m = base("[图片]")
            m.kind = .image
            m.imageUrl = large?.url ?? thumb?.url
            m.imageThumbUrl = thumb?.url ?? large?.url
            m.imageWidth = Int(large?.width ?? 0)
            m.imageHeight = Int(large?.height ?? 0)
            return m
        case .ELEM_TYPE_VIDEO:
            // 视频消息占位（同 Android base("[视频]")）：供查找结果定位/历史占位，不丢消息
            return base("[视频]")
        case .ELEM_TYPE_GROUP_TIPS:
            // 群提示消息一律按系统消息处理（tips 为空也兜底，不能落到 [消息]）
            let text = GroupTipsFormatter.format(tips: msg.groupTipsElem, myId: myId)
            var m = base(text)
            m.isSystem = true
            m.isMine = false
            m.senderId = ""
            m.senderName = ""
            m.senderAvatar = nil
            m.quoteText = nil
            m.quoteSenderName = nil
            m.isAtMe = false
            return m
        case .ELEM_TYPE_SOUND:
            guard let sound = msg.soundElem else { return base("[语音]") }
            if let mid = msg.msgID, !mid.isEmpty {
                if soundElems.count >= 400 { soundElems.removeAll() }
                soundElems[mid] = sound
            }
            // path 只在自己发的消息上可靠（本机录音文件）；接收方要先异步下载本地缓存，
            // 这里只取能立刻拿到的值：本机存在的录音路径，或「收到即预取」已下好的缓存
            var localPath: String?
            if let path = sound.path, !path.isEmpty, FileManager.default.fileExists(atPath: path) {
                localPath = path
            } else {
                localPath = ChatVoiceCache.shared.cachedPath(msg.msgID)
            }
            var m = base("[语音]")
            m.kind = .voice
            m.soundPath = localPath
            m.soundDuration = Int(sound.duration)
            return m
        case .ELEM_TYPE_CUSTOM:
            guard let data = msg.customElem?.data,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let type = obj["type"] as? String else { return nil }
            switch type {
            case "image":
                guard let url = obj["url"] as? String else { return nil }
                var m = base("[图片]")
                m.kind = .image
                m.imageUrl = url
                m.imageThumbUrl = url
                return m
            case "gift":
                var m = base("[礼物] \(obj["name"] as? String ?? "")")
                m.kind = .gift
                m.giftName = obj["name"] as? String
                m.giftIcon = obj["icon"] as? String
                m.giftCount = (obj["count"] as? Int) ?? 1
                m.giftScale = (obj["scale"] as? Int) ?? 100
                let to = obj["to"] as? String ?? ""
                m.giftToName = to.isEmpty ? nil : to
                return m
            case "sticker":
                guard let pack = obj["pack"] as? String, !pack.isEmpty,
                      let name = obj["name"] as? String, !name.isEmpty else { return nil }
                var m = base("[表情]")
                m.kind = .sticker
                m.stickerPack = pack
                m.stickerName = name
                return m
            case "red_packet":
                let packetId = (obj["packetId"] as? Int64) ?? Int64((obj["packetId"] as? Int) ?? 0)
                guard packetId > 0 else { return nil }
                let greeting = (obj["greeting"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "恭喜发财，大吉大利"
                var m = base("[红包] \(greeting)")
                m.kind = .redPacket
                m.redPacketId = packetId
                m.redPacketGreeting = greeting
                let wt = obj["walletType"] as? String ?? ""
                m.redPacketWalletType = wt.isEmpty ? nil : wt
                let to = obj["to"] as? String ?? ""
                m.redPacketToName = to.isEmpty ? nil : to
                return m
            case "post_share":
                let postId = (obj["postId"] as? Int64) ?? Int64((obj["postId"] as? Int) ?? 0)
                guard postId > 0 else { return nil }
                var m = base("[帖子] \(obj["title"] as? String ?? "")")
                m.kind = .postShare
                m.postId = postId
                m.postTitle = obj["title"] as? String
                let cover = obj["cover"] as? String ?? ""
                m.postCover = cover.isEmpty ? nil : cover
                return m
            // 活动卡片：{"type":"activity","activityType":"pageant|group_event","id":123,"title":"...","cover":"..."}
            case "activity":
                let activityType = obj["activityType"] as? String ?? ""
                let activityId = (obj["id"] as? NSNumber)?.int64Value ?? 0
                let title = obj["title"] as? String ?? ""
                if (activityType == "pageant" || activityType == "group_event"), activityId > 0 {
                    var m = base(title.isEmpty ? "[活动]" : "[活动] \(title)")
                    m.kind = .activity
                    m.activityType = activityType
                    m.activityId = activityId
                    m.activityTitle = title
                    let cover = obj["cover"] as? String ?? ""
                    m.activityCover = cover.isEmpty ? nil : cover
                    return m
                }
                return base("[活动]")
            // 心愿卡片：{"type":"wish","wishId":12}（服务端完成消息 / 加号发送 / 历史重连）
            case "wish":
                let rawJson = String(data: data, encoding: .utf8)
                switch WishChatLogic.parseWishCustomMessage(json: rawJson) {
                case .wishCard(let wishId):
                    var m = base("[心愿]")
                    m.kind = .wish
                    m.wishId = wishId
                    return m
                case .invalidWish:
                    // wishId 缺失/非法：不可用心愿占位消息，不请求详情、不误判其他类型
                    var m = base("[心愿]")
                    m.kind = .wish
                    m.wishId = nil
                    return m
                case .notWish:
                    return nil
                }
            default:
                return nil
            }
        default:
            return nil
        }
    }

    // MARK: - 发送

    /// 发送文字（引用经 cloudCustomData 携带；群聊带 @ 目标时走 at 消息）
    func sendText(_ text: String, quote: ChatMessage? = nil) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        var cloudData: String?
        if let quote {
            cloudData = "{\"t\":\"q\",\"txt\":\"\(String(quote.text.prefix(50)))\",\"sn\":\"\(quote.senderName)\"}"
        }
        let atIds = isGroup ? Array(atUserIds) : []
        Task {
            // 发送前预检（腾讯发送前回调已停用）：接发条数/禁言/封号等由服务端判定
            if let deny = await MessageCheckAPI.check(scene: isGroup ? "group" : "c2c", target: peerId, text: t) {
                self.error = deny
                return
            }
            do {
                if !atIds.isEmpty {
                    try await ImManager.shared.sendTextAt(t, atUsers: atIds, to: peerId, cloudCustomData: cloudData)
                } else {
                    try await ImManager.shared.sendText(t, to: peerId, isGroup: isGroup, cloudCustomData: cloudData)
                }
                var m = ChatMessage(isMine: true, senderId: "", senderName: "", senderAvatar: myAvatar,
                                    text: t, timestamp: Int64(Date().timeIntervalSince1970))
                m.quoteText = quote.map { String($0.text.prefix(50)) }
                m.quoteSenderName = quote?.senderName
                appendMine(m)
                atUserIds = []
                // 彩蛋「墙角的耳语」：私聊中连续发送 3 条消息
                if !isGroup {
                    consecutivePrivateSent += 1
                    if consecutivePrivateSent >= 3 { EggTrigger.report("whisper") }
                }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    /// 发送图片（本地文件路径）
    func sendImage(localPath: String) {
        Task {
            if let deny = await MessageCheckAPI.check(scene: isGroup ? "group" : "c2c", target: peerId) {
                self.error = deny
                return
            }
            do {
                try await ImManager.shared.sendImage(localPath, to: peerId, isGroup: isGroup)
                var m = ChatMessage(isMine: true, senderId: "", senderName: "", senderAvatar: myAvatar,
                                    text: "[图片]", timestamp: Int64(Date().timeIntervalSince1970))
                m.kind = .image
                m.imageThumbUrl = localPath
                appendMine(m)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    /// 发送语音（本地录音文件绝对路径 + 时长秒；对齐安卓 sendSoundMessage）
    /// 先过发送前预检（非互关限一条/禁言/封禁），时长越界/文件异常直接拦截提示。
    func sendVoice(localPath: String, seconds: Int) {
        guard seconds >= Self.minVoiceSeconds else {
            error = "说话时间太短"
            return
        }
        guard seconds <= Self.maxVoiceSeconds else {
            error = "语音时长不能超过\(Self.maxVoiceSeconds)秒"
            return
        }
        let attrs = (try? FileManager.default.attributesOfItem(atPath: localPath)) ?? [:]
        let size = (attrs[.size] as? NSNumber)?.intValue ?? 0
        guard size > 0 else {
            error = "录音失败，请重试"
            return
        }
        Task {
            if let deny = await MessageCheckAPI.check(scene: isGroup ? "group" : "c2c", target: peerId) {
                self.error = deny
                return
            }
            do {
                if isGroup {
                    try await ImManager.shared.sendSound(localPath, seconds: Int32(seconds), to: peerId, isGroup: true)
                } else {
                    try await ImManager.shared.sendC2CSound(localPath, seconds: Int32(seconds), to: peerId)
                }
                var m = ChatMessage(isMine: true, senderId: "", senderName: "", senderAvatar: myAvatar,
                                    text: "[语音]", timestamp: Int64(Date().timeIntervalSince1970))
                m.kind = .voice
                m.soundPath = localPath
                m.soundDuration = seconds
                appendMine(m)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    /// 发送礼物消息（送礼成功后调用）
    func sendGiftMessage(gift: GiftItem, count: Int = 1, toName: String? = nil) {
        var obj: [String: Any] = [
            "type": "gift", "name": gift.name,
            "icon": giftDisplayIcon(gift.icon, gift.animationUrl) ?? "",
            "count": count, "scale": gift.iconScale ?? 100,
        ]
        if let toName, !toName.isEmpty { obj["to"] = toName }
        guard let data = try? JSONSerialization.data(withJSONObject: obj),
              let json = String(data: data, encoding: .utf8) else { return }
        Task {
            if let deny = await MessageCheckAPI.check(scene: isGroup ? "group" : "c2c", target: peerId) {
                self.error = deny
                return
            }
            do {
                try await ImManager.shared.sendCustom(json, to: peerId, isGroup: isGroup)
                var m = ChatMessage(isMine: true, senderId: "", senderName: "", senderAvatar: myAvatar,
                                    text: "[礼物] \(gift.name)", timestamp: Int64(Date().timeIntervalSince1970))
                m.kind = .gift
                m.giftName = gift.name
                m.giftIcon = giftDisplayIcon(gift.icon, gift.animationUrl)
                m.giftCount = count
                m.giftScale = gift.iconScale ?? 100
                m.giftToName = toName
                appendMine(m)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    /// 发送活动卡片自定义消息（加号「活动」面板选中活动后调用；对齐安卓 sendActivityMessage）
    /// activityType：pageant 选美 / group_event 组局；接收方点击卡片直达活动页。
    func sendActivityMessage(activityType: String, activityId: Int64, title: String, cover: String?) {
        guard activityId > 0, activityType == "pageant" || activityType == "group_event" else { return }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let safeTitle = trimmedTitle.isEmpty ? (activityType == "pageant" ? "选美活动" : "组局") : trimmedTitle
        let safeCover = cover?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let obj: [String: Any] = [
            "type": "activity", "activityType": activityType, "id": activityId,
            "title": safeTitle, "cover": safeCover,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: obj),
              let json = String(data: data, encoding: .utf8) else { return }
        Task {
            if let deny = await MessageCheckAPI.check(scene: isGroup ? "group" : "c2c", target: peerId) {
                self.error = deny
                return
            }
            do {
                try await ImManager.shared.sendCustom(json, to: peerId, isGroup: isGroup)
                var m = ChatMessage(isMine: true, senderId: "", senderName: "", senderAvatar: myAvatar,
                                    text: "[活动] \(safeTitle)", timestamp: Int64(Date().timeIntervalSince1970))
                m.kind = .activity
                m.activityType = activityType
                m.activityId = activityId
                m.activityTitle = safeTitle
                m.activityCover = safeCover.isEmpty ? nil : safeCover
                appendMine(m)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    /// 发送心愿卡自定义消息（加号「心愿」选择器选中后调用；对齐安卓 sendWishCard）。
    /// 协议 {"type":"wish","wishId":<数字>}，单聊/群聊同 activity 卡走 ImManager 自定义消息通道；
    /// 成功后才追加本地乐观消息，失败/预检拒绝只回调错误并提示，不伪造成功。
    func sendWishCard(
        wishId: Int64,
        onSuccess: (() -> Void)? = nil,
        onError: ((String) -> Void)? = nil
    ) {
        guard let json = WishChatLogic.buildWishMessageJson(wishId: wishId) else {
            let message = WishChatLogic.sendInvalidParams
            error = message
            onError?(message)
            return
        }
        Task {
            if let deny = await MessageCheckAPI.check(scene: isGroup ? "group" : "c2c", target: peerId) {
                self.error = deny
                onError?(deny)
                return
            }
            do {
                try await ImManager.shared.sendCustom(json, to: peerId, isGroup: isGroup)
                var m = ChatMessage(isMine: true, senderId: "", senderName: "", senderAvatar: myAvatar,
                                    text: "[心愿]", timestamp: Int64(Date().timeIntervalSince1970))
                m.kind = .wish
                m.wishId = wishId
                appendMine(m)
                onSuccess?()
            } catch {
                let message = error.localizedDescription
                self.error = message
                onError?(message)
            }
        }
    }

    /// 发送表情包
    func sendSticker(pack: String, name: String) {
        let json = "{\"type\":\"sticker\",\"pack\":\"\(pack)\",\"name\":\"\(name)\"}"
        Task {
            if let deny = await MessageCheckAPI.check(scene: isGroup ? "group" : "c2c", target: peerId) {
                self.error = deny
                return
            }
            do {
                try await ImManager.shared.sendCustom(json, to: peerId, isGroup: isGroup)
                var m = ChatMessage(isMine: true, senderId: "", senderName: "", senderAvatar: myAvatar,
                                    text: "[表情]", timestamp: Int64(Date().timeIntervalSince1970))
                m.kind = .sticker
                m.stickerPack = pack
                m.stickerName = name
                appendMine(m)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    /// 发送红包消息（红包 API 创建成功后调用；IM 发送失败则撤回红包退款）
    func sendRedPacketMessage(packetId: Int64, greeting: String, walletType: String, toName: String? = nil) {
        guard sentRedPacketIds.insert(packetId).inserted else { return }
        var obj: [String: Any] = [
            "type": "red_packet", "packetId": packetId, "greeting": greeting, "walletType": walletType,
        ]
        if let toName, !toName.isEmpty { obj["to"] = toName }
        guard let data = try? JSONSerialization.data(withJSONObject: obj),
              let json = String(data: data, encoding: .utf8) else { return }
        Task {
            if let deny = await MessageCheckAPI.check(scene: isGroup ? "group" : "c2c", target: peerId) {
                // 预检拒绝 → 撤回红包，金额原路退回（与发送失败同口径）
                _ = try? await RedPacketAPI.cancel(packetId: packetId)
                self.error = "红包发送失败：\(deny)（金额已退回钱包）"
                return
            }
            do {
                try await ImManager.shared.sendCustom(json, to: peerId, isGroup: isGroup)
                var m = ChatMessage(isMine: true, senderId: "", senderName: "", senderAvatar: myAvatar,
                                    text: "[红包] \(greeting)", timestamp: Int64(Date().timeIntervalSince1970))
                m.kind = .redPacket
                m.redPacketId = packetId
                m.redPacketGreeting = greeting
                m.redPacketWalletType = walletType
                m.redPacketToName = toName
                appendMine(m)
            } catch {
                // IM 消息发送失败 → 撤回红包，金额原路退回
                _ = try? await RedPacketAPI.cancel(packetId: packetId)
                self.error = "红包发送失败：\(error.localizedDescription)（金额已退回钱包）"
            }
        }
    }

    // MARK: - 语音下载（对齐安卓 ChatVoiceCache 接入）

    /// 补齐语音消息的可播放本地路径（接收方）。
    /// `soundElem.path` 是发方设备路径，接收方本机没有；统一交给全局 ChatVoiceCache 下载到本地，
    /// 完成后按 msgId 回填 soundPath。失败保持 null，点气泡时提示并重试。
    private func backfillSoundUrls(_ raws: [V2TIMMessage]) {
        for raw in raws {
            guard raw.elemType == .ELEM_TYPE_SOUND,
                  let mid = raw.msgID, !mid.isEmpty,
                  let elem = raw.soundElem else { continue }
            // 已经有可播路径（自己的录音 / 之前下载过）就不用再下
            let current = messages.first(where: { $0.msgId == mid })?.soundPath
            if isPlayableSoundPath(current) { continue }
            // 文件其实已在盘上（全局预取先下好、模型还没回填）→ 直接回填，不再重复下载
            if let cached = ChatVoiceCache.shared.cachedPath(mid) {
                onSoundReady(mid: mid, path: cached)
                continue
            }
            downloadSound(mid: mid, elem: elem)
        }
    }

    /// 交给全局语音缓存下载；完成/失败后按 msgId 回填气泡状态
    private func downloadSound(mid: String, elem: V2TIMSoundElem) {
        if let idx = messages.firstIndex(where: { $0.msgId == mid }) {
            if isPlayableSoundPath(messages[idx].soundPath) { return }
            if messages[idx].soundDownloading { return }
            messages[idx].soundDownloading = true
            messages[idx].soundDownloadFailed = false
        }
        ChatVoiceCache.shared.prefetchElem(msgId: mid, elem: elem, onReady: { [weak self] path in
            Task { @MainActor in self?.onSoundReady(mid: mid, path: path) }
        }, onFailed: { [weak self] in
            Task { @MainActor in self?.onSoundFailed(mid: mid) }
        })
    }

    private func onSoundReady(mid: String, path: String) {
        guard let idx = messages.firstIndex(where: { $0.msgId == mid }) else { return }
        messages[idx].soundPath = path
        messages[idx].soundDownloading = false
        messages[idx].soundDownloadFailed = false
    }

    private func onSoundFailed(mid: String) {
        guard let idx = messages.firstIndex(where: { $0.msgId == mid }) else { return }
        messages[idx].soundDownloading = false
        messages[idx].soundDownloadFailed = true
    }

    /// 可播放路径判定：远端直链，或本机真实存在的文件（防止缓存被系统清掉后仍误判已就绪）
    private func isPlayableSoundPath(_ path: String?) -> Bool {
        guard let path, !path.isEmpty else { return false }
        if path.hasPrefix("http") { return true }
        return FileManager.default.fileExists(atPath: path)
    }

    /// 点气泡时路径还没就绪：先看盘上有没有，没有才触发下载（自愈口）
    func retrySoundDownload(msgId: String?) {
        guard let msgId, !msgId.isEmpty else { return }
        // 文件其实已经下好（全局预取 / 上次下载完成但回调丢失）→ 直接回填，不再提示
        if let path = ChatVoiceCache.shared.cachedPath(msgId) {
            onSoundReady(mid: msgId, path: path)
            return
        }
        if let idx = messages.firstIndex(where: { $0.msgId == msgId }), messages[idx].soundDownloading {
            return
        }
        guard let elem = soundElems[msgId] else {
            onSoundFailed(mid: msgId)
            return
        }
        downloadSound(mid: msgId, elem: elem)
    }

    // MARK: - 内部

    private func addMessage(_ msg: V2TIMMessage) {
        // 只收当前会话消息
        let belongs = isGroup ? (msg.groupID == peerId) : (msg.sender == peerId || msg.userID == peerId)
        guard belongs else { return }
        if let mid = msg.msgID, messages.contains(where: { $0.msgId == mid }) { return }
        guard let chatMsg = v2ToChat(msg) else { return }
        // 自己刚发的消息回执/同步：认领本地乐观消息（否则一上一下双条，重进才收敛）
        if claimOptimistic(chatMsg) {
            if chatMsg.kind == .voice { backfillSoundUrls([msg]) }
            return
        }
        messages.append(chatMsg)
        // 语音消息：入列后异步补下载本地缓存
        if chatMsg.kind == .voice {
            backfillSoundUrls([msg])
        }
        markRead()
        // 系统提示没有发送者：不触发发送者资料补全
        if !chatMsg.isSystem {
            Task { await enrichSenders() }
        }
    }

    /// 用带 msgId 的正式消息认领本地乐观消息（isMine && msgId==nil && 同文同类）：
    /// 命中则把 msgId 盖章到本地那条上（保持原位），返回 true 表示无需再插入。
    /// 语音额外按时长匹配，避免连发多条语音时本地录音路径/时长与服务器副本错配。
    @discardableResult
    private func claimOptimistic(_ m: ChatMessage) -> Bool {
        guard let mid = m.msgId, m.isMine else { return false }
        func matches(_ c: ChatMessage) -> Bool {
            c.msgId == nil && c.isMine && c.text == m.text && c.kind == m.kind
        }
        // 语音优先按时长匹配；时长对不上时退回同文同类，避免重复气泡
        var idx = messages.firstIndex { matches($0) && (m.kind != .voice || $0.soundDuration == m.soundDuration) }
        if idx == nil, m.kind == .voice { idx = messages.firstIndex { matches($0) } }
        guard let idx else { return false }
        messages[idx].msgId = mid
        if m.kind == .voice, messages[idx].soundPath == nil, let path = m.soundPath {
            messages[idx].soundPath = path
        }
        return true
    }

    private func appendMine(_ m: ChatMessage) {
        messages.append(m)
        Task { await enrichSenders() }
    }

    /// 批量补全发送者头像框/段位（IM 消息只带 faceUrl，走后端批量查）
    private func enrichSenders() async {
        let myId = String(TokenManager.shared.userId ?? 0)
        let foreignIds = Array(Set(messages.filter { !$0.isSystem }.map(\.senderId)
            .filter { !$0.isEmpty && $0 != myId }
            .compactMap { Int64($0) }))
        // 缓存做底：气泡头像框即时显示（对齐安卓）；网络覆盖 + 回写缓存
        let cached = UserDisplayCache.getMap(foreignIds)
        if !cached.isEmpty { applySenderDisplays(cached) }
        var userMap: [Int64: UserInfoResp] = [:]
        if !foreignIds.isEmpty, let users = try? await UserAPI.getUserInfoList(ids: foreignIds) {
            UserDisplayCache.putAll(users.map { $0.toCachedDisplay() })
            userMap = Dictionary(uniqueKeysWithValues: users.map { ($0.id, $0) })
        }
        messages = messages.map { msg in
            var m = msg
            // 系统消息没有发送者：不查 /member/user/list，也不覆写任何字段
            if m.isSystem { return m }
            if m.isMine {
                m.senderAvatarFrame = myAvatarFrame
                m.senderAvatarFrameScale = myAvatarFrameScale
                m.senderLevelName = myLevelName
                m.senderLevelNum = myLevelNum
            } else if let u = userMap[Int64(m.senderId) ?? 0] {
                m.senderAvatarFrame = u.avatarFrame
                m.senderAvatarFrameScale = u.avatarFrameScale ?? 1.0
                m.senderLevelName = u.level?.name
                m.senderLevelNum = u.level?.levelInTier
            }
            return m
        }
    }

    /// 用缓存的展示信息先刷一遍气泡（网络返回前的即时帧）
    private func applySenderDisplays(_ map: [Int64: CachedDisplay]) {
        messages = messages.map { m in
            guard !m.isSystem, !m.isMine, let uid = Int64(m.senderId), let d = map[uid] else { return m }
            var m = m
            m.senderAvatarFrame = d.avatarFrame
            m.senderAvatarFrameScale = d.avatarFrameScale
            m.senderLevelName = d.levelName
            m.senderLevelNum = d.levelNum
            return m
        }
    }

    private func parseQuote(_ data: String?) -> (text: String, senderName: String)? {
        guard let data, !data.isEmpty,
              let d = data.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              obj["t"] as? String == "q" else { return nil }
        return (obj["txt"] as? String ?? "", obj["sn"] as? String ?? "")
    }

    func clearError() {
        error = nil
        groupDeleted = false
    }
}

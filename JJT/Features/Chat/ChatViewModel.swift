import Foundation
import ImSDK_Plus

// MARK: - 消息模型（对齐安卓 ChatMessage）

enum ChatMsgKind {
    case text
    case image
    case gift
    case sticker
    case redPacket
    case postShare
}

struct ChatMessage: Identifiable {
    /// 列表项唯一 ID（实例创建即生成；防止同秒同内容 key 冲突）
    let localId = UUID().uuidString
    var id: String { localId }
    /// IM 消息 ID（去重/历史合并用；本地乐观消息为 nil）
    var msgId: String?
    let isMine: Bool
    let senderId: String
    var senderName: String = ""
    var senderAvatar: String?
    let text: String
    let timestamp: Int64
    var kind: ChatMsgKind = .text
    // 图片
    var imageUrl: String?
    var imageThumbUrl: String?
    var imageWidth = 0
    var imageHeight = 0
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
        case .ELEM_TYPE_SOUND:
            // 语音占位（票 06 接入完整语音发送/解析后替换）：保证查找定位与历史不丢语音消息
            return base("[语音]")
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

    // MARK: - 内部

    private func addMessage(_ msg: V2TIMMessage) {
        // 只收当前会话消息
        let belongs = isGroup ? (msg.groupID == peerId) : (msg.sender == peerId || msg.userID == peerId)
        guard belongs else { return }
        if let mid = msg.msgID, messages.contains(where: { $0.msgId == mid }) { return }
        guard let chatMsg = v2ToChat(msg) else { return }
        // 自己刚发的消息回执/同步：认领本地乐观消息（否则一上一下双条，重进才收敛）
        if claimOptimistic(chatMsg) { return }
        messages.append(chatMsg)
        markRead()
        Task { await enrichSenders() }
    }

    /// 用带 msgId 的正式消息认领本地乐观消息（isMine && msgId==nil && 同文同类）：
    /// 命中则把 msgId 盖章到本地那条上（保持原位），返回 true 表示无需再插入
    @discardableResult
    private func claimOptimistic(_ m: ChatMessage) -> Bool {
        guard let mid = m.msgId else { return false }
        guard let idx = messages.lastIndex(where: {
            $0.msgId == nil && $0.isMine && $0.text == m.text && $0.kind == m.kind
        }) else { return false }
        messages[idx].msgId = mid
        return true
    }

    private func appendMine(_ m: ChatMessage) {
        messages.append(m)
        Task { await enrichSenders() }
    }

    /// 批量补全发送者头像框/段位（IM 消息只带 faceUrl，走后端批量查）
    private func enrichSenders() async {
        let myId = String(TokenManager.shared.userId ?? 0)
        let foreignIds = Array(Set(messages.map(\.senderId)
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
        messages = messages.map { m in
            var m = m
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
            guard !m.isMine, let uid = Int64(m.senderId), let d = map[uid] else { return m }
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

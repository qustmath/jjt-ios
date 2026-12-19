import Foundation
import ImSDK_Plus

/// IM 全局通知
extension Notification.Name {
    /// 新消息（object: V2TIMMessage）
    static let jjtIMNewMessage = Notification.Name("jjtIMNewMessage")
    /// 未读总数变化（object: Int）
    static let jjtIMUnreadChanged = Notification.Name("jjtIMUnreadChanged")
    /// 断线重连/回前台 → 各页重拉数据（对齐安卓 dataRefreshSignal）
    static let jjtIMDataRefresh = Notification.Name("jjtIMDataRefresh")
    /// 本地会话状态变更：免打扰/置顶等操作成功后通知列表与底部角标重算（对齐安卓 conversationLocalChanged）
    static let jjtIMConversationLocalChanged = Notification.Name("jjtIMConversationLocalChanged")
    /// 被踢下线 / userSig 过期 → 需重新登录 IM
    static let jjtIMNeedRelogin = Notification.Name("jjtIMNeedRelogin")
}

/// 本地免打扰覆盖（对齐安卓 MessageHomeStore.mutedIds 兜底）：
/// 腾讯 C2C 会话的 recvOpt 实测不一定同步为 2，设置成功时落本地，
/// 列表/角标用「SDK 状态 ∪ 本地集合」判定。
enum ChatMuteStore {
    private static let key = "jjt_chat_muted_ids"

    static func mutedIds() -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
    }

    static func isMuted(_ convId: String) -> Bool {
        mutedIds().contains(convId)
    }

    static func setMuted(_ convId: String, _ muted: Bool) {
        var ids = mutedIds()
        if muted { ids.insert(convId) } else { ids.remove(convId) }
        UserDefaults.standard.set(Array(ids), forKey: key)
    }
}

/// 腾讯 IM SDK 管理器（单例，对齐安卓 ImManager）
@MainActor
final class ImManager: NSObject {

    static let shared = ImManager()

    private(set) var isLoggedIn = false
    private var sdkInited = false

    private let sdkListener = SDKListener()
    private var msgListener: AdvancedMsgListener?
    private var convListener: ConversationListener?

    private override init() {
        super.init()
        sdkListener.owner = self
    }

    // MARK: - 初始化 + 登录

    /// 初始化并登录 IM（userSig 由后端签发）。重复调用：已登录直接成功。
    func initAndLogin(userSig: String) async throws {
        if isLoggedIn { return }
        if !sdkInited {
            let config = V2TIMSDKConfig()
            let ok: Bool = await withCheckedContinuation { cont in
                sdkListener.onInitResult = { cont.resume(returning: $0) }
                V2TIMManager.sharedInstance().initSDK(Config.imSDKAppID, config: config, listener: sdkListener)
            }
            guard ok else { throw APIError.business(code: -1, message: "IM 初始化失败") }
            sdkInited = true
        }
        let userId = String(TokenManager.shared.userId ?? 0)
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            V2TIMManager.sharedInstance().login(userID: userId, userSig: userSig) {
                self.isLoggedIn = true
                self.registerGlobalListeners()
                cont.resume()
            } fail: { code, msg in
                cont.resume(throwing: APIError.business(code: Int(code), message: "IM登录失败: \(msg ?? "")"))
            }
        }
    }

    private func registerGlobalListeners() {
        if msgListener == nil {
            let l = AdvancedMsgListener()
            msgListener = l
            V2TIMManager.sharedInstance().addAdvancedMsgListener(listener: l)
        }
        if convListener == nil {
            let l = ConversationListener()
            convListener = l
            V2TIMManager.sharedInstance().addConversationListener(listener: l)
        }
        // 收到语音即后台下载，打开聊天页即可直接播（对齐安卓 ChatVoiceCache.startPrefetchListener）
        ChatVoiceCache.shared.startPrefetchListener()
    }

    /// App 回前台：广播数据刷新（对齐安卓 notifyForeground）
    func notifyForeground() {
        if isLoggedIn {
            NotificationCenter.default.post(name: .jjtIMDataRefresh, object: nil)
        }
    }

    /// 本地会话状态变更广播（列表/角标重算）
    func notifyConversationLocalChanged() {
        NotificationCenter.default.post(name: .jjtIMConversationLocalChanged, object: nil)
    }

    /// 确保 IM 已登录（未登录则用后端 userSig 登录一次）
    func ensureLoggedIn() async throws {
        if isLoggedIn { return }
        let sig = try await ImAPI.userSig(userId: TokenManager.shared.userId ?? 0)
        try await initAndLogin(userSig: sig)
    }

    func logout() {
        V2TIMManager.sharedInstance().logout {} fail: { (_, _: String?) in }
        isLoggedIn = false
    }

    // MARK: - SDK 回调（由 listener 转发）

    fileprivate func handleConnectSuccess() {
        if sdkInited {
            // 运行期断线重连成功 → 通知各页重拉数据
            NotificationCenter.default.post(name: .jjtIMDataRefresh, object: nil)
        }
    }

    fileprivate func handleKickedOrExpired() {
        isLoggedIn = false
        NotificationCenter.default.post(name: .jjtIMNeedRelogin, object: nil)
    }

    // MARK: - 会话

    func conversationList() async throws -> [V2TIMConversation] {
        try await withCheckedThrowingContinuation { cont in
            V2TIMManager.sharedInstance().getConversationList(nextSeq: 0, count: 100) { list, _, _ in
                cont.resume(returning: list ?? [])
            } fail: { code, msg in
                cont.resume(throwing: APIError.business(code: Int(code), message: msg ?? "获取会话失败"))
            }
        }
    }

    func totalUnreadCount() async -> Int {
        await withCheckedContinuation { cont in
            V2TIMManager.sharedInstance().getTotalUnreadMessageCount { count in
                cont.resume(returning: Int(count))
            } fail: { (_, _: String?) in
                cont.resume(returning: 0)
            }
        }
    }

    func markRead(conversationID: String) {
        V2TIMManager.sharedInstance().cleanConversationUnreadMessageCount(conversationID: conversationID, cleanTimestamp: 0, cleanSequence: 0) {
            // 已读清零不一定触发 onConversationChanged；本地列表/角标立即重算（对齐安卓）
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .jjtIMConversationLocalChanged, object: nil)
            }
        } fail: { (_, _: String?) in }
    }

    func deleteConversation(_ conversationID: String) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            V2TIMManager.sharedInstance().deleteConversation(conversation: conversationID) {
                cont.resume()
            } fail: { code, msg in
                cont.resume(throwing: APIError.business(code: Int(code), message: msg ?? "删除失败"))
            }
        }
    }

    func pinConversation(_ conversationID: String, pinned: Bool) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            V2TIMManager.sharedInstance().pinConversation(conversationID: conversationID, isPinned: pinned) {
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: .jjtIMConversationLocalChanged, object: nil)
                }
                cont.resume()
            } fail: { code, msg in
                cont.resume(throwing: APIError.business(code: Int(code), message: msg ?? "操作失败"))
            }
        }
    }

    /// 读取会话状态：置顶 / 免打扰（SDK 会话对象是真相源，CS 端叠加本地覆盖）
    func conversationFlags(conversationID: String) async -> (pinned: Bool, muted: Bool) {
        guard let list = try? await conversationList() else { return (false, false) }
        let conv = list.first { conv in
            if let id = conv.conversationID, id == conversationID { return true }
            let fallback = conv.type == .GROUP
                ? "group_\(conv.groupID ?? "")"
                : "c2c_\(conv.userID ?? "")"
            return fallback == conversationID
        }
        guard let conv else { return (false, false) }
        return (conv.isPinned, conv.recvOpt.rawValue == 2)
    }

    /// 设置免打扰（对齐安卓 ImManager.setMute）：
    /// C2C 用 setC2CReceiveMessageOpt，群聊用 setGroupReceiveMessageOpt；opt=2 接收但不推送。
    func setMute(peerId: String, isGroup: Bool, muted: Bool) async -> Bool {
        guard let opt = V2TIMReceiveMessageOpt(rawValue: muted ? 2 : 0) else { return false }
        if isGroup {
            return await withCheckedContinuation { cont in
                V2TIMManager.sharedInstance().setGroupReceiveMessageOpt(groupID: peerId, opt: opt) {
                    DispatchQueue.main.async {
                        NotificationCenter.default.post(name: .jjtIMConversationLocalChanged, object: nil)
                    }
                    cont.resume(returning: true)
                } fail: { _, _ in
                    cont.resume(returning: false)
                }
            }
        } else {
            return await withCheckedContinuation { cont in
                V2TIMManager.sharedInstance().setC2CReceiveMessageOpt(userIDList: [peerId], opt: opt) {
                    DispatchQueue.main.async {
                        NotificationCenter.default.post(name: .jjtIMConversationLocalChanged, object: nil)
                    }
                    cont.resume(returning: true)
                } fail: { _, _ in
                    cont.resume(returning: false)
                }
            }
        }
    }

    // MARK: - 历史消息（游标分页，对齐安卓：lastMsg 用最旧原始消息）

    func c2cHistory(peerId: String, count: Int32 = 20, lastMsg: V2TIMMessage? = nil) async -> [V2TIMMessage] {
        await withCheckedContinuation { cont in
            V2TIMManager.sharedInstance().getC2CHistoryMessageList(userID: peerId, count: count, lastMsg: lastMsg) { msgs in
                cont.resume(returning: msgs ?? [])
            } fail: { (_, _: String?) in
                cont.resume(returning: [])
            }
        }
    }

    func groupHistory(groupId: String, count: Int32 = 20, lastMsg: V2TIMMessage? = nil) async -> [V2TIMMessage] {
        await withCheckedContinuation { cont in
            V2TIMManager.sharedInstance().getGroupHistoryMessageList(groupID: groupId, count: count, lastMsg: lastMsg) { msgs in
                cont.resume(returning: msgs ?? [])
            } fail: { (_, _: String?) in
                cont.resume(returning: [])
            }
        }
    }

    // MARK: - 发送

    /// text / imagePath / customData 三选一由调用方组合；isGroup 决定路由
    func sendText(_ text: String, to peerId: String, isGroup: Bool, cloudCustomData: String? = nil) async throws {
        guard let msg = V2TIMManager.sharedInstance().createTextMessage(text: text) else { return }
        msg.cloudCustomData = cloudCustomData?.data(using: .utf8)
        try await send(msg, to: peerId, isGroup: isGroup)
    }

    func sendImage(_ localPath: String, to peerId: String, isGroup: Bool, cloudCustomData: String? = nil) async throws {
        guard let msg = V2TIMManager.sharedInstance().createImageMessage(imagePath: localPath) else { return }
        msg.cloudCustomData = cloudCustomData?.data(using: .utf8)
        try await send(msg, to: peerId, isGroup: isGroup)
    }

    func sendCustom(_ jsonData: String, to peerId: String, isGroup: Bool, cloudCustomData: String? = nil) async throws {
        guard let msg = V2TIMManager.sharedInstance().createCustomMessage(data: Data(jsonData.utf8)) else { return }
        msg.cloudCustomData = cloudCustomData?.data(using: .utf8)
        try await send(msg, to: peerId, isGroup: isGroup)
    }

    /// @所有人 的特殊 at 目标（SDK kMesssageAtALL 的值；展开全体成员会撞单条 30 人上限，用 @all 代替）
    static let atAll = "@all"

    /// 发送带 @ 的群消息（atUsers 为被 @ 的用户 IM ID 列表，@所有人传 atAll；对齐安卓 sendGroupAtMessage）
    func sendTextAt(_ text: String, atUsers: [String], to groupId: String, cloudCustomData: String? = nil) async throws {
        guard let msg = V2TIMManager.sharedInstance().createTextMessage(text: text) else { return }
        msg.cloudCustomData = cloudCustomData?.data(using: .utf8)
        // createAtSignedGroupMessage 为现行 API（createTextAtMessage 已废弃）
        guard let atMsg = V2TIMManager.sharedInstance().createAtSignedGroupMessage(message: msg, atUserList: NSMutableArray(array: atUsers)) else { return }
        try await send(atMsg, to: groupId, isGroup: true)
    }

    private func send(_ msg: V2TIMMessage, to peerId: String, isGroup: Bool) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            V2TIMManager.sharedInstance().sendMessage(
                message: msg,
                receiver: isGroup ? nil : peerId,
                groupID: isGroup ? peerId : nil,
                priority: .PRIORITY_DEFAULT,
                onlineUserOnly: false,
                offlinePushInfo: nil,
                progress: nil
            ) {
                cont.resume()
            } fail: { code, desc in
                cont.resume(throwing: APIError.business(code: Int(code), message: Self.translateError(desc)))
            }
        }
    }

    /// 加入群聊（大厅 AVChatRoom 用；10013=已在群里由调用方按成功处理）
    func joinGroup(_ groupId: String) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            V2TIMManager.sharedInstance().joinGroup(groupID: groupId, msg: "join lobby") {
                cont.resume()
            } fail: { code, msg in
                cont.resume(throwing: APIError.business(code: Int(code), message: msg ?? "进群失败"))
            }
        }
    }

    /// 已加入的群 ID 集合（直播群 AVChatRoom 不支持该 API、不在结果里——门店群/聚合群天然不在名单）。
    /// 密语列表以它为群会话显示白名单（对齐安卓 getJoinedGroupList 口径）。
    func joinedGroupIds() async -> Set<String> {
        await withCheckedContinuation { cont in
            V2TIMManager.sharedInstance().getJoinedGroupList(succ: { list in
                cont.resume(returning: Set((list ?? []).compactMap { $0.groupID }))
            }, fail: { _, _ in
                cont.resume(returning: [])
            })
        }
    }

    /// 检查群在腾讯 IM 是否仍存在（用于识别已删除群聊，对齐安卓 ImManager.checkGroupExists）。
    /// onSuccess 拿不到 groupInfo → (false, nil)；onError → (false, code)，
    /// 调用方仅在 code 为 10010（群不存在）时判为已删除。
    func checkGroupExists(groupId: String) async -> (exists: Bool, errorCode: Int?) {
        await withCheckedContinuation { cont in
            V2TIMManager.sharedInstance().getGroupsInfo([groupId], succ: { results in
                let info = results?.first?.info
                cont.resume(returning: (info != nil, nil))
            }, fail: { code, _ in
                cont.resume(returning: (false, Int(code)))
            })
        }
    }

    /// 发送语音消息（本地录音文件路径 + 时长秒；单聊/群聊共用，对齐安卓 sendSoundMessage / sendGroupSoundMessage）
    func sendSound(_ localPath: String, seconds: Int32, to peerId: String, isGroup: Bool, cloudCustomData: String? = nil) async throws {
        guard let msg = V2TIMManager.sharedInstance().createSoundMessage(audioFilePath: localPath, duration: seconds) else { return }
        msg.cloudCustomData = cloudCustomData?.data(using: .utf8)
        try await send(msg, to: peerId, isGroup: isGroup)
    }

    /// 发送单聊语音消息（对齐安卓 ImManager.sendSoundMessage；走腾讯 IM C2C）
    func sendC2CSound(_ localPath: String, seconds: Int32, to userId: String, cloudCustomData: String? = nil) async throws {
        try await sendSound(localPath, seconds: seconds, to: userId, isGroup: false, cloudCustomData: cloudCustomData)
    }

    /// 设置自己的 IM 名片（昵称+头像）
    func updateSelfInfo(nickname: String, avatar: String) {
        let info = V2TIMUserFullInfo()
        info.nickName = nickname
        info.faceURL = avatar
        V2TIMManager.sharedInstance().setSelfInfo(info: info) {} fail: { (_, _: String?) in }
    }

    /// 翻译 IM SDK 常见英文错误为中文（对齐安卓 translateError；大厅发送失败分流也要用）
    static func translateError(_ desc: String?) -> String {
        let msg = desc ?? "发送失败"
        let lower = msg.lowercased()
        if lower.contains("only send one message") || lower.contains("non-friend") || lower.contains("at most once") {
            return "非好友只能发送一条消息"
        }
        if lower.contains("not a friend") || lower.contains("not friend") || lower.contains("friend check failed") || lower.contains("need friend") {
            return "对方不是您的好友"
        }
        if lower.contains("blocked") || lower.contains("blacklist") {
            return "消息被拒收"
        }
        if lower.contains("forbid the message") || lower.contains("callback prior to sending") {
            return lower.contains("one-to-one") ? "你们还未互相关注，只能发送一条消息" : "消息被平台拦截，发送失败"
        }
        if lower.contains("muted") || lower.contains("silent") || lower.contains("forbidden") {
            return "您已被禁言"
        }
        return msg
    }
}

// MARK: - SDK 监听器（ObjC 协议桥接）

private final class SDKListener: NSObject, V2TIMSDKListener {
    weak var owner: ImManager?
    var onInitResult: ((Bool) -> Void)?

    func onConnectSuccess() {
        onInitResult?(true)
        onInitResult = nil
        Task { @MainActor in self.owner?.handleConnectSuccess() }
    }

    func onConnectFailed(_ code: Int32, msg: String?) {
        if let cb = onInitResult {
            onInitResult = nil
            cb(false)
        }
        // 运行期重连失败：SDK 自动重试，静默
    }

    func onKickedOffline() {
        Task { @MainActor in self.owner?.handleKickedOrExpired() }
    }

    func onUserSigExpired() {
        Task { @MainActor in self.owner?.handleKickedOrExpired() }
    }
}

private final class AdvancedMsgListener: NSObject, V2TIMAdvancedMsgListener {
    func onRecvNewMessage(msg: V2TIMMessage?) {
        guard let msg else { return }
        NotificationCenter.default.post(name: .jjtIMNewMessage, object: msg)
    }
}

private final class ConversationListener: NSObject, V2TIMConversationListener {
    func onTotalUnreadMessageCountChanged(totalUnreadCount: UInt64) {
        NotificationCenter.default.post(name: .jjtIMUnreadChanged, object: Int(totalUnreadCount))
    }

    func onConversationChanged(conversationList: [V2TIMConversation]?) {
        // 会话内容变化 → 会话列表页重拉
        NotificationCenter.default.post(name: .jjtIMDataRefresh, object: nil)
    }
}

import Foundation
import Combine

/// 底部导航「消息」未读角标（对齐安卓 WhisperBadgeViewModel）。
///
/// 口径（用户 2026-11-16 明确要求）：**排除系统消息**——官方号（1001 荆棘兔 /
/// 1002 客服 / 1003 VIP客服）与站内通知都不计入底部角标；系统消息卡自己有数字。
/// 其余可见会话：打招呼/私聊 + 群聊 + 组局。群会话只在仍在此群时计入，当前所在的
/// 语音房群不计；本地隐藏 / 删除的会话不计；免打扰会话不计；「标为未读」本地覆盖计入。
/// 未登录时恒 0。
@MainActor
final class WhisperUnreadCenter: ObservableObject {

    static let shared = WhisperUnreadCenter()

    @Published private(set) var count = 0

    private var started = false

    /// 主界面创建后调用；登录后再次调用安全（观察者只注册一次，每次都重算）
    func start() {
        if !started {
            started = true
            // 未读变化 / 会话变化 / 新消息 / 断线重连与回前台 / 被踢需重登 /
            // 本地覆盖态（标为未读 / 不显示 / 删除）变化 → 重算
            for name in [Notification.Name.jjtIMUnreadChanged,
                         .jjtIMDataRefresh,
                         .jjtIMConversationLocalChanged,
                         .jjtIMNewMessage,
                         .jjtIMNeedRelogin,
                         .jjtMessageHomeChanged] {
                NotificationCenter.default.addObserver(
                    forName: name, object: nil, queue: .main
                ) { [weak self] _ in
                    Task { @MainActor in await self?.recompute() }
                }
            }
        }
        Task { await recompute() }
    }

    private func recompute() async {
        guard TokenManager.shared.userId ?? 0 > 0 else { count = 0; return }
        if !ImManager.shared.isLoggedIn {
            do {
                let sig = try await ImAPI.userSig(userId: TokenManager.shared.userId ?? 0)
                try await ImManager.shared.initAndLogin(userSig: sig)
            } catch {
                return
            }
        }
        guard let list = try? await ImManager.shared.conversationList() else { return }
        let joined = await ImManager.shared.joinedGroupIds()
        let voiceRoomGroup = VoiceRoomSession.shared.detail?.imGroupIdStr
        // 「标为未读」是本地覆盖（IM 无回退接口），角标也要算上，否则会话上挂着 1、底部没有角标
        let manual = MessageHomeStore.manualUnread()
        // 与被隐藏/删除的会话对齐：否则角标数字里含着列表上看不到的未读
        let hiddenIds = MessageHomeStore.localHiddenConvIds()
        var total = 0
        for conv in list {
            let isGroup = conv.type == .GROUP
            let groupId = conv.groupID
            let userId = conv.userID
            let peerId = isGroup ? groupId : userId
            let convId = conv.conversationID ?? (isGroup
                ? "group_\(groupId ?? "")"
                : "c2c_\(userId ?? "")")
            // 可见性口径统一走 ConversationVisibility（消息首页 4 张卡同一判定）
            guard ConversationVisibility.shouldCount(
                conversationID: conv.conversationID ?? convId,
                peerId: peerId,
                isGroup: isGroup,
                joinedGroupIds: joined,
                voiceRoomGroupId: voiceRoomGroup,
                deletedIds: hiddenIds
            ) else { continue }
            // 系统消息（官方号）按用户要求排除在底部角标外
            if !isGroup && ConversationVisibility.isOfficial(peerId: peerId) { continue }
            // 免打扰会话：不推送，也不计入底部角标（SDK recvOpt + 本地覆盖）
            if conv.recvOpt.rawValue == 2 || ChatMuteStore.isMuted(convId) { continue }
            total += max(Int(conv.unreadCount), manual[convId] ?? 0)
        }
        count = total
    }
}

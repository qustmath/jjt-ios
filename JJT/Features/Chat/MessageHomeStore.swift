import Foundation

extension Notification.Name {
    /// 消息首页本地覆盖态变化（标为未读 / 不显示 / 删除 / 打开会话清标为未读）：
    /// 消息列表与底部角标各自监听并重算（对齐安卓 MessageHomeStore.changes）。
    static let jjtMessageHomeChanged = Notification.Name("jjtMessageHomeChanged")
}

/// 消息首页本地覆盖态存储（对齐安卓 MessageHomeStore）。
///
/// 存三类东西：
/// - 「标为未读」：convId → 未读数（IM SDK 没有把已读态改回未读的接口）
/// - 「不显示该聊天」：convId → 隐藏时的最后消息时间（来新消息自动恢复）
/// - 「删除会话」：convId / peerId（与删除行为共用）
///
/// 底部角标（WhisperUnreadCenter）读同一份数据，避免被隐藏/删除的会话未读仍计角标，
/// 数字与页面看到的对不上。
enum MessageHomeStore {

    private static let manualUnreadKey = "jjt_msg_home_manual_unread"
    private static let hiddenKey = "jjt_msg_home_hidden"
    private static let deletedKey = "jjt_msg_home_deleted"

    /// 「标为未读」本地覆盖：convId → 未读数
    static func manualUnread() -> [String: Int] {
        let raw = UserDefaults.standard.stringArray(forKey: manualUnreadKey) ?? []
        var map: [String: Int] = [:]
        for entry in raw {
            let parts = entry.split(separator: "|", maxSplits: 1).map(String.init)
            if parts.count == 2, let count = Int(parts[1]) {
                map[parts[0]] = count
            }
        }
        return map
    }

    static func saveManualUnread(_ map: [String: Int]) {
        UserDefaults.standard.set(map.map { "\($0.key)|\($0.value)" }, forKey: manualUnreadKey)
    }

    /// 被「不显示」的会话：convId → 隐藏时的最后消息时间（毫秒，来新消息自动恢复）
    static func hiddenConvs() -> [String: Int64] {
        let raw = UserDefaults.standard.stringArray(forKey: hiddenKey) ?? []
        var map: [String: Int64] = [:]
        for entry in raw {
            let parts = entry.split(separator: "|", maxSplits: 1).map(String.init)
            if parts.count == 2 {
                map[parts[0]] = Int64(parts[1]) ?? 0
            }
        }
        return map
    }

    static func saveHiddenConvs(_ map: [String: Int64]) {
        UserDefaults.standard.set(map.map { "\($0.key)|\($0.value)" }, forKey: hiddenKey)
    }

    /// 被「不显示」的会话 convId 集合
    static func hiddenConvIds() -> Set<String> {
        Set(hiddenConvs().keys.filter { !$0.isEmpty })
    }

    /// 本地删除过的会话 id（含 convId 与 peerId，删除时会同时写入两者）
    static func deletedConvIds() -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: deletedKey) ?? [])
    }

    static func saveDeletedIds(_ ids: Set<String>) {
        UserDefaults.standard.set(Array(ids), forKey: deletedKey)
    }

    /// 「标为未读」本地覆盖变更广播（列表 / 底部角标 / 聊天页写入后统一走这里）
    static func notifyChanged() {
        NotificationCenter.default.post(name: .jjtMessageHomeChanged, object: nil)
    }

    /// 进入会话后清掉该会话的「标为未读」本地覆盖。
    /// 群聊从「群聊总览」或通知路由进入时不经过消息首页的 markRead，
    /// 只清 IM 未读会让首页的本地覆盖把角标复活（对齐安卓）。
    static func clearManualUnread(_ convId: String) {
        var map = manualUnread()
        guard map.removeValue(forKey: convId) != nil else { return }
        saveManualUnread(map)
        notifyChanged()
    }

    /// 角标 / 列表统一用的「本地不可见」集合：隐藏 ∪ 删除
    static func localHiddenConvIds() -> Set<String> {
        hiddenConvIds().union(deletedConvIds())
    }
}

/// 会话可见性口径的唯一来源（对齐安卓 ConversationVisibility）。
///
/// 2026-11 用户反馈「没有群聊消息却显示未读」的根因是三处口径不一致：
/// 底部 Tab 角标排除了官方号与残留群，页面内却用全量相加。
/// 现在 WhisperUnreadCenter（Tab 角标）与 ConversationListViewModel（消息首页 4 张卡）
/// 都走本对象的判定，要改口径只改这一处。
enum ConversationVisibility {

    /// 官方号：1001 荆棘兔 / 1002 客服 / 1003 VIP客服
    static let officialIds: Set<String> = ["1001", "1002", "1003"]

    static func isOfficial(peerId: String?) -> Bool {
        guard let peerId, !peerId.isEmpty else { return false }
        return officialIds.contains(peerId)
    }

    /// 会话是否计入消息可见列表（已映射模型入口）。
    ///
    /// - C2C：可见（官方号是否进角标由调用方按 isOfficial 再判）
    /// - 群会话：必须仍在已加入群白名单，且不是当前所在语音房群
    /// - deletedIds 同时包含删除的 convId / peerId 以及隐藏的 convId
    static func shouldCount(
        peerId: String?,
        isGroup: Bool,
        joinedGroupIds: Set<String>,
        voiceRoomGroupId: String?,
        deletedIds: Set<String>
    ) -> Bool {
        guard let peerId, !peerId.isEmpty else { return false }
        if deletedIds.contains(peerId) { return false }
        if !isGroup { return true }
        return joinedGroupIds.contains(peerId) && peerId != voiceRoomGroupId
    }

    /// 带 conversationID 的入口（底部角标用）：convId 在本地不可见集合时过滤
    static func shouldCount(
        conversationID: String?,
        peerId: String?,
        isGroup: Bool,
        joinedGroupIds: Set<String>,
        voiceRoomGroupId: String?,
        deletedIds: Set<String>
    ) -> Bool {
        if let conversationID, deletedIds.contains(conversationID) { return false }
        return shouldCount(
            peerId: peerId,
            isGroup: isGroup,
            joinedGroupIds: joinedGroupIds,
            voiceRoomGroupId: voiceRoomGroupId,
            deletedIds: deletedIds
        )
    }
}

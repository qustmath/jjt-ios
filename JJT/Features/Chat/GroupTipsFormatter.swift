import Foundation
import ImSDK_Plus

/// 群提示消息里可单测的最小成员数据（与腾讯 IM SDK 对象解耦，对齐安卓 GroupTipsMemberData）
struct GroupTipsMemberData {
    let userId: String?
    let nameCard: String?
    let nickName: String?
    let friendRemark: String?

    init(userId: String? = nil, nameCard: String? = nil, nickName: String? = nil, friendRemark: String? = nil) {
        self.userId = userId
        self.nameCard = nameCard
        self.nickName = nickName
        self.friendRemark = friendRemark
    }
}

/// 群资料变更项（type 为腾讯 IM V2TIMGroupInfoChangeType 原始值）
struct GroupTipsGroupChangeData {
    let type: Int
    let value: String?
    let boolValue: Bool

    init(type: Int, value: String? = nil, boolValue: Bool = false) {
        self.type = type
        self.value = value
        self.boolValue = boolValue
    }
}

/// 成员资料变更项
struct GroupTipsMemberChangeData {
    let userId: String?

    init(userId: String? = nil) {
        self.userId = userId
    }
}

/// 群提示消息纯数据（type 为腾讯 IM V2TIMGroupTipsType 原始值）
struct GroupTipsData {
    let type: Int
    let opMember: GroupTipsMemberData?
    let members: [GroupTipsMemberData]
    let groupChanges: [GroupTipsGroupChangeData]
    let memberChanges: [GroupTipsMemberChangeData]

    init(
        type: Int,
        opMember: GroupTipsMemberData? = nil,
        members: [GroupTipsMemberData] = [],
        groupChanges: [GroupTipsGroupChangeData] = [],
        memberChanges: [GroupTipsMemberChangeData] = []
    ) {
        self.type = type
        self.opMember = opMember
        self.members = members
        self.groupChanges = groupChanges
        self.memberChanges = memberChanges
    }
}

/// 腾讯 IM 群提示消息（V2TIM_ELEM_TYPE_GROUP_TIPS）→ 中文系统提示文案。
/// 与安卓 GroupTipsFormatter 完全同口径；聊天页与「消息」会话列表共用同一套规则。
/// 任何输入都必须返回非空文案，不出现 `[消息]` / `null` 字面量，不抛异常。
enum GroupTipsFormatter {

    static let fallbackText = "群聊系统消息"
    static let unknownMember = "有人"

    // MARK: - SDK 入口

    /// SDK 入口：把平台对象转成纯数据后交给 formatData
    static func format(tips: V2TIMGroupTipsElem?, myId: String? = nil) -> String {
        guard let tips else { return fallbackText }
        let data = GroupTipsData(
            type: tips.type.rawValue,
            opMember: memberData(tips.opMember),
            members: (tips.memberList as? [V2TIMGroupMemberInfo])?.compactMap { memberData($0) } ?? [],
            groupChanges: (tips.groupChangeInfoList as? [V2TIMGroupChangeInfo])?.map { changeData($0) } ?? [],
            memberChanges: (tips.memberChangeInfoList as? [V2TIMGroupMemberChangeInfo])?.compactMap { memberChangeData($0) } ?? []
        )
        return formatData(data, myId: myId)
    }

    // MARK: - 纯函数入口

    /// 纯函数入口：只依赖 GroupTipsData，不依赖 SDK 对象
    static func formatData(_ data: GroupTipsData?, myId: String? = nil) -> String {
        guard let data else { return fallbackText }
        let text = formatDataInternal(data, myId: myId)
        return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? fallbackText : text
    }

    private static func formatDataInternal(_ data: GroupTipsData, myId: String?) -> String {
        let membersText = formatMemberNamesOrNull(data.members, myId: myId)
        let opName = displayName(data.opMember, myId: myId)
        switch data.type {
        case 1: // V2TIM_GROUP_TIPS_TYPE_JOIN
            return "\(membersText ?? unknownMember) 加入了群聊"
        case 2: // V2TIM_GROUP_TIPS_TYPE_INVITE
            let joined = membersText ?? unknownMember
            if let opName {
                return "\(opName) 邀请 \(joined) 加入了群聊"
            }
            return "\(joined) 加入了群聊"
        case 3: // V2TIM_GROUP_TIPS_TYPE_QUIT
            return "\(membersText ?? opName ?? unknownMember) 退出了群聊"
        case 4: // V2TIM_GROUP_TIPS_TYPE_KICKED
            let kicked = membersText ?? unknownMember
            if let opName {
                return "\(opName) 将 \(kicked) 移出了群聊"
            }
            return "\(kicked) 被移出群聊"
        case 5: // V2TIM_GROUP_TIPS_TYPE_SET_ADMIN
            return "\(membersText ?? unknownMember) 被设为管理员"
        case 6: // V2TIM_GROUP_TIPS_TYPE_CANCEL_ADMIN
            return "\(membersText ?? unknownMember) 被取消管理员"
        case 7: // V2TIM_GROUP_TIPS_TYPE_GROUP_INFO_CHANGE
            let parts = data.groupChanges.map { formatGroupChange($0) }
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            return parts.isEmpty ? "群资料已更新" : parts.joined(separator: "；")
        case 8: // V2TIM_GROUP_TIPS_TYPE_MEMBER_INFO_CHANGE
            let changedMembers = mergeMemberChanges(members: data.members, memberChanges: data.memberChanges)
            if let changedText = formatMemberNamesOrNull(changedMembers, myId: myId) {
                return "\(changedText) 修改了群昵称"
            }
            return "群成员资料已更新"
        case 9: // V2TIM_GROUP_TIPS_TYPE_TOPIC_INFO_CHANGE
            return "群话题已更新"
        case 10, 11: // PINNED_MESSAGE_ADDED / PINNED_MESSAGE_DELETED
            return "群置顶消息已更新"
        default:
            return fallbackText
        }
    }

    private static func formatGroupChange(_ change: GroupTipsGroupChangeData) -> String {
        switch change.type {
        case 1: // V2TIM_GROUP_INFO_CHANGE_TYPE_NAME
            if let value = trimmed(change.value) {
                return "群名称已修改为「\(value)」"
            }
            return "群资料已更新"
        case 3: // V2TIM_GROUP_INFO_CHANGE_TYPE_NOTIFICATION
            return "群公告已更新"
        case 4: // V2TIM_GROUP_INFO_CHANGE_TYPE_FACE / FACE_URL
            return "群头像已更新"
        case 5: // V2TIM_GROUP_INFO_CHANGE_TYPE_OWNER
            return "群主已转让"
        case 8: // V2TIM_GROUP_INFO_CHANGE_TYPE_SHUT_UP_ALL
            return change.boolValue ? "全员禁言已开启" : "全员禁言已关闭"
        default:
            return "群资料已更新"
        }
    }

    /// 合并成员资料变更提示的成员来源：members 优先，缺失成员用 memberChanges 的 userId 补成仅含 userId 的成员
    /// （displayName 会退化为「用户{userID}」）；按 userId 去重，空 userId 忽略。
    private static func mergeMemberChanges(
        members: [GroupTipsMemberData],
        memberChanges: [GroupTipsMemberChangeData]
    ) -> [GroupTipsMemberData] {
        if memberChanges.isEmpty { return members }
        var seenIds = Set(members.compactMap { trimmed($0.userId) })
        var merged = members
        for change in memberChanges {
            guard let userId = trimmed(change.userId) else { continue }
            if seenIds.insert(userId).inserted {
                merged.append(GroupTipsMemberData(userId: userId))
            }
        }
        return merged
    }

    // MARK: - 成员名规则

    /// 当前登录用户 → 「你」；否则 nameCard → nickName → friendRemark（均去空白）→ 「用户{userID}」
    static func displayName(_ member: GroupTipsMemberData?, myId: String? = nil) -> String? {
        guard let member else { return nil }
        let userId = trimmed(member.userId)
        let selfId = trimmed(myId)
        if let userId, let selfId, userId == selfId { return "你" }
        return trimmed(member.nameCard)
            ?? trimmed(member.nickName)
            ?? trimmed(member.friendRemark)
            ?? userId.map { "用户\($0)" }
    }

    /// 1–3 人用「、」连接；>3 人「前 3 个名字 等 N 人」；无可用名字返回 nil（调用方降级「有人」/「群成员资料已更新」）
    private static func formatMemberNamesOrNull(
        _ members: [GroupTipsMemberData],
        myId: String?
    ) -> String? {
        let names = members.compactMap { displayName($0, myId: myId) }
        if names.isEmpty { return nil }
        if names.count <= 3 {
            return names.joined(separator: "、")
        }
        return "\(names.prefix(3).joined(separator: "、")) 等 \(names.count) 人"
    }

    private static func trimmed(_ value: String?) -> String? {
        guard let value else { return nil }
        let t = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    // MARK: - SDK 对象转换

    private static func memberData(_ member: V2TIMGroupMemberInfo?) -> GroupTipsMemberData? {
        guard let member else { return nil }
        return GroupTipsMemberData(
            userId: member.userID,
            nameCard: member.nameCard,
            nickName: member.nickName,
            friendRemark: member.friendRemark
        )
    }

    private static func changeData(_ change: V2TIMGroupChangeInfo) -> GroupTipsGroupChangeData {
        GroupTipsGroupChangeData(
            type: change.type.rawValue,
            value: change.value,
            boolValue: change.boolValue
        )
    }

    private static func memberChangeData(_ change: V2TIMGroupMemberChangeInfo) -> GroupTipsMemberChangeData {
        GroupTipsMemberChangeData(userId: change.userID)
    }
}

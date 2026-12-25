import Foundation

/// 群成员分页纯状态（对齐安卓 GroupMemberPaging）：
/// - 按成员记录 id（GroupMember.id）去重（追加时保留先出现项）
/// - 游标分页：lastId = 上一成功页「原始返回列表」最后一项的 id（服务端按 id 升序，即最大 id）
/// - hasMore 由本次成功页「原始 list 条数 >= pageSize」决定，不用 members.count < total：
///   成员退群/被踢时 total 会变，offset 分页会错位漏人且可能永远算不出结束
/// - total 仍保存用于显示人数
/// - 加载失败保留已加载数据 / lastId / hasMore，仅记录错误并复位加载态，可重试
struct GroupMemberPagingState {
    var members: [GroupMember] = []
    var total: Int64 = 0
    /// 下一页游标：上一成功页原始列表最后一项 id；nil 表示尚未成功加载第 1 页
    var lastId: Int64?
    /// 本次成功页原始条数 >= pageSize 才可能还有下一页（空页/不满页为 false）
    var hasMore: Bool = false
    var loaded: Bool = false
    var loading: Bool = false
    var error: String?
}

enum GroupMemberPaging {
    /// 群成员列表 / 群管理页每页条数（与服务端默认值一致）
    static let pageSize = 30
    /// 群聊信息页首屏成员网格只需前 11 人 + 1 条余量
    static let chatInfoPageSize = 12

    static func beginLoad(_ state: GroupMemberPagingState) -> GroupMemberPagingState {
        var s = state
        s.loading = true
        s.error = nil
        return s
    }

    /// 应用一页结果：
    /// - reset=true（首屏/刷新第 1 页）：用本页替换现有列表，并做页内去重；lastId 从本页重新起算
    /// - reset=false（加载更多）：按 lastId 游标追加到现有列表，按成员 id 去重
    /// - total 以服务端返回为准；hasMore 只看「本页原始 list 条数 >= pageSize」
    /// - lastId 取本页原始列表最后一项 id；空页时保留旧 lastId（reset 空页则清为 nil）
    static func applyPage(
        _ state: GroupMemberPagingState,
        page: PageResult<GroupMember>,
        reset: Bool,
        pageSize: Int = GroupMemberPaging.pageSize
    ) -> GroupMemberPagingState {
        let incoming = (page.list ?? []).map(normalize)
        let base = reset ? [] : state.members
        let merged = mergeById(existing: base, incoming: incoming)
        var s = state
        s.members = merged
        s.total = page.total ?? state.total
        s.lastId = incoming.last?.id ?? (reset ? nil : state.lastId)
        s.hasMore = incoming.count >= pageSize
        s.loaded = true
        s.loading = false
        s.error = nil
        return s
    }

    /// 加载失败：保留已加载的列表/total/lastId/hasMore，只记录错误并复位加载态（可重试）
    static func fail(_ state: GroupMemberPagingState, error: String) -> GroupMemberPagingState {
        var s = state
        s.loading = false
        s.error = error
        return s
    }

    /// 按成员记录 id（GroupMember.id）去重：保留先出现项，跳过重复项
    static func mergeById(existing: [GroupMember], incoming: [GroupMember]) -> [GroupMember] {
        guard !incoming.isEmpty else { return existing }
        var seen = Set(existing.map(\.id))
        var out = existing
        out.reserveCapacity(existing.count + incoming.count)
        for member in incoming where seen.insert(member.id).inserted {
            out.append(member)
        }
        return out
    }

    /// 头像框缩放兜底 1（服务端可空）
    static func normalize(_ member: GroupMember) -> GroupMember {
        var m = member
        if m.avatarFrameScale == nil {
            m.avatarFrameScale = 1.0
        }
        return m
    }
}

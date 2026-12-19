import Foundation

/// 站内通知（对齐后端 AppNotificationRespVO / 安卓 NotificationApi）
struct NotificationItem: Decodable, Identifiable {
    let id: Int64
    let category: String?
    let type: String?
    let title: String?
    let content: String?
    let bizType: String?
    let bizId: Int64?
    let jumpTarget: String?
    /// 业务扩展 JSON：commentId / operatorUserId / kind / important / actionLabel 等
    let extra: String?
    let readStatus: Int?
    let createTime: Int64?

    init(
        id: Int64,
        category: String? = nil,
        type: String? = nil,
        title: String? = nil,
        content: String? = nil,
        bizType: String? = nil,
        bizId: Int64? = nil,
        jumpTarget: String? = nil,
        extra: String? = nil,
        readStatus: Int? = 0,
        createTime: Int64? = nil
    ) {
        self.id = id
        self.category = category
        self.type = type
        self.title = title
        self.content = content
        self.bizType = bizType
        self.bizId = bizId
        self.jumpTarget = jumpTarget
        self.extra = extra
        self.readStatus = readStatus
        self.createTime = createTime
    }

    private enum CodingKeys: String, CodingKey {
        case id, category, type, title, content, bizType, bizId, jumpTarget, extra, readStatus, createTime
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int64.self, forKey: .id)
        category = try c.decodeIfPresent(String.self, forKey: .category)
        type = try c.decodeIfPresent(String.self, forKey: .type)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        content = try c.decodeIfPresent(String.self, forKey: .content)
        bizType = try c.decodeIfPresent(String.self, forKey: .bizType)
        bizId = try c.decodeIfPresent(Int64.self, forKey: .bizId)
        jumpTarget = try c.decodeIfPresent(String.self, forKey: .jumpTarget)
        extra = try c.decodeIfPresent(String.self, forKey: .extra)
        readStatus = try c.decodeIfPresent(Int.self, forKey: .readStatus)
        // 后端 LocalDateTime 由 TimestampLocalDateTimeSerializer 序列化为毫秒时间戳；
        // 兼容极少数字符串 / 浮点序列化，避免整条通知解码失败
        if let v = try? c.decodeIfPresent(Int64.self, forKey: .createTime) {
            createTime = v
        } else if let d = try? c.decodeIfPresent(Double.self, forKey: .createTime) {
            createTime = Int64(d)
        } else if let s = try? c.decodeIfPresent(String.self, forKey: .createTime), let v = Int64(s) {
            createTime = v
        } else {
            createTime = nil
        }
    }

    var isUnread: Bool { (readStatus ?? 0) == 0 }

    func withReadStatus(_ status: Int) -> NotificationItem {
        NotificationItem(
            id: id,
            category: category,
            type: type,
            title: title,
            content: content,
            bizType: bizType,
            bizId: bizId,
            jumpTarget: jumpTarget,
            extra: extra,
            readStatus: status,
            createTime: createTime
        )
    }

    // MARK: - extra JSON 解析（对齐安卓 extraLong / JSONObject.opt*）

    private var extraDictionary: [String: Any] {
        guard let extra, !extra.isEmpty,
              let data = extra.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        return obj
    }

    /// 正整数扩展字段（缺失 / <=0 返回 nil，对齐安卓 extraLong）
    func extraLong(_ key: String) -> Int64? {
        guard let raw = extraDictionary[key] else { return nil }
        let value: Int64?
        if let n = raw as? NSNumber {
            value = n.int64Value
        } else if let s = raw as? String {
            value = Int64(s)
        } else {
            value = nil
        }
        guard let value, value > 0 else { return nil }
        return value
    }

    func extraString(_ key: String) -> String? {
        guard let raw = extraDictionary[key] else { return nil }
        if raw is NSNull { return nil }
        if let s = raw as? String { return s }
        if let n = raw as? NSNumber { return n.stringValue }
        return nil
    }

    func extraBool(_ key: String) -> Bool? {
        guard let raw = extraDictionary[key] else { return nil }
        if raw is NSNull { return nil }
        if let n = raw as? NSNumber { return n.boolValue }
        if let s = raw as? String {
            switch s.lowercased() {
            case "true", "1": return true
            case "false", "0": return false
            default: return nil
            }
        }
        return nil
    }
}

/// /unread-count 返回 {total, byCategory:{...}}
struct NotificationUnread: Decodable {
    let total: Int64?
    let byCategory: [String: Int64]?
}

struct NotificationPage: Decodable {
    let total: Int64?
    let list: [NotificationItem]?
}

struct MarkReadReq: Encodable {
    let ids: [Int64]
}

extension Notification.Name {
    /// 站内通知未读变化（已读 / 全部已读 / 删除成功；系统消息页监听刷新未读角标）
    static let jjtNotificationUnreadChanged = Notification.Name("jjtNotificationUnreadChanged")
}

/// 站内通知接口（`app-api/im/notification/*`，对齐安卓 NotificationApi）
enum NotificationAPI {

    static func list(category: String? = nil, pageNo: Int = 1, pageSize: Int = 20) async throws -> NotificationPage {
        var query: [String: String] = ["pageNo": "\(pageNo)", "pageSize": "\(pageSize)"]
        if let category { query["category"] = category }
        return try await APIClient.shared.get("app-api/im/notification/list", query: query)
    }

    static func unreadCount() async throws -> NotificationUnread {
        try await APIClient.shared.get("app-api/im/notification/unread-count")
    }

    static func markRead(ids: [Int64]) async throws -> Bool {
        let ok: Bool = try await APIClient.shared.put("app-api/im/notification/read", body: MarkReadReq(ids: ids))
        return ok
    }

    static func markAllRead(category: String? = nil) async throws -> Bool {
        let query: [String: String] = category.map { ["category": $0] } ?? [:]
        let ok: Bool = try await APIClient.shared.put("app-api/im/notification/read-all", query: query)
        return ok
    }

    static func delete(id: Int64) async throws -> Bool {
        let ok: Bool = try await APIClient.shared.delete("app-api/im/notification/delete", query: ["id": "\(id)"])
        return ok
    }
}

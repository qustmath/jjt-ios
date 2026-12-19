import SwiftUI

/// 通知跳转目标（集中封装，后续新页面（组局 V2 / 新 Space 等）只需替换 `NotificationDestinationView` 的映射）
enum NotificationDestination {
    case post(postId: Int64, commentId: Int64, showReportFeedback: Bool)
    case editPost(postId: Int64)
    case newPost
    case user(userId: Int64)
    case friendApplies
    case groupEvent(eventId: Int64)
    case newGroupEvent
    case editGroupEventDraft(eventId: Int64)
    case resubmitGroupEvent(eventId: Int64)
    case orderDetail(orderId: Int64)
    case orderList
    case couponCenter
    case groupChat(imGroupId: String, title: String?)
    case groupSettings(imGroupId: String)
    case chat(peerId: String, title: String?)
    case pageant
    case ticketWallet
    case activity(activityId: Int64)
    case walletHome
    case wallet(walletType: String)
    case fallback(title: String?, content: String?)
}

/// fullScreenCover(item:) 载体
struct NotificationRoute: Identifiable {
    let id = UUID()
    let destination: NotificationDestination

    init(destination: NotificationDestination) {
        self.destination = destination
    }
}

/// 站内通知跳转分发（对齐安卓 NotificationRouter）：
/// 优先级：`bizType + bizId` → 轻量存在性检查（帖子/组局/用户各一次详情接口）→ 具体页面；
/// 不存在/检查失败 → `jumpTarget` / 操作目标路由 → 都不行 → 兜底页（展示通知原文，不白屏）。
/// 订单列表页本身能承载空态，不做预检（与安卓 §6.9 一致）。
enum NotificationRouter {

    /// 帖子作者收到举报通知（进入详情后拉最近一条举报反馈）
    private static let typeReportAuthor = "report_author"

    static func resolve(_ item: NotificationItem) async -> NotificationDestination {
        let id = item.bizId
        // 审核未通过：直接进编辑页（帖子/组局），比看详情更符合处理动作
        if item.type == "audit_reject", let id {
            switch item.bizType ?? "" {
            case "post":
                return .editPost(postId: id)
            case "group_event":
                // 对齐 Android：audit_reject（单数）仅由 legacy 审核后台发送，旧局已被置为草稿(-1)，
                // 直接进草稿编辑页；V2 拒审通知类型为 audit_rejected，经 bizType 进详情页后
                // 再由详情页「去重审」进入 CreateGroupEventV2View(resubmitId:)。
                return .editGroupEventDraft(eventId: id)
            default:
                break
            }
        }
        switch item.bizType ?? "" {
        case "post":
            return await openPost(item)
        case "user":
            return await openUser(item)
        case "group_event":
            return await openGroupEvent(item)
        case "friend_apply":
            return .friendApplies
        case "activity":
            let isPageant = item.jumpTarget == "pageant" || (item.type?.hasPrefix("pageant") == true)
            return isPageant ? .pageant : .ticketWallet
        case "pageant":
            return .pageant
        case "group":
            if let id { return await openGroup(id: id, item: item) }
            return fallback(item)
        case "order":
            if let id { return await orderDestination(orderId: id, fallbackItem: item) }
            return .orderList
        case "coupon", "stamp":
            return .couponCenter
        default:
            return byJumpTarget(item)
        }
    }

    /// 帖子跳转（互动消息按帖点击 / 通知行 / 官方操作 target 共用）：先查详情确认目标存在
    static func postDestination(
        postId: Int64,
        commentId: Int64 = 0,
        reportFeedback: Bool = false,
        fallbackItem: NotificationItem? = nil
    ) async -> NotificationDestination {
        do {
            _ = try await SocialAPI.postDetail(id: postId)
            return .post(postId: postId, commentId: commentId, showReportFeedback: reportFeedback)
        } catch let error as APIError {
            if case .business = error {
                return fallback(
                    fallbackItem,
                    titleOverride: "内容已不存在",
                    contentOverride: "该帖子已被删除或暂不可用。"
                )
            }
            return byJumpTarget(fallbackItem)
        } catch {
            return byJumpTarget(fallbackItem)
        }
    }

    private static func openPost(_ item: NotificationItem) async -> NotificationDestination {
        guard let id = item.bizId else { return byJumpTarget(item) }
        let commentId = item.extraLong("commentId") ?? 0
        let reportFeedback = item.type == typeReportAuthor
        return await postDestination(
            postId: id,
            commentId: commentId,
            reportFeedback: reportFeedback,
            fallbackItem: item
        )
    }

    private static func openGroupEvent(_ item: NotificationItem) async -> NotificationDestination {
        guard let id = item.bizId else { return byJumpTarget(item) }
        do {
            _ = try await GroupEventAPI.v2Detail(id: id)
            return .groupEvent(eventId: id)
        } catch {
            return byJumpTarget(item)
        }
    }

    private static func openUser(_ item: NotificationItem) async -> NotificationDestination {
        guard let id = item.bizId else { return byJumpTarget(item) }
        return await userDestination(userId: id, fallbackItem: item)
    }

    private static func userDestination(userId: Int64, fallbackItem: NotificationItem?) async -> NotificationDestination {
        do {
            let users = try await UserAPI.getUserInfoList(ids: [userId])
            if !users.isEmpty { return .user(userId: userId) }
            return byJumpTarget(fallbackItem)
        } catch {
            return byJumpTarget(fallbackItem)
        }
    }

    /// 群通知只带本地群 id，需要换出腾讯 imGroupId 才能进聊天（对齐安卓 openGroup）
    private static func openGroup(id: Int64, item: NotificationItem) async -> NotificationDestination {
        do {
            let group = try await GroupAPI.get(id: id)
            guard let imGroupId = group.imGroupId, !imGroupId.isEmpty else {
                return fallback(item)
            }
            if item.jumpTarget == "group-settings" {
                return .groupSettings(imGroupId: imGroupId)
            }
            return .groupChat(imGroupId: imGroupId, title: group.name ?? "群聊")
        } catch {
            return fallback(item)
        }
    }

    /// 订单跳转（iOS OrderDetailView 无空态，先查详情，目标不存在/失败进兜底页避免一直转圈）
    private static func orderDestination(orderId: Int64, fallbackItem: NotificationItem?) async -> NotificationDestination {
        do {
            _ = try await OrderAPI.detail(id: orderId)
            return .orderDetail(orderId: orderId)
        } catch let error as APIError {
            if case .business = error {
                return fallback(
                    fallbackItem,
                    titleOverride: "内容已不存在",
                    contentOverride: "该订单已被删除或暂不可用。"
                )
            }
            return fallback(fallbackItem)
        } catch {
            return fallback(fallbackItem)
        }
    }

    private static func byJumpTarget(_ item: NotificationItem?) -> NotificationDestination {
        guard let item else { return fallback(nil) }
        switch item.jumpTarget ?? "" {
        case "create-post":
            return .newPost
        case "create-group-event":
            return .newGroupEvent
        case "friend-applies":
            return .friendApplies
        case "ticketWallet":
            return .ticketWallet
        case "pageant":
            return .pageant
        case "coupon/my", "coupon/center":
            return .couponCenter
        case "wallet", "walletHome":
            return .walletHome
        case "orders", "order/list":
            return .orderList
        case "order":
            if let id = item.bizId { return .orderDetail(orderId: id) }
            return .orderList
        default:
            return fallback(item)
        }
    }

    private static func fallback(
        _ item: NotificationItem?,
        titleOverride: String? = nil,
        contentOverride: String? = nil
    ) -> NotificationDestination {
        let title = titleOverride ?? item?.title ?? "通知"
        let content = contentOverride ?? item?.content ?? "内容已删除或暂不可用"
        return .fallback(title: title, content: content)
    }

    // MARK: - 官方消息主/次按钮 & 通用路由字符串（对齐安卓 navController.navigate(target)）

    static func resolveAction(_ rawTarget: String, fallbackItem: NotificationItem? = nil) async -> NotificationDestination {
        let target = rawTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else { return fallback(fallbackItem) }

        let querySplit = target.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let rawPath = querySplit.first.map(String.init) ?? ""
        let rawQuery = querySplit.count > 1 ? String(querySplit[1]) : ""

        var query: [String: String] = [:]
        if !rawQuery.isEmpty {
            for pair in rawQuery.split(separator: "&") {
                let kv = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                let rawKey = kv.first.map(String.init) ?? ""
                let key = rawKey.removingPercentEncoding ?? rawKey
                let rawValue = kv.count > 1 ? String(kv[1]) : ""
                query[key] = rawValue.removingPercentEncoding ?? rawValue
            }
        }

        let segments: [String] = rawPath.split(separator: "/").map { seg in
            let s = String(seg)
            return s.removingPercentEncoding ?? s
        }
        guard let first = segments.first else { return fallback(fallbackItem) }

        switch first {
        case "post":
            if segments.count >= 2, let id = Int64(segments[1]) {
                let commentId = Int64(query["commentId"] ?? "") ?? 0
                let reportFeedback = (query["reportFeedback"] ?? "") == "true"
                return await postDestination(
                    postId: id,
                    commentId: commentId,
                    reportFeedback: reportFeedback,
                    fallbackItem: fallbackItem
                )
            }
        case "userProfile", "user":
            if segments.count >= 2, let id = Int64(segments[1]) {
                return await userDestination(userId: id, fallbackItem: fallbackItem)
            }
        case "group-event":
            if segments.count >= 2, let id = Int64(segments[1]) {
                do {
                    _ = try await GroupEventAPI.v2Detail(id: id)
                    return .groupEvent(eventId: id)
                } catch {
                    return fallback(fallbackItem)
                }
            }
        case "order":
            if segments.count >= 2 {
                if segments[1] == "list" { return .orderList }
                if let id = Int64(segments[1]) { return await orderDestination(orderId: id, fallbackItem: fallbackItem) }
            }
            return .orderList
        case "orders":
            return .orderList
        case "coupon":
            return .couponCenter
        case "chat":
            if segments.count >= 2 {
                if segments[1] == "group", segments.count >= 3 {
                    let imGroupId = segments[2]
                    do {
                        _ = try await GroupAPI.get(imGroupId: imGroupId)
                        return .groupChat(imGroupId: imGroupId, title: query["title"])
                    } catch {
                        return fallback(fallbackItem)
                    }
                }
                return .chat(peerId: segments[1], title: query["title"])
            }
        case "group-settings":
            if segments.count >= 2 {
                let imGroupId = segments[1]
                do {
                    _ = try await GroupAPI.get(imGroupId: imGroupId)
                    return .groupSettings(imGroupId: imGroupId)
                } catch {
                    return fallback(fallbackItem)
                }
            }
        case "activity":
            if segments.count >= 2, let id = Int64(segments[1]) {
                do {
                    _ = try await ActivityAPI.get(id: id)
                    return .activity(activityId: id)
                } catch {
                    return fallback(fallbackItem)
                }
            }
        case "wallet":
            if segments.count >= 2, ["rabbit_coin", "radish_coin", "earnings"].contains(segments[1]) {
                return .wallet(walletType: segments[1])
            }
            return .walletHome
        case "walletHome":
            return .walletHome
        case "ticketWallet":
            return .ticketWallet
        case "pageant":
            return .pageant
        case "create-post":
            if let edit = query["editPostId"], let id = Int64(edit) { return .editPost(postId: id) }
            return .newPost
        case "create-group-event":
            if let resubmit = query["resubmitId"], let id = Int64(resubmit), id > 0 {
                return .resubmitGroupEvent(eventId: id)
            }
            if let draft = query["draftId"], let id = Int64(draft), id > 0 {
                return .editGroupEventDraft(eventId: id)
            }
            return .newGroupEvent
        case "friend-applies":
            return .friendApplies
        default:
            break
        }

        // 单段 key（无斜杠）
        switch target {
        case "wallet":
            return .walletHome
        case "walletHome":
            return .walletHome
        case "ticketWallet":
            return .ticketWallet
        case "pageant":
            return .pageant
        case "friend-applies":
            return .friendApplies
        case "create-post":
            return .newPost
        case "create-group-event":
            return .newGroupEvent
        default:
            return fallback(fallbackItem)
        }
    }

    /// 官方号消息入口：单聊会话（荆棘兔 / 客服 / VIP 客服）
    static func officialChatDestination(peerId: String) -> NotificationDestination {
        .chat(peerId: peerId, title: nil)
    }
}

/// 通知目标渲染容器：集中映射到 iOS 现有页面（新页面落地后在这里替换）
struct NotificationDestinationView: View {

    let destination: NotificationDestination

    var body: some View {
        Group {
            switch destination {
            case .post(let postId, let commentId, let showReportFeedback):
                PostDetailView(postId: postId, targetCommentId: commentId, showReportFeedback: showReportFeedback)
            case .editPost(let postId):
                CreatePostView(editPostId: postId)
            case .newPost:
                CreatePostView()
            case .user(let userId):
                UserProfileView(userId: userId)
            case .friendApplies:
                FriendApplyListView()
            case .groupEvent(let eventId):
                GroupEventDetailView(eventId: eventId)
            case .newGroupEvent:
                CreateGroupEventV2View()
            case .editGroupEventDraft(let eventId):
                CreateGroupEventV2View(draftId: eventId)
            case .resubmitGroupEvent(let eventId):
                CreateGroupEventV2View(resubmitId: eventId)
            case .orderDetail(let orderId):
                OrderDetailView(orderId: orderId)
            case .orderList:
                OrderListView()
            case .couponCenter:
                CouponCenterView()
            case .groupChat(let imGroupId, let title):
                ChatView(peerId: imGroupId, isGroup: true, title: title)
            case .groupSettings(let imGroupId):
                GroupSettingsView(imGroupId: imGroupId)
            case .chat(let peerId, let title):
                ChatView(peerId: peerId, isGroup: false, title: title)
            case .pageant:
                PageantHomeView()
            case .ticketWallet:
                TicketWalletView()
            case .activity(let activityId):
                ActivityView(activityId: activityId)
            case .walletHome:
                WalletHomeView()
            case .wallet(let walletType):
                WalletView(walletType: walletType)
            case .fallback(let title, let content):
                NotificationFallbackView(title: title, content: content)
            }
        }
        .notificationToastOverlay()
    }
}

import SwiftUI

/// 官方消息页（对齐安卓 OfficialInboxScreen）：
/// 官方认证头部 + 全部/重要筛选 + 按天分组 + 类别/重要度卡片 + 主/次操作按钮 +
/// 全部已读 + 底部「联系官方」三行（官方号单聊）。
struct OfficialInboxView: View {

    var onBack: (() -> Void)? = nil

    @StateObject private var vm = OfficialInboxViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var onlyImportant = false
    @State private var route: NotificationRoute?

    var body: some View {
        ZStack {
            jjtColor(0x0C0D12).ignoresSafeArea()
            VStack(spacing: 0) {
                header
                channelRow
                content
            }
        }
        .notificationToastOverlay()
        .task { await vm.load() }
        .fullScreenCover(item: $route) { r in
            NotificationDestinationView(destination: r.destination)
        }
    }

    private var visibleMessages: [OfficialMessage] {
        vm.messages.filter { !onlyImportant || $0.important }
    }

    private var dayHeaderIds: Set<Int64> {
        var ids = Set<Int64>()
        var previousDay = ""
        for message in visibleMessages {
            let day = formatOfficialDay(message.item.createTime)
            if day != previousDay {
                previousDay = day
                if !day.isEmpty { ids.insert(message.item.id) }
            }
        }
        return ids
    }

    // MARK: - 顶栏：返回 + 官方认证 + 全部已读

    private var header: some View {
        HStack(spacing: 0) {
            Button {
                if let onBack { onBack() } else { dismiss() }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.75))
                    .frame(width: 40, height: 40)
                    .background(Color.white.opacity(0.045))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.1), lineWidth: 1))
            }
            .buttonStyle(.plain)

            Spacer().frame(width: 12)

            ZStack {
                RoundedRectangle(cornerRadius: 13).fill(jjtColor(0x5BAED7, opacity: 0x1F / 255))
                RoundedRectangle(cornerRadius: 13).stroke(jjtColor(0x79C8EF, opacity: 0x3B / 255), lineWidth: 1)
                Image(systemName: "checkmark.shield")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(jjtColor(0xA4DDF8))
            }
            .frame(width: 39, height: 39)

            Spacer().frame(width: 9)

            VStack(alignment: .leading, spacing: 2) {
                Text("官方消息")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Noir.ivory)
                HStack(spacing: 3) {
                    Image(systemName: "checkmark.seal")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(jjtColor(0x8FC9E2))
                    Text("荆棘兔官方认证")
                        .font(.system(size: 9))
                        .foregroundStyle(jjtColor(0x8FC9E2))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                Task { await vm.markAllRead() }
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(jjtColor(0xA9D9F5))
                    .frame(width: 42, height: 42)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("全部已读")
        }
        .padding(.horizontal, 18)
        .padding(.top, 15)
        .padding(.bottom, 12)
    }

    // MARK: - 频道行：官方后台主动通知 + 全部/重要

    private var channelRow: some View {
        HStack(spacing: 0) {
            Image(systemName: "bell")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.43))
            Spacer().frame(width: 5)
            Text("官方后台主动通知")
                .font(.system(size: 10))
                .foregroundStyle(Color.white.opacity(0.43))
            Spacer()
            HStack(spacing: 0) {
                officialFilterTab("全部", selected: !onlyImportant) { onlyImportant = false }
                officialFilterTab("重要", selected: onlyImportant) { onlyImportant = true }
            }
            .padding(3)
            .background(Color.white.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 11))
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 9)
    }

    private func officialFilterTab(_ label: String, selected: Bool, onClick: @escaping () -> Void) -> some View {
        Button(action: onClick) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(selected ? jjtColor(0xF5EEE9) : Color.white.opacity(0.4))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(selected ? jjtColor(0x2B2931) : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 列表内容

    @ViewBuilder
    private var content: some View {
        if vm.loading {
            VStack(spacing: 0) {
                Spacer()
                ProgressView().tint(jjtColor(0x8FCDF2))
                Spacer()
            }
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    if visibleMessages.isEmpty {
                        Text("暂无官方消息")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.white.opacity(0.3))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 80)
                    }
                    ForEach(visibleMessages) { message in
                        if dayHeaderIds.contains(message.item.id) {
                            HStack {
                                Spacer()
                                Text(formatOfficialDay(message.item.createTime))
                                    .font(.system(size: 9))
                                    .foregroundStyle(Color.white.opacity(0.3))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(Color.white.opacity(0.035))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                Spacer()
                            }
                            .padding(.vertical, 12)
                        }
                        OfficialMessageRow(
                            message: message,
                            onClick: { Task { await vm.markRead(message) } },
                            onAction: { target in handleAction(target, message: message) }
                        )
                    }
                    Text("这里接收官方通知，无需回复")
                        .font(.system(size: 9))
                        .foregroundStyle(Color.white.opacity(0.23))
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)
                        .padding(.bottom, 14)
                    OfficialContactSection { peerId in
                        route = NotificationRoute(
                            destination: NotificationRouter.officialChatDestination(peerId: peerId)
                        )
                    }
                    Spacer().frame(height: 24)
                }
                .padding(.horizontal, 15)
                .padding(.top, 4)
            }
        }
    }

    private func handleAction(_ target: String, message: OfficialMessage) {
        Task { await vm.markRead(message) }
        let trimmed = target.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            let dest = await NotificationRouter.resolveAction(trimmed, fallbackItem: message.item)
            route = NotificationRoute(destination: dest)
        }
    }
}

// MARK: - 模型与 ViewModel

struct OfficialMessage: Identifiable {
    var item: NotificationItem
    let kind: String
    let important: Bool
    let actionLabel: String?
    let actionTarget: String?
    let secondaryLabel: String?
    let secondaryTarget: String?

    var id: Int64 { item.id }
}

@MainActor
final class OfficialInboxViewModel: ObservableObject {

    @Published var loading = true
    @Published var messages: [OfficialMessage] = []

    func load() async {
        loading = true
        do {
            let page = try await NotificationAPI.list(category: "official", pageNo: 1, pageSize: 50)
            messages = (page.list ?? []).map { item in
                OfficialMessage(
                    item: item,
                    kind: Self.nonBlank(item.extraString("kind")) ?? "官方公告",
                    important: item.extraBool("important") ?? false,
                    actionLabel: Self.nonBlank(item.extraString("actionLabel")),
                    actionTarget: Self.nonBlank(item.extraString("actionTarget")),
                    secondaryLabel: Self.nonBlank(item.extraString("secondaryLabel")),
                    secondaryTarget: Self.nonBlank(item.extraString("secondaryTarget"))
                )
            }
            loading = false
        } catch {
            loading = false
            messages = []
            NotificationToastCenter.shared.show("官方消息加载失败")
        }
    }

    /// 已读成功才本地置已读（失败有错误提示且不误标本地已读）
    func markRead(_ message: OfficialMessage) async {
        guard message.item.isUnread else { return }
        do {
            _ = try await NotificationAPI.markRead(ids: [message.item.id])
            if let idx = messages.firstIndex(where: { $0.item.id == message.item.id }) {
                messages[idx].item = messages[idx].item.withReadStatus(1)
            }
            NotificationCenter.default.post(name: .jjtNotificationUnreadChanged, object: nil)
        } catch {
            NotificationToastCenter.shared.show("标记已读失败，请稍后重试")
        }
    }

    func markAllRead() async {
        guard messages.contains(where: { $0.item.isUnread }) else { return }
        do {
            _ = try await NotificationAPI.markAllRead(category: "official")
            messages = messages.map { m in
                var m = m
                m.item = m.item.withReadStatus(1)
                return m
            }
            NotificationCenter.default.post(name: .jjtNotificationUnreadChanged, object: nil)
        } catch {
            NotificationToastCenter.shared.show("全部已读失败，请稍后重试")
        }
    }

    private static func nonBlank(_ s: String?) -> String? {
        guard let s, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return s
    }
}

// MARK: - 官方消息卡片

private struct OfficialMessageRow: View {

    let message: OfficialMessage
    let onClick: () -> Void
    let onAction: (String) -> Void

    private var bubbleShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 6,
            bottomLeadingRadius: 19,
            bottomTrailingRadius: 19,
            topTrailingRadius: 19
        )
    }

    private var kindIcon: String {
        switch message.kind {
        case "邀请奖励": return "gift"
        case "账号安全": return "exclamationmark.shield"
        case "活动通知": return "sparkles"
        case "权益通知": return "checkmark.seal"
        default: return "megaphone"
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 11).fill(jjtColor(0x18232B))
                RoundedRectangle(cornerRadius: 11).stroke(jjtColor(0x7ECBF6, opacity: 0x33 / 255), lineWidth: 1)
                Image(systemName: "checkmark.shield")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(jjtColor(0x9DD8FF))
            }
            .frame(width: 31, height: 31)
            .padding(.top, 3)

            Spacer().frame(width: 8)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Image(systemName: kindIcon)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(message.important ? jjtColor(0xFFABC1) : jjtColor(0xA7D9EF))
                    Spacer().frame(width: 5)
                    Text(message.kind)
                        .font(.system(size: 10))
                        .foregroundStyle(message.important ? jjtColor(0xFFABC1) : jjtColor(0xA7D9EF))
                    Spacer()
                    Text(message.important ? "重要" : "常规")
                        .font(.system(size: 8))
                        .foregroundStyle(message.important ? jjtColor(0xFFC1D1) : Color.white.opacity(0.36))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(
                            message.important
                                ? jjtColor(0xEB4B76, opacity: 0x26 / 255)
                                : Color.white.opacity(0.045)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }

                Spacer().frame(height: 9)

                HStack(spacing: 7) {
                    Text(message.item.title ?? "")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(jjtColor(0xF5EFEB))
                    if message.item.isUnread {
                        Circle()
                            .fill(jjtColor(0xF04F79))
                            .frame(width: 7, height: 7)
                    }
                    Spacer(minLength: 0)
                }

                if let content = message.item.content, !content.isEmpty {
                    Spacer().frame(height: 7)
                    Text(content)
                        .font(.system(size: 12))
                        .lineSpacing(6)
                        .foregroundStyle(
                            message.important
                                ? jjtColor(0xFAEDF2, opacity: 0xB8 / 255)
                                : Color.white.opacity(0.61)
                        )
                }

                if message.actionLabel != nil || message.secondaryLabel != nil {
                    Spacer().frame(height: 12)
                    HStack(spacing: 8) {
                        if let actionLabel = message.actionLabel {
                            Button {
                                onAction(message.actionTarget ?? "")
                            } label: {
                                HStack(spacing: 4) {
                                    Text(actionLabel)
                                        .font(.system(size: 10))
                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 10, weight: .semibold))
                                }
                                .foregroundStyle(
                                    message.important ? jjtColor(0xF7E3EA) : jjtColor(0xC6DCE7)
                                )
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(
                                    message.important
                                        ? jjtColor(0xC5365E, opacity: 0x33 / 255)
                                        : jjtColor(0x68A0BC, opacity: 0x1A / 255)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                            }
                            .buttonStyle(.plain)
                        }
                        if let secondaryLabel = message.secondaryLabel {
                            Button {
                                onAction(message.secondaryTarget ?? "")
                            } label: {
                                Text(secondaryLabel)
                                    .font(.system(size: 10))
                                    .foregroundStyle(jjtColor(0xE8D8B7))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(jjtColor(0xC9A45C, opacity: 0x1A / 255))
                                    .clipShape(RoundedRectangle(cornerRadius: 11))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Spacer().frame(height: 8)

                HStack(spacing: 4) {
                    Spacer()
                    Text(formatOfficialTime(message.item.createTime))
                        .font(.system(size: 8))
                        .foregroundStyle(Color.white.opacity(0.25))
                    if !message.item.isUnread {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.25))
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(
                    colors: message.important
                        ? [jjtColor(0x6A1F39, opacity: 0x7A / 255), jjtColor(0x1C171F)]
                        : [jjtColor(0x1B1C23), jjtColor(0x15161C)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(bubbleShape)
            .overlay(
                bubbleShape.stroke(
                    message.important
                        ? jjtColor(0xEF5B80, opacity: 0x59 / 255)
                        : Color.white.opacity(0.08),
                    lineWidth: 1
                )
            )
            .contentShape(bubbleShape)
            .onTapGesture { onClick() }
        }
        .padding(.bottom, 15)
    }
}

// MARK: - 联系官方（三个官方号单聊入口）

private struct OfficialContactAccount: Identifiable {
    let peerId: String
    let name: String
    let hint: String
    var id: String { peerId }
}

private struct OfficialContactSection: View {

    let onOpenChat: (String) -> Void

    private static let accounts: [OfficialContactAccount] = [
        .init(peerId: "1001", name: "荆棘兔", hint: "官方通知"),
        .init(peerId: "1002", name: "客服", hint: "在线客服"),
        .init(peerId: "1003", name: "VIP客服", hint: "VIP 专属"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("联系官方")
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.4))
                .padding(.top, 8)
                .padding(.bottom, 8)
                .padding(.leading, 2)

            ForEach(Self.accounts) { account in
                Button {
                    onOpenChat(account.peerId)
                } label: {
                    HStack(spacing: 0) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12).fill(jjtColor(0x5BAED7, opacity: 0x1F / 255))
                            RoundedRectangle(cornerRadius: 12).stroke(jjtColor(0x79C8EF, opacity: 0x3B / 255), lineWidth: 1)
                            Image(systemName: "checkmark.shield")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(jjtColor(0xA4DDF8))
                        }
                        .frame(width: 40, height: 40)

                        Spacer().frame(width: 12)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(account.name)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(jjtColor(0xFFF3E5))
                            Text(account.hint)
                                .font(.system(size: 11))
                                .foregroundStyle(Color.white.opacity(0.4))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.25))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 12)
                    .background(Color.white.opacity(0.03))
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.07), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .padding(.bottom, 8)
            }
        }
    }
}

// MARK: - 时间格式化

private func formatOfficialDay(_ ms: Int64?) -> String {
    guard let ms, ms > 0 else { return "" }
    let date = Date(timeIntervalSince1970: TimeInterval(ms) / 1000)
    if Calendar.current.isDateInToday(date) { return "今天" }
    if Calendar.current.isDateInYesterday(date) { return "昨天" }
    let f = DateFormatter()
    f.locale = Locale(identifier: "zh_CN")
    f.dateFormat = "MM 月 dd 日"
    return f.string(from: date)
}

private func formatOfficialTime(_ ms: Int64?) -> String {
    guard let ms, ms > 0 else { return "" }
    let f = DateFormatter()
    f.dateFormat = "HH:mm"
    return f.string(from: Date(timeIntervalSince1970: TimeInterval(ms) / 1000))
}

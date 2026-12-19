import SwiftUI

/// 加号「活动」面板数据层（对齐安卓 ActivityPickViewModel）：
/// 选美取我参与过投票的活动并只保留进行中（phase == 1）；
/// 组局取我参与的 V2 组局并排除已取消(2)/已完结(3)及活动时间已过期的场次。
@MainActor
final class ChatActivityPickViewModel: ObservableObject {

    @Published var loading = true
    @Published var pageants: [MyVotedActivity] = []
    @Published var events: [GroupEventInfo] = []
    @Published var error: String?

    func load() {
        loading = true
        error = nil
        Task { @MainActor in
            do {
                let pageants = try await PageantAPI.myVotedActivities()
                let eventPage = try await GroupEventAPI.v2List(pageSize: 100, tab: "mine_joined")
                self.pageants = pageants.filter { $0.phase == 1 }
                self.events = (eventPage.list ?? []).filter { e in
                    e.status != 2 && e.status != 3 && !GroupEventCard.isEventStarted(e.eventTime)
                }
            } catch {
                self.error = error.localizedDescription
            }
            self.loading = false
        }
    }
}

/// 加号「活动」选择面板（对齐安卓 ActivityPickerSheet）
struct ChatActivityPickerSheet: View {

    let onClose: () -> Void
    let onPick: (_ type: String, _ id: Int64, _ title: String, _ cover: String?) -> Void

    @StateObject private var vm = ChatActivityPickViewModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("我参与的活动")
                .font(.system(size: 15, weight: .semibold, design: .serif))
                .foregroundStyle(Noir.ivory)
            Spacer().frame(height: 10)
            content
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Noir.noir2)
        .onAppear { vm.load() }
    }

    @ViewBuilder
    private var content: some View {
        if vm.loading {
            HStack {
                Spacer()
                ProgressView()
                    .tint(Noir.crimson)
                    .scaleEffect(1.1)
                Spacer()
            }
            .padding(.vertical, 24)
        } else if let error = vm.error {
            VStack(spacing: 10) {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
                    .multilineTextAlignment(.center)
                Button { vm.load() } label: {
                    Text("重试")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Noir.gold)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .background(Noir.gold.opacity(0.12))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
        } else if vm.pageants.isEmpty && vm.events.isEmpty {
            Text("还没有参与中的投票或组局")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.35))
                .padding(.vertical, 24)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(vm.pageants) { a in
                        pageantRow(a)
                    }
                    ForEach(vm.events) { e in
                        eventRow(e)
                    }
                }
            }
            .frame(maxHeight: 380)
        }
    }

    private func pageantRow(_ a: MyVotedActivity) -> some View {
        let title = Self.nonEmpty(a.name) ?? "选美活动"
        return ChatActivityPickRow(cover: a.cover, title: title, badge: "投票中") {
            onPick("pageant", a.id, title, a.cover)
            onClose()
        }
    }

    private func eventRow(_ e: GroupEventInfo) -> some View {
        let title = Self.nonEmpty(e.title) ?? "组局"
        return ChatActivityPickRow(cover: e.coverImage, title: title, badge: "组局") {
            onPick("group_event", e.id, title, e.coverImage)
            onClose()
        }
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// 活动面板行（封面 + 标题 + 类型角标，对齐安卓 ActivityPickRow）
private struct ChatActivityPickRow: View {

    let cover: String?
    let title: String
    let badge: String
    let onTap: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            WebImage(url: webImageURL(cover), contentMode: .fill) {
                LinearGradient(
                    colors: [Color(red: 0x2E/255, green: 0x0A/255, blue: 0x14/255),
                             Color(red: 0x10/255, green: 0x06/255, blue: 0x0A/255)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            }
            .frame(width: 40, height: 40)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Noir.hairlineGold, lineWidth: 1))

            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(Noir.ivory)
                .lineLimit(1)

            Spacer(minLength: 8)

            Text(badge)
                .font(.system(size: 9))
                .foregroundStyle(Noir.gold)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Noir.gold.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

/// 聊天中的活动卡片气泡（对齐安卓 ChatBubble 活动卡片）：封面+标题+类型，点击直达活动页
struct ChatActivityCard: View {

    let activityType: String
    let title: String?
    let cover: String?
    let onTap: () -> Void

    private var isPageant: Bool { activityType == "pageant" }
    private var typeLabel: String { isPageant ? "选美活动" : "组局" }
    private var displayTitle: String {
        if let title {
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return typeLabel
    }

    var body: some View {
        VStack(spacing: 0) {
            if let cover, !cover.isEmpty, webImageURL(cover) != nil {
                WebImage(url: webImageURL(cover), contentMode: .fill) {
                    Color.black.opacity(0.3)
                }
                .frame(width: 200, height: 110)
                .clipped()
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(Noir.goldLight)
                    Text(typeLabel)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Noir.goldLight)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .frame(width: 200, height: 64)
                .background(
                    LinearGradient(
                        colors: [Noir.gold.opacity(0.18),
                                 Color(red: 0x1A/255, green: 0x10/255, blue: 0x12/255)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(displayTitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text("\(typeLabel) · 点击查看")
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(width: 200, alignment: .leading)
        }
        .frame(width: 200)
        .background(Color(red: 0x14/255, green: 0x08/255, blue: 0x0A/255).opacity(0xE6/255))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Noir.gold.opacity(0.35), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .onTapGesture(perform: onTap)
    }
}

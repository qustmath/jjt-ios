import SwiftUI
import ImSDK_Plus

/// 群聊总览：我的群聊 / 群聊大厅（对齐安卓 GroupHallScreen）
///
/// 大厅由服务端 `/im/group/hall` 提供，已排除「已加入」与「仅邀请」；
/// 加入成功后本地立刻从大厅移除并切回「我的群聊」。
/// 我的群聊排序：置顶群最前 → 其余按 max(最后消息时间, 建群时间) 倒序。
struct GroupHallView: View {

    @StateObject private var vm = GroupHallViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var chatTarget: HallChatTarget?
    @State private var showCreateGroup = false
    @State private var pinTarget: GroupInfo?

    private struct HallChatTarget: Identifiable {
        let id: String
        let title: String
    }

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                searchAndCreateRow
                tabBar
                content
            }
        }
        .jjtPageGestures()
        .onAppear { vm.load() }
        .alert("提示", isPresented: Binding(
            get: { vm.error != nil },
            set: { if !$0 { vm.error = nil } }
        )) {
            Button("确定") { vm.error = nil }
        } message: {
            Text(vm.error ?? "")
        }
        .confirmationDialog(
            pinTarget?.name ?? "群聊",
            isPresented: Binding(
                get: { pinTarget != nil },
                set: { if !$0 { pinTarget = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let group = pinTarget {
                Button(vm.isPinned(group) ? "取消置顶该群聊" : "置顶该群聊") {
                    vm.togglePin(group)
                    pinTarget = nil
                }
                Button("取消", role: .cancel) { pinTarget = nil }
            }
        }
        .fullScreenCover(item: $chatTarget, onDismiss: { vm.load() }) { target in
            ChatView(peerId: target.id, isGroup: true, title: target.title)
        }
        .fullScreenCover(isPresented: $showCreateGroup, onDismiss: { vm.load() }) {
            CreateGroupView(onCreated: { imGroupId, name in
                showCreateGroup = false
                chatTarget = HallChatTarget(id: imGroupId, title: name)
            })
        }
    }

    // MARK: - 顶栏

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 40, height: 40)
                    .background(Color.white.opacity(0.05))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.1), lineWidth: 1))
            }
            .buttonStyle(.plain)
            Spacer()
            Text("群聊 · 圈子频道")
                .font(.system(size: 15, weight: .semibold, design: .serif))
                .tracking(2)
                .foregroundStyle(Noir.goldText)
            Spacer()
            Color.clear.frame(width: 34, height: 34)
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    // MARK: - 搜索 + 创建

    private var searchAndCreateRow: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14))
                    .foregroundStyle(Noir.gold)
                TextField("", text: Binding(
                    get: { vm.keyword },
                    set: { vm.setKeyword($0) }
                ))
                .font(.system(size: 12))
                .foregroundStyle(Noir.ivory)
                .tint(Noir.crimsonHot)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .overlay(alignment: .leading) {
                    if vm.keyword.isEmpty {
                        Text("搜索群聊名称或标签")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.25))
                            .allowsHitTesting(false)
                    }
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 44)
            .background(jjtColor(0x1C1016))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(jjtColor(0x7D1B30, opacity: 0.65), lineWidth: 1))

            Button { showCreateGroup = true } label: {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(jjtColor(0xE8CF9A))
                    .frame(width: 44, height: 44)
                    .background(jjtColor(0x8B0A1E, opacity: 0.35))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Noir.gold.opacity(0.4), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("创建群聊")
        }
        .padding(.horizontal, 14)
    }

    // MARK: - 双标签

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(Array(["我的群聊", "群聊大厅"].enumerated()), id: \.offset) { index, label in
                let selected = vm.tab == index
                Button { vm.setTab(index) } label: {
                    Text(label)
                        .font(.system(size: 12, weight: selected ? .semibold : .regular))
                        .foregroundStyle(selected ? jjtColor(0xEAD7AA) : jjtColor(0xA67879))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(selected ? jjtColor(0x8B0A1E, opacity: 0.65) : Color.clear)
                        .clipShape(Capsule())
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(jjtColor(0x1B1016))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(jjtColor(0x7D1B30, opacity: 0.45), lineWidth: 1))
        .padding(.horizontal, 14)
        .padding(.top, 12)
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        if vm.isLoading {
            VStack {
                Spacer()
                ProgressView().tint(Noir.crimson).scaleEffect(0.9)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let list = vm.visibleList
            if list.isEmpty {
                VStack {
                    Text(vm.tab == 0 ? "还没有加入任何群聊" : "没有找到相关群聊")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.28))
                        .padding(.top, 70)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(list) { group in
                            groupCard(group)
                        }
                        if vm.tab == 1 && vm.hallHasMore {
                            Button {
                                vm.loadHall(loadMore: true)
                            } label: {
                                Text(vm.loadingMore ? "加载中…" : "加载更多")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Noir.goldLight)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(Color.white.opacity(0.04))
                                    .clipShape(Capsule())
                                    .overlay(Capsule().stroke(Noir.hairlineGold, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .disabled(vm.loadingMore)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }
            }
        }
    }

    // MARK: - 群卡片

    private func groupCard(_ group: GroupInfo) -> some View {
        let joinable = vm.tab == 1
        let joining = vm.joiningId == group.id
        let unread = vm.tab == 0 ? (group.imGroupId.flatMap { vm.groupUnread[$0] } ?? 0) : 0
        let pinned = vm.tab == 0 && vm.isPinned(group)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                ZStack(alignment: .topTrailing) {
                    groupAvatar(group)
                    if unread > 0 {
                        CountBadge(count: unread)
                            .offset(x: 4, y: -4)
                    }
                }
                .frame(width: 62, height: 62)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        Text(group.name ?? "")
                            .font(.system(size: 15, weight: .semibold, design: .serif))
                            .foregroundStyle(jjtColor(0xF0DFBD))
                            .lineLimit(1)
                        if pinned {
                            Text("置顶")
                                .font(.system(size: 9))
                                .foregroundStyle(Noir.gold)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Noir.gold.opacity(0.12))
                                .clipShape(Capsule())
                                .fixedSize()
                        }
                    }
                    if let desc = group.description,
                       !desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Spacer().frame(height: 5)
                        Text(desc)
                            .font(.system(size: 11))
                            .lineSpacing(4)
                            .foregroundStyle(.white.opacity(0.42))
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            let tags = group.tags ?? []
            if !tags.isEmpty {
                Spacer().frame(height: 10)
                HStack(spacing: 6) {
                    ForEach(Array(tags.prefix(5).enumerated()), id: \.offset) { index, tag in
                        let colors = groupTagColors[index % groupTagColors.count]
                        Text(tag)
                            .font(.system(size: 9))
                            .foregroundStyle(colors.fg)
                            .lineLimit(1)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(colors.accent.opacity(0.16))
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(colors.accent.opacity(0.35), lineWidth: 1))
                    }
                }
            }
            Spacer().frame(height: 12)
            HStack(spacing: 0) {
                HStack(spacing: 5) {
                    Image(systemName: "person.2")
                        .font(.system(size: 11))
                        .foregroundStyle(jjtColor(0xC6A17F))
                    Text("\(group.memberCount ?? 0) 名成员")
                        .font(.system(size: 11))
                        .foregroundStyle(jjtColor(0xC6A17F))
                }
                Spacer()
                if joinable {
                    Button {
                        vm.join(group)
                    } label: {
                        Text(joining ? "加入中…" : "加入群聊")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(jjtColor(0xF2DFB4))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Noir.crimsonDeep.opacity(0.55))
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Noir.gold.opacity(0.5), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(joining)
                }
            }
        }
        .padding(14)
        .background(Color.white.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .stroke(Color.white.opacity(0.08), lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture {
            if !joinable { openGroup(group) }
        }
        .onLongPressGesture(minimumDuration: 0.4) {
            if vm.tab == 0 { pinTarget = group }
        }
    }

    private func groupAvatar(_ group: GroupInfo) -> some View {
        let cover = group.coverImage?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let url = webImageURL(cover.isEmpty ? group.avatar : group.coverImage)
        return WebImage(url: url, contentMode: .fill) {
            ZStack {
                Noir.noir3
                Image(systemName: "person.2.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Noir.gold.opacity(0.5))
            }
        }
        .frame(width: 62, height: 62)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(Noir.gold.opacity(0.35), lineWidth: 1))
    }

    private func openGroup(_ group: GroupInfo) {
        guard let imGroupId = group.imGroupId, !imGroupId.isEmpty else { return }
        chatTarget = HallChatTarget(id: imGroupId, title: group.name ?? "")
    }
}

// MARK: - ViewModel（对齐安卓 GroupHallViewModel）

@MainActor
final class GroupHallViewModel: ObservableObject {

    @Published var tab = 0
    @Published var keyword = ""
    @Published var mine: [GroupInfo] = []
    @Published var hall: [GroupInfo] = []
    @Published var isLoading = true
    @Published var joiningId: Int64?
    /// 已置顶群的 imGroupId（来自 IM 会话；我的群聊据此排最前）
    @Published var pinnedGroupIds: Set<String> = []
    /// imGroupId -> 未读数（我的群聊卡片角标）
    @Published var groupUnread: [String: Int] = [:]
    @Published var hallPage = 1
    @Published var hallTotal: Int64 = 0
    @Published var loadingMore = false
    @Published var error: String?

    private var hallRequestSeq = 0

    struct GroupConversationInfo {
        let lastTime: Int64
        let pinned: Bool
        let unread: Int
    }

    var hallHasMore: Bool {
        Int64(hall.count) < hallTotal
    }

    var visibleList: [GroupInfo] {
        let kw = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        if tab == 0 {
            guard !kw.isEmpty else { return mine }
            return mine.filter { group in
                if let name = group.name,
                   name.range(of: kw, options: .caseInsensitive) != nil { return true }
                return (group.tags ?? []).contains { $0.range(of: kw, options: .caseInsensitive) != nil }
            }
        }
        return hall
    }

    func isPinned(_ group: GroupInfo) -> Bool {
        guard let gid = group.imGroupId else { return false }
        return pinnedGroupIds.contains(gid)
    }

    func load() {
        Task {
            await loadMine()
            await performLoadHall(loadMore: false)
        }
    }

    private func loadMine() async {
        do {
            _ = try? await ImManager.shared.ensureLoggedIn()
            let list = try await GroupAPI.list()
            let convInfo = await fetchGroupConvInfo()
            mine = sortMine(list, convInfo: convInfo)
            pinnedGroupIds = Set(convInfo.filter { $0.value.pinned }.map { $0.key })
            groupUnread = convInfo.mapValues { $0.value.unread }
            isLoading = false
        } catch {
            isLoading = false
            self.error = error.localizedDescription
        }
    }

    /// 置顶/取消置顶某个群：写 IM 会话（与消息首页同一份置顶状态），成功后重排
    func togglePin(_ group: GroupInfo) {
        guard let gid = group.imGroupId, !gid.isEmpty else { return }
        let convId = "group_\(gid)"
        let target = !pinnedGroupIds.contains(gid)
        Task {
            do {
                try await ImManager.shared.pinConversation(convId, pinned: target)
                await loadMine()
            } catch {
                self.error = "置顶失败，请重试"
            }
        }
    }

    /**
     我的群聊排序（对齐安卓）：
     1) 置顶群最前——与消息首页同口径，置顶状态来自 IM 会话（SDK 持久化）
     2) 其余按「最后消息时间 / 建群时间」取大值倒序
     */
    private func sortMine(_ list: [GroupInfo], convInfo: [String: GroupConversationInfo]) -> [GroupInfo] {
        list.sorted { a, b in
            let infoA = a.imGroupId.flatMap { convInfo[$0] }
            let infoB = b.imGroupId.flatMap { convInfo[$0] }
            let pinnedA = infoA?.pinned ?? false
            let pinnedB = infoB?.pinned ?? false
            if pinnedA != pinnedB { return pinnedA }
            let timeA = max(infoA?.lastTime ?? 0, a.createTime ?? 0)
            let timeB = max(infoB?.lastTime ?? 0, b.createTime ?? 0)
            return timeA > timeB
        }
    }

    /// 群会话的（最后消息时间、是否置顶、未读数）；SDK 还没有会话的群不在表里，用建群时间兜底
    private func fetchGroupConvInfo() async -> [String: GroupConversationInfo] {
        guard let list = try? await ImManager.shared.conversationList() else { return [:] }
        var map: [String: GroupConversationInfo] = [:]
        for conv in list {
            guard conv.type == .GROUP, let gid = conv.groupID, !gid.isEmpty else { continue }
            let lastMs = Int64((conv.lastMessage?.timestamp?.timeIntervalSince1970 ?? 0) * 1000)
            map[gid] = GroupConversationInfo(
                lastTime: lastMs,
                pinned: conv.isPinned,
                unread: Int(conv.unreadCount)
            )
        }
        return map
    }

    func loadHall(loadMore: Bool = false) {
        Task { await performLoadHall(loadMore: loadMore) }
    }

    private func performLoadHall(loadMore: Bool) async {
        if loadMore && loadingMore { return }
        let nextPage = loadMore ? hallPage + 1 : 1
        if loadMore {
            loadingMore = true
        } else {
            loadingMore = false
        }
        hallRequestSeq += 1
        let seq = hallRequestSeq
        do {
            let kw = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
            let page = try await GroupAPI.hall(
                pageNo: nextPage,
                pageSize: 20,
                keyword: kw.isEmpty ? nil : kw
            )
            guard seq == hallRequestSeq else { return }
            let incoming = page.list ?? []
            if loadMore {
                hall.append(contentsOf: incoming)
            } else {
                hall = incoming
            }
            hallPage = nextPage
            hallTotal = page.total ?? 0
            isLoading = false
            loadingMore = false
        } catch {
            guard seq == hallRequestSeq else { return }
            isLoading = false
            loadingMore = false
            self.error = error.localizedDescription
        }
    }

    func setTab(_ tab: Int) {
        self.tab = tab
        if tab == 1 && hall.isEmpty { loadHall() }
    }

    func setKeyword(_ keyword: String) {
        self.keyword = keyword
        hallPage = 1
        loadHall()
    }

    func join(_ group: GroupInfo) {
        guard joiningId == nil else { return }
        joiningId = group.id
        Task {
            defer { joiningId = nil }
            do {
                _ = try await GroupAPI.join(groupId: group.id)
                // 加入成功：大厅移除 + 切回我的群聊，然后整表重拉（排序/置顶以服务端+IM 为准）
                hall.removeAll { $0.id == group.id }
                tab = 0
                let list = try await GroupAPI.list()
                let convInfo = await fetchGroupConvInfo()
                mine = sortMine(list, convInfo: convInfo)
                pinnedGroupIds = Set(convInfo.filter { $0.value.pinned }.map { $0.key })
                groupUnread = convInfo.mapValues { $0.value.unread }
                isLoading = false
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

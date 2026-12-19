import SwiftUI
import Foundation

/// 圈友通讯录（对齐安卓 ContactsScreen）
///
/// 三段：星标圈友（置顶）→ 亲密度好友（荆棘之火 + 连续互动天数）→ 其余按拼音 A-Z。
/// 拼音首字母用系统 ICU（Mandarin-Latin + 去声调），不引第三方拼音库；
/// 星标/取消星标回写 `PUT /member/follow/star`，与好友列表/聊天信息页共用同一份后端状态。
struct ContactsView: View {

    var onBack: (() -> Void)? = nil

    @StateObject private var vm = ContactsViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var peerProfileId: Int64?
    @State private var chatTarget: ContactChatTarget?
    @State private var starTarget: StarTarget?

    private struct ContactChatTarget: Identifiable {
        let id: Int64
        let title: String
    }

    private struct StarTarget: Identifiable {
        let userId: Int64
        let nickname: String
        /// true = 设为星标；false = 取消星标
        let target: Bool
        var id: String { "\(userId)-\(target)" }
    }

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                Rectangle().fill(Noir.goldLine).frame(height: 1)

                if vm.isLoading, !vm.hasContent {
                    Spacer()
                    ProgressView().tint(Noir.crimson)
                    Spacer()
                } else if let loadError = vm.loadError, !vm.hasContent {
                    Spacer()
                    loadErrorView(loadError)
                    Spacer()
                } else if !vm.hasContent {
                    emptyView
                } else {
                    contentList
                }
            }
        }
        .jjtPageGestures()
        .onAppear { vm.loadIfNeeded() }
        .alert("提示", isPresented: Binding(
            get: { vm.error != nil },
            set: { if !$0 { vm.clearError() } }
        )) {
            Button("确定") { vm.clearError() }
        } message: {
            Text(vm.error ?? "")
        }
        .alert(starTarget.map { $0.nickname.isEmpty ? "圈友" : $0.nickname } ?? "", isPresented: Binding(
            get: { starTarget != nil },
            set: { if !$0 { starTarget = nil } }
        )) {
            if let target = starTarget {
                Button(target.target ? "星标" : "取消星标",
                       role: target.target ? nil : ButtonRole.destructive) {
                    vm.setStarred(userId: target.userId, starred: target.target)
                    starTarget = nil
                }
                Button(target.target ? "取消" : "保留", role: .cancel) { starTarget = nil }
            }
        } message: {
            if let target = starTarget {
                Text(target.target ? "星标后，该圈友会置顶在星标好友分组。" : "取消星标后，该圈友会回到字母分组。")
            }
        }
        .fullScreenCover(isPresented: Binding(
            get: { peerProfileId != nil },
            set: { if !$0 { peerProfileId = nil } }
        ), onDismiss: { vm.reload() }) {
            if let id = peerProfileId {
                UserProfileView(userId: id)
            }
        }
        .fullScreenCover(item: $chatTarget, onDismiss: { vm.reload() }) { target in
            ChatView(peerId: String(target.id), isGroup: false, title: target.title)
        }
    }

    // MARK: - 顶栏

    private var topBar: some View {
        HStack(spacing: 12) {
            Button {
                if let onBack { onBack() } else { dismiss() }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 40, height: 40)
                    .background(Color.white.opacity(0.05))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.1), lineWidth: 1))
            }
            .buttonStyle(.plain)
            Text("圈友")
                .font(.system(size: 18, weight: .semibold, design: .serif))
                .foregroundStyle(Noir.ivory)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    // MARK: - 空态 / 失败重试

    private var emptyView: some View {
        VStack(spacing: 0) {
            Text("暂无圈友，去广场认识新同好吧")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.3))
                .padding(.top, 80)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private func loadErrorView(_ message: String) -> some View {
        VStack(spacing: 10) {
            Text("加载失败，请重试")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.35))
            Text(message)
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.22))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Button { vm.load() } label: {
                Text("重试")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Noir.goldLight)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    .overlay(Capsule().stroke(Noir.hairlineGold, lineWidth: 1))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
    }

    // MARK: - 列表（分段 + 字母索引）

    private var contentList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    // 星标圈友
                    if !vm.starred.isEmpty {
                        sectionHeader(icon: "star.fill", title: "星标好友", color: Noir.gold, hint: "")
                        ForEach(vm.starred) { user in
                            contactRow(user, showDays: false)
                        }
                    }
                    // 亲密度好友
                    if !vm.intimate.isEmpty {
                        sectionHeader(
                            icon: "flame.fill",
                            title: "亲密度好友",
                            color: Color(red: 0xFF/255, green: 0x9A/255, blue: 0x68/255),
                            hint: "荆棘之火"
                        )
                        ForEach(vm.intimate) { user in
                            contactRow(user, showDays: true)
                        }
                    }
                    // 其余按拼音字母
                    ForEach(vm.groups) { group in
                        letterHeader(group.letter)
                        ForEach(group.users) { user in
                            contactRow(user, showDays: false)
                        }
                    }
                }
                .padding(.bottom, 24)
            }
            .overlay(alignment: .trailing) {
                if !vm.groups.isEmpty {
                    letterIndexBar(proxy: proxy)
                }
            }
        }
    }

    private func sectionHeader(icon: String, title: String, color: Color, hint: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .resizable()
                .scaledToFit()
                .frame(width: 13, height: 13)
                .foregroundStyle(color)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(color)
            if !hint.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(hint)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.25))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 18)
        .padding(.trailing, 16)
        .padding(.top, 18)
        .padding(.bottom, 8)
    }

    private func letterHeader(_ letter: String) -> some View {
        Text(letter)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Noir.gold.opacity(0.8))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(Noir.noir2.opacity(0.6))
            .id("letter-\(letter)")
    }

    private func letterIndexBar(proxy: ScrollViewProxy) -> some View {
        VStack(spacing: 1) {
            ForEach(vm.groups) { group in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        proxy.scrollTo("letter-\(group.letter)", anchor: .top)
                    }
                } label: {
                    Text(group.letter)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Noir.gold.opacity(0.85))
                        .frame(width: 16, height: 15)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 6)
    }

    // MARK: - 圈友行

    private func contactRow(_ user: FollowUser, showDays: Bool) -> some View {
        Button {
            peerProfileId = user.userId
        } label: {
            HStack(spacing: 12) {
                AppAvatar(url: user.avatar, size: 48)
                    .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(user.nickname ?? "用户\(user.userId)")
                            .font(.system(size: 14))
                            .foregroundStyle(Noir.ivory)
                            .lineLimit(1)
                        if let vip = user.vipLevel,
                           !vip.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            NotificationVipChip(
                                name: vip,
                                levelInTier: user.levelInTier,
                                colorHex: user.vipLevelColor
                            )
                        }
                    }
                    if user.starred == true {
                        HStack(spacing: 4) {
                            Image(systemName: "star.fill")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 9, height: 9)
                                .foregroundStyle(Noir.goldLight)
                            Text("星标圈友")
                                .font(.system(size: 9))
                                .foregroundStyle(Noir.goldLight)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if showDays, let days = user.continuousDays, days > 0 {
                    daysPill(days)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                starTarget = StarTarget(
                    userId: user.userId,
                    nickname: user.nickname ?? "圈友",
                    target: !(user.starred == true)
                )
            } label: {
                Label(user.starred == true ? "取消星标" : "星标圈友",
                      systemImage: user.starred == true ? "star.fill" : "star")
            }
            Button {
                chatTarget = ContactChatTarget(
                    id: user.userId,
                    title: user.nickname ?? "用户\(user.userId)"
                )
            } label: {
                Label("发消息", systemImage: "bubble.left")
            }
            Button {
                peerProfileId = user.userId
            } label: {
                Label("查看主页", systemImage: "person")
            }
        }
    }

    private func daysPill(_ days: Int) -> some View {
        let flameColor = Color(red: 0xFF/255, green: 0x9A/255, blue: 0x68/255)
        return HStack(spacing: 0) {
            Image(systemName: "flame.fill")
                .resizable()
                .scaledToFit()
                .frame(width: 12, height: 12)
                .foregroundStyle(flameColor)
            Spacer().frame(width: 3)
            Text("\(days)")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(flameColor)
            Text("天")
                .font(.system(size: 8))
                .foregroundStyle(flameColor)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0x58/255, green: 0x11/255, blue: 0x27/255),
                    Color(red: 0x3C/255, green: 0x1C/255, blue: 0x13/255),
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .clipShape(Capsule())
        .overlay(
            Capsule().stroke(
                Color(red: 0xE8/255, green: 0x5D/255, blue: 0x4F/255).opacity(0.35),
                lineWidth: 1
            )
        )
    }
}

// MARK: - 分组模型 + 拼音首字母

struct ContactGroup: Identifiable {
    let letter: String
    let users: [FollowUser]
    var id: String { letter }
}

/// 取昵称首字的拼音首字母；非中文按自身大写；取不到归 #（对齐安卓 ContactsScreen.firstLetter）
private func contactsFirstLetter(_ name: String) -> String {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let first = trimmed.first else { return "#" }
    // ASCII 快速路径：字母转大写，其余（数字/符号）归 #
    if first.unicodeScalars.count == 1,
       let scalar = first.unicodeScalars.first,
       scalar.value < 128 {
        let upper = String(first).uppercased()
        if let scalar = upper.unicodeScalars.first,
           upper.unicodeScalars.count == 1,
           scalar.value >= 65, scalar.value <= 90 {
            return upper
        }
        return "#"
    }
    // 中文走系统 ICU「Han-Latin」转写 + 去声调；日文假名等非拉丁文字取不到 A-Z 归 #
    let latin = String(first)
        .applyingTransform(.mandarinToLatin, reverse: false)?
        .folding(options: .diacriticInsensitive, locale: nil) ?? ""
    if let letter = latin.uppercased().first(where: { $0.isLetter }),
       letter.unicodeScalars.count == 1,
       let scalar = letter.unicodeScalars.first,
       scalar.value >= 65, scalar.value <= 90 {
        return String(letter)
    }
    return "#"
}

// MARK: - ViewModel

@MainActor
final class ContactsViewModel: ObservableObject {

    @Published var isLoading = true
    @Published var starred: [FollowUser] = []
    @Published var intimate: [FollowUser] = []
    @Published var groups: [ContactGroup] = []
    /// 首次加载失败（页面显示失败重试态）
    @Published var loadError: String?
    /// 操作失败（星标切换等，弹窗提示，不打断已有内容）
    @Published var error: String?
    @Published var busyStarIds: Set<Int64> = []

    private var allFriends: [FollowUser] = []
    private var didLoad = false
    private var loadToken = 0

    var hasContent: Bool {
        !starred.isEmpty || !intimate.isEmpty || !groups.isEmpty
    }

    func loadIfNeeded() {
        guard !didLoad else { return }
        didLoad = true
        load()
    }

    /// 拉取全部互关好友并分三段（对齐安卓 ContactsViewModel.load）
    func load() {
        loadToken += 1
        let token = loadToken
        if !hasContent { isLoading = true }
        loadError = nil
        Task {
            do {
                let page = try await FollowAPI.friends()
                guard token == self.loadToken else { return }
                allFriends = page.list ?? []
                applySegments()
                isLoading = false
                loadError = nil
            } catch {
                guard token == self.loadToken else { return }
                isLoading = false
                if self.hasContent {
                    self.error = error.localizedDescription
                } else {
                    self.loadError = error.localizedDescription
                }
            }
        }
    }

    func reload() {
        load()
    }

    /// 星标/取消星标：回写服务端后本地立即重排，再拉取一次与好友列表/服务端保持最终一致
    func setStarred(userId: Int64, starred: Bool) {
        guard !busyStarIds.contains(userId) else { return }
        busyStarIds = busyStarIds.union([userId])
        Task {
            defer { self.busyStarIds = self.busyStarIds.subtracting([userId]) }
            do {
                _ = try await FollowAPI.star(userId: userId, starred: starred)
                if let idx = self.allFriends.firstIndex(where: { $0.userId == userId }) {
                    self.allFriends[idx].starred = starred
                    self.applySegments()
                }
                if let page = try? await FollowAPI.friends() {
                    self.allFriends = page.list ?? []
                    self.applySegments()
                }
                self.loadError = nil
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    func clearError() { error = nil }

    private func applySegments() {
        let friends = allFriends
        let starred = friends.filter { $0.starred == true }
        let intimate = friends
            .filter { ($0.continuousDays ?? 0) > 0 && $0.starred != true }
            .sorted { ($0.continuousDays ?? 0) > ($1.continuousDays ?? 0) }
        let rest = friends.filter { $0.starred != true && ($0.continuousDays ?? 0) <= 0 }
        let grouped = Dictionary(grouping: rest) { contactsFirstLetter($0.nickname ?? "") }
        let groups = grouped
            .map { ContactGroup(letter: $0.key, users: $0.value) }
            .sorted { a, b in
                if a.letter == "#" { return false }
                if b.letter == "#" { return true }
                return a.letter < b.letter
            }
        self.starred = starred
        self.intimate = intimate
        self.groups = groups
    }
}

import SwiftUI
import UIKit

/// 活动入口卡 / 活动足迹页共享色值（对齐 Android ActivityEntryCard.kt / ActivityFootprintScreen.kt）
enum ActivityFootprintPalette {
    static let gold = Noir.gold
    static let goldLight = Noir.goldLight
    static let goldDim = argb(0xFFD8BD82)
    static let goldTint = argb(0xFFFFE2A1)
    static let crimson = argb(0xFF8F1630)
    static let surfaceDeep = argb(0xFF251018)
    static let hairline = Color.white.opacity(0.08)

    static func argb(_ hex: UInt32) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: Double((hex >> 24) & 0xFF) / 255.0
        )
    }
}

// MARK: - ViewModel（对齐 Android ActivityFootprintViewModel）

@MainActor
final class ActivityFootprintViewModel: ObservableObject {

    @Published var activities: ProfileActivities?
    @Published var loading = true
    @Published var error = false
    /// 正在保存的项 key（scope:refId），防重复提交
    @Published var savingKey: String?
    /// 正在保存 voter-hidden 开关
    @Published var savingVoterHidden = false

    private var loadGeneration = 0
    private var loadTask: Task<Void, Never>?

    func load(userId: Int64) {
        loadGeneration += 1
        let generation = loadGeneration
        loadTask?.cancel()
        // 重拉/切换用户先清旧数据；加载中由 loading 态兜底
        activities = nil
        loading = true
        error = false

        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let data = try await UserAPI.getActivities(userId: userId)
                guard !Task.isCancelled, generation == self.loadGeneration else { return }
                self.activities = data
                self.loading = false
                self.error = false
            } catch is CancellationError {
                return
            } catch {
                if Task.isCancelled { return }
                guard generation == self.loadGeneration else { return }
                self.loading = false
                self.error = true
            }
        }
    }

    /// 保存单项可见性；成功回调后重拉聚合（服务端为权威口径）
    func setVisibility(
        userId: Int64,
        scope: String,
        refId: Int64,
        visible: Bool,
        onDone: @escaping (Bool) -> Void
    ) {
        guard savingKey == nil else { return }
        let key = "\(scope):\(refId)"
        savingKey = key
        Task { [weak self] in
            guard let self else { return }
            defer {
                if self.savingKey == key {
                    self.savingKey = nil
                }
            }
            do {
                _ = try await UserAPI.updateActivityVisibility(
                    scope: scope,
                    refId: refId,
                    visible: visible
                )
                guard !Task.isCancelled else { return }
                onDone(true)
                self.load(userId: userId)
            } catch is CancellationError {
                // 离页/取消不是业务失败，不得回调 onDone(false)
                return
            } catch {
                if Task.isCancelled { return }
                onDone(false)
            }
        }
    }

    /// 恢复/隐藏投票信息（无参赛作品时也能完成设置）
    func setVoterHidden(userId: Int64, hidden: Bool, onDone: @escaping (Bool) -> Void) {
        guard !savingVoterHidden else { return }
        savingVoterHidden = true
        Task { [weak self] in
            guard let self else { return }
            defer { self.savingVoterHidden = false }
            do {
                _ = try await PageantAPI.setVoterHidden(hidden)
                guard !Task.isCancelled else { return }
                onDone(true)
                self.load(userId: userId)
            } catch is CancellationError {
                return
            } catch {
                if Task.isCancelled { return }
                onDone(false)
            }
        }
    }
}

// MARK: - 活动足迹页

private enum ActivityFootprintRoute: Identifiable {
    case pageantEntry(Int64)
    case pageantHome
    case groupEvent(Int64)

    var id: String {
        switch self {
        case .pageantEntry(let id): return "pageant-entry-\(id)"
        case .pageantHome: return "pageant-home"
        case .groupEvent(let id): return "group-event-\(id)"
        }
    }
}

private struct ActivityPrivacyTarget: Equatable {
    let scope: String
    let refId: Int64
    let title: String
    let visible: Bool
}

/// 活动足迹页（票 33）：参赛作品 → 投票人榜 → 进行中组局；本人长按逐项设置可见性。
/// 对齐 Android ActivityFootprintScreen.kt 当前实现；只渲染服务端返回的数据。
struct ActivityFootprintView: View {

    let userId: Int64
    var selfHint: Bool = false
    var onBack: (() -> Void)? = nil

    @StateObject private var vm = ActivityFootprintViewModel()
    @Environment(\.dismiss) private var dismiss

    @State private var privacyTarget: ActivityPrivacyTarget?
    @State private var showVoterHiddenSheet = false
    @State private var route: ActivityFootprintRoute?
    @State private var localToast: String?

    private var isSelf: Bool { vm.activities?.isSelf ?? selfHint }

    var body: some View {
        ZStack(alignment: .top) {
            Noir.noir.ignoresSafeArea()

            topGlow

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    topBar
                    Rectangle()
                        .fill(ActivityFootprintPalette.gold.opacity(0.4))
                        .frame(height: 1)
                    content
                        .padding(.horizontal, 20)
                        .padding(.top, 20)
                        .padding(.bottom, 40)
                }
                .frame(maxWidth: .infinity)
            }

            if let target = privacyTarget {
                ActivityVisibilitySheet(
                    title: target.title,
                    visible: target.visible,
                    saving: vm.savingKey != nil,
                    onSelect: { visible in
                        selectVisibility(target: target, visible: visible)
                    },
                    onClose: {
                        if vm.savingKey == nil { privacyTarget = nil }
                    }
                )
                .zIndex(100)
            }

            if showVoterHiddenSheet {
                VoterHiddenSheet(
                    saving: vm.savingVoterHidden,
                    onRestore: { restoreVoterHidden() },
                    onKeepHidden: {
                        if !vm.savingVoterHidden { showVoterHiddenSheet = false }
                    },
                    onClose: {
                        if !vm.savingVoterHidden { showVoterHiddenSheet = false }
                    }
                )
                .zIndex(100)
            }

            if let localToast {
                VStack {
                    Text(localToast)
                        .font(.system(size: 13))
                        .foregroundStyle(Noir.ivory)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Noir.noir3.opacity(0.95), in: Capsule())
                        .padding(.top, 20)
                    Spacer(minLength: 0)
                }
                .allowsHitTesting(false)
                .zIndex(110)
            }
        }
        .onAppear {
            vm.load(userId: userId)
        }
        .onChange(of: userId) { _, newUserId in
            privacyTarget = nil
            showVoterHiddenSheet = false
            route = nil
            localToast = nil
            vm.load(userId: newUserId)
        }
        .fullScreenCover(item: $route) { destination in
            switch destination {
            case .pageantEntry(let entryId):
                PageantEntryView(entryId: entryId)
            case .pageantHome:
                PageantHomeView()
            case .groupEvent(let eventId):
                GroupEventDetailView(eventId: eventId)
            }
        }
        .jjtPageGestures()
    }

    // MARK: - 顶部光晕 / 顶栏

    private var topGlow: some View {
        RadialGradient(
            colors: [
                ActivityFootprintPalette.argb(0x47870F28),
                Color.clear
            ],
            center: UnitPoint(x: 0.55, y: 0),
            startRadius: 0,
            endRadius: 280
        )
        .frame(maxWidth: .infinity)
        .frame(height: 288)
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Button(action: handleBack) {
                LucideIcon(
                    name: "ic_lucide_chevron_left",
                    size: 19,
                    color: .white.opacity(0.75)
                )
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.white.opacity(0.05)))
                .overlay(Circle().stroke(ActivityFootprintPalette.hairline, lineWidth: 1))
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("返回")

            VStack(alignment: .leading, spacing: 0) {
                Text(isSelf ? "我参与的活动" : "TA 参与的活动")
                    .font(.system(size: 19, weight: .semibold, design: .serif))
                    .foregroundStyle(Noir.ivory)
                    .lineLimit(1)
                Text(isSelf ? "长按活动卡片可设置是否对外可见" : "仅展示对方公开的活动")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.4))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
    }

    private func handleBack() {
        if let onBack {
            onBack()
        } else {
            dismiss()
        }
    }

    // MARK: - 状态分支（严格按 Android 顺序）

    @ViewBuilder
    private var content: some View {
        if vm.loading {
            ProgressView()
                .progressViewStyle(.circular)
                .tint(ActivityFootprintPalette.crimson)
                .frame(maxWidth: .infinity)
                .frame(height: 320)
        } else if vm.error {
            EmptyBlockView(
                title: "加载失败",
                subtitle: "请稍后重试",
                onRetry: { vm.load(userId: userId) }
            )
        } else if let activities = vm.activities {
            loadedContent(activities)
        } else {
            EmptyBlockView(
                title: isSelf ? "暂无参与中的活动" : "对方暂未公开参与活动",
                subtitle: isSelf ? "参与选美或组局后会在这里显示" : "私密活动不会在这里出现"
            )
        }
    }

    private func loadedContent(_ activities: ProfileActivities) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // 已隐藏投票信息时优先给提示条，避免入口无声消失（即使其余项为 0）
            if isSelf && activities.voterHidden == true {
                VoterHiddenBannerView(onTap: { showVoterHiddenSheet = true })
                Spacer().frame(height: 20)
            }
            if (activities.total ?? 0) <= 0 {
                EmptyBlockView(
                    title: isSelf ? "暂无参与中的活动" : "对方暂未公开参与活动",
                    subtitle: isSelf ? "参与选美或组局后会在这里显示" : "私密活动不会在这里出现"
                )
            } else {
                loadedSections(activities)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func loadedSections(_ activities: ProfileActivities) -> some View {
        let firstEntry = activities.pageantEntries?.first
        let events = activities.groupEvents ?? []
        return VStack(alignment: .leading, spacing: 0) {
            if let entry = firstEntry {
                ContestSectionView(
                    entry: entry,
                    isSelf: isSelf,
                    onOpen: { route = .pageantEntry(entry.id) },
                    onLongPress: contestLongPressHandler(entry)
                )
            }
            if let voter = activities.pageantVoter {
                if firstEntry != nil {
                    Spacer().frame(height: 20)
                }
                VoterSectionView(
                    voter: voter,
                    isSelf: isSelf,
                    onOpen: { route = .pageantHome },
                    onLongPress: voterLongPressHandler(voter)
                )
            }
            if !events.isEmpty {
                Spacer().frame(height: 28)
                GroupEventSectionView(
                    events: events,
                    isSelf: isSelf,
                    onOpen: { eventId in route = .groupEvent(eventId) },
                    onLongPress: groupEventLongPressHandler()
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 长按目标（仅本人）

    private func contestLongPressHandler(_ entry: ProfilePageantEntry) -> (() -> Void)? {
        guard isSelf else { return nil }
        return {
            privacyTarget = ActivityPrivacyTarget(
                scope: "pageant_entry",
                refId: 0,
                title: "选美投票 · 我的参赛作品",
                visible: entry.visible != false
            )
        }
    }

    private func voterLongPressHandler(_ voter: ProfileVoterRank) -> (() -> Void)? {
        guard isSelf else { return nil }
        return {
            privacyTarget = ActivityPrivacyTarget(
                scope: "pageant_voter",
                refId: 0,
                title: "选美投票 · 投票人榜单排名",
                visible: voter.visible != false
            )
        }
    }

    private func groupEventLongPressHandler() -> ((ProfileGroupEvent) -> Void)? {
        guard isSelf else { return nil }
        return { event in
            privacyTarget = ActivityPrivacyTarget(
                scope: "group_event",
                refId: event.id,
                title: event.title ?? "组局",
                visible: event.visible != false
            )
        }
    }

    // MARK: - 保存回调（失败保持弹层 + 本页可见提示）

    private func selectVisibility(target: ActivityPrivacyTarget, visible: Bool) {
        vm.setVisibility(
            userId: userId,
            scope: target.scope,
            refId: target.refId,
            visible: visible
        ) { ok in
            if ok {
                if sameActivityTarget(privacyTarget, target: target) {
                    privacyTarget = nil
                }
            } else if sameActivityTarget(privacyTarget, target: target) {
                showLocalToast("保存失败，请重试")
            }
        }
    }

    private func restoreVoterHidden() {
        vm.setVoterHidden(userId: userId, hidden: false) { ok in
            if ok {
                showVoterHiddenSheet = false
            } else {
                showLocalToast("保存失败，请重试")
            }
        }
    }

    private func showLocalToast(_ text: String) {
        withAnimation { localToast = text }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if localToast == text {
                withAnimation { localToast = nil }
            }
        }
    }
}

private func sameActivityTarget(_ current: ActivityPrivacyTarget?, target: ActivityPrivacyTarget) -> Bool {
    guard let current else { return false }
    return current.scope == target.scope && current.refId == target.refId
}

// MARK: - 空态 / 提示条 / SectionHeader

private struct EmptyBlockView: View {
    let title: String
    let subtitle: String
    var onRetry: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            LucideIcon(name: "ic_lucide_lock", size: 30, color: ActivityFootprintPalette.gold)
            Spacer().frame(height: 20)
            Text(title)
                .font(.system(size: 18, design: .serif))
                .foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center)
            Spacer().frame(height: 8)
            Text(subtitle)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.4))
                .multilineTextAlignment(.center)
            if let onRetry {
                Spacer().frame(height: 16)
                Button(action: onRetry) {
                    Text("重试")
                        .font(.system(size: 12))
                        .foregroundStyle(ActivityFootprintPalette.goldLight)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .overlay(
                            Capsule().stroke(ActivityFootprintPalette.gold.opacity(0.5), lineWidth: 1)
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 420)
    }
}

private struct VoterHiddenBannerView: View {
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 0) {
                LucideIcon(
                    name: "ic_lucide_eye_off",
                    size: 14,
                    color: ActivityFootprintPalette.goldLight
                )
                Spacer().frame(width: 8)
                Text("你已隐藏投票信息")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer(minLength: 0)
                Text("去设置")
                    .font(.system(size: 12))
                    .foregroundStyle(ActivityFootprintPalette.goldLight)
                LucideIcon(
                    name: "ic_lucide_chevron_right",
                    size: 14,
                    color: ActivityFootprintPalette.goldLight
                )
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(ActivityFootprintPalette.crimson.opacity(0.16))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(ActivityFootprintPalette.gold.opacity(0.3), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}

private struct FootprintSectionHeader: View {
    let icon: String
    let title: String
    var trailing: String? = nil
    var hidden: Bool = false

    var body: some View {
        HStack(spacing: 0) {
            LucideIcon(name: icon, size: 15, color: ActivityFootprintPalette.goldLight)
            Spacer().frame(width: 8)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
            Spacer(minLength: 0)
            if hidden {
                LucideIcon(
                    name: "ic_lucide_eye_off",
                    size: 11,
                    color: .white.opacity(0.45)
                )
                Spacer().frame(width: 4)
                Text("仅自己可见")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.45))
            } else if let trailing {
                Text(trailing)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.35))
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 选美大卡

private struct ContestSectionView: View {
    let entry: ProfilePageantEntry
    let isSelf: Bool
    let onOpen: () -> Void
    let onLongPress: (() -> Void)?

    private var ownerLabel: String { isSelf ? "我的" : "TA" }
    private var entryTitle: String { "暗夜选美 · \(ownerLabel)参赛作品" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FootprintSectionHeader(
                icon: "ic_lucide_crown",
                title: "选美投票",
                hidden: isSelf && entry.visible == false
            )
            Spacer().frame(height: 12)
            ActivityPressableCard(
                accessibilityLabel: entryTitle,
                onTap: onOpen,
                onLongPress: onLongPress
            ) {
                cardContent
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            coverArea
            statsRow
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [
                    ActivityFootprintPalette.argb(0xB84A0A1A),
                    ActivityFootprintPalette.argb(0xF4140A0E)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .overlay(
            RoundedRectangle(cornerRadius: 26)
                .stroke(ActivityFootprintPalette.gold.opacity(0.32), lineWidth: 1)
        )
    }

    private var coverArea: some View {
        ZStack(alignment: .bottomLeading) {
            coverImage
            LinearGradient(
                colors: [
                    Color.black.opacity(0.1),
                    ActivityFootprintPalette.argb(0xFF170A0F)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            overlayContent
        }
        .frame(maxWidth: .infinity)
        .frame(height: 192)
        .clipped()
    }

    @ViewBuilder
    private var coverImage: some View {
        if let url = webImageURL(entry.cover) {
            WebImage(url: url, contentMode: .fill) { Color.clear }
        } else {
            LinearGradient(
                colors: [
                    ActivityFootprintPalette.argb(0xFF4A0A1A),
                    ActivityFootprintPalette.argb(0xFF170A0F)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private var overlayContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                Text("正在参赛")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(ActivityFootprintPalette.crimson.opacity(0.9)))
                Spacer(minLength: 0)
                if let rank = entry.rank {
                    Text("N°\(rank)")
                        .font(.system(size: 11))
                        .foregroundStyle(ActivityFootprintPalette.goldTint)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.black.opacity(0.55)))
                }
            }
            .padding(16)
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 0) {
                Text(entryTitle)
                    .font(.system(size: 21, weight: .bold, design: .serif))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                LucideIcon(
                    name: "ic_lucide_chevron_right",
                    size: 20,
                    color: ActivityFootprintPalette.goldTint
                )
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var statsRow: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                LucideIcon(
                    name: "ic_lucide_ticket",
                    size: 15,
                    color: ActivityFootprintPalette.goldLight
                )
                Text("当前票数")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.65))
            }
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 4) {
                Text("\(entry.votes ?? 0)")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(ActivityFootprintPalette.goldTint)
                Text("票")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(.bottom, 2)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
    }
}

// MARK: - 投票人榜条卡

private struct VoterSectionView: View {
    let voter: ProfileVoterRank
    let isSelf: Bool
    let onOpen: () -> Void
    let onLongPress: (() -> Void)?

    var body: some View {
        ActivityPressableCard(
            accessibilityLabel: "投票人榜 · 第 \(voter.rank ?? 0) 名",
            onTap: onOpen,
            onLongPress: onLongPress
        ) {
            rowContent
        }
    }

    private var rowContent: some View {
        HStack(spacing: 0) {
            ZStack {
                Circle()
                    .fill(ActivityFootprintPalette.crimson.opacity(0.15))
                LucideIcon(
                    name: "ic_lucide_medal",
                    size: 19,
                    color: ActivityFootprintPalette.goldLight
                )
            }
            .frame(width: 40, height: 40)
            Spacer().frame(width: 12)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text("投票人榜 · 第 \(voter.rank ?? 0) 名")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                    if isSelf && voter.visible == false {
                        LucideIcon(
                            name: "ic_lucide_eye_off",
                            size: 11,
                            color: .white.opacity(0.4)
                        )
                    }
                }
                Spacer().frame(height: 4)
                Text("累计投票 \(voter.votes ?? 0) 票")
                    .font(.system(size: 11))
                    .foregroundStyle(ActivityFootprintPalette.goldDim)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            LucideIcon(
                name: "ic_lucide_chevron_right",
                size: 16,
                color: .white.opacity(0.3)
            )
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color.white.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}

// MARK: - 组局列表

private struct GroupEventSectionView: View {
    let events: [ProfileGroupEvent]
    let isSelf: Bool
    let onOpen: (Int64) -> Void
    let onLongPress: ((ProfileGroupEvent) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FootprintSectionHeader(
                icon: "ic_lucide_calendar_check",
                title: "组局",
                trailing: "\(events.count) 场进行中"
            )
            Spacer().frame(height: 12)
            VStack(alignment: .leading, spacing: 16) {
                ForEach(events) { event in
                    eventRow(event)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func eventRow(_ event: ProfileGroupEvent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if isSelf && event.visible == false {
                HStack(spacing: 4) {
                    LucideIcon(
                        name: "ic_lucide_eye_off",
                        size: 11,
                        color: .white.opacity(0.45)
                    )
                    Text("仅自己可见")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .padding(.bottom, 8)
            }
            ActivityPressableCard(
                accessibilityLabel: event.title ?? "组局",
                onTap: { onOpen(event.id) },
                onLongPress: longPressAction(for: event)
            ) {
                cardContent(event)
            }
        }
    }

    private func longPressAction(for event: ProfileGroupEvent) -> (() -> Void)? {
        guard let onLongPress else { return nil }
        return { onLongPress(event) }
    }

    private func cardContent(_ event: ProfileGroupEvent) -> some View {
        HStack(spacing: 0) {
            ZStack {
                ActivityFootprintPalette.surfaceDeep
                if let url = webImageURL(event.cover) {
                    WebImage(url: url, contentMode: .fill) { Color.clear }
                }
            }
            .frame(width: 124, height: 106)
            .clipShape(RoundedRectangle(cornerRadius: 18))

            Spacer().frame(width: 16)

            VStack(alignment: .leading, spacing: 0) {
                Text(event.title ?? "组局")
                    .font(.system(size: 17, weight: .semibold, design: .serif))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer().frame(height: 8)
                Text(formatEventTime(event.eventTime))
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                if let location = event.location, !location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Spacer().frame(height: 6)
                    HStack(spacing: 4) {
                        LucideIcon(
                            name: "ic_lucide_map_pin",
                            size: 11,
                            color: ActivityFootprintPalette.gold
                        )
                        Text(location)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.5))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                Spacer().frame(height: 8)
                HStack(spacing: 4) {
                    LucideIcon(
                        name: "ic_lucide_users",
                        size: 11,
                        color: ActivityFootprintPalette.goldDim
                    )
                    Text("\(event.currentCount ?? 0)/\(event.participantLimit ?? 0) 人 · 查看详情")
                        .font(.system(size: 10))
                        .foregroundStyle(ActivityFootprintPalette.goldDim)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            LucideIcon(
                name: "ic_lucide_chevron_right",
                size: 17,
                color: .white.opacity(0.3)
            )
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(Color.white.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}

/// yyyy-MM-dd HH:mm:ss → 12月24日 19:30；解析失败原样展示；空/空白返回空串
private func formatEventTime(_ raw: String?) -> String {
    guard let raw else { return "" }
    guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "" }
    let parser = DateFormatter()
    parser.locale = Locale(identifier: "en_US_POSIX")
    parser.timeZone = .current
    parser.dateFormat = "yyyy-MM-dd HH:mm:ss"
    parser.isLenient = false
    guard let date = parser.date(from: raw) else { return raw }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .current
    let comps = calendar.dateComponents([.month, .day, .hour, .minute], from: date)
    guard let month = comps.month,
          let day = comps.day,
          let hour = comps.hour,
          let minute = comps.minute else { return raw }
    return "\(month)月\(day)日 " + String(format: "%02d:%02d", hour, minute)
}

// MARK: - 可见性弹层（本人长按）

private func footprintBottomSafeInset() -> CGFloat {
    let scene = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .first
    guard let scene else { return 0 }
    let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first
    return window?.safeAreaInsets.bottom ?? 0
}

private struct ActivityVisibilitySheet: View {

    let title: String
    let visible: Bool
    let saving: Bool
    let onSelect: (Bool) -> Void
    let onClose: () -> Void

    private var sheetShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 30,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: 30
        )
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.7)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    if !saving { onClose() }
                }

            card
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
    }

    private var card: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color.white.opacity(0.2))
                .frame(width: 40, height: 4)
            Spacer().frame(height: 16)

            HStack(alignment: .center, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.system(size: 20, weight: .semibold, design: .serif))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer().frame(height: 4)
                    Text("设置这项活动是否出现在他人可见的主页中")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button(action: { if !saving { onClose() } }) {
                    LucideIcon(
                        name: "ic_lucide_x",
                        size: 18,
                        color: .white.opacity(0.65)
                    )
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.white.opacity(0.05)))
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(saving)
                .accessibilityLabel("关闭可见性设置")
            }

            Spacer().frame(height: 20)

            HStack(spacing: 12) {
                VisibilityOptionView(
                    selected: visible,
                    enabled: !saving,
                    icon: "ic_lucide_eye",
                    label: "对外可见",
                    subtitle: "他人可以查看并进入",
                    onTap: { onSelect(true) }
                )
                VisibilityOptionView(
                    selected: !visible,
                    enabled: !saving,
                    icon: "ic_lucide_eye_off",
                    label: "仅自己可见",
                    subtitle: "他人页面自动隐藏",
                    onTap: { onSelect(false) }
                )
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 32 + footprintBottomSafeInset())
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(
                stops: [
                    .init(color: ActivityFootprintPalette.argb(0xFF251018), location: 0),
                    .init(color: ActivityFootprintPalette.argb(0xFF0D0B0E), location: 0.65),
                    .init(color: ActivityFootprintPalette.argb(0xFF0D0B0E), location: 1)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(sheetShape)
        .overlay(
            sheetShape
                .stroke(ActivityFootprintPalette.gold.opacity(0.45), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {}
    }
}

// MARK: - 投票信息隐私弹层（提示条去设置）

private struct VoterHiddenSheet: View {

    let saving: Bool
    let onRestore: () -> Void
    let onKeepHidden: () -> Void
    let onClose: () -> Void

    private var sheetShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 30,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: 30
        )
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.7)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    if !saving { onClose() }
                }

            card
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
    }

    private var card: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color.white.opacity(0.2))
                .frame(width: 40, height: 4)
            Spacer().frame(height: 16)

            VStack(alignment: .leading, spacing: 0) {
                Text("投票信息隐私")
                    .font(.system(size: 20, weight: .semibold, design: .serif))
                    .foregroundStyle(.white)
                Spacer().frame(height: 4)
                Text("你已隐藏投票信息，投票人榜不会出现在他人主页")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer().frame(height: 20)

            HStack(spacing: 12) {
                VisibilityOptionView(
                    selected: false,
                    enabled: !saving,
                    icon: "ic_lucide_eye",
                    label: "恢复公开",
                    subtitle: "重新展示投票人榜",
                    onTap: onRestore
                )
                VisibilityOptionView(
                    selected: true,
                    enabled: !saving,
                    icon: "ic_lucide_eye_off",
                    label: "保持隐藏",
                    subtitle: "继续对他人隐藏",
                    onTap: onKeepHidden
                )
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 32 + footprintBottomSafeInset())
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(
                stops: [
                    .init(color: ActivityFootprintPalette.argb(0xFF251018), location: 0),
                    .init(color: ActivityFootprintPalette.argb(0xFF0D0B0E), location: 0.65),
                    .init(color: ActivityFootprintPalette.argb(0xFF0D0B0E), location: 1)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(sheetShape)
        .overlay(
            sheetShape
                .stroke(ActivityFootprintPalette.gold.opacity(0.45), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {}
    }
}

// MARK: - 可见性选项按钮

private struct VisibilityOptionView: View {
    let selected: Bool
    let enabled: Bool
    let icon: String
    let label: String
    let subtitle: String
    let onTap: () -> Void

    private var foreground: Color {
        selected ? ActivityFootprintPalette.goldTint : Color.white.opacity(0.65)
    }

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 0) {
                LucideIcon(name: icon, size: 21, color: foreground)
                Spacer().frame(height: 8)
                HStack(spacing: 4) {
                    Text(label)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(foreground)
                    if selected {
                        LucideIcon(
                            name: "ic_lucide_check",
                            size: 14,
                            color: ActivityFootprintPalette.goldTint
                        )
                    }
                }
                Spacer().frame(height: 4)
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(foreground.opacity(0.6))
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, minHeight: 104)
            .background(
                RoundedRectangle(cornerRadius: 22)
                    .fill(
                        selected
                            ? ActivityFootprintPalette.crimson.opacity(0.35)
                            : Color.white.opacity(0.04)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22)
                    .stroke(
                        selected ? ActivityFootprintPalette.gold.opacity(0.5) : Color.clear,
                        lineWidth: 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

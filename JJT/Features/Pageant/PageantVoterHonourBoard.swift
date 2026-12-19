import SwiftUI
import UIKit

// MARK: - 投票人荣耀榜（对齐安卓 PageantVoterHonourBoard.kt / v252 原型）

/// 领奖台三列顺序：左 = 第 2 名，中 = 第 1 名，右 = 第 3 名
private let pageantPodiumRanks: [Int] = [2, 1, 3]

/// ARGB 色值（0xAARRGGBB，对齐 UI-SPEC 与安卓 Color(0x...)）
private func pageantColor(_ argb: UInt32) -> Color {
    Color(
        red: Double((argb >> 16) & 0xFF) / 255,
        green: Double((argb >> 8) & 0xFF) / 255,
        blue: Double(argb & 0xFF) / 255,
        opacity: Double((argb >> 24) & 0xFF) / 255
    )
}

/// 投票人荣耀榜数据拆分：领奖台三列（缺的名次为 nil）+ 第 4 名起的荣耀席
private struct VoterHonourSections {
    /// 下标 0 = 第 2 名、1 = 第 1 名、2 = 第 3 名
    let podium: [PageantEntryDetail.Voter?]
    /// 第 4 名起，按名次升序
    let seats: [PageantEntryDetail.Voter]
}

private func arrangeVoterHonour(_ voters: [PageantEntryDetail.Voter]) -> VoterHonourSections? {
    guard !voters.isEmpty else { return nil }
    let top = Array(voters.prefix(20))
    func at(_ index: Int) -> PageantEntryDetail.Voter? {
        index >= 0 && index < top.count ? top[index] : nil
    }
    return VoterHonourSections(
        podium: [at(1), at(0), at(2)],
        seats: Array(top.dropFirst(3))
    )
}

/// 荣耀榜点击目标：本人 → 打开「我的投票信息」弹层；他人未隐藏且 userId 非空 → 跳个人主页；否则无响应
private enum VoterTap {
    case openPrivacy
    case openProfile(Int64)
    case none
}

private func voterTap(_ voter: PageantEntryDetail.Voter) -> VoterTap {
    if voter.mine == true { return .openPrivacy }
    if voter.hidden != true, let userId = voter.userId { return .openProfile(userId) }
    return .none
}

private func hasVipLevel(_ voter: PageantEntryDetail.Voter) -> Bool {
    guard let level = voter.vipLevel else { return false }
    return !level.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
}

private func podiumTone(_ rank: Int) -> Color {
    switch rank {
    case 1: return pageantColor(0xFFFFE2A1)
    case 2: return pageantColor(0xFFD8D4CF)
    default: return pageantColor(0xFFD9A274)
    }
}

private func podiumLabel(_ rank: Int) -> String {
    switch rank {
    case 1: return "至尊冠军"
    case 2: return "荣耀亚军"
    default: return "荣耀季军"
    }
}

private func podiumAvatarSize(_ rank: Int) -> CGFloat {
    rank == 1 ? 86 : 68
}

private func podiumColumnHeight(rank: Int, hasVip: Bool) -> CGFloat {
    podiumAvatarSize(rank) + 12 + 19.5 + (hasVip ? 4 + 25 : 0) + 4 + 19.5 + 4 + 15
}

// MARK: - 荣耀榜卡片

struct PageantVoterHonourBoard: View {

    let voters: [PageantEntryDetail.Voter]
    let onOpenPrivacy: () -> Void
    let onUserClick: (Int64) -> Void

    var body: some View {
        if let sections = arrangeVoterHonour(voters) {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    titleSection
                    Spacer().frame(height: 24)
                    podiumSection(sections.podium)
                }
                .padding(.horizontal, 16)
                .padding(.top, 24)
                .padding(.bottom, 20)

                if !sections.seats.isEmpty {
                    seatsSection(sections.seats)
                }
            }
            .padding(.top, 1)
            .padding(.horizontal, 1)
            .background(boardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 30))
            .overlay(
                RoundedRectangle(cornerRadius: 30)
                    .stroke(pageantColor(0x8CE8CF9A), lineWidth: 1)
            )
        }
    }

    // MARK: 卡片底

    private var boardBackground: some View {
        ZStack(alignment: .top) {
            AngledGradientBackground(
                angleDeg: 155,
                stops: [
                    .init(color: pageantColor(0xEB4F0F1F), location: 0),
                    .init(color: pageantColor(0xFA140C10), location: 0.52),
                    .init(color: pageantColor(0xE037260F), location: 1),
                ]
            )
            BoardAmbientGlow()
            Rectangle()
                .fill(pageantColor(0x1FFFF0BE))
                .frame(height: 1)
                .padding(.top, 1)
        }
    }

    // MARK: 标题区

    private var titleSection: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle().fill(pageantColor(0x1AE8CF9A))
                Circle().strokeBorder(pageantColor(0x47E8CF9A), lineWidth: 1)
                LucideIcon(name: "ic_pageant_gem_thin", size: 22, color: pageantColor(0xFFFFE2A1))
            }
            .frame(width: 44, height: 44)

            Spacer().frame(height: 12)

            Text("投票人荣耀榜")
                .font(.system(size: 23, weight: .bold, design: .serif))
                .tracking(0.6)
                .foregroundStyle(.white)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: 34.5)

            Spacer().frame(height: 6)

            Text("TOP 20 · 以累计投票加冕偏爱")
                .font(.system(size: 11, weight: .medium))
                .tracking(2.2)
                .foregroundStyle(pageantColor(0xFFE8CF9A))
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: 16.5)

            Spacer().frame(height: 16)

            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [
                            pageantColor(0x00C9A45C),
                            pageantColor(0xFFC9A45C),
                            pageantColor(0x00C9A45C),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: 144, height: 1)
        }
    }

    // MARK: 领奖台

    private func podiumSection(_ podium: [PageantEntryDetail.Voter?]) -> some View {
        let heights: [CGFloat] = (0..<3).compactMap { column in
            guard let voter = podium[column] else { return nil }
            return podiumColumnHeight(
                rank: pageantPodiumRanks[column],
                hasVip: hasVipLevel(voter)
            )
        }
        let height = heights.max() ?? 0

        return GeometryReader { geo in
            let columnWidth = max((geo.size.width - 8) / 3, 0)
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(0..<3, id: \.self) { column in
                    let rank = pageantPodiumRanks[column]
                    if let voter = (column < podium.count ? podium[column] : nil) {
                        VoterTapArea(
                            voter: voter,
                            onOpenPrivacy: onOpenPrivacy,
                            onUserClick: onUserClick
                        ) {
                            PodiumColumn(
                                rank: rank,
                                voter: voter,
                                onOpenPrivacy: onOpenPrivacy
                            )
                            .frame(width: columnWidth)
                        }
                        .offset(y: rank == 1 ? -8 : 0)
                    } else {
                        Color.clear.frame(width: columnWidth, height: 0)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
        }
        .frame(height: height)
    }

    // MARK: 荣耀席

    private func seatsSection(_ seats: [PageantEntryDetail.Voter]) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                Text("荣耀席 · 第 4—20 名")
                    .font(.system(size: 11, weight: .medium))
                    .tracking(0.55)
                    .foregroundStyle(pageantColor(0xFFE8CF9A))
                    .lineLimit(1)
                    .frame(height: 16.5)
                Spacer(minLength: 8)
                Text("左右滑动查看")
                    .font(.system(size: 10, weight: .regular))
                    .tracking(0.5)
                    .foregroundStyle(pageantColor(0x8FEFE9DD))
                    .lineLimit(1)
                    .frame(height: 15)
            }
            .frame(height: 16.5)
            .padding(.horizontal, 16)

            Spacer().frame(height: 12)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(Array(seats.enumerated()), id: \.offset) { index, voter in
                        VoterTapArea(
                            voter: voter,
                            onOpenPrivacy: onOpenPrivacy,
                            onUserClick: onUserClick
                        ) {
                            VoterSeatCard(
                                rank: index + 4,
                                voter: voter,
                                onOpenPrivacy: onOpenPrivacy
                            )
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 4)
            }
        }
        .padding(.top, 17)
        .padding(.bottom, 17)
        .background(
            ZStack(alignment: .top) {
                pageantColor(0x33000000)
                Rectangle()
                    .fill(pageantColor(0x1AE8CF9A))
                    .frame(height: 1)
            }
        )
    }
}

// MARK: - 领奖台列

private struct PodiumColumn: View {

    let rank: Int
    let voter: PageantEntryDetail.Voter
    let onOpenPrivacy: () -> Void

    private var tone: Color { podiumTone(rank) }
    private var avatarSize: CGFloat { podiumAvatarSize(rank) }
    private var hasVip: Bool { hasVipLevel(voter) }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                VoterAvatar(
                    voter: voter,
                    size: avatarSize,
                    mine: voter.mine == true,
                    onOpenPrivacy: onOpenPrivacy
                )
                Text("\(rank)")
                    .font(.system(size: 11, weight: .bold, design: .serif))
                    .tracking(0.4)
                    .foregroundStyle(pageantColor(0xFF2A140C))
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(tone))
                    .overlay(Circle().strokeBorder(pageantColor(0xFF2A1418), lineWidth: 2))
                    .offset(y: 4)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .top) {
                if rank == 1 {
                    Image("ic_pageant_crown_filled")
                        .renderingMode(.original)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 26, height: 26)
                        .offset(y: -28)
                        .allowsHitTesting(false)
                }
            }

            Spacer().frame(height: 12)

            Text(voter.nickname ?? "神秘人")
                .font(.system(size: 13, weight: .semibold, design: .serif))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity)
                .frame(height: 19.5)

            if hasVip, let vipLevel = voter.vipLevel {
                Spacer().frame(height: 4)
                ZStack {
                    MemberVipBadge(
                        tier: MemberTierTheme.tier(fromName: vipLevel),
                        name: vipLevel,
                        levelInTier: voter.levelInTier,
                        colorHex: voter.vipLevelColor,
                        small: true
                    )
                    .fixedSize(horizontal: true, vertical: false)
                    .scaleEffect(0.7, anchor: .center)
                }
                .frame(height: 25)
            }

            Spacer().frame(height: 4)

            PageantVotesText(votes: voter.votes, fontSize: 13, spacing: 0.5)
                .foregroundStyle(tone)
                .frame(height: 19.5)

            Spacer().frame(height: 4)

            Text(podiumLabel(rank))
                .font(.system(size: 10, weight: .medium))
                .tracking(0.5)
                .foregroundStyle(tone)
                .lineLimit(1)
                .frame(height: 15)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 荣耀席卡片

private struct VoterSeatCard: View {

    let rank: Int
    let voter: PageantEntryDetail.Voter
    let onOpenPrivacy: () -> Void

    private var mine: Bool { voter.mine == true }
    private var hidden: Bool { voter.hidden == true }
    private var hasVip: Bool { hasVipLevel(voter) }

    var body: some View {
        HStack(spacing: 12) {
            Text("\(rank)")
                .font(.system(size: 12, weight: .semibold, design: .serif))
                .tracking(0.5)
                .foregroundStyle(pageantColor(0xFFC9A45C))
                .multilineTextAlignment(.center)
                .frame(width: 20, height: 18)

            ZStack(alignment: .top) {
                VoterAvatar(
                    voter: voter,
                    size: 48,
                    mine: mine,
                    onOpenPrivacy: onOpenPrivacy
                )
                if mine {
                    Text("长按头像")
                        .font(.system(size: 7, weight: .regular))
                        .foregroundStyle(.white)
                        .frame(height: 10.5)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(pageantColor(0xFF8F1630)))
                        .fixedSize()
                        .offset(y: 44)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: 48, height: 48)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Text(voter.nickname ?? "神秘人")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if hidden {
                        LucideIcon(
                            name: "ic_lucide_eye_off",
                            size: 11,
                            color: pageantColor(0x99EFE9DD)
                        )
                        .fixedSize()
                    }
                }
                .frame(height: 19.5)

                if hasVip, let vipLevel = voter.vipLevel {
                    Spacer().frame(height: 4)
                    ZStack(alignment: .topLeading) {
                        MemberVipBadge(
                            tier: MemberTierTheme.tier(fromName: vipLevel),
                            name: vipLevel,
                            levelInTier: voter.levelInTier,
                            colorHex: voter.vipLevelColor,
                            small: true
                        )
                        .fixedSize(horizontal: true, vertical: false)
                        .scaleEffect(0.68, anchor: .leading)
                    }
                    .frame(height: 29, alignment: .topLeading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 0) {
                PageantVotesText(votes: voter.votes, fontSize: 14, spacing: 0.6)
                    .foregroundStyle(pageantColor(0xFFFFE2A1))
                    .frame(height: 21)

                Spacer().frame(height: 4)

                HStack(spacing: 4) {
                    LucideIcon(
                        name: "ic_lucide_medal",
                        size: 9,
                        color: pageantColor(0xFFC9A45C)
                    )
                    .fixedSize()
                    Text("累计投票")
                        .font(.system(size: 9, weight: .regular))
                        .tracking(0.45)
                        .foregroundStyle(pageantColor(0xFFC9A45C))
                        .lineLimit(1)
                        .frame(height: 13.5)
                }
                .frame(height: 13.5)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(12)
        .frame(width: 246, height: 80.5)
        .background(pageantColor(0x09FFFFFF))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(pageantColor(0x47E8CF9A), lineWidth: 1)
        )
    }
}

// MARK: - 票数文本（「{票数} 票」，「票」10sp 常规同基线）

private struct PageantVotesText: View {

    let votes: Int64?
    let fontSize: CGFloat
    let spacing: CGFloat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("\(votes ?? 0) ")
                .font(.system(size: fontSize, weight: .semibold, design: .serif))
                .tracking(spacing)
                .lineLimit(1)
            Text("票")
                .font(.system(size: 10, weight: .regular, design: .serif))
                .tracking(spacing)
                .lineLimit(1)
        }
    }
}

// MARK: - 头像（佩戴头像框优先，否则 v252 素圈；本人头像支持 550ms 长按）

private struct VoterAvatar: View {

    let voter: PageantEntryDetail.Voter
    let size: CGFloat
    let mine: Bool
    let onOpenPrivacy: () -> Void

    private var hasFrame: Bool {
        !(voter.avatarFrame ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty
    }

    private var avatarContent: some View {
        AppAvatar(
            url: voter.avatar,
            size: size,
            frameURL: voter.avatarFrame,
            frameScale: CGFloat(voter.avatarFrameScale ?? 1.0)
        )
        .frame(width: size, height: size)
        .overlay {
            if !hasFrame {
                Circle().stroke(pageantColor(0x24FFFFFF), lineWidth: 1)
            }
        }
    }

    var body: some View {
        if mine {
            avatarContent
                .contentShape(Rectangle())
                .onTapGesture { onOpenPrivacy() }
                .onLongPressGesture(
                    minimumDuration: 0.55,
                    maximumDistance: 10,
                    perform: {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        onOpenPrivacy()
                    }
                )
        } else {
            avatarContent
        }
    }
}

// MARK: - 整列 / 整卡点击

private struct VoterTapArea<Content: View>: View {

    let voter: PageantEntryDetail.Voter
    let onOpenPrivacy: () -> Void
    let onUserClick: (Int64) -> Void
    let content: Content

    init(
        voter: PageantEntryDetail.Voter,
        onOpenPrivacy: @escaping () -> Void,
        onUserClick: @escaping (Int64) -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.voter = voter
        self.onOpenPrivacy = onOpenPrivacy
        self.onUserClick = onUserClick
        self.content = content()
    }

    var body: some View {
        switch voterTap(voter) {
        case .openPrivacy:
            content
                .contentShape(Rectangle())
                .onTapGesture { onOpenPrivacy() }
        case .openProfile(let userId):
            content
                .contentShape(Rectangle())
                .onTapGesture { onUserClick(userId) }
        case .none:
            content
        }
    }
}

// MARK: - 渐变与顶部环境光

private struct AngledGradientBackground: View {

    let angleDeg: Double
    let stops: [Gradient.Stop]

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            if w > 0, h > 0 {
                let theta = angleDeg * .pi / 180
                let dx = CGFloat(sin(theta))
                let dy = CGFloat(-cos(theta))
                let length = w * abs(dx) + h * abs(dy)
                let start = UnitPoint(
                    x: (w / 2 - dx * length / 2) / w,
                    y: (h / 2 - dy * length / 2) / h
                )
                let end = UnitPoint(
                    x: (w / 2 + dx * length / 2) / w,
                    y: (h / 2 + dy * length / 2) / h
                )
                Rectangle()
                    .fill(
                        LinearGradient(
                            stops: stops,
                            startPoint: start,
                            endPoint: end
                        )
                    )
            }
        }
    }
}

/// 卡片顶部环境光：椭圆径向渐变（中心在顶边中点，横半径 0.7071×宽，纵半径 362），裁进顶部 256
private struct BoardAmbientGlow: View {

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let horizontalRadius = 0.7071 * w
            let verticalRadius: CGFloat = 362
            let ambientHeight = min(256, h)
            if horizontalRadius > 0, h > 0 {
                ZStack(alignment: .topLeading) {
                    RadialGradient(
                        gradient: Gradient(stops: [
                            .init(color: pageantColor(0x30E8CF9A), location: 0),
                            .init(color: pageantColor(0x00E8CF9A), location: 0.67),
                        ]),
                        center: .center,
                        startRadius: 0,
                        endRadius: horizontalRadius
                    )
                    .frame(width: horizontalRadius * 2, height: horizontalRadius * 2)
                    .scaleEffect(y: verticalRadius / horizontalRadius)
                    .offset(x: w / 2 - horizontalRadius, y: -horizontalRadius)
                }
                .frame(width: w, height: ambientHeight, alignment: .topLeading)
                .clipped()
            }
        }
    }
}

// MARK: - 隐私弹层「我的投票信息」

struct PageantVoterPrivacyOverlay: View {

    let hidden: Bool
    let busy: Bool
    let onDismiss: () -> Void
    let onConfirm: () -> Void

    private var sheetShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 30,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: 30
        )
    }

    private var bottomSafeInset: CGFloat {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first
        guard let scene else { return 0 }
        let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first
        return window?.safeAreaInsets.bottom ?? 0
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            pageantColor(0xBF000000)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { onDismiss() }

            VStack(spacing: 0) {
                Capsule()
                    .fill(pageantColor(0x33FFFFFF))
                    .frame(width: 40, height: 4)

                Spacer().frame(height: 16)

                HStack(alignment: .center) {
                    Text("我的投票信息")
                        .font(.system(size: 20, weight: .semibold, design: .serif))
                        .foregroundStyle(.white)
                        .frame(height: 30)
                    Spacer()
                    Button(action: onDismiss) {
                        LucideIcon(
                            name: "ic_lucide_x",
                            size: 17,
                            color: Color.white.opacity(0.60)
                        )
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(pageantColor(0x0DFFFFFF)))
                        .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("关闭")
                }
                .frame(height: 40)

                Spacer().frame(height: 20)

                LucideIcon(
                    name: "ic_lucide_eye_off",
                    size: 25,
                    color: pageantColor(0xFFE8CF9A)
                )

                Spacer().frame(height: 12)

                Text(hidden ? "当前已隐藏详细信息" : "隐藏我的详细投票信息？")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .frame(height: 21)

                Spacer().frame(height: 8)

                VStack(spacing: 0) {
                    Text("隐藏后仅展示头像、昵称首字加 **** 和 VIP 等级")
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(pageantColor(0xA3EFE9DD))
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .frame(height: 20)
                    Text("累计票数照常展示")
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(pageantColor(0xA3EFE9DD))
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .frame(height: 20)
                }

                Spacer().frame(height: 24)

                HStack(spacing: 12) {
                    Button(action: onDismiss) {
                        Text("取消")
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(Color.white.opacity(0.65))
                            .frame(maxWidth: .infinity)
                            .frame(height: 45.5)
                            .background(Capsule().fill(pageantColor(0x0DFFFFFF)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(busy)

                    Button(action: onConfirm) {
                        Group {
                            if busy {
                                PrivacySheetSpinner()
                            } else {
                                Text(hidden ? "取消隐藏" : "确认隐藏")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 45.5)
                        .background(
                            AngledGradientBackground(
                                angleDeg: 135,
                                stops: [
                                    .init(color: pageantColor(0xFFD51438), location: 0),
                                    .init(color: pageantColor(0xFF990E27), location: 0.58),
                                    .init(color: pageantColor(0xFF650B1B), location: 1),
                                ]
                            )
                            .clipShape(Capsule())
                        )
                        .overlay(Capsule().strokeBorder(pageantColor(0x3DFF798F), lineWidth: 1))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(busy)
                }
                .frame(height: 45.5)
            }
            .padding(.horizontal, 20)
            .padding(.top, 17)
            .padding(.bottom, 32 + bottomSafeInset)
            .frame(maxWidth: .infinity)
            .background(
                AngledGradientBackground(
                    angleDeg: 155,
                    stops: [
                        .init(color: pageantColor(0xFF251018), location: 0),
                        .init(color: pageantColor(0xFF0D0B0E), location: 0.65),
                        .init(color: pageantColor(0xFF0D0B0E), location: 1),
                    ]
                )
            )
            .clipShape(sheetShape)
            .overlay {
                sheetShape
                    .stroke(pageantColor(0x73C9A45C), lineWidth: 1)
                    .mask(alignment: .top) {
                        Rectangle().frame(height: 30)
                    }
            }
            .contentShape(Rectangle())
            .onTapGesture { }
        }
        .ignoresSafeArea()
    }
}

private struct PrivacySheetSpinner: View {

    @State private var rotating = false

    var body: some View {
        Circle()
            .trim(from: 0, to: 0.72)
            .stroke(Color.white, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .frame(width: 16, height: 16)
            .rotationEffect(.degrees(rotating ? 360 : 0))
            .onAppear {
                withAnimation(.linear(duration: 0.8).repeatForever(autoreverses: false)) {
                    rotating = true
                }
            }
    }
}

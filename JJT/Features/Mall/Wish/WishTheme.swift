import SwiftUI

// MARK: - 心软的神（紫色 / 酸绿）主题 token（v258 mall.css 最终覆盖段 + 安卓 WishUi.kt）

private func wishHexColor(_ hex: UInt32, alpha: Double = 1) -> Color {
    Color(
        .sRGB,
        red: Double((hex >> 16) & 0xFF) / 255,
        green: Double((hex >> 8) & 0xFF) / 255,
        blue: Double(hex & 0xFF) / 255,
        opacity: alpha
    )
}

enum WishColors {
    static let bg = wishHexColor(0x141514)             // #141514
    static let bgMid = wishHexColor(0x1D1426)          // #1D1426
    static let panel = wishHexColor(0x4C2A71)          // #4C2A71
    static let panelRaised = wishHexColor(0x60378B)    // #60378B
    static let panelDeep = wishHexColor(0x351D50)      // #351D50
    static let fieldBg = wishHexColor(0x2C183F)        // #2C183F
    static let ink = wishHexColor(0xF0E9F7)            // #F0E9F7
    static let body = wishHexColor(0xD8C6E8)           // #D8C6E8
    static let muted = wishHexColor(0xCBB9DC)          // #CBB9DC
    static let dim = wishHexColor(0xA990C0)            // #A990C0
    static let hint = wishHexColor(0x8E759F)           // #8E759F
    static let acid = wishHexColor(0xADCF37)           // #ADCF37
    static let acidBright = wishHexColor(0xC7F052)     // #C7F052
    static let line = wishHexColor(0x79539D)           // #79539D
    static let danger = wishHexColor(0xFFB4C0)         // #FFB4C0
    static let cardLine = wishHexColor(0x79539D)       // #79539D
    static let optionBg = wishHexColor(0x3A2354)       // #3A2354
    static let disabledBg = wishHexColor(0x3A2B4A)     // #3A2B4A
    static let disabledLine = wishHexColor(0x5B4377)   // #5B4377

    static let personLine = wishHexColor(0xD8C6E8, alpha: Double(0x40) / 255)   // 0x40D8C6E8
    static let infoLine = wishHexColor(0xD8C6E8, alpha: Double(0x33) / 255)     // 0x33D8C6E8
    static let overlay = wishHexColor(0x141514, alpha: Double(0xEB) / 255)      // 0xEB141514
    static let statusTagBg = wishHexColor(0x141514, alpha: Double(0xE6) / 255)  // 0xE6141514
    static let panelFade = wishHexColor(0x4C2A71, alpha: Double(0xF0) / 255)    // 0xF04C2A71
    static let cardShadowCurrent = wishHexColor(0xADCF37, alpha: Double(0x33) / 255) // 0x33ADCF37
    static let cardShadowIdle = wishHexColor(0x000000, alpha: Double(0x7A) / 255)    // 0x7A000000
    static let rowShadow = wishHexColor(0x000000, alpha: Double(0x61) / 255)         // 0x61000000
    static let detailLoadingDim = wishHexColor(0x141514, alpha: Double(0x66) / 255)  // 0x66141514
    static let paymentShadow = wishHexColor(0xADCF37, alpha: Double(0x29) / 255)     // 0x29ADCF37
    static let shortfallText = wishHexColor(0xFFD0D8)                               // #FFD0D8

    /// 心愿卡 / 详情卡紫渐变（145deg / linearGradient）
    static let cardGradient = LinearGradient(
        stops: [
            .init(color: wishHexColor(0x60378B), location: 0),
            .init(color: wishHexColor(0x4C2A71), location: 0.68),
            .init(color: wishHexColor(0x351D50), location: 1)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// 页面底色纵向渐变
    static let pageGradient = LinearGradient(
        stops: [
            .init(color: WishColors.bg, location: 0),
            .init(color: WishColors.bgMid, location: 0.58),
            .init(color: WishColors.bg, location: 1)
        ],
        startPoint: .top,
        endPoint: .bottom
    )
}

// MARK: - 通用修饰器 / 背景

/// v258 硬偏移投影（box-shadow: dx dy 0 color）
private struct WishHardShadowModifier: ViewModifier {
    let radius: CGFloat
    let color: Color
    let dx: CGFloat
    let dy: CGFloat

    func body(content: Content) -> some View {
        content.background(
            RoundedRectangle(cornerRadius: radius)
                .fill(color)
                .offset(x: dx, y: dy)
        )
    }
}

extension View {
    func wishHardShadow(radius: CGFloat, color: Color, dx: CGFloat, dy: CGFloat) -> some View {
        modifier(WishHardShadowModifier(radius: radius, color: color, dx: dx, dy: dy))
    }
}

/// 页面底色：深紫黑纵向渐变 + 极淡斜纹（对应 CSS repeating-linear-gradient 122deg）
struct WishPageBackground: View {
    var body: some View {
        ZStack {
            WishColors.pageGradient
            Canvas { context, size in
                let step: CGFloat = 52
                let lineColor = WishColors.acid.opacity(Double(0x06) / 255)
                var x = -size.height
                while x < size.width + size.height {
                    var path = Path()
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x + size.height, y: size.height))
                    context.stroke(path, with: .color(lineColor), lineWidth: 1)
                    x += step
                }
            }
        }
    }
}

struct WishSpinner: View {
    var size: CGFloat = 20
    var color: Color = WishColors.acid

    var body: some View {
        ProgressView()
            .progressViewStyle(.circular)
            .tint(color)
            .scaleEffect(size / 20)
            .frame(width: size, height: size)
    }
}

// MARK: - 商品图 / 头像 / 状态标签

/// 商品图 / 头像占位：空图或加载失败不崩溃，露出底图图标
struct WishProductImage: View {
    let picUrl: String?
    let contentDescription: String?
    var iconSize: CGFloat = 28

    var body: some View {
        ZStack {
            WishColors.fieldBg
            LucideIcon(name: "ic_lucide_shopping_bag", size: iconSize, color: WishColors.panelRaised)
            if let picUrl,
               !picUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                WebImage(url: webImageURL(picUrl), contentMode: .fill) {
                    Color.clear
                }
            }
        }
        .clipped()
        .accessibilityLabel(contentDescription ?? "商品图片")
    }
}

/// 头像 + 酸绿描边（加载失败走 AppAvatar 默认头像）
struct WishAvatar: View {
    let url: String?
    let size: CGFloat

    var body: some View {
        ZStack {
            AppAvatar(url: url, size: size)
            Circle()
                .stroke(WishColors.acid, lineWidth: 1)
                .frame(width: size, height: size)
        }
        .frame(width: size, height: size)
    }
}

/// 卡面状态标签：open=心愿好物，completed=心愿已完成
struct WishStatusTag: View {
    let status: Int?

    var body: some View {
        Text(WishLogic.statusTag(status: status))
            .font(.system(size: 10))
            .foregroundStyle(WishColors.acidBright)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(WishColors.statusTagBg)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(WishColors.acid, lineWidth: 1))
    }
}

/// 商品图头（卡 230 / 详情 250）+ 底部渐变 + 状态标签
struct WishProductHero: View {
    let picUrl: String?
    let productName: String?
    let status: Int?
    let iconSize: CGFloat
    let height: CGFloat

    var body: some View {
        ZStack {
            WishProductImage(picUrl: picUrl, contentDescription: productName, iconSize: iconSize)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            LinearGradient(
                stops: [
                    .init(color: Color.clear, location: 0.45),
                    .init(color: WishColors.panelFade, location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    WishStatusTag(status: status)
                    Spacer(minLength: 0)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipped()
    }
}

// MARK: - 发起人信息行（心愿卡 / 详情共用）

struct WishPersonRow: View {
    let ownerName: String?
    let ownerAvatar: String?
    let ownerCity: String?

    var body: some View {
        HStack(spacing: 9) {
            WishAvatar(url: ownerAvatar, size: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(WishLogic.ownerDisplayName(ownerName))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(WishColors.ink)
                    .lineLimit(1)
                Text(WishLogic.formatOwnerMeta(city: ownerCity))
                    .font(.system(size: 10))
                    .foregroundStyle(WishColors.muted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            LucideIcon(name: "ic_lucide_heart_handshake", size: 20, color: WishColors.acid)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(WishColors.personLine)
                .frame(height: 1)
        }
        .padding(.top, 17)
        .padding(.horizontal, 18)
    }
}

// MARK: - 心愿卡（公开墙卡片 / 发起预览共用）

struct WishCardView: View {
    let productName: String
    let picUrl: String?
    let priceFen: Int
    let note: String
    let ownerName: String
    let ownerAvatar: String?
    let ownerCity: String?
    let status: Int?
    let isCurrent: Bool
    let showExpandHint: Bool

    private var displayName: String {
        let trimmed = productName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "心愿好物" : productName
    }

    var body: some View {
        VStack(spacing: 0) {
            WishProductHero(
                picUrl: picUrl,
                productName: productName,
                status: status,
                iconSize: 36,
                height: 230
            )
            copySection
            WishPersonRow(ownerName: ownerName, ownerAvatar: ownerAvatar, ownerCity: ownerCity)
            if showExpandHint {
                Text("点击放大心愿卡")
                    .font(.system(size: 10))
                    .foregroundStyle(WishColors.acid)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 19)
            }
        }
        .background(WishColors.cardGradient)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(isCurrent ? WishColors.acid : WishColors.cardLine, lineWidth: isCurrent ? 2 : 1)
        )
        .wishHardShadow(
            radius: 14,
            color: isCurrent ? WishColors.cardShadowCurrent : WishColors.cardShadowIdle,
            dx: 9,
            dy: 12
        )
    }

    private var copySection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(displayName)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(WishColors.ink)
                .lineSpacing(5)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(height: 8)
            Text(WishLogic.formatWishPrice(priceFen))
                .font(.system(size: 25, weight: .bold))
                .foregroundStyle(WishColors.acidBright)
                .lineLimit(1)
            Spacer().frame(height: 12)
            Text(WishLogic.quotedNote(note))
                .font(.system(size: 12))
                .foregroundStyle(WishColors.body)
                .lineSpacing(5)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 18)
        .padding(.top, 3)
    }
}

// MARK: - 顶栏（心愿墙双按钮 / 发起编辑页单按钮）

/// 心愿墙顶栏：返回 + 居中标题「心软的神」+ 发起心愿 / 我的心愿 双按钮
struct WishWallHeader: View {
    let isMineActive: Bool
    let onBack: () -> Void
    let onCreate: () -> Void
    let onMine: () -> Void

    private var compact: Bool { JJTMetrics.screenWidth < 370 }

    var body: some View {
        let isCompact = compact
        let backSize: CGFloat = isCompact ? 42 : 44
        let createWidth: CGFloat = isCompact ? 63 : 67
        let mineWidth: CGFloat = isCompact ? 63 : 68
        let buttonFont: CGFloat = isCompact ? 8 : 9
        let actionsWidth: CGFloat = isCompact ? 132 : 140
        return HStack(spacing: isCompact ? 4 : 6) {
            backButton(size: backSize)
            titleText
            HStack(spacing: 5) {
                createButton(width: createWidth, fontSize: buttonFont)
                mineButton(width: mineWidth, fontSize: buttonFont)
            }
            .frame(width: actionsWidth, alignment: .trailing)
        }
        .padding(.horizontal, isCompact ? 10 : 14)
        .padding(.vertical, 12)
        .frame(height: 78)
        .frame(maxWidth: .infinity)
        .background(WishColors.panel)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(WishColors.acid)
                .frame(height: 1)
        }
    }

    private var titleText: some View {
        Text("心软的神")
            .font(.system(size: 19, weight: .semibold, design: .serif))
            .tracking(2.5)
            .foregroundStyle(WishColors.ink)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    private func backButton(size: CGFloat) -> some View {
        Button(action: onBack) {
            ZStack {
                Circle().fill(WishColors.bg)
                LucideIcon(name: "ic_lucide_chevron_left", size: 20, color: WishColors.acid)
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(Circle().stroke(WishColors.acid, lineWidth: 1))
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("返回")
    }

    private func createButton(width: CGFloat, fontSize: CGFloat) -> some View {
        Button(action: onCreate) {
            HStack(spacing: 3) {
                LucideIcon(name: "ic_lucide_plus", size: 13, color: WishColors.bg)
                Text("发起心愿")
                    .font(.system(size: fontSize, weight: .bold))
                    .foregroundStyle(WishColors.bg)
                    .lineLimit(1)
            }
            .frame(width: width, height: 38)
            .background(WishColors.acid)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(WishColors.acidBright, lineWidth: 1))
            .wishHardShadow(radius: 8, color: WishColors.bg, dx: 3, dy: 4)
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("发起心愿")
    }

    private func mineButton(width: CGFloat, fontSize: CGFloat) -> some View {
        let active = isMineActive
        return Button(action: onMine) {
            HStack(spacing: 3) {
                LucideIcon(
                    name: "ic_lucide_heart_handshake",
                    size: 13,
                    color: active ? WishColors.panelDeep : WishColors.acidBright
                )
                Text("我的心愿")
                    .font(.system(size: fontSize, weight: .bold))
                    .foregroundStyle(active ? WishColors.panelDeep : WishColors.acidBright)
                    .lineLimit(1)
            }
            .frame(width: width, height: 38)
            .background(active ? WishColors.ink : WishColors.bg)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(WishColors.acidBright, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("我的心愿")
    }
}

/// 发起/编辑/错误态顶栏：返回 + 居中标题
struct WishSimpleHeader: View {
    let title: String
    let onBack: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            backButton
            Text(title)
                .font(.system(size: 19, weight: .semibold, design: .serif))
                .tracking(2.5)
                .foregroundStyle(WishColors.ink)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .center)
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(height: 78)
        .frame(maxWidth: .infinity)
        .background(WishColors.panel)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(WishColors.acid)
                .frame(height: 1)
        }
    }

    private var backButton: some View {
        Button(action: onBack) {
            ZStack {
                Circle().fill(WishColors.bg)
                LucideIcon(name: "ic_lucide_chevron_left", size: 20, color: WishColors.acid)
            }
            .frame(width: 44, height: 44)
            .clipShape(Circle())
            .overlay(Circle().stroke(WishColors.acid, lineWidth: 1))
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("返回")
    }
}

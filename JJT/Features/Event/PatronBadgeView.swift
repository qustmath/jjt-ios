import SwiftUI

/// 金主局独立徽章（对齐安卓 `PatronBadge.kt`）。
/// 视觉：黑金皇冠盾牌（资产 `patron_crown_shield`）+ 暖金背光/旋转光芒 + 下方「金主局」名称牌。
/// 尺寸：大厅卡片 60pt / 容器宽 68pt；紧凑列表 34pt 横排；详情页 78pt / 容器宽 90pt。
struct PatronBadgeView: View {

    var compact: Bool = false
    var detail: Bool = false
    var showLabel: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(compact: Bool = false, detail: Bool = false, showLabel: Bool = true) {
        self.compact = compact
        self.detail = detail
        self.showLabel = showLabel
    }

    private var stageSize: CGFloat {
        if compact { return 34 }
        if detail { return 78 }
        return 60
    }
    private var labelFontSize: CGFloat {
        if compact { return 10 }
        if detail { return 14 }
        return 11
    }
    private var labelPadH: CGFloat { compact ? 7 : 6 }
    private var labelPadTop: CGFloat { compact ? 5 : 3 }
    private var labelPadBottom: CGFloat { compact ? 5 : 4 }
    private var labelOverlap: CGFloat {
        if compact { return 0 }
        if detail { return -4 }
        return -3
    }

    var body: some View {
        Group {
            if compact {
                HStack(spacing: 4) {
                    crest
                    if showLabel { label }
                }
            } else {
                VStack(spacing: 0) {
                    crest
                    if showLabel {
                        label.offset(y: labelOverlap)
                    }
                }
                .frame(width: detail ? 90 : 68)
            }
        }
    }

    private var crest: some View {
        ZStack {
            if reduceMotion {
                crestBacklight(phase: 0.6)
            } else {
                TimelineView(.periodic(from: .now, by: 1.0 / 30.0)) { timeline in
                    let phase = timeline.date.timeIntervalSinceReferenceDate
                        .truncatingRemainder(dividingBy: 3) / 3
                    crestBacklight(phase: phase)
                }
            }
            Image("patron_crown_shield")
                .resizable()
                .scaledToFit()
                .frame(width: stageSize, height: stageSize)
        }
        .frame(width: stageSize, height: stageSize)
    }

    @ViewBuilder
    private func crestBacklight(phase: Double) -> some View {
        let minDim = stageSize
        let pulse: Double = reduceMotion ? 0.6 : (sin(phase * 2 * .pi - .pi / 2) + 1) / 2
        let glowScale: CGFloat = reduceMotion ? 1.0 : CGFloat(0.88 + 0.22 * pulse)
        let glowAlpha: Double = reduceMotion ? 0.45 : 0.28 + 0.62 * pulse
        ZStack {
            Circle()
                .fill(Color.black.opacity(0.3))
                .frame(width: minDim * 0.62, height: minDim * 0.62)
                .offset(y: minDim * 0.07)
            Circle()
                .fill(
                    RadialGradient(
                        stops: [
                            .init(color: Color(red: 0xFF/255, green: 0xD3/255, blue: 0x74/255).opacity(0x6B/255), location: 0.0),
                            .init(color: Color(red: 0xDB/255, green: 0x92/255, blue: 0x31/255).opacity(0x21/255), location: 0.45),
                            .init(color: .clear, location: 0.72),
                            .init(color: .clear, location: 1.0)
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: minDim * 0.36 * glowScale
                    )
                )
                .frame(width: minDim * 0.72 * glowScale, height: minDim * 0.72 * glowScale)
                .opacity(glowAlpha)
            if !reduceMotion {
                Canvas { context, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let minSide = min(size.width, size.height)
                    let inner = minSide * 0.30
                    let outer = minSide * 0.52
                    let stroke = max(minSide * 0.013, 1)
                    let opacity: Double = compact ? 0.22 : 0.32
                    let color = Color(red: 0xFF/255, green: 0xE7/255, blue: 0xA4/255).opacity(0.32 * opacity)
                    var path = Path()
                    for i in 0..<20 {
                        let rad = Double(i) * 18.0 * .pi / 180.0 + phase * 2 * .pi
                        let dx = CGFloat(cos(rad))
                        let dy = CGFloat(sin(rad))
                        path.move(to: CGPoint(x: center.x + dx * inner, y: center.y + dy * inner))
                        path.addLine(to: CGPoint(x: center.x + dx * outer, y: center.y + dy * outer))
                    }
                    context.stroke(path, with: .color(color), lineWidth: stroke)
                }
                .frame(width: stageSize, height: stageSize)
            }
        }
    }

    private var label: some View {
        Text("金主局")
            .font(.system(size: labelFontSize, weight: .black, design: .serif))
            .tracking(labelFontSize * 0.12)
            .foregroundStyle(Color(red: 0xFF/255, green: 0xF0/255, blue: 0xB5/255))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, labelPadH)
            .padding(.top, labelPadTop)
            .padding(.bottom, labelPadBottom)
            .background(
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(LinearGradient(
                        colors: [
                            Color(red: 0x5D/255, green: 0x10/255, blue: 0x1F/255),
                            Color(red: 0x21/255, green: 0x0B/255, blue: 0x12/255)
                        ],
                        startPoint: .top, endPoint: .bottom
                    ))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .stroke(Color(red: 0xFF/255, green: 0xDE/255, blue: 0x8E/255).opacity(0x9E/255), lineWidth: 1)
            )
    }
}

/// 金主局卡片流光边框（对齐安卓 `Modifier.patronPartyCard`）。
/// 非金主局卡片 `enabled == false` 时原样返回。
struct PatronCardModifier: ViewModifier {

    let cornerRadius: CGFloat
    let enabled: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(cornerRadius: CGFloat, enabled: Bool) {
        self.cornerRadius = cornerRadius
        self.enabled = enabled
    }

    func body(content: Content) -> some View {
        Group {
            if enabled {
                content
                    .shadow(color: Color(red: 0xC9/255, green: 0xA4/255, blue: 0x5C/255).opacity(0.12), radius: 8)
                    .shadow(color: Color.black.opacity(0.28), radius: 12)
                    .overlay {
                        PatronCardDecoration(cornerRadius: cornerRadius, reduceMotion: reduceMotion)
                            .allowsHitTesting(false)
                    }
            } else {
                content
            }
        }
    }
}

private struct PatronCardDecoration: View {

    let cornerRadius: CGFloat
    let reduceMotion: Bool

    var body: some View {
        if reduceMotion {
            Canvas { context, size in
                context.drawPatronCardDecoration(cornerRadius: cornerRadius, size: size, phase: 0.5, reduceMotion: true)
            }
        } else {
            TimelineView(.periodic(from: .now, by: 1.0 / 30.0)) { timeline in
                let phase = timeline.date.timeIntervalSinceReferenceDate
                    .truncatingRemainder(dividingBy: 10) / 10
                Canvas { context, size in
                    context.drawPatronCardDecoration(cornerRadius: cornerRadius, size: size, phase: phase, reduceMotion: false)
                }
            }
        }
    }
}

private extension GraphicsContext {

    mutating func drawPatronCardDecoration(cornerRadius: CGFloat, size: CGSize, phase: Double, reduceMotion: Bool) {
        let w = size.width
        let h = size.height
        guard w > 0, h > 0 else { return }
        let radius = min(cornerRadius, min(w, h) / 2)

        // 1px 内高光（rgba(255,240,190,.06)）
        let hairRect = CGRect(x: 0.5, y: 0.5, width: max(w - 1, 0), height: max(h - 1, 0))
        stroke(
            Path(roundedRect: hairRect, cornerRadius: max(radius - 0.5, 0)),
            with: .color(Color(red: 1, green: 0xF0/255, blue: 0xBE/255).opacity(0x0F/255)),
            lineWidth: 1
        )

        // 内侧细线：距边缘 4pt，1pt，rgba(255,230,174,.14)，20pt 圆角
        let inset: CGFloat = 4
        let innerRect = CGRect(x: inset, y: inset, width: max(w - inset * 2, 0), height: max(h - inset * 2, 0))
        stroke(
            Path(roundedRect: innerRect, cornerRadius: 20),
            with: .color(Color(red: 1, green: 0xE6/255, blue: 0xAE/255).opacity(0x24/255)),
            lineWidth: 1
        )

        // 2pt 循环流光：110° 金色渐变，260% 卡宽，10s 线性无限循环
        let imageWidth = w * 2.6
        let position: CGFloat = reduceMotion ? 0.5 : CGFloat(1.3 - 2.6 * phase)
        let startX = (w - imageWidth) * position
        let start = CGPoint(x: startX, y: 0)
        let end = CGPoint(x: startX + imageWidth, y: imageWidth * 0.364)
        let gradient = Gradient(stops: [
            .init(color: .clear, location: 0.00),
            .init(color: .clear, location: 0.18),
            .init(color: Color(red: 0xC9/255, green: 0xA4/255, blue: 0x5C/255).opacity(0x14/255), location: 0.32),
            .init(color: Color(red: 0xFF/255, green: 0xDE/255, blue: 0x8E/255).opacity(0xA3/255), location: 0.43),
            .init(color: Color(red: 0xFF/255, green: 0xFF/255, blue: 0xD8/255), location: 0.49),
            .init(color: Color(red: 0xF4/255, green: 0xC5/255, blue: 0x5E/255).opacity(0xD1/255), location: 0.53),
            .init(color: Color(red: 0xC9/255, green: 0xA4/255, blue: 0x5C/255).opacity(0x14/255), location: 0.66),
            .init(color: .clear, location: 0.80),
            .init(color: .clear, location: 1.00)
        ])
        stroke(
            Path(roundedRect: CGRect(x: 1, y: 1, width: max(w - 2, 0), height: max(h - 2, 0)), cornerRadius: max(radius - 1, 0)),
            with: .linearGradient(gradient, startPoint: start, endPoint: end),
            lineWidth: 2
        )
    }
}

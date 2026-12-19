import SwiftUI

/// lucide: smile（精确还原 Android `res/drawable/ic_lucide_smile.xml` 的 24×24 矢量路径，
/// strokeWidth 2 / round cap & join；聊天页表情入口使用，不用 SF Symbols 近似替代）。
struct LucideSmileIcon: View {

    var size: CGFloat = 18
    var color: Color

    var body: some View {
        LucideSmileShape()
            .stroke(color, style: StrokeStyle(lineWidth: size * 2 / 24, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
    }
}

struct LucideSmileShape: Shape {

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        let ox = rect.minX + (rect.width - 24 * scale) / 2
        let oy = rect.minY + (rect.height - 24 * scale) / 2
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: ox + x * scale, y: oy + y * scale)
        }

        var path = Path()
        // M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0
        path.addEllipse(in: CGRect(x: ox + 2 * scale, y: oy + 2 * scale,
                                   width: 20 * scale, height: 20 * scale))
        // M8 14s1.5 2 4 2 4-2 4-2
        path.move(to: pt(8, 14))
        path.addCurve(to: pt(12, 16), control1: pt(8, 14), control2: pt(9.5, 16))
        path.addCurve(to: pt(16, 14), control1: pt(14.5, 16), control2: pt(16, 14))
        // M9 9h.01 / M15 9h.01（圆头短划线 = 点状眼睛）
        path.move(to: pt(9, 9))
        path.addLine(to: pt(9.01, 9))
        path.move(to: pt(15, 9))
        path.addLine(to: pt(15.01, 9))
        return path
    }
}

/// lucide: check-check（精确还原 Android `res/drawable/ic_lucide_check_check.xml`；
/// 消息首页/系统消息页「已读」与官方消息已读回执使用）。
struct LucideCheckCheckIcon: View {

    var size: CGFloat = 14
    var color: Color

    var body: some View {
        LucideCheckCheckShape()
            .stroke(color, style: StrokeStyle(lineWidth: size * 2 / 24, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
    }
}

struct LucideCheckCheckShape: Shape {

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        let ox = rect.minX + (rect.width - 24 * scale) / 2
        let oy = rect.minY + (rect.height - 24 * scale) / 2
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: ox + x * scale, y: oy + y * scale)
        }

        var path = Path()
        // M18 6 7 17l-5-5
        path.move(to: pt(18, 6))
        path.addLine(to: pt(7, 17))
        path.addLine(to: pt(2, 12))
        // m22 10-7.5 7.5L13 16
        path.move(to: pt(22, 10))
        path.addLine(to: pt(14.5, 17.5))
        path.addLine(to: pt(13, 16))
        return path
    }
}

/// 资产目录 SVG 版 lucide 线性图标（路径逐字取自 Android `res/drawable/ic_lucide_*.xml`，
/// 24×24 viewBox / strokeWidth 2 / round cap & join；以 template 渲染，颜色由调用方 tint）。
struct LucideIcon: View {

    let name: String
    var size: CGFloat = 14
    var color: Color = .white

    var body: some View {
        Image(name)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .foregroundStyle(color)
    }
}

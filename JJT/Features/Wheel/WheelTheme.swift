import SwiftUI
import UIKit

// MARK: - 幸运抽奖设计令牌（UI-SPEC 1.1 / 1.2，数值逐字对齐安卓 WheelScreen.kt）
// 说明：Android 统一显式写 1.4em 行高；SwiftUI 无直接等价属性，
// 多行文本用 .lineSpacing(字号 × 系数) 近似、标题用固定行盒高度近似，其余单行文本交给系统默认行高。

extension Color {
    /// #RRGGBB（sRGB）+ 不透明度
    init(wheelRGB rgb: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255,
            opacity: opacity
        )
    }

    /// 0xAARRGGBB（与安卓 Color(0x...) 一致）
    init(wheelARGB argb: UInt32) {
        self.init(
            .sRGB,
            red: Double((argb >> 16) & 0xFF) / 255,
            green: Double((argb >> 8) & 0xFF) / 255,
            blue: Double(argb & 0xFF) / 255,
            opacity: Double((argb >> 24) & 0xFF) / 255
        )
    }
}

enum WheelPalette {
    static let textMain = Color(wheelRGB: 0xFBEEE9)
    static let textSub = Color(wheelRGB: 0xD9BCB2)
    static let textWeak = Color(wheelRGB: 0xA18279)
    static let strokeWarm = Color(wheelRGB: 0xFFBAA0, opacity: 0.2)
    static let gold = Color(wheelRGB: 0xF3C66A)

    static let pageTop = Color(wheelRGB: 0x1C0A0D)
    static let pageBottom = Color(wheelRGB: 0x0A0405)
    static let dimColor = Color(wheelRGB: 0x0A0406)

    static let tierUr = Color(wheelRGB: 0xF6D57A)
    static let tierSsr = Color(wheelRGB: 0xC08CFF)
    static let tierSr = Color(wheelRGB: 0x6FB6FF)

    // 浮层底 rgba(22,9,11,x)
    static let glass66 = Color(wheelRGB: 0x16090B, opacity: 0.66)
    static let glass62 = Color(wheelRGB: 0x16090B, opacity: 0.62)
    static let glass72 = Color(wheelRGB: 0x16090B, opacity: 0.72)

    // 余额不足的文字与按钮
    static let insufficientText = Color(wheelRGB: 0xFF9C9C)
    static let insufficientTop = Color(wheelRGB: 0xE0A04A)
    static let insufficientBottom = Color(wheelRGB: 0x8A5A14)

    // 全屏浮层
    static let sheetMask = Color(wheelRGB: 0x080304, opacity: 0.64)
    static let resultMask = Color(wheelRGB: 0x080304, opacity: 0.76)
    static let toastBase = Color(wheelRGB: 0x280E11, opacity: 0.96)
    static let panelTop = Color(wheelRGB: 0x321216, opacity: 0.98)
    static let panelBottom = Color(wheelRGB: 0x120709, opacity: 0.98)
    static let drawerTop = Color(wheelRGB: 0x2C1013, opacity: 0.97)
    static let drawerBottom = Color(wheelRGB: 0x120709, opacity: 0.98)

    // 拖动主按钮 / 规则徽标
    static let primaryTop = Color(wheelRGB: 0xE2404A)
    static let primaryBottom = Color(wheelRGB: 0x8C1622)

    // 标题
    static let titleFill = Color(wheelRGB: 0xFFF4EE)
    static let titleStroke = Color(wheelRGB: 0x7C1622)

    // 品质名称色（UI-SPEC 1.2）
    static let tierNameUr = Color(wheelRGB: 0xF6D57A)
    static let tierNameSsr = Color(wheelRGB: 0xD6A8FF)
    static let tierNameSr = Color(wheelRGB: 0x9FD0FF)

    static let primaryGradient = LinearGradient(
        colors: [primaryTop, primaryBottom],
        startPoint: .top,
        endPoint: .bottom
    )
}

/// 解析后台配置的 #RGB / #RRGGBB / #AARRGGBB 颜色（空/非法返回 nil）
func wheelParseHexColor(_ hex: String?) -> Color? {
    guard let raw = hex?.trimmingCharacters(in: .whitespacesAndNewlines), raw.hasPrefix("#") else {
        return nil
    }
    let s = String(raw.dropFirst())
    guard let value = UInt64(s, radix: 16) else { return nil }
    switch s.count {
    case 3:
        let r = (value >> 8) & 0xF
        let g = (value >> 4) & 0xF
        let b = value & 0xF
        return Color(.sRGB, red: Double(r) / 15, green: Double(g) / 15, blue: Double(b) / 15, opacity: 1)
    case 6:
        return Color(wheelRGB: UInt32(value))
    case 8:
        return Color(wheelARGB: UInt32(value))
    default:
        return nil
    }
}

/// 刘海/无刘海安全区（页面铺满窗口后由内容自己留一次）
enum WheelSafeArea {
    static var insets: (top: CGFloat, bottom: CGFloat) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap { $0.windows }
        let window = windows.first(where: { $0.isKeyWindow })
            ?? scenes.first?.windows.first(where: { $0.rootViewController != nil })
        return (window?.safeAreaInsets.top ?? 0, window?.safeAreaInsets.bottom ?? 0)
    }
}

/// 网络图片读取（共享内存缓存；分享海报与页面背景复用）
func wheelLoadUIImage(_ urlString: String?) async -> UIImage? {
    guard let url = webImageURL(urlString) else { return nil }
    if let cached = WebImageCache.shared.object(forKey: url as NSURL) {
        return cached
    }
    do {
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              let image = UIImage(data: data) else { return nil }
        WebImageCache.shared.setObject(image, forKey: url as NSURL)
        return image
    } catch {
        return nil
    }
}

/// 奖品图标：等比缩放、透明占位、带缓存
struct WheelRemoteImage: View {
    let urlString: String?
    let size: CGFloat

    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image = image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .task(id: urlString) {
            let loaded = await wheelLoadUIImage(urlString)
            if !Task.isCancelled {
                image = loaded
            }
        }
    }
}

/// 滑入/滑出过渡（面板从下方 105%，抽屉从右侧 104%）
struct WheelOffsetTransitionModifier: ViewModifier {
    let offset: CGSize

    func body(content: Content) -> some View {
        content.offset(offset)
    }
}

/// 通用按压动效（UI-SPEC：0.1s，按下缩放 / 下移 / 提亮）
struct WheelPressButtonStyle: ButtonStyle {
    var offsetY: CGFloat = 0
    var scale: CGFloat = 1
    var brightness: Double = 0
    var duration: Double = 0.1

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && scale != 1 ? scale : 1)
            .offset(y: configuration.isPressed ? offsetY : 0)
            .brightness(configuration.isPressed ? brightness : 0)
            .animation(.easeOut(duration: duration), value: configuration.isPressed)
    }
}

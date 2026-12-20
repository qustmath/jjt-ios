import UIKit

enum WheelShareOutcome {
    case launched
    case failed(String)
    case cancelled
}

/**
 * 幸运抽奖分享海报（对齐安卓 WheelShare.kt）。
 * 750×1000：活动标题 + 活动背景图（没有背景图用深色底）+ 带本人邀请码的注册链接二维码。
 * 分享拉起沿用选美/心愿的系统分享范式（UIActivityViewController），不引入微信 SDK。
 */
@MainActor
enum WheelShare {

    private static let W: CGFloat = 750
    private static let H: CGFloat = 1000
    /// 海报安全边距
    private static let PAD: CGFloat = 60

    private static let titleColor = UIColor(red: 255 / 255, green: 244 / 255, blue: 238 / 255, alpha: 1)
    private static let subColor = UIColor(red: 217 / 255, green: 188 / 255, blue: 178 / 255, alpha: 1)
    private static let cardColor = UIColor.white
    private static let cardText = UIColor(red: 28 / 255, green: 10 / 255, blue: 13 / 255, alpha: 1)

    /// 生成海报并拉起系统分享。返回是否拉起成功：没拉起时调用方不调上报接口。
    /// 二维码内容与选美分享同一口径（注册链接带本人邀请码，取不到码也照常分享）。
    static func launch(title: String, cover: String?) async -> WheelShareOutcome {
        var inviteCode = ""
        do {
            let resp = try await UserAPI.getInviteCode()
            inviteCode = resp.inviteCode ?? ""
        } catch is CancellationError {
            return .cancelled
        } catch {
            if Task.isCancelled { return .cancelled }
            inviteCode = ""
        }
        if Task.isCancelled { return .cancelled }

        let coverImage = await wheelLoadUIImage(cover)
        if Task.isCancelled { return .cancelled }

        guard let poster = build(title: title, cover: coverImage, qrContent: registerLink(inviteCode)) else {
            return .failed("海报生成失败")
        }
        if Task.isCancelled { return .cancelled }
        guard let top = topViewController() else {
            return .failed("无法分享，请稍后重试")
        }
        let vc = UIActivityViewController(activityItems: [poster], applicationActivities: nil)
        if let popover = vc.popoverPresentationController {
            popover.sourceView = top.view
            popover.sourceRect = CGRect(
                x: top.view.bounds.midX,
                y: top.view.bounds.midY,
                width: 1,
                height: 1
            )
            popover.permittedArrowDirections = []
        }
        top.present(vc, animated: true)
        return .launched
    }

    /// 注册链接：`{H5_REGISTER_BASE}?c={邀请码}`；取不到邀请码也照常分享
    private static func registerLink(_ inviteCode: String) -> String {
        let base = Config.h5RegisterURL.absoluteString
        return "\(base.hasSuffix("/") ? base : base + "/")?c=\(inviteCode)"
    }

    /// 每次分享生成新的 UIImage，不缓存旧图
    static func build(title: String, cover: UIImage?, qrContent: String) -> UIImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: W, height: H), format: format)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            drawBackground(cg: cg, cover: cover)
            drawDim(cg: cg)
            drawTitle(title: title)
            drawQrCard(cg: cg, qrContent: qrContent)
            drawFooter()
        }
    }

    /// 深色底（页面底色渐变），有背景图时按封面铺满
    private static func drawBackground(cg: CGContext, cover: UIImage?) {
        guard let cover else {
            let colors = [
                UIColor(red: 0x1C / 255, green: 0x0A / 255, blue: 0x0D / 255, alpha: 1).cgColor,
                UIColor(red: 0x0A / 255, green: 0x04 / 255, blue: 0x05 / 255, alpha: 1).cgColor,
            ]
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors as CFArray,
                locations: [0, 1]
            ) {
                cg.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: 0, y: H),
                    options: []
                )
            }
            return
        }
        let scale = max(W / max(cover.size.width, 1), H / max(cover.size.height, 1))
        let w = cover.size.width * scale
        let h = cover.size.height * scale
        let rect = CGRect(x: (W - w) / 2, y: (H - h) / 2, width: w, height: h)
        cover.draw(in: rect)
    }

    /// 与主界面同方向的压暗：顶部和底部更暗，中间留出画面
    private static func drawDim(cg: CGContext) {
        let colors = [
            UIColor(red: 10 / 255, green: 4 / 255, blue: 6 / 255, alpha: 200 / 255).cgColor,
            UIColor(red: 10 / 255, green: 4 / 255, blue: 6 / 255, alpha: 90 / 255).cgColor,
            UIColor(red: 10 / 255, green: 4 / 255, blue: 6 / 255, alpha: 150 / 255).cgColor,
            UIColor(red: 10 / 255, green: 4 / 255, blue: 6 / 255, alpha: 235 / 255).cgColor,
        ]
        if let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: colors as CFArray,
            locations: [0, 0.32, 0.62, 1]
        ) {
            cg.drawLinearGradient(
                gradient,
                start: CGPoint(x: 0, y: 0),
                end: CGPoint(x: 0, y: H),
                options: []
            )
        }
    }

    private static func drawTitle(title: String) {
        let brandFont = UIFont.boldSystemFont(ofSize: 26)
        drawCentered(
            "荆棘兔 · 幸运抽奖",
            font: brandFont,
            color: subColor,
            baselineY: 92,
            kern: 26 * 0.12
        )

        // 标题按宽度收缩；缩到最小仍放不下时截断加省略号，不出框
        let maxWidth = W - PAD * 2
        var size: CGFloat = 62
        var font = UIFont.boldSystemFont(ofSize: size)
        while size > 30 && measure(title, font: font) > maxWidth {
            size -= 2
            font = UIFont.boldSystemFont(ofSize: size)
        }
        var display = title
        if measure(display, font: font) > maxWidth {
            var end = display.count
            var found = false
            while end > 0 {
                let candidate = String(display.prefix(end)) + "…"
                if measure(candidate, font: font) <= maxWidth {
                    display = candidate
                    found = true
                    break
                }
                end -= 1
            }
            if !found {
                display = "…"
            }
        }
        let shadow = NSShadow()
        shadow.shadowColor = UIColor(white: 0, alpha: 180 / 255)
        shadow.shadowOffset = CGSize(width: 0, height: 4)
        shadow.shadowBlurRadius = 18
        drawCentered(
            display,
            font: font,
            color: titleColor,
            baselineY: 176,
            kern: 0,
            shadow: shadow
        )
    }

    private static func drawQrCard(cg: CGContext, qrContent: String) {
        let cardRect = CGRect(x: 175, y: 548, width: 400, height: 370)
        let cardPath = UIBezierPath(roundedRect: cardRect, cornerRadius: 28).cgPath
        cg.saveGState()
        cg.setShadow(
            offset: CGSize(width: 0, height: 10),
            blur: 12,
            color: UIColor(white: 0, alpha: 150 / 255).cgColor
        )
        cg.setFillColor(cardColor.cgColor)
        cg.addPath(cardPath)
        cg.fillPath()
        cg.restoreGState()

        if let qr = qrCodeImage(qrContent, side: 1200) {
            cg.saveGState()
            cg.interpolationQuality = .none
            qr.draw(in: CGRect(x: 225, y: 578, width: 300, height: 300))
            cg.restoreGState()
        }

        let captionFont = UIFont.boldSystemFont(ofSize: 24)
        drawCentered(
            "微信扫码参与抽奖",
            font: captionFont,
            color: cardText,
            baselineY: 906,
            kern: 0
        )
    }

    private static func drawFooter() {
        drawCentered(
            "和好友一起试试手气",
            font: UIFont.systemFont(ofSize: 22),
            color: subColor,
            baselineY: 962,
            kern: 0
        )
    }

    private static func measure(_ text: String, font: UIFont) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font]).width
    }

    private static func drawCentered(
        _ text: String,
        font: UIFont,
        color: UIColor,
        baselineY: CGFloat,
        kern: CGFloat,
        shadow: NSShadow? = nil
    ) {
        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .kern: kern,
        ]
        if let shadow {
            attrs[.shadow] = shadow
        }
        let size = (text as NSString).size(withAttributes: attrs)
        let point = CGPoint(x: (W - size.width) / 2, y: baselineY - font.ascender)
        (text as NSString).draw(at: point, withAttributes: attrs)
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap { $0.windows }
        let window = windows.first(where: { $0.isKeyWindow })
            ?? scenes.first?.windows.first(where: { $0.rootViewController != nil })
        guard var top = window?.rootViewController else { return nil }
        while let presented = top.presentedViewController {
            top = presented
        }
        guard top.viewIfLoaded?.window != nil,
              top.presentedViewController == nil,
              !top.isBeingPresented,
              !top.isBeingDismissed else {
            return nil
        }
        return top
    }
}

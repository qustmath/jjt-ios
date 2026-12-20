import SwiftUI
import UIKit

// MARK: - 心愿外部分享底部弹层（对齐安卓 WishShareSheet.kt + v258 ExternalWishShare）

/// 心愿外部分享弹层：底 #140D13、顶部圆角 30、最大宽 430、最大高约屏高 92%。
/// 仅本人 open/completed 且商品可用的心愿可进入（调用方按 `WishLogic.canShareWish` 门控）。
/// 卡片最大宽 340、商品图高 176、二维码显示 112×112（320px 生成 `jjt://wish/{id}`）；
/// 支持调用系统分享与复制完整链接；二维码/复制/系统分享失败均有降级提示，不伪造成功统计。
struct WishShareSheet: View {

    let wish: WishInfo
    let onClose: () -> Void

    @State private var state: WishShareState
    @State private var qrImage: UIImage?
    @State private var contentHeight: CGFloat = 0
    @State private var qrTask: Task<Void, Never>?

    init(wish: WishInfo, onClose: @escaping () -> Void) {
        self.wish = wish
        self.onClose = onClose
        _state = State(initialValue: WishShareLogic.initialState(wishId: wish.id))
    }

    var body: some View {
        GeometryReader { geo in
            let maxSheetHeight = max(geo.size.height * 0.92, 240)
            ZStack(alignment: .bottom) {
                scrim
                sheetBody(maxHeight: maxSheetHeight)
                    .frame(maxWidth: 430)
                    .frame(maxWidth: .infinity)
            }
        }
        .ignoresSafeArea(edges: .bottom)
        .onAppear { loadQr() }
        .onChange(of: wish.id) { _, _ in resetAndLoadQr() }
        .onDisappear { dispose() }
    }

    // MARK: - 遮罩 / 弹层容器

    private var scrim: some View {
        WishSharePalette.scrim
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { onClose() }
    }

    private func sheetBody(maxHeight: CGFloat) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                headerRow
                Spacer().frame(height: 20)
                cardView
                Spacer().frame(height: 20)
                systemShareButton
                Spacer().frame(height: 12)
                linkRow
                noticeSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 32)
            .background(
                GeometryReader { contentGeo in
                    Color.clear.preference(
                        key: WishShareContentHeightKey.self,
                        value: contentGeo.size.height
                    )
                }
            )
        }
        .onPreferenceChange(WishShareContentHeightKey.self) { height in
            contentHeight = height
        }
        .frame(height: contentHeight > 0 ? min(contentHeight, maxHeight) : maxHeight, alignment: .top)
        .frame(maxWidth: .infinity)
        .background(WishSharePalette.sheetBg)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(WishSharePalette.topLine)
                .frame(height: 1)
                .allowsHitTesting(false)
        }
        .clipShape(
            UnevenRoundedRectangle(
                topLeadingRadius: 30,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 30
            )
        )
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(WishShareLogic.SHARE_SHEET_TITLE)
                .font(.system(size: 19, weight: .semibold, design: .serif))
                .foregroundStyle(WishSharePalette.title)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onClose) {
                ZStack {
                    Circle().fill(WishSharePalette.closeBg)
                    LucideIcon(
                        name: "ic_lucide_x",
                        size: 18,
                        color: WishSharePalette.closeIcon
                    )
                }
                .frame(width: 34, height: 34)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭分享心愿卡")
        }
    }

    // MARK: - 分享卡片

    private var cardView: some View {
        VStack(spacing: 0) {
            WishProductImage(
                picUrl: wish.picUrl,
                contentDescription: wish.productName,
                iconSize: 36
            )
            .frame(maxWidth: .infinity)
            .frame(height: 176)
            .clipped()
            cardCopySection
            qrSection
        }
        .frame(maxWidth: 340)
        .background(WishSharePalette.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(WishSharePalette.cardBorder, lineWidth: 1)
        )
        .shadow(color: WishSharePalette.cardShadow, radius: 18, x: 0, y: 18)
        .frame(maxWidth: .infinity)
    }

    private var shareProductName: String {
        let trimmed = (wish.productName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "心愿好物" : trimmed
    }

    private var cardCopySection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(WishShareLogic.moduleLabel(status: wish.status))
                .font(.system(size: 11))
                .foregroundStyle(WishSharePalette.module)
                .lineLimit(1)
            Spacer().frame(height: 8)
            Text(shareProductName)
                .font(.system(size: 21, weight: .semibold, design: .serif))
                .foregroundStyle(WishSharePalette.cardInk)
                .lineSpacing(4)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Spacer().frame(height: 12)
            Text(WishLogic.quotedNote(wish.note))
                .font(.system(size: 13))
                .foregroundStyle(WishSharePalette.note)
                .lineSpacing(8)
                .multilineTextAlignment(.leading)
            Spacer().frame(height: 16)
            Rectangle()
                .fill(WishSharePalette.cardDivider)
                .frame(height: 1)
            Spacer().frame(height: 16)
            ownerRow
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var ownerRow: some View {
        HStack(spacing: 12) {
            ZStack {
                AppAvatar(url: wish.ownerAvatar, size: 40)
                Circle()
                    .stroke(WishSharePalette.avatarBorder, lineWidth: 1)
                    .frame(width: 40, height: 40)
            }
            .frame(width: 40, height: 40)
            Text("\(WishLogic.ownerDisplayName(wish.ownerNickname))的心愿")
                .font(.system(size: 13))
                .foregroundStyle(WishSharePalette.cardInk)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var qrSection: some View {
        HStack(alignment: .center, spacing: 16) {
            qrBox
            VStack(alignment: .leading, spacing: 0) {
                Text(WishShareLogic.QR_HINT_TITLE)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(WishSharePalette.qrInk)
                    .lineLimit(1)
                Spacer().frame(height: 8)
                Text(WishShareLogic.QR_HINT_DESC)
                    .font(.system(size: 12))
                    .foregroundStyle(WishSharePalette.qrInk)
                    .lineSpacing(5)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WishSharePalette.qrBg)
    }

    private var qrBox: some View {
        ZStack {
            if let qrImage {
                Image(uiImage: qrImage)
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                    .frame(width: 112, height: 112)
                    .accessibilityLabel("荆棘兔 App 心愿入口二维码")
            } else if state.qrFailed {
                qrFailedBox
            } else {
                WishSpinner(size: 24, color: WishSharePalette.qrInk)
            }
        }
        .frame(width: 112, height: 112)
    }

    private var qrFailedBox: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(WishSharePalette.qrFailedBg)
            Text("二维码生成失败")
                .font(.system(size: 10))
                .foregroundStyle(WishSharePalette.qrInk)
                .lineSpacing(3)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .padding(.horizontal, 6)
        }
        .frame(width: 112, height: 112)
    }

    // MARK: - 系统分享 / 复制链接 / 通知

    private var systemShareButton: some View {
        Button(action: runSystemShare) {
            HStack(spacing: 8) {
                LucideIcon(
                    name: "ic_lucide_share_2",
                    size: 16,
                    color: WishSharePalette.goldLight
                )
                Text("调用系统分享")
                    .font(.system(size: 12))
                    .foregroundStyle(WishSharePalette.goldLight)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(WishSharePalette.goldButtonBg)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(WishSharePalette.goldButtonBorder, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("调用系统分享")
    }

    private var linkRow: some View {
        Button(action: runCopy) {
            HStack(spacing: 8) {
                LucideIcon(
                    name: "ic_lucide_link2",
                    size: 14,
                    color: WishSharePalette.gold
                )
                Text(state.link ?? "心愿链接生成失败")
                    .font(.system(size: 10))
                    .foregroundStyle(WishSharePalette.linkText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                WishContentCopyIcon(size: 14, color: WishSharePalette.linkText)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(WishSharePalette.linkBg)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("复制链接")
    }

    @ViewBuilder
    private var noticeSection: some View {
        if let notice = state.notice, !notice.isEmpty {
            Spacer().frame(height: 12)
            WishShareNoticeRow(notice: notice, isError: state.noticeError)
        }
    }

    // MARK: - 二维码生成

    private func loadQr() {
        qrTask?.cancel()
        qrImage = nil
        let initial = WishShareLogic.initialState(wishId: wish.id)
        state = initial
        guard let link = initial.link else {
            state = WishShareLogic.onQrResult(initial, success: false)
            return
        }
        let wishId = wish.id
        qrTask = Task { @MainActor in
            let image: UIImage? = await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    continuation.resume(
                        returning: qrCodeImage(link, side: CGFloat(WishShareLogic.QR_SIZE))
                    )
                }
            }
            guard !Task.isCancelled, wish.id == wishId else { return }
            qrImage = image
            state = WishShareLogic.onQrResult(state, success: image != nil)
        }
    }

    private func resetAndLoadQr() {
        qrTask?.cancel()
        qrTask = nil
        qrImage = nil
        state = WishShareLogic.initialState(wishId: wish.id)
        loadQr()
    }

    private func dispose() {
        qrTask?.cancel()
        qrTask = nil
        qrImage = nil
        state = WishShareLogic.initialState(wishId: wish.id)
    }

    // MARK: - 复制链接

    private func runCopy() {
        let copied = copyToPasteboard(state.link)
        state = WishShareLogic.onCopyResult(state, success: copied)
    }

    /// 写入剪贴板并返回真实结果：空链接/写入后无字符串内容均视为失败，不伪造成功
    private func copyToPasteboard(_ link: String?) -> Bool {
        guard let link else { return false }
        guard !link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        let pasteboard = UIPasteboard.general
        pasteboard.string = link
        return pasteboard.hasStrings
    }

    // MARK: - 调用系统分享

    private func runSystemShare() {
        guard let text = WishShareLogic.shareText(wish: wish),
              let link = state.link else {
            state = WishShareLogic.onSystemShareResult(
                state,
                outcome: .unavailable,
                fallbackCopied: false
            )
            return
        }
        let subject = WishShareLogic.shareSubject(wish: wish)
        if presentSystemShare(subject: subject, text: text) {
            // 拉起成功：用户取消/返回均保持当前卡片，不显示成功提示、不伪造统计
            state = WishShareLogic.onSystemShareResult(state, outcome: .launched)
        } else {
            let copied = copyToPasteboard(link)
            state = WishShareLogic.onSystemShareResult(
                state,
                outcome: .unavailable,
                fallbackCopied: copied
            )
        }
    }

    private func presentSystemShare(subject: String, text: String) -> Bool {
        guard let top = topViewController(),
              top.viewIfLoaded?.window != nil,
              top.presentedViewController == nil,
              !top.isBeingPresented,
              !top.isBeingDismissed else {
            return false
        }
        let item = WishShareActivityItemSource(subject: subject, text: text)
        let vc = UIActivityViewController(activityItems: [item], applicationActivities: nil)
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
        return true
    }

    private func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let keyWindow = scenes.flatMap { $0.windows }.first(where: { $0.isKeyWindow })
        let window = keyWindow
            ?? scenes.first?.windows.first(where: { $0.rootViewController != nil })
        guard var top = window?.rootViewController else { return nil }
        while let presented = top.presentedViewController {
            top = presented
        }
        return top
    }
}

// MARK: - 通知行

private struct WishShareNoticeRow: View {

    let notice: String
    let isError: Bool

    private var color: Color {
        isError ? WishSharePalette.error : WishSharePalette.goldLight
    }

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            LucideIcon(
                name: isError ? "ic_lucide_x" : "ic_lucide_check",
                size: 14,
                color: color
            )
            Text(notice)
                .font(.system(size: 11))
                .foregroundStyle(color)
                .lineSpacing(3)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 2)
    }
}

// MARK: - 系统分享条目（携带标题/正文，对齐安卓 EXTRA_SUBJECT / EXTRA_TEXT）

private final class WishShareActivityItemSource: NSObject, UIActivityItemSource {

    private let subject: String
    private let text: String

    init(subject: String, text: String) {
        self.subject = subject
        self.text = text
    }

    func activityViewControllerPlaceholderItem(
        _ activityViewController: UIActivityViewController
    ) -> Any {
        text
    }

    func activityViewController(
        _ activityViewController: UIActivityViewController,
        itemForActivityType activityType: UIActivity.ActivityType?
    ) -> Any? {
        text
    }

    func activityViewController(
        _ activityViewController: UIActivityViewController,
        subjectForActivityType activityType: UIActivity.ActivityType?
    ) -> String {
        subject
    }
}

// MARK: - 配色（对齐安卓 WishShareSheet.kt 顶部颜色常量）

private enum WishSharePalette {

    static let scrim = shareColor(0xCC000000)
    static let sheetBg = shareColor(0xFF140D13)
    static let topLine = shareColor(0x4CC9A45C)
    static let title = shareColor(0xFFF0DFBD)
    static let gold = shareColor(0xFFC9A45C)
    static let goldLight = shareColor(0xFFE8CF9A)
    static let cardBg = shareColor(0xFF4C2A71)
    static let cardBorder = shareColor(0x8CC9A45C)
    static let cardInk = shareColor(0xFFF0E9F7)
    static let note = shareColor(0xFFE2D5EC)
    static let module = shareColor(0xFFD8F27A)
    static let avatarBorder = shareColor(0xFFC7F052)
    static let qrBg = shareColor(0xFFF2E9D8)
    static let qrInk = shareColor(0xFF211B16)
    static let qrFailedBg = shareColor(0xFFE7DCC8)
    static let error = shareColor(0xFFFFD0D8)
    static let goldButtonBg = shareColor(0x1AC9A45C)
    static let goldButtonBorder = shareColor(0x66C9A45C)
    static let linkBg = shareColor(0x40000000)
    static let closeBg = shareColor(0x0DFFFFFF)
    static let closeIcon = shareColor(0x8CFFFFFF)
    static let linkText = shareColor(0x8CFFFFFF)
    static let cardDivider = shareColor(0x26FFFFFF)
    static let cardShadow = shareColor(0x66000000)
}

private func shareColor(_ argb: UInt32) -> Color {
    let a = Double((argb >> 24) & 0xFF) / 255
    let r = Double((argb >> 16) & 0xFF) / 255
    let g = Double((argb >> 8) & 0xFF) / 255
    let b = Double(argb & 0xFF) / 255
    return Color(.sRGB, red: r, green: g, blue: b, opacity: a)
}

// MARK: - 复制图标（Material Icons Filled `content_copy` 路径，对齐安卓 Icons.Filled.ContentCopy）

private struct WishContentCopyShape: Shape {

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        let ox = rect.minX + (rect.width - 24 * scale) / 2
        let oy = rect.minY + (rect.height - 24 * scale) / 2
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: ox + x * scale, y: oy + y * scale)
        }
        var path = Path()
        // 后页：M16 1H4c-1.1 0-2 .9-2 2v14h2V3h12V1z
        path.move(to: pt(16, 1))
        path.addLine(to: pt(4, 1))
        path.addCurve(to: pt(2, 3), control1: pt(2.9, 1), control2: pt(2, 1.9))
        path.addLine(to: pt(2, 17))
        path.addLine(to: pt(4, 17))
        path.addLine(to: pt(4, 3))
        path.addLine(to: pt(16, 3))
        path.closeSubpath()
        // 前页外框：M19 5H8c-1.1 0-2 .9-2 2v14c0 1.1.9 2 2 2h11c1.1 0 2-.9 2-2V7c0-1.1-.9-2-2-2z
        path.move(to: pt(19, 5))
        path.addLine(to: pt(8, 5))
        path.addCurve(to: pt(6, 7), control1: pt(6.9, 5), control2: pt(6, 5.9))
        path.addLine(to: pt(6, 21))
        path.addCurve(to: pt(8, 23), control1: pt(6, 22.1), control2: pt(6.9, 23))
        path.addLine(to: pt(19, 23))
        path.addCurve(to: pt(21, 21), control1: pt(20.1, 23), control2: pt(21, 22.1))
        path.addLine(to: pt(21, 7))
        path.addCurve(to: pt(19, 5), control1: pt(21, 5.9), control2: pt(20.1, 5))
        path.closeSubpath()
        // 前页内孔：m0 16H8V7h11v14z（even-odd 镂空）
        path.move(to: pt(19, 21))
        path.addLine(to: pt(8, 21))
        path.addLine(to: pt(8, 7))
        path.addLine(to: pt(19, 7))
        path.closeSubpath()
        return path
    }
}

private struct WishContentCopyIcon: View {

    var size: CGFloat = 14
    var color: Color = .white

    var body: some View {
        WishContentCopyShape()
            .fill(color, style: FillStyle(eoFill: true))
            .frame(width: size, height: size)
    }
}

// MARK: - 内容高度测量

private struct WishShareContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

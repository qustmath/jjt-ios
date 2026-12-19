import SwiftUI

/// 统一头像组件（对齐安卓 AppAvatar + TierFrameV239，v248 口径）：有头像显示头像，无头像显示默认图标。
/// frameURL：会员头像框（透明底静态图，后台上传），以画布中心对齐头像中心叠加，
/// frameScale 为整体外扩比例（默认 1.25，对齐安卓卡片用法）。
/// tier：会员段位（1...8）。仅当未设置自选头像框 `frameURL` 时作为 `TierFrame` 渲染；
/// 优先级：自选 `frameURL` > `TierFrame(tier)` > 基础圆头像；`tier` 为 nil/非 1...8 时不显示段位框，
/// 不伪造 V1。后续 Space / 我的页 / 选美 / 大厅资料卡直接传 `tier: profile.level?.tier` 即可。
/// 注意：SVG/SVGA 动效素材 iOS 原生不支持，仅 PNG/JPG 有效（后续按需接 SVGKit/SVGAPlayer）。
struct AppAvatar: View {
    let url: String?
    var size: CGFloat = 36
    var frameURL: String? = nil
    var frameScale: CGFloat = 1.25
    /// 会员段位（1...8）；自选 frameURL 优先，为空且为本范围时走 TierFrame
    var tier: Int? = nil

    var body: some View {
        if let frameURL, !frameURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            framedAvatar(frameURL: frameURL)
        } else if let tier, (1...8).contains(tier) {
            TierFrame(tier: tier, size: size, avatar: url)
        } else {
            plainAvatar
        }
    }

    private var plainAvatar: some View {
        AsyncImage(url: webImageURL(url)) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .foregroundStyle(Noir.gold.opacity(0.4))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }

    private func framedAvatar(frameURL: String) -> some View {
        ZStack {
            plainAvatar
            if frameURL.lowercased().hasSuffix(".svga") {
                // SVGA 动框（SVGAPlayer 播放，全局缓存解析结果）
                SvgaView(url: frameURL)
                    .frame(width: size * frameScale, height: size * frameScale)
                    .allowsHitTesting(false)
            } else if let fURL = webImageURL(frameURL) {
                AsyncImage(url: fURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFit()
                    }
                }
                .frame(width: size * frameScale, height: size * frameScale)
                .allowsHitTesting(false)
            }
        }
        .frame(width: size, height: size)
    }
}

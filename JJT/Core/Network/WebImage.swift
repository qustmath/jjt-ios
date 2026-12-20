import SwiftUI

/// 图片 URL 归一化（对齐安卓 usesCleartextTraffic=true 的容忍度）：
/// 1. 相对路径（/upload/x.jpg）→ 拼 API 域名
/// 2. 协议相对（//cdn/x.jpg）→ 补 https
/// 3. http 明文原样返回（Info.plist 已放行 ATS，与安卓一致）
/// 空串/非法返回 nil（调用方显示占位）。
func webImageURL(_ raw: String?) -> URL? {
    guard let raw else { return nil }
    var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !s.isEmpty else { return nil }
    if s.hasPrefix("//") {
        s = "https:" + s
    } else if !s.hasPrefix("http://") && !s.hasPrefix("https://") {
        let base = Config.apiBaseURL.absoluteString.hasSuffix("/")
            ? Config.apiBaseURL.absoluteString
            : Config.apiBaseURL.absoluteString + "/"
        s = s.hasPrefix("/") ? base + s.dropFirst() : base + s
    }
    // URL 含未编码的空格/中文时 URL(string:) 返回 nil（安卓 Coil 自动编码不受影响），
    // 兜底整体 percent 编码
    if let u = URL(string: s) { return u }
    let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~:/?#[]@!$&'()*+,;=%")
    return URL(string: s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s)
}

/// 全 App 共享的内存图片缓存
enum WebImageCache {
    static let shared: NSCache<NSURL, UIImage> = {
        let c = NSCache<NSURL, UIImage>()
        c.countLimit = 200
        return c
    }()
}

/// 网络图片（替代 AsyncImage：URL 归一化 + 内存缓存 + 取消/复用友好）。
/// 加载中/失败均显示 placeholder，与安卓 Coil 的占位行为对齐。
struct WebImage<Placeholder: View>: View {
    let url: URL?
    var contentMode: ContentMode = .fill
    /// 拉伸铺满（对齐安卓 ContentScale.FillBounds）：平面图这类按容器百分比标定的图必须整图
    /// 拉伸，cover 等比裁剪会让图上元素与百分比标注错位
    var stretch = false
    /// 非居中裁切锚点（对应 CSS object-position / 安卓 BiasAlignment）；仅 fill 且非 stretch 时生效，
    /// nil 保持原有居中布局。商城活动轮播需要 center 37% 用 `UnitPoint(x: 0.5, y: 0.37)`。
    var fillAnchor: UnitPoint? = nil
    @ViewBuilder var placeholder: () -> Placeholder

    @State private var image: UIImage?

    init(url: URL?, contentMode: ContentMode = .fill, stretch: Bool = false, fillAnchor: UnitPoint? = nil,
         @ViewBuilder placeholder: @escaping () -> Placeholder) {
        self.url = url
        self.contentMode = contentMode
        self.stretch = stretch
        self.fillAnchor = fillAnchor
        self.placeholder = placeholder
    }

    var body: some View {
        Group {
            if let anchor = fillAnchor, contentMode == .fill, !stretch {
                // 非居中裁切：按 CSS object-position 公式换算缩放后的图片偏移，避免近似对齐
                GeometryReader { geo in
                    if let image {
                        let imgSize = image.size
                        let scale = max(geo.size.width / max(imgSize.width, 1),
                                        geo.size.height / max(imgSize.height, 1))
                        let w = imgSize.width * scale
                        let h = imgSize.height * scale
                        Image(uiImage: image)
                            .resizable()
                            .frame(width: w, height: h)
                            .position(
                                x: (geo.size.width - w) * anchor.x + w / 2,
                                y: (geo.size.height - h) * anchor.y + h / 2
                            )
                    } else {
                        placeholder()
                            .frame(width: geo.size.width, height: geo.size.height)
                    }
                }
                .clipped()
            } else {
                // 关键：以 Color.clear 为底座——它总是服从外部 frame 提议，
                // 避免图片按自身像素尺寸无限撑大（ScrollView 内高度无界时会整页撑爆）
                Color.clear
                    .overlay {
                        if let image {
                            if stretch {
                                // resizable 后不加比例修饰符：直接拉伸到容器（FillBounds）
                                Image(uiImage: image)
                                    .resizable()
                            } else {
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFill()
                            }
                        } else {
                            placeholder()
                        }
                    }
                    .clipped()
            }
        }
        .task(id: url) { await load() }
    }

    private func load() async {
        image = nil
        guard let url else { return }
        if let cached = WebImageCache.shared.object(forKey: url as NSURL) {
            image = cached
            return
        }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let img = UIImage(data: data) else { return }
            WebImageCache.shared.setObject(img, forKey: url as NSURL)
            guard !Task.isCancelled else { return }
            image = img
        } catch {
            // 失败保持占位（与安卓失败静默一致）
        }
    }
}

extension WebImage where Placeholder == Color {
    /// 默认占位：noir2 近黑底（对齐安卓 AsyncImage 无占位时的底色）
    init(url: URL?, contentMode: ContentMode = .fill) {
        self.init(url: url, contentMode: contentMode) { Noir.noir2 }
    }
}

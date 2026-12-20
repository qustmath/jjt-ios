import SwiftUI
import UIKit

/// 引导锚点统一根坐标系名称（挂在 MainTabView 外层）。
enum GuideCoordinateSpace {
    static let root = "jjt.guide.root"
}

/// 锚点上报：key -> 统一根坐标系中的 CGRect（字典 reduce 合并）。
struct GuideAnchorPreferenceKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// 锚点重新量取信号：消息页 List / 我的页 ScrollView 滚到目标后触发，
/// 让行内 GeometryReader 重新求值一次（List 行随滚动移位时不一定触发布局重算）。
final class GuideAnchorRefreshCenter: ObservableObject {
    static let shared = GuideAnchorRefreshCenter()

    @Published private(set) var epoch = 0

    private init() {}

    func bump() {
        epoch &+= 1
    }
}

/// 屏幕安全区 / 模态覆盖检测（供触发判据与气泡安全区定位使用）。
enum GuideScreenMetrics {

    private static var scenes: [UIWindowScene] {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    }

    static var keyWindow: UIWindow? {
        let active = scenes.first(where: { $0.activationState == .foregroundActive })
        let ordered = (active.map { [$0] } ?? []) + scenes
        for scene in ordered {
            if let window = scene.windows.first(where: { $0.isKeyWindow }) {
                return window
            }
        }
        return active?.windows.first ?? scenes.first?.windows.first
    }

    static var windowBounds: CGRect {
        keyWindow?.bounds ?? CGRect(x: 0, y: 0, width: 390, height: 844)
    }

    static var safeAreaInsets: UIEdgeInsets {
        keyWindow?.safeAreaInsets ?? .zero
    }

    /// 是否有 UIKit 模态覆盖（SwiftUI fullScreenCover / sheet / alert 等）。
    static var isCoverPresented: Bool {
        guard let root = keyWindow?.rootViewController else { return false }
        return root.presentedViewController != nil
    }
}

extension View {
    /// 给目标挂锚点：背景 GeometryReader 不改变被挂载视图的布局尺寸；
    /// 通过 PreferenceKey 上报统一根坐标系中的 CGRect。
    func guideAnchor(_ key: String) -> some View {
        background(GuideAnchorReader(key: key).allowsHitTesting(false))
    }

    /// 可选锚点（key 为 nil 时不挂载）。
    @ViewBuilder
    func guideAnchorIfPresent(_ key: String?) -> some View {
        if let key {
            guideAnchor(key)
        } else {
            self
        }
    }
}

private struct GuideAnchorReader: View {
    let key: String

    @State private var owner = UUID()
    @ObservedObject private var refresh = GuideAnchorRefreshCenter.shared

    var body: some View {
        // 保持稳定视图身份与 owner：refresh.epoch 变化只触发重新量取，不重建 GeometryReader，
        // 因此不会触发 onDisappear 误删刚重新登记的锚点。
        GeometryReader { proxy in
            let rect = proxy.frame(in: .named(GuideCoordinateSpace.root))
            Color.clear
                .preference(key: GuideAnchorPreferenceKey.self, value: [key: rect])
                .onAppear {
                    GuideRuntime.shared.setAnchor(key: key, rect: rect, owner: owner)
                }
                .onChange(of: rect) { _, newRect in
                    GuideRuntime.shared.setAnchor(key: key, rect: newRect, owner: owner)
                }
                .onChange(of: refresh.epoch) { _, _ in
                    let refreshed = proxy.frame(in: .named(GuideCoordinateSpace.root))
                    GuideRuntime.shared.setAnchor(key: key, rect: refreshed, owner: owner)
                }
        }
        .onPreferenceChange(GuideAnchorPreferenceKey.self) { value in
            guard let rect = value[key] else { return }
            GuideRuntime.shared.setAnchor(key: key, rect: rect, owner: owner)
        }
        .onDisappear {
            let currentOwner = owner
            DispatchQueue.main.async {
                GuideRuntime.shared.removeAnchor(key: key, owner: currentOwner)
            }
        }
    }
}

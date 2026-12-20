import SwiftUI

/// 引导滚动请求（消息页回卡片页/回顶、我的页滚到钱包/商城）。
struct GuideScrollRequest: Equatable {
    let target: String
    let token: Int
}

/// 引导时长/轮询常量与可取消等待（对齐安卓 GuideTour.kt）。
enum GuideTiming {
    static let pollNanoseconds: UInt64 = 50_000_000
    static let startDelayNanoseconds: UInt64 = 600_000_000
    static let modalRetryNanoseconds: UInt64 = 300_000_000
    static let listReadyTimeoutLoops = 30      // 1.5s / 50ms
    static let scrollSettleNanoseconds: UInt64 = 250_000_000
    static let anchorTimeoutLoops = 50         // 2.5s / 50ms
    static let holeDuration: Double = 0.4
    static let bubblePopDuration: Double = 0.3
    static let closeFadeDuration: Double = 0.28
    static let closeFadeNanoseconds: UInt64 = 280_000_000
    static let breathHalfDuration: Double = 1.05

    static func sleep(_ nanoseconds: UInt64) async -> Bool {
        do {
            try await Task.sleep(nanoseconds: nanoseconds)
            return !Task.isCancelled
        } catch {
            return false
        }
    }
}

/// 首启功能指引运行态（对齐安卓 GuideRuntime + MainActivity 引导状态）。
/// 只在主线程（SwiftUI 回调 / @MainActor task）读写。
final class GuideRuntime: ObservableObject {
    static let shared = GuideRuntime()

    /// 引导进行中（含因彩蛋 / 全屏覆盖 / 切后台而临时隐藏暂停期间）
    @Published private(set) var active = false
    /// 当前引导 uid（active 时有效）
    @Published private(set) var activeUid: Int64 = 0
    /// 锚点字典：key -> 统一根坐标系 CGRect
    @Published private(set) var anchorRects: [String: CGRect] = [:]
    /// 彩蛋弹窗可见性（EggPopupHost 同步）
    @Published var eggVisible = false
    /// 运营启动弹窗可见性（StartupPopupHost 当前未挂载，预留同步）
    @Published var startupPopupVisible = false
    /// 滚动请求信号
    @Published private(set) var scrollRequest: GuideScrollRequest?
    /// 已回执的滚动请求 token
    @Published private(set) var scrollAck: Int = 0

    private var anchorOwners: [String: UUID] = [:]
    private var nextScrollToken = 0

    private init() {}

    func start(uid: Int64) {
        guard uid > 0, !active else { return }
        activeUid = uid
        anchorRects = [:]
        anchorOwners = [:]
        scrollRequest = nil
        scrollAck = 0
        active = true
        // 通知已挂载锚点重新量取一次
        GuideAnchorRefreshCenter.shared.bump()
    }

    func endSession() {
        guard active || activeUid != 0 || scrollRequest != nil || !anchorRects.isEmpty else { return }
        active = false
        activeUid = 0
        scrollRequest = nil
        scrollAck = 0
        anchorRects = [:]
        anchorOwners = [:]
    }

    func setAnchor(key: String, rect: CGRect, owner: UUID) {
        guard active else { return }
        anchorOwners[key] = owner
        if anchorRects[key] != rect {
            anchorRects[key] = rect
        }
    }

    func removeAnchor(key: String, owner: UUID) {
        guard anchorOwners[key] == owner else { return }
        anchorOwners.removeValue(forKey: key)
        guard active, anchorRects[key] != nil else { return }
        var next = anchorRects
        next.removeValue(forKey: key)
        anchorRects = next
    }

    func setEggVisible(_ visible: Bool) {
        if eggVisible != visible { eggVisible = visible }
    }

    func setStartupPopupVisible(_ visible: Bool) {
        if startupPopupVisible != visible { startupPopupVisible = visible }
    }

    @discardableResult
    func requestScroll(target: String) -> GuideScrollRequest {
        nextScrollToken += 1
        let request = GuideScrollRequest(target: target, token: nextScrollToken)
        scrollRequest = request
        return request
    }

    func acknowledgeScroll(token: Int) {
        guard let request = scrollRequest, request.token == token else { return }
        if scrollAck != token { scrollAck = token }
    }

    func isScrollAcknowledged(token: Int) -> Bool {
        scrollAck == token
    }
}

import SwiftUI
import Bugly

/// 待消费的外部心愿深链 `jjt://wish/{id}`（冷启动时序/未登录时暂存，MainTabView 就绪后消费）
struct PendingWishDeepLink: Equatable, Identifiable {
    let id = UUID()
    let wishId: Int64
}

/// 全局应用状态：登录态路由（登录页 ↔ 主界面）
@MainActor
final class AppState: ObservableObject {

    @Published var isLoggedIn: Bool
    /// 外部深链暂存：登录成功后 MainTabView 出现或已出现时自动消费
    @Published var pendingWishDeepLink: PendingWishDeepLink?

    init() {
        isLoggedIn = TokenManager.shared.isLoggedIn
        // token 失效 → 回登录页（同 actor 隔离，无并发捕获问题）
        Task { @MainActor in
            for await _ in NotificationCenter.default.notifications(named: .jjtUnauthorized) {
                isLoggedIn = false
                pendingWishDeepLink = nil
                resetLobbySessions()
            }
        }
    }

    /// 处理外部打开 `jjt://wish/{id}`：
    /// - 合法 id：暂存待消费（已登录/冷启动由 MainTabView onAppear/onChange 消费；未登录保留到登录后）
    /// - 非法 `jjt://wish...`：轻提示「心愿链接无效」，不误跳其它页面
    /// - 非 wish 的 jjt:// 或其它 URL：忽略，不影响既有功能
    func handleOpenURL(_ url: URL) {
        let raw = url.absoluteString
        guard WishShareLogic.isWishLink(raw) else { return }
        guard let wishId = WishShareLogic.parseWishLink(raw) else {
            jjtShowToast(WishShareLogic.INVALID_LINK_NOTICE)
            return
        }
        pendingWishDeepLink = PendingWishDeepLink(wishId: wishId)
    }

    func didLogin(_ resp: LoginResp) {
        guard let at = resp.accessToken, let rt = resp.refreshToken, let uid = resp.userId else { return }
        TokenManager.shared.save(accessToken: at, refreshToken: rt, userId: uid)
        Bugly.setUserIdentifier(String(uid))
        isLoggedIn = true
    }

    func logout() {
        Task {
            await AuthAPI.logout()
            ImManager.shared.logout()
            TokenManager.shared.clear()
            resetLobbySessions()
            await MainActor.run {
                pendingWishDeepLink = nil
                isLoggedIn = false
            }
        }
    }

    /// 大厅会话清理（坐席态 + 公屏消息/群状态 + 语音房 LiveKit 连接；对齐安卓登出清理）
    private func resetLobbySessions() {
        LobbySeatSession.shared.reset()
        LobbyImSession.shared.clear()
        VoiceRoomSession.shared.clear()
    }
}

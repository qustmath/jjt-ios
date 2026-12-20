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
    /// 登录/注册成功时刻的完善资料门禁检查中（避免主界面闪现；不持久化）
    @Published var gateChecking = false
    /// 完善资料流程展示中（不持久化：杀进程后冷启动不自动拉起）
    @Published var showProfileSetup = false

    private var profileSetupGateTask: Task<Void, Never>?

    init() {
        isLoggedIn = TokenManager.shared.isLoggedIn
        // token 失效 → 回登录页（同 actor 隔离，无并发捕获问题）
        Task { @MainActor in
            for await _ in NotificationCenter.default.notifications(named: .jjtUnauthorized) {
                clearAuthState()
            }
        }
    }

    /// 登出/Token 失效统一清理（含门禁状态；保留既有大厅会话清理）
    private func clearAuthState() {
        profileSetupGateTask?.cancel()
        profileSetupGateTask = nil
        // 先切回登录页，再清门禁/深链态，避免中间态短暂落到主界面
        isLoggedIn = false
        gateChecking = false
        showProfileSetup = false
        pendingWishDeepLink = nil
        resetLobbySessions()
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
        // 只在登录/注册成功此刻判一次门禁；先置 gateChecking 再切 isLoggedIn，避免主界面闪现。
        // 冷启动不走这里（init 只恢复 isLoggedIn，不发请求、不跳转）。
        profileSetupGateTask?.cancel()
        showProfileSetup = false
        gateChecking = true
        isLoggedIn = true
        profileSetupGateTask = Task { [weak self] in
            guard let self else { return }
            await self.checkProfileSetupGate()
        }
    }

    /// 门禁检查（仅登录成功回调触发）：
    /// - needSetup == true → 进入完善资料流程
    /// - 否则/开关关闭/请求失败（网络、404、解码、业务错误）→ fail-open 直接进主界面
    /// - Token 失效 → 清理登录态与门禁状态回登录页（既有 .jjtUnauthorized 链路）
    private func checkProfileSetupGate() async {
        do {
            let status = try await ProfileSetupAPI.status()
            guard !Task.isCancelled, isLoggedIn else { return }
            // 先置 showProfileSetup 再结束 checking，避免中间态闪现主界面
            showProfileSetup = status.needSetup
            gateChecking = false
            profileSetupGateTask = nil
        } catch let caught {
            guard !Task.isCancelled else { return }
            if let apiError = caught as? APIError, case .unauthorized = apiError {
                clearAuthState()
                return
            }
            // fail-open：直接进主界面，不锁死用户；下次登录再判
            if isLoggedIn {
                showProfileSetup = false
                gateChecking = false
                profileSetupGateTask = nil
            }
        }
    }

    /// 完善资料流程完成（03 保存成功，票 29 阶段落主页）或确认退出 → 关闭流程显示主界面
    func closeProfileSetup() {
        showProfileSetup = false
    }

    func logout() {
        Task {
            await AuthAPI.logout()
            ImManager.shared.logout()
            TokenManager.shared.clear()
            resetLobbySessions()
            await MainActor.run {
                profileSetupGateTask?.cancel()
                profileSetupGateTask = nil
                isLoggedIn = false
                gateChecking = false
                showProfileSetup = false
                pendingWishDeepLink = nil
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

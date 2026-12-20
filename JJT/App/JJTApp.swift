import SwiftUI
import Bugly

@main
struct JJTApp: App {

    @StateObject private var appState = AppState()

    init() {
        // 用户展示信息缓存回填（会话/聊天头像框即时显示）
        UserDisplayCache.load()
        // Bugly 崩溃上报（App ID 为空则跳过；对齐安卓 initBugly）
        if !Config.buglyAppID.isEmpty {
            let config = BuglyConfig()
            #if DEBUG
            config.debugMode = true
            #endif
            Bugly.start(withAppId: Config.buglyAppID, config: config)
            // 崩溃按用户标记
            if let uid = TokenManager.shared.userId, uid > 0 {
                Bugly.setUserIdentifier(String(uid))
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if appState.isLoggedIn {
                    if appState.gateChecking {
                        gateLoadingView
                    } else if appState.showProfileSetup {
                        ProfileSetupView(
                            onDone: { appState.closeProfileSetup() },
                            onExit: { appState.closeProfileSetup() }
                        )
                    } else {
                        MainTabView()
                    }
                } else {
                    LoginView()
                }
            }
            .environmentObject(appState)
            .preferredColorScheme(.dark)
            // 回前台 → IM 数据刷新信号（对齐安卓 notifyForeground）
            .onReceive(NotificationCenter.default.publisher(for: UIScene.willEnterForegroundNotification)) { _ in
                Task { @MainActor in ImManager.shared.notifyForeground() }
            }
            // 外部深链 jjt://wish/{id}（冷/热启动；未登录暂存，登录后自动消费）
            .onOpenURL { url in
                Task { @MainActor in
                    appState.handleOpenURL(url)
                }
            }
        }
    }

    /// 登录成功门禁请求返回前的极简过渡（避免主界面闪现）
    private var gateLoadingView: some View {
        ZStack {
            RegPalette.background.ignoresSafeArea()
            ProgressView()
                .progressViewStyle(.circular)
                .tint(RegRed.accent)
        }
    }
}

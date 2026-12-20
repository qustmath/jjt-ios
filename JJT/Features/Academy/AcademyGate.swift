import Foundation
import Combine

/// 学园总开关门控（对齐安卓 MainActivity tabs 层拉取 /filters 的 enabled）。
/// fail-close：未登录 / 请求失败 / 解码失败一律保持或置 false；不抛错、不阻塞首页渲染。
@MainActor
final class AcademyGate: ObservableObject {

    static let shared = AcademyGate()

    @Published private(set) var enabled = false
    @Published private(set) var loaded = false
    @Published private(set) var loading = false

    private init() {}

    /// App 启动进入主界面时调用一次；已加载/加载中不重复请求
    func loadIfNeeded() {
        guard !loaded, !loading else { return }
        refresh()
    }

    /// 拉取开关；同一时刻防重入，失败按关闭处理
    func refresh() {
        guard !loading else { return }
        guard TokenManager.shared.isLoggedIn else {
            enabled = false
            return
        }
        loading = true
        Task { [weak self] in
            let result: Bool
            do {
                let filters = try await AcademyAPI.filters()
                result = filters.enabled
            } catch {
                result = false
            }
            guard let self else { return }
            self.enabled = result
            self.loaded = true
            self.loading = false
        }
    }
}

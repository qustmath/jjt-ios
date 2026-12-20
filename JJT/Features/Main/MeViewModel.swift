import Foundation

@MainActor
final class MeViewModel: ObservableObject {

    @Published var user: UserInfoResp?
    @Published var isLoading = false
    @Published var error: String?
    // 今日任务进度面板
    @Published var taskClaimable = 0
    @Published var taskDailyDone = 0
    @Published var taskDailyTotal = 0
    // 入口角标：票夹=待使用票、我的订单=待付款、优惠券=未使用（失败静默保持旧值）
    @Published var ticketUsable = 0
    @Published var orderUnpaid = 0
    @Published var couponUsable = 0

    /// 对齐安卓 ProfileViewModel.loadProfile：主资料 + 任务摘要（失败静默）
    func load() {
        guard !isLoading else { return }
        isLoading = true
        Task {
            do {
                user = try await UserAPI.getUserInfo()
                error = nil
            } catch {
                self.error = error.localizedDescription
            }
            isLoading = false
        }
        Task {
            if let tasks = try? await TaskAPI.taskList() {
                let dailies = tasks.filter { $0.type == "DAILY" }
                taskClaimable = tasks.filter { $0.status == "CLAIMABLE" }.count
                taskDailyDone = dailies.filter { ($0.currentCount ?? 0) >= ($0.threshold ?? Int.max) }.count
                taskDailyTotal = dailies.count
            }
        }
        loadBadges()
    }

    /// 入口角标数（对齐安卓 ProfileViewModel.loadBadges；失败静默）。
    /// 票夹=前 50 条里待使用（与票夹页同源）；订单=待付款（get-count unpaidCount，
    /// 与订单列表待付款 tab 同源）；优惠券=未使用（status=1 的 total 精确值，pageSize=1 只为拿 total）。
    func loadBadges() {
        Task {
            if let page = try? await ActivityAPI.ticketPage(pageNo: 1, pageSize: 50) {
                ticketUsable = (page.list ?? []).filter { $0.status == 0 }.count
            }
        }
        Task {
            if let counts = try? await OrderAPI.counts() {
                orderUnpaid = Int(counts["unpaidCount"] ?? 0)
            }
        }
        Task {
            if let page = try? await CouponAPI.myPage(status: 1, pageNo: 1, pageSize: 1) {
                couponUsable = Int(page.total ?? 0)
            }
        }
    }

    func clearError() { error = nil }
}

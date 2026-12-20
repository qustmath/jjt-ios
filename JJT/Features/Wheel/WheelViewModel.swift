import SwiftUI
import Foundation

/// 分享拉起成功后等待 5 秒再上报（PRD 第 8 节，与选美分享得票一致）
private let shareReportDelayNs: UInt64 = 5_000_000_000
/// 提示条停留 1.8 秒后消失（UI-SPEC 2.1）
private let toastDurationNs: UInt64 = 1_800_000_000
/// 轮询粒度：落点/空转等待跳过信号与结果到达（16ms ≈ 60fps）
private let drawPumpNs: UInt64 = 16_000_000

/// 支付密码相关错误码（1004021000-1004021003）：抛回给 PayPasswordGuard，
/// 让密码错误 / 锁定留在密码弹窗里可重试，其余错误走页面提示。
private let payPasswordErrorCodes: Set<Int> = [1_004_021_000, 1_004_021_001, 1_004_021_002, 1_004_021_003]

private enum WheelTaskKey {
    static let refresh = "refresh"
    static let draw = "draw"
    static let share = "share"
    static let records = "records"
    static let toast = "toast"
    static let exchange = "exchange"
}

private enum WheelDrawError: Error {
    case emptyResults
}

/// 任务袋子：VM 销毁时兜底取消；也用于同 key 新任务替换旧任务
private final class WheelTaskBag {
    private let lock = NSLock()
    private var cancels: [String: () -> Void] = [:]

    func set(_ key: String, _ task: Task<Void, Never>?) {
        if let task {
            set(key, cancel: { task.cancel() })
        } else {
            set(key, cancel: nil)
        }
    }

    func set(_ key: String, cancel: (() -> Void)?) {
        lock.lock()
        let old = cancels[key]
        if let cancel {
            cancels[key] = cancel
        } else {
            cancels.removeValue(forKey: key)
        }
        lock.unlock()
        old?()
    }

    func cancelAll() {
        lock.lock()
        let all = Array(cancels.values)
        cancels.removeAll()
        lock.unlock()
        for cancel in all { cancel() }
    }

    deinit {
        cancelAll()
    }
}

/// 抽奖请求槽：请求在后台并发执行，空转每格边界读结果；失败可立即中断当前格
@MainActor
private final class WheelDrawRequestSlot {
    var outcome: Result<WheelDrawResponse, Error>?
    private var task: Task<Void, Never>?

    func start(count: Int) {
        task = Task { @MainActor [weak self] in
            do {
                let response = try await WheelAPI.draw(count: count)
                if let self = self {
                    self.outcome = .success(response)
                }
            } catch {
                if let self = self {
                    self.outcome = .failure(error)
                }
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}

/**
 * 幸运抽奖主界面 ViewModel：把 v2 活动快照变成 WheelPageState，界面不直接调接口。
 * 行为对齐安卓 WheelViewModel.kt。
 */
@MainActor
final class WheelViewModel: ObservableObject {

    @Published private(set) var state = WheelPageState()

    /// 请求代次：只应用最后一次刷新的结果，旧响应晚到不覆盖新快照
    private var generation = 0
    /// 提示条序号：每条新提示加一，界面据此判断是否重播动效
    private var toastSeq = 0
    /// 打开过充值页：回到本页时静默重拉一次
    private var rechargeOpened = false
    /// 兑换请求在途：防重复提交不随面板开合重置
    private var exchangeInFlight = false
    /// 抽取动效的跳过信号（CONFLATED 一次）：一次抽取只消费一次
    private var skipPending = false
    /// 记录抽屉请求代次
    private var recordsGeneration = 0
    /// 记录过期：抽奖或兑换成功后有新记录，下次打开记录抽屉时清空重拉
    private var recordsStale = false
    /// 页面已退出：取消在途请求后不再弹提示 / 再起刷新
    private var tornDown = false

    private let taskBag = WheelTaskBag()

    init() {
        refresh()
    }

    // MARK: - 活动快照刷新

    func refresh() {
        generation += 1
        let current = generation
        replacePage(WheelPageState(phase: .loading))
        let task: Task<Void, Never> = Task { @MainActor [weak self] in
            do {
                let snapshot = try await WheelAPI.activity()
                guard !Task.isCancelled else { return }
                guard let self = self else { return }
                if current == self.generation {
                    self.applySnapshot(snapshot, keepSheet: true)
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                guard let self = self else { return }
                if current == self.generation {
                    if self.isNullOrEmptyActivityData(error) {
                        self.applySnapshot(nil, keepSheet: true)
                    } else {
                        self.replacePage(WheelPageState(phase: .failed(wheelErrorMessage(error))))
                    }
                }
            }
        }
        taskBag.set(WheelTaskKey.refresh, task)
    }

    /**
     * 保留当前内容静默刷新：从充值页返回、兑换失败校正余额时用。
     * 失败只提示，不把已经显示的内容换成失败态。
     */
    func refreshKeepingContent() {
        generation += 1
        let current = generation
        let task: Task<Void, Never> = Task { @MainActor [weak self] in
            do {
                let snapshot = try await WheelAPI.activity()
                guard !Task.isCancelled else { return }
                guard let self = self else { return }
                if current == self.generation {
                    self.applySnapshot(snapshot, keepSheet: true)
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                guard let self = self else { return }
                if current == self.generation {
                    if self.isNullOrEmptyActivityData(error) {
                        self.applySnapshot(nil, keepSheet: true)
                    } else {
                        self.showToast(wheelErrorMessage(error))
                    }
                }
            }
        }
        taskBag.set(WheelTaskKey.refresh, task)
    }

    /// 去充值页之前记一笔；返回本页时消费一次标记
    func onRechargeOpened() {
        rechargeOpened = true
    }

    func consumeRechargeReturn() -> Bool {
        let pending = rechargeOpened
        rechargeOpened = false
        return pending
    }

    /// 页面真正退出时停掉在途计时/请求/分享任务
    func cancelAllTasks() {
        tornDown = true
        taskBag.cancelAll()
        skipPending = false
    }

    // MARK: - 获取次数：兑换面板

    /// 打开兑换面板（radish / coin）；来源关闭或活动非进行中时不响应
    func openExchange(type: String) {
        let page = state
        guard page.phase.isOngoing else { return }
        guard let source = page.sources.first(where: { $0.type == type && $0.enabled }) else { return }
        let sheet: WheelExchangeSheet
        switch type {
        case WheelExchangeKind.radish.source:
            sheet = WheelExchangeSheet(
                kind: .radish,
                countInput: "1",
                maxCount: 1,
                balance: page.radishBalance,
                price: source.price,
                busy: exchangeInFlight
            )
        case WheelExchangeKind.coin.source:
            let maxCount = maxExchangeCount(
                balance: page.rabbitCoinBalance,
                price: source.price,
                dailyLimit: source.dailyLimit,
                leftToday: source.leftToday
            )
            sheet = WheelExchangeSheet(
                kind: .coin,
                countInput: "1",
                maxCount: maxCount,
                balance: page.rabbitCoinBalance,
                price: source.price,
                dailyLimit: source.dailyLimit,
                leftToday: source.leftToday,
                busy: exchangeInFlight
            )
        default:
            return
        }
        state.exchangeSheet = sheet
    }

    func closeExchange() {
        if state.exchangeSheet == nil { return }
        state.exchangeSheet = nil
    }

    /// 输入框变化：只留数字，超过今日剩余/9999 截到上限，最小 1（清空时保留空串便于继续输入）
    func setExchangeInput(raw: String) {
        guard var sheet = state.exchangeSheet, sheet.kind == .coin, !sheet.busy else { return }
        let limit = sheet.inputLimit
        let digits = raw.filter { $0 >= "0" && $0 <= "9" }
        if digits.isEmpty {
            sheet.countInput = ""
        } else {
            // 用 Int64 解析，粘贴超长数字时也只会截到上限而不是溢出
            let parsed = Int64(digits) ?? Int64(limit)
            let clamped = min(max(parsed, 1), Int64(limit))
            sheet.countInput = String(clamped)
        }
        state.exchangeSheet = sheet
    }

    /// 加减号：在当前数量上步进，夹在 1..输入上限
    func stepExchange(delta: Int) {
        guard var sheet = state.exchangeSheet, sheet.kind == .coin, !sheet.busy else { return }
        let next = min(max(sheet.count + delta, 1), sheet.inputLimit)
        sheet.countInput = String(next)
        state.exchangeSheet = sheet
    }

    /// 「最大」：余额可兑、今日剩余、9999 三者取小；为 0 时按最小 1 显示
    func applyMaxExchange() {
        guard var sheet = state.exchangeSheet, sheet.kind == .coin, !sheet.busy else { return }
        let limit = min(max(sheet.maxCount, 1), sheet.inputLimit)
        sheet.countInput = String(limit)
        state.exchangeSheet = sheet
    }

    /// 快捷档 1 / 5 / 10 / 20 / 50：超过输入上限时截到上限
    func selectQuickExchange(quick: Int) {
        guard var sheet = state.exchangeSheet, sheet.kind == .coin, !sheet.busy else { return }
        let value = min(max(quick, 1), sheet.inputLimit)
        sheet.countInput = String(value)
        state.exchangeSheet = sheet
    }

    /// 萝贝兑换：一次 1 次，不需要支付密码（PRD 第 8 节）
    func exchangeRadish() {
        if exchangeInFlight { return }
        guard let sheet = state.exchangeSheet, sheet.kind == .radish else { return }
        exchangeInFlight = true
        setSheetBusy(true)
        let task: Task<Void, Never> = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let snapshot = try await WheelAPI.exchangeChance(
                    source: WheelExchangeKind.radish.source,
                    count: 1,
                    payPassword: nil
                )
                self.applyExchangeSuccess(snapshot: snapshot, gained: 1)
            } catch is CancellationError {
                // 页面退出取消：不改内容
            } catch {
                if !Task.isCancelled && !self.tornDown {
                    self.failExchange(error)
                }
            }
            self.exchangeInFlight = false
            self.resetSheetBusy()
        }
        taskBag.set(WheelTaskKey.exchange, task)
    }

    /**
     * 兔币兑换：支付密码由 PayPasswordGuard 传入，只随请求提交，不落地、不打日志。
     * 密码错误 / 锁定抛回守卫留在弹窗里重试；其余错误走页面提示并保留面板。
     */
    func exchangeCoin(payPassword: String) async throws {
        if exchangeInFlight { return }
        guard let sheet = state.exchangeSheet, sheet.kind == .coin else { return }
        exchangeInFlight = true
        let count = sheet.count
        setSheetBusy(true)
        let requestTask = Task<WheelActivitySnapshot, Error> {
            try await WheelAPI.exchangeChance(
                source: WheelExchangeKind.coin.source,
                count: count,
                payPassword: payPassword
            )
        }
        taskBag.set(WheelTaskKey.exchange, cancel: { requestTask.cancel() })
        do {
            let snapshot = try await requestTask.value
            exchangeInFlight = false
            resetSheetBusy()
            applyExchangeSuccess(snapshot: snapshot, gained: count)
        } catch let apiError as APIError {
            exchangeInFlight = false
            resetSheetBusy()
            if tornDown { return }
            if case .business(let code, _) = apiError, payPasswordErrorCodes.contains(code) {
                throw apiError
            }
            if Task.isCancelled { return }
            failExchange(apiError)
        } catch is CancellationError {
            exchangeInFlight = false
            resetSheetBusy()
        } catch {
            exchangeInFlight = false
            resetSheetBusy()
            if tornDown || Task.isCancelled { return }
            failExchange(error)
        }
    }

    // MARK: - 分享得次

    /**
     * 分享：先生成海报并拉起系统分享，拉起成功后 5 秒再上报。
     * 没拉起（失败/取消）不调上报接口；上报进行中重复点击不重复上报。
     */
    func share() {
        if state.sharing { return }
        let title = state.title
        let cover = state.cover
        state.sharing = true
        let task: Task<Void, Never> = Task { @MainActor [weak self] in
            defer {
                if let self = self { self.state.sharing = false }
            }
            let outcome = await WheelShare.launch(title: title, cover: cover)
            if Task.isCancelled { return }
            switch outcome {
            case .cancelled:
                return
            case .failed(let message):
                self?.showToast(message)
                return
            case .launched:
                break
            }
            do {
                try await Task.sleep(nanoseconds: shareReportDelayNs)
                if Task.isCancelled { return }
                let snapshot = try await WheelAPI.shareEarn()
                guard !Task.isCancelled else { return }
                guard let self = self else { return }
                self.generation += 1
                self.applySnapshot(snapshot, keepSheet: true)
                self.showToast("分享成功，获得 1 次抽奖次数")
            } catch is CancellationError {
                return
            } catch {
                if Task.isCancelled { return }
                guard let self = self else { return }
                self.showToast(wheelErrorMessage(error))
                self.refreshKeepingContent()
            }
        }
        taskBag.set(WheelTaskKey.share, task)
    }

    // MARK: - 右侧抽屉

    /// 打开 / 收回抽屉：同一时刻最多开一个，再点同一个入口收回
    func openDrawer(_ drawer: WheelDrawer) {
        let page = state
        guard page.hasActivity else { return }
        if page.drawer == drawer {
            closeDrawer()
            return
        }
        state.drawer = drawer
        if drawer == .record {
            let records = state.records
            // 首次加载在途时不重复发请求；过期（抽奖 / 兑换后）则一定重拉
            if recordsStale || (!records.loaded && !records.loading) {
                recordsStale = false
                refreshRecords()
            }
        }
    }

    func closeDrawer() {
        if state.drawer == nil { return }
        state.drawer = nil
    }

    /// 刷新记录：清空当前列表，从第一页重拉
    func refreshRecords() {
        recordsGeneration += 1
        let current = recordsGeneration
        var list = WheelRecordList()
        list.loading = true
        state.records = list
        loadRecordPage(pageNo: 1, generation: current)
    }

    /// 滚到底加载下一页；加载中、没有更多或页面不可用时忽略
    func loadMoreRecords() {
        let page = state
        let records = page.records
        if !page.hasActivity || records.loading || !records.hasMore { return }
        loadRecordPage(pageNo: records.pageNo + 1, generation: recordsGeneration)
    }

    /**
     * 拉一页记录并追加：按 id 去重（服务端分页边界可能重复），
     * 刷新后旧响应晚到不覆盖新列表（代次不同直接丢弃）。
     */
    private func loadRecordPage(pageNo: Int, generation: Int) {
        var loadingRecords = state.records
        loadingRecords.loading = true
        loadingRecords.failed = false
        state.records = loadingRecords
        let task: Task<Void, Never> = Task { @MainActor [weak self] in
            do {
                let result = try await WheelAPI.recordPage(pageNo: pageNo, pageSize: WheelAPI.recordPageSize)
                guard !Task.isCancelled else { return }
                guard let self = self else { return }
                if generation != self.recordsGeneration { return }
                let current = self.state.records
                let known = Set(current.items.compactMap { $0.id })
                let fresh = (result.list ?? []).map(mapWheelRecord).filter { record in
                    guard let id = record.id else { return true }
                    return !known.contains(id)
                }
                let rawSize = result.list?.count ?? 0
                let total = result.total ?? 0
                let hasMore = rawSize >= WheelAPI.recordPageSize
                    && (total <= 0 || Int64(pageNo) * Int64(WheelAPI.recordPageSize) < total)
                var updated = current
                updated.items = current.items + fresh
                updated.pageNo = pageNo
                updated.hasMore = hasMore
                updated.loading = false
                updated.loaded = true
                updated.failed = false
                self.state.records = updated
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                guard let self = self else { return }
                if generation == self.recordsGeneration {
                    var records = self.state.records
                    records.loading = false
                    records.failed = true
                    self.state.records = records
                    self.showToast(wheelErrorMessage(error))
                }
            }
        }
        taskBag.set(WheelTaskKey.records, task)
    }

    /// 有新的中奖记录：下次打开记录抽屉时清空重拉
    private func markRecordsStale() {
        recordsStale = true
    }

    // MARK: - 抽奖：动效层与开奖弹窗

    /**
     * 抽奖按钮点击：先用本地快照判断次数，不足时提示「还差 N 次」且不发请求。
     * 满足条件立即进入动效层并开始空转，同时发请求（PRD 第 11 节）。
     */
    func requestDraw(count: Int) {
        if count != 1 && count != 10 { return }
        // 动效层开着就视为一次抽取在进行中：重复点击不再发请求
        if state.draw != nil { return }
        let page = state
        guard page.phase.isOngoing else {
            switch page.phase {
            case .notStarted(_):
                showToast("活动未开始")
            case .ended(_):
                showToast("活动已结束")
            default:
                break
            }
            return
        }
        var message: String?
        if count >= 10 && page.tenDraw == nil {
            message = "十连未开启"
        } else if page.chances < count {
            message = "抽奖次数不足，还差 \(count - page.chances) 次"
        }
        if let message = message {
            showToast(message)
            return
        }
        startDraw(count: count, page: page)
    }

    /// 点动效层任意位置跳过：结果已到直接开奖；结果未到就停在原地等结果
    func skipDraw() {
        if state.draw == nil { return }
        skipPending = true
    }

    /// 关闭开奖弹窗
    func closeResult() {
        if state.result == nil { return }
        state.result = nil
    }

    /// 再抽：沿用上一次的张数；次数不够时关闭弹窗并提示（PRD 第 11 节）
    func drawAgain() {
        guard let result = state.result else { return }
        state.result = nil
        requestDraw(count: result.count)
    }

    /// 进入动效层：先摆好奖品条与起步位置，再起任务播放脚本
    private func startDraw(count: Int, page: WheelPageState) {
        drainSkipSignals()
        var next = page
        next.draw = WheelDrawStage(
            count: count,
            prizes: page.prizes,
            stripIndex: drawStartIndex(period: page.prizes.count)
        )
        next.result = nil
        state = next
        let task: Task<Void, Never> = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.runDraw(count: count)
            } catch is CancellationError {
                self.handleDrawCancelled()
            } catch {
                if Task.isCancelled {
                    self.handleDrawCancelled()
                } else {
                    self.failDraw(error)
                }
            }
        }
        taskBag.set(WheelTaskKey.draw, task)
    }

    /**
     * 一次抽取的完整播放：空转等结果 → 按节奏逐张落点 → 开奖。
     * 空转按整格计时：结果（或跳过）在半格到达时先把这一格滚完，再到格线上改状态。
     * 请求失败立即退出动效层。
     */
    private func runDraw(count: Int) async throws {
        let slot = WheelDrawRequestSlot()
        slot.start(count: count)
        defer { slot.cancel() }

        var response: WheelDrawResponse?
        var skipped = false
        while response == nil {
            if Task.isCancelled { throw CancellationError() }
            if let outcome = slot.outcome {
                switch outcome {
                case .success(let value):
                    response = value
                case .failure(let error):
                    throw error
                }
                break
            }
            if takeSkip() {
                skipped = true
                break
            }
            guard let stage = state.draw else { return }
            let from = stage.stripIndex
            var updated = stage
            updated.spin = WheelSpin(
                fromIndex: from,
                toIndex: from + 1,
                durationMs: WheelDrawRhythm.idleSpinMs,
                easing: .linear
            )
            updated.stripIndex = from + 1
            state.draw = updated
            // 这一格的结束时刻：结果在半格到达时也要等它跑完，奖品条才不瞬移
            let deadline = Date().addingTimeInterval(Double(WheelDrawRhythm.idleSpinMs) / 1000)
            while Date() < deadline {
                try await Task.sleep(nanoseconds: drawPumpNs)
                if Task.isCancelled { throw CancellationError() }
                if let outcome = slot.outcome {
                    if case .failure(let error) = outcome {
                        throw error
                    }
                }
            }
        }
        // 停在格线上：此后才置空 spin，避免奖品条瞬移
        stopStrip()
        let arrived: WheelDrawResponse
        if let response = response {
            arrived = response
        } else {
            arrived = try await waitForResponse(slot)
        }
        let rawResults = arrived.results ?? []
        guard !rawResults.isEmpty else { throw WheelDrawError.emptyResults }

        // 抽奖成功：用返回的快照整体替换页面状态（保留 sharing），再按节奏落点
        generation += 1
        applySnapshot(arrived.activity, keepSheet: false)
        markRecordsStale()

        let results = mapDrawResults(rawResults)
        guard let stage = state.draw else { return }
        let period = buildDrawPeriod(prizes: stage.prizes, results: results)
        // 奖品条周期变了（结果里有快照没有的奖品）时重新起步，否则接着空转的位置滚
        let start = period.count != stage.prizes.count
            ? drawStartIndex(period: period.count)
            : stage.stripIndex
        var current = stage
        current.prizes = period
        current.spin = nil
        current.stripIndex = start
        current.current = nil
        current.collected = []
        state.draw = current

        if !skipped {
            skipped = try await waitOrSkip(ms: WheelDrawRhythm.startDelayMs)
        }
        if !skipped {
            for step in planDrawSpins(results: results, period: period, count: count, startIndex: start) {
                current.spin = step.spin
                state.draw = current
                if try await waitOrSkip(ms: step.spin.durationMs) { break }
                // 停下：选中格放大发光、下方显示奖品名、收进已抽栏
                current.spin = nil
                current.stripIndex = step.spin.toIndex
                current.current = step.prize
                current.collected.append(step.prize)
                state.draw = current
                if try await waitOrSkip(ms: step.holdMs) { break }
            }
        }
        finishDraw(count: count, results: rawResults)
    }

    private func waitForResponse(_ slot: WheelDrawRequestSlot) async throws -> WheelDrawResponse {
        while true {
            if Task.isCancelled { throw CancellationError() }
            if let outcome = slot.outcome {
                switch outcome {
                case .success(let value):
                    return value
                case .failure(let error):
                    throw error
                }
            }
            try await Task.sleep(nanoseconds: drawPumpNs)
        }
    }

    /// 等待 ms，期间点了跳过则返回 true（立即结束动效）
    private func waitOrSkip(ms: Int64) async throws -> Bool {
        let deadline = Date().addingTimeInterval(Double(ms) / 1000)
        while true {
            if takeSkip() { return true }
            if Task.isCancelled { throw CancellationError() }
            let remaining = deadline.timeIntervalSinceNow
            if remaining <= 0 { return false }
            let step = min(remaining, 0.016)
            try await Task.sleep(nanoseconds: UInt64(step * 1_000_000_000))
        }
    }

    /// 停在格线上：stripIndex 已是这一格的终点，此后才置空 spin
    private func stopStrip() {
        guard var stage = state.draw, stage.spin != nil else { return }
        stage.spin = nil
        state.draw = stage
    }

    /// 开奖：收起动效层，弹出结果（顺序与服务端 results 一致）
    private func finishDraw(count: Int, results: [WheelDrawResult]) {
        var page = state
        page.draw = nil
        page.result = buildResultView(count: count, results: results, totalDraws: page.totalDraws)
        state = page
    }

    /**
     * 请求失败：退出动效层、不自动重试，再按服务端口径校正页面。
     * 业务错误是服务端明确拒绝，保持统一错误提示；网络 / 超时等结果未知，
     * 服务端可能已抽成功并写了记录，按 PRD 第 6 节引导用户去记录里查看。
     */
    private func failDraw(_ error: Error) {
        var page = state
        page.draw = nil
        state = page
        if let apiError = error as? APIError, case .business = apiError {
            showToast(wheelErrorMessage(error))
        } else {
            markRecordsStale()
            showToast("请到记录中查看本次结果")
        }
        refreshKeepingContent()
    }

    private func handleDrawCancelled() {
        guard state.draw != nil else { return }
        var page = state
        page.draw = nil
        state = page
    }

    /// 清掉上一轮遗留的跳过信号，避免新一轮一开播就被跳过
    private func drainSkipSignals() {
        skipPending = false
    }

    /// 活动接口 200 但 data 为空（APIClient 以 code=-1/「数据为空」抛出）按无活动处理
    private func isNullOrEmptyActivityData(_ error: Error) -> Bool {
        guard let apiError = error as? APIError else { return false }
        if case .business(let code, let message) = apiError, code == -1, message == "数据为空" {
            return true
        }
        return false
    }

    private func takeSkip() -> Bool {
        if skipPending {
            skipPending = false
            return true
        }
        return false
    }

    // MARK: - 内部

    /// 整体替换页面状态。sharing 只由 share 自己改，任何替换都保留
    private func replacePage(_ page: WheelPageState) {
        var next = page
        next.sharing = state.sharing
        state = next
    }

    /**
     * 用接口返回的快照替换页面状态：所有快照落地都走这一个入口。
     * 兑换面板与提示条是页面自己的状态：刷新时按新快照校正面板后保留，兑换成功时收起面板；
     * 提示条、抽取动效层、开奖弹窗、抽屉与记录分页一律保留（抽奖成功时动效层还没播完）。
     */
    private func applySnapshot(_ snapshot: WheelActivitySnapshot?, keepSheet: Bool) {
        let mapped = mapSnapshotToPageState(snapshot)
        let current = state
        var next = mapped
        next.exchangeSheet = keepSheet ? current.exchangeSheet.flatMap { syncSheet($0, page: mapped) } : nil
        next.toast = current.toast
        next.draw = current.draw
        next.result = current.result
        next.drawer = current.drawer
        next.records = current.records
        replacePage(next)
    }

    /// 用新快照校正打开中的面板：余额、上限、数量；来源关闭或活动结束时收起面板
    private func syncSheet(_ sheet: WheelExchangeSheet, page: WheelPageState) -> WheelExchangeSheet? {
        guard page.phase.isOngoing else { return nil }
        guard let source = page.sources.first(where: { $0.type == sheet.kind.source }) else { return nil }
        switch sheet.kind {
        case .coin:
            let max = maxExchangeCount(
                balance: page.rabbitCoinBalance,
                price: source.price,
                dailyLimit: source.dailyLimit,
                leftToday: source.leftToday
            )
            var updated = sheet
            updated.maxCount = max
            updated.balance = page.rabbitCoinBalance
            updated.price = source.price
            updated.dailyLimit = source.dailyLimit
            updated.leftToday = source.leftToday
            updated.countInput = clampCountInput(updated.countInput, inputLimit: updated.inputLimit)
            return updated
        case .radish:
            var updated = sheet
            updated.countInput = "1"
            updated.maxCount = 1
            updated.balance = page.radishBalance
            updated.price = source.price
            return updated
        }
    }

    private func clampCountInput(_ input: String, inputLimit: Int) -> String {
        let parsed = Int(input) ?? 1
        return String(min(max(parsed, 1), inputLimit))
    }

    /// 兑换成功：关面板，用返回的快照整体替换，提示本次获得次数
    private func applyExchangeSuccess(snapshot: WheelActivitySnapshot, gained: Int) {
        generation += 1
        applySnapshot(snapshot, keepSheet: false)
        markRecordsStale()
        showToast("兑换成功 +\(gained) 次抽奖")
    }

    /// 兑换失败：面板不关，错误走页面提示，再静默拉一次快照校正余额
    private func failExchange(_ error: Error) {
        showToast(wheelErrorMessage(error))
        refreshKeepingContent()
    }

    private func setSheetBusy(_ busy: Bool) {
        guard var sheet = state.exchangeSheet, sheet.busy != busy else { return }
        sheet.busy = busy
        state.exchangeSheet = sheet
    }

    private func resetSheetBusy() {
        guard var sheet = state.exchangeSheet, sheet.busy else { return }
        sheet.busy = false
        state.exchangeSheet = sheet
    }

    private func showToast(_ text: String) {
        toastSeq += 1
        let toast = WheelToast(id: toastSeq, text: text)
        state.toast = toast
        let task: Task<Void, Never> = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: toastDurationNs)
            if Task.isCancelled { return }
            guard let self else { return }
            if self.state.toast?.id == toast.id {
                self.state.toast = nil
            }
        }
        taskBag.set(WheelTaskKey.toast, task)
    }
}

import Foundation

// MARK: - 抽取动效层的播放脚本（对齐安卓 WheelDrawScript.kt，纯函数与常量）

enum WheelDrawRhythm {
    /// 起步延迟：进入落点序列前的停顿
    static let startDelayMs: Int64 = 300

    static let singleSpinMs: Int64 = 1_800
    static let singleHoldMs: Int64 = 420

    static let tenSpinMs: Int64 = 560
    static let tenHoldMs: Int64 = 380

    /// 十连最后一张略长
    static let tenLastSpinMs: Int64 = 900
    static let tenLastHoldMs: Int64 = 480

    /// 滚动距离（格）：单抽 33，十连每张 11，最后一张 22
    static let singleCells = 33
    static let tenCells = 11
    static let tenLastCells = 22

    /// 空转每格用时：与十连单张同速，匀速滚动
    static let idleSpinMs: Int64 = 560
}

/// 一张结果的落点步骤
struct WheelDrawStep {
    let spin: WheelSpin
    /// 停下后停留多久再滚下一张；最后一张停完出开奖弹窗
    let holdMs: Int64
    /// 落点奖品（按服务端 results 顺序）
    let prize: WheelPrizeView
}

/// 起步位置：第二圈内随机（UI-SPEC 2.3「起步位置随机」），奖品条向前滚不会撞到起点
func drawStartIndex(period: Int) -> Int {
    guard period > 0 else { return 0 }
    return period + Int.random(in: 0..<period)
}

/// 奖品在周期里的下标：按 id 匹配，缺 id 时按名称；找不到返回 -1
func periodIndexOrNull(period: [WheelPrizeView], prize: WheelPrizeView) -> Int {
    if let id = prize.id, let index = period.firstIndex(where: { $0.id == id }) {
        return index
    }
    return period.firstIndex(where: { $0.name == prize.name }) ?? -1
}

private struct WheelPrizeIdentity: Hashable {
    let id: Int64?
    let name: String
}

/**
 * 奖品条的一个周期：活动快照的全部上架奖品，顺序不变；
 * 结果里不在快照中的奖品补在后面，保证每张结果都能落点（结果以服务端为准）。
 */
func buildDrawPeriod(prizes: [WheelPrizeView], results: [WheelPrizeView]) -> [WheelPrizeView] {
    if prizes.isEmpty {
        var seen = Set<WheelPrizeIdentity>()
        var output: [WheelPrizeView] = []
        for prize in results where seen.insert(WheelPrizeIdentity(id: prize.id, name: prize.name)).inserted {
            output.append(prize)
        }
        return output
    }
    var period = prizes
    for prize in results where periodIndexOrNull(period: period, prize: prize) < 0 {
        period.append(prize)
    }
    return period
}

/**
 * 落点脚本：逐张向前滚、只朝一个方向，每张先滚固定格数再对齐到结果奖品；
 * 顺序与服务端 results 一致，时长与停留按 UI-SPEC 2.3 节奏表。
 */
func planDrawSpins(
    results: [WheelPrizeView],
    period: [WheelPrizeView],
    count: Int,
    startIndex: Int
) -> [WheelDrawStep] {
    guard !period.isEmpty, !results.isEmpty else { return [] }
    let single = count < 10
    var position = startIndex
    var steps: [WheelDrawStep] = []
    steps.reserveCapacity(results.count)
    let periodCount = period.count
    for (index, prize) in results.enumerated() {
        let target = max(periodIndexOrNull(period: period, prize: prize), 0)
        let delta = ((target - position % periodCount) + periodCount) % periodCount
        let last = index == results.count - 1
        let cells: Int
        if single {
            cells = WheelDrawRhythm.singleCells
        } else if last {
            cells = WheelDrawRhythm.tenLastCells
        } else {
            cells = WheelDrawRhythm.tenCells
        }
        let to = position + cells + delta
        let duration: Int64
        if single {
            duration = WheelDrawRhythm.singleSpinMs
        } else if last {
            duration = WheelDrawRhythm.tenLastSpinMs
        } else {
            duration = WheelDrawRhythm.tenSpinMs
        }
        let hold: Int64
        if single {
            hold = WheelDrawRhythm.singleHoldMs
        } else if last {
            hold = WheelDrawRhythm.tenLastHoldMs
        } else {
            hold = WheelDrawRhythm.tenHoldMs
        }
        steps.append(WheelDrawStep(
            spin: WheelSpin(fromIndex: position, toIndex: to, durationMs: duration, easing: .landing),
            holdMs: hold,
            prize: prize
        ))
        position = to
    }
    return steps
}

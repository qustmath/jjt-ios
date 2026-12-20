import Foundation

/// 首启功能指引本地状态（本机 UserDefaults，按 uid 隔离，不云同步）。
/// 键名对齐安卓 GuideStore：seen_v2_<uid> / completed_v2_<uid> / skipped_v2_<uid> / step_v2_<uid>。
enum GuideStore {

    private static var defaults: UserDefaults { .standard }

    static func isSeen(uid: Int64) -> Bool {
        uid > 0 && defaults.bool(forKey: key(uid, "seen"))
    }

    /// 断点：上次看到第几步（0 起，读取后夹在 0...3）
    static func step(uid: Int64) -> Int {
        guard uid > 0 else { return 0 }
        let raw = defaults.integer(forKey: key(uid, "step"))
        return min(max(raw, 0), GuideSteps.lastIndex)
    }

    static func setStep(uid: Int64, step: Int) {
        guard uid > 0 else { return }
        let clamped = min(max(step, 0), GuideSteps.lastIndex)
        defaults.set(clamped, forKey: key(uid, "step"))
    }

    /// 完成：seen + completed，移除 step（不改 skipped）
    static func markCompleted(uid: Int64) {
        mark(uid: uid, flagName: "completed")
    }

    /// 跳过：seen + skipped，移除 step（不改 completed）
    static func markSkipped(uid: Int64) {
        mark(uid: uid, flagName: "skipped")
    }

    /// 调试用：清除当前账号的引导状态（关于页连点版本号 5 次）
    static func reset(uid: Int64) {
        guard uid > 0 else { return }
        for name in ["seen", "completed", "skipped", "step"] {
            defaults.removeObject(forKey: key(uid, name))
        }
    }

    private static func mark(uid: Int64, flagName: String) {
        guard uid > 0 else { return }
        defaults.set(true, forKey: key(uid, "seen"))
        defaults.set(true, forKey: key(uid, flagName))
        defaults.removeObject(forKey: key(uid, "step"))
    }

    private static func key(_ uid: Int64, _ name: String) -> String {
        "\(name)_v2_\(uid)"
    }
}

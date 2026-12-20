import Foundation
import CoreFoundation

// MARK: - 心愿外部分享 / 深链纯逻辑（对齐安卓 WishShareLogic.kt + WishDeepLink.kt）

/// 系统分享拉起结果（用户取消与正常拉起都不报错、不改提示）
enum SystemShareOutcome: Equatable {
    case launched
    case cancelled
    case unavailable
}

/// 心愿外部分享弹层状态（纯逻辑，便于审查/单测）
struct WishShareState: Equatable {
    var link: String?
    var qrReady: Bool
    var qrFailed: Bool
    var notice: String?
    var noticeError: Bool

    init(
        link: String? = nil,
        qrReady: Bool = false,
        qrFailed: Bool = false,
        notice: String? = nil,
        noticeError: Bool = false
    ) {
        self.link = link
        self.qrReady = qrReady
        self.qrFailed = qrFailed
        self.notice = notice
        self.noticeError = noticeError
    }
}

/// 扫一扫 / 深链 payload 的 wishId 解析结果：
/// 缺失/null 打开心愿墙首页；合法正整数打开详情；其余按非法处理（不误跳）
enum WishPayloadResolution: Equatable {
    case home
    case detail(Int64)
    case invalid
}

/// 心愿外部分享纯逻辑（票 28）：
/// - 链接统一为 `jjt://wish/{id}`（正整数 id）
/// - 二维码 320px 生成，失败降级提示但不影响复制/系统分享
/// - 复制成功/失败提示、系统分享取消不报错、无处理器降级
enum WishShareLogic {

    static let MODULE_NAME = "心软的神"
    static let MODULE_LABEL_OPEN = "心软的神 · 心愿好物"
    static let MODULE_LABEL_COMPLETED = "已完成的心愿"

    static let SHARE_SHEET_TITLE = "分享心愿卡"
    static let QR_SIZE = 320

    static let QR_HINT_TITLE = "扫码打开荆棘兔"
    static let QR_HINT_DESC = "查看并回应这个心愿\n使用荆棘兔扫一扫打开"
    static let QR_FAILED_NOTICE = "二维码生成失败，请使用链接分享"
    static let COPY_SUCCESS_NOTICE = "心愿链接已复制，可粘贴到外部应用"
    static let COPY_FAILED_NOTICE = "复制失败，请手动复制链接"
    static let SHARE_FALLBACK_COPIED_NOTICE = "当前设备不支持系统分享，心愿链接已复制"
    static let SHARE_FAILED_NOTICE = "无法打开系统分享，请手动复制链接"

    static let INVALID_LINK_NOTICE = "心愿链接无效"

    /// 分享链接：`jjt://wish/{id}`；非法 id 返回 nil
    static func wishLink(_ wishId: Int64) -> String? {
        guard wishId > 0 else { return nil }
        return "jjt://wish/\(wishId)"
    }

    /// 是否 `jjt://wish` 深链（大小写不敏感 scheme/host；用于区分非法心愿链接与其它链接）
    static func isWishLink(_ raw: String?) -> Bool {
        let text = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }
        if let comps = URLComponents(string: text) {
            return comps.scheme?.lowercased() == "jjt" && comps.host?.lowercased() == "wish"
        }
        let lower = text.lowercased()
        let prefix = "jjt://wish"
        guard lower.hasPrefix(prefix) else { return false }
        let nextIndex = lower.index(lower.startIndex, offsetBy: prefix.count)
        if nextIndex == lower.endIndex { return true }
        let next = lower[nextIndex]
        return next == "/" || next == "?" || next == "#" || next == ":"
    }

    /// 解析 `jjt://wish/{id}` 中的正整数 id（对齐安卓 WishDeepLink.parseWishId）：
    /// scheme `jjt` / host `wish` 大小写不敏感；path 必须恰为单个 `/数字` 段；
    /// 多段/尾斜杠/0/负数/非数字/空/非法 URL 一律返回 nil（调用方忽略/轻提示，不崩溃）。
    static func parseWishLink(_ raw: String?) -> Int64? {
        let text = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        guard text.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { return nil }
        guard let comps = URLComponents(string: text) else { return nil }
        guard comps.scheme?.lowercased() == "jjt" else { return nil }
        guard comps.host?.lowercased() == "wish" else { return nil }
        let path = comps.percentEncodedPath
        guard path.hasPrefix("/") else { return nil }
        let segment = String(path.dropFirst())
        guard isASCIIDigits(segment), let id = Int64(segment), id > 0 else { return nil }
        return id
    }

    /// 解析 JSON 深链/二维码里的 `wishId` 字段值（NSNumber 或数字字符串，兼容整数双精度）：
    /// 仅接受正整数，否则返回 nil；JSON Bool 与小数不视为合法 id。
    static func parseWishIdValue(_ value: Any?) -> Int64? {
        guard let value, !(value is NSNull) else { return nil }
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
            let doubleValue = number.doubleValue
            guard doubleValue.isFinite,
                  doubleValue > 0,
                  doubleValue.rounded() == doubleValue,
                  doubleValue < 9.223372036854775e18 else { return nil }
            let id = number.int64Value
            return id > 0 ? id : nil
        }
        if let text = value as? String {
            guard isASCIIDigits(text), let id = Int64(text), id > 0 else { return nil }
            return id
        }
        return nil
    }

    /// 解析扫一扫/深链 payload 的 wishId 字段
    static func resolvePayload(_ obj: [String: Any]) -> WishPayloadResolution {
        guard let raw = obj["wishId"], !(raw is NSNull) else { return .home }
        guard let id = parseWishIdValue(raw) else { return .invalid }
        return .detail(id)
    }

    private static func isASCIIDigits(_ text: String) -> Bool {
        !text.isEmpty && text.allSatisfy { $0 >= "0" && $0 <= "9" }
    }

    /// 分享卡片模块文案：open=心软的神 · 心愿好物，completed=已完成的心愿
    static func moduleLabel(status: Int?) -> String {
        status == WishConst.statusCompleted ? MODULE_LABEL_COMPLETED : MODULE_LABEL_OPEN
    }

    /// 系统分享标题：`{昵称}的心愿`
    static func shareSubject(_ wish: WishInfo) -> String {
        "\(WishLogic.ownerDisplayName(wish.ownerNickname))的心愿"
    }

    /// 系统分享正文：心愿标题 + 商品名 + 心愿说明 + `jjt://wish/{id}`
    static func shareText(_ wish: WishInfo) -> String? {
        guard let link = wishLink(wish.id) else { return nil }
        let trimmedProduct = (wish.productName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let product = trimmedProduct.isEmpty ? "心愿好物" : trimmedProduct
        let note = (wish.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var lines = ["\(shareSubject(wish))：\(product)"]
        if !note.isEmpty { lines.append("“\(note)”") }
        lines.append(link)
        return lines.joined(separator: "\n")
    }

    static func initialState(wishId: Int64) -> WishShareState {
        WishShareState(link: wishLink(wishId))
    }

    /// 二维码生成结果：成功置就绪；失败降级提示，仍可复制/系统分享
    static func onQrResult(_ state: WishShareState, success: Bool) -> WishShareState {
        if success {
            var next = state
            next.qrReady = true
            next.qrFailed = false
            return next
        }
        var next = state
        next.qrReady = false
        next.qrFailed = true
        next.notice = QR_FAILED_NOTICE
        next.noticeError = true
        return next
    }

    /// 复制结果：成功/失败均按真实结果提示，不伪造成功
    static func onCopyResult(_ state: WishShareState, success: Bool) -> WishShareState {
        var next = state
        next.notice = success ? COPY_SUCCESS_NOTICE : COPY_FAILED_NOTICE
        next.noticeError = !success
        return next
    }

    /// 系统分享结果：
    /// - launched / cancelled：用户取消或直接返回都保持当前卡片，不报错、不改提示
    /// - unavailable：无处理器/拉起失败时降级提示（已复制提示已复制，否则提示手动复制）
    static func onSystemShareResult(
        _ state: WishShareState,
        outcome: SystemShareOutcome,
        fallbackCopied: Bool = false
    ) -> WishShareState {
        switch outcome {
        case .launched, .cancelled:
            return state
        case .unavailable:
            var next = state
            next.notice = fallbackCopied ? SHARE_FALLBACK_COPIED_NOTICE : SHARE_FAILED_NOTICE
            next.noticeError = !fallbackCopied
            return next
        }
    }
}

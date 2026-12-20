import Foundation

/// 兔币充值自定义金额换算纯逻辑（1 元 = 10 兔币，1 兔币 = 0.1 元，对齐安卓 CoinRechargeLogic）
enum CoinRechargeLogic {

    /// 差额兔币数 → 自定义金额输入框预填元金额（固定两位小数）；<= 0 返回空串
    static func formatPrefillYuan(_ prefillCoins: Int) -> String {
        guard prefillCoins > 0 else { return "" }
        let yuan = prefillCoins / 10
        let jiao = prefillCoins % 10
        return "\(yuan).\(jiao)0"
    }

    /// 元字符串 → 兔币数（1 元 = 10 兔币），非法或非 0.1 元整数倍返回 nil
    static func parseYuanToCoins(_ yuan: String) -> Int? {
        let trimmed = yuan.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var negative = false
        var body = trimmed[...]
        if body.first == "-" {
            negative = true
            body = body.dropFirst()
        } else if body.first == "+" {
            body = body.dropFirst()
        }
        guard !body.isEmpty else { return nil }
        let parts = body.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2 else { return nil }
        let integerPart = parts[0]
        let fractionPart = parts.count == 2 ? parts[1] : ""
        guard !(integerPart.isEmpty && fractionPart.isEmpty) else { return nil }
        // "18." 视为非法（输入中未完成的小数点）
        if parts.count == 2 && fractionPart.isEmpty { return nil }
        guard integerPart.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        guard fractionPart.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        // 仅允许 0.1 元整数倍：小数第一位（角）有效，其后各位必须全为 0
        if fractionPart.count > 1 {
            let extra = fractionPart.dropFirst()
            guard extra.allSatisfy({ $0 == "0" }) else { return nil }
        }
        let integerText = integerPart.isEmpty ? "0" : String(integerPart)
        guard let integerValue = Int64(integerText) else { return nil }
        let jiao: Int64
        if let firstFraction = fractionPart.first,
           let digit = Int64(String(firstFraction)) {
            jiao = digit
        } else {
            jiao = 0
        }
        let (base, overflow1) = integerValue.multipliedReportingOverflow(by: 10)
        guard !overflow1 else { return nil }
        let (magnitude, overflow2) = base.addingReportingOverflow(jiao)
        guard !overflow2 else { return nil }
        let signed = negative ? -magnitude : magnitude
        return Int(exactly: signed)
    }
}

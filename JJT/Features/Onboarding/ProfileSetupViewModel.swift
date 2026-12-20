import Foundation
import Combine

// MARK: - 日期工具（公历 + 当前时区，按日粒度；处理闰年/月末 clamp、完整日期算年龄）

enum ProfileSetupDate {

    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }

    /// 构造本地日期的 00:00；非法日期（如 2/30）返回 nil
    static func date(year: Int, month: Int, day: Int) -> Date? {
        guard (1...9999).contains(year), (1...12).contains(month), (1...31).contains(day) else { return nil }
        let cal = calendar
        var comps = DateComponents()
        comps.calendar = cal
        comps.timeZone = cal.timeZone
        comps.year = year
        comps.month = month
        comps.day = day
        guard let result = cal.date(from: comps) else { return nil }
        let check = cal.dateComponents([.year, .month, .day], from: result)
        guard check.year == year, check.month == month, check.day == day else { return nil }
        return result
    }

    static func components(_ date: Date) -> (year: Int, month: Int, day: Int) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return (year: c.year ?? 0, month: c.month ?? 0, day: c.day ?? 1)
    }

    static func daysInMonth(year: Int, month: Int) -> Int {
        guard let first = date(year: year, month: month, day: 1),
              let range = calendar.range(of: .day, in: .month, for: first) else {
            return 31
        }
        return range.count
    }

    /// yyyy-MM-dd
    static func format(_ date: Date) -> String {
        let c = components(date)
        return String(format: "%04d-%02d-%02d", c.year, c.month, c.day)
    }

    /// 解析 yyyy-MM-dd（严格格式；非法/空返回 nil）
    static func parse(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        let parts = raw.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (1900...9999).contains(year) else { return nil }
        return date(year: year, month: month, day: day)
    }

    /// 默认生日：25 年前（同日，月末/闰年 clamp）
    static func defaultBirthday(now: Date = Date()) -> Date {
        let c = components(now)
        let year = c.year - 25
        let day = min(max(c.day, 1), daysInMonth(year: year, month: max(min(c.month, 12), 1)))
        return date(year: year, month: max(min(c.month, 12), 1), day: day) ?? now
    }

    /// 按完整日期计算周岁（未过今年生日减 1）
    static func age(of birthday: Date, now: Date = Date()) -> Int {
        let b = components(birthday)
        let n = components(now)
        var years = n.year - b.year
        if n.month < b.month || (n.month == b.month && n.day < b.day) {
            years -= 1
        }
        return years
    }

    static func sameDay(_ lhs: Date, _ rhs: Date) -> Bool {
        let a = components(lhs)
        let b = components(rhs)
        return a.year == b.year && a.month == b.month && a.day == b.day
    }
}

// MARK: - 校验/过滤规则（与安卓 ProfileSetupViewModel companion 同口径）

enum ProfileSetupRules {

    /// 默认昵称「用户 + 4~6 位数字」或空视为未设置（沿用 ProfileCompleteChecker 口径）
    static func isDefaultNickname(_ value: String?) -> Bool {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return true }
        guard value.hasPrefix("用户") else { return false }
        let suffix = value.dropFirst(2)
        guard (4...6).contains(suffix.count) else { return false }
        return suffix.allSatisfy { $0 >= "0" && $0 <= "9" }
    }

    /// trim 后 2–12 个字，仅 Unicode 字母/间隔号「·」
    static func nicknameValid(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let chars = Array(trimmed)
        guard (2...12).contains(chars.count) else { return false }
        return chars.allSatisfy { $0.isLetter || $0 == "·" }
    }

    /// 输入实时过滤：仅保留 Unicode 字母与「·」，最多 12 个字符（对齐安卓 setNickname）
    static func filterNickname(_ value: String) -> String {
        var result = ""
        for ch in value where ch.isLetter || ch == "·" {
            result.append(ch)
            if result.count >= 12 { break }
        }
        return result
    }

    /// 与 v203/安卓同源的两段式随机昵称（本地生成，不发请求）
    static func randomNickname() -> String {
        let prefixes = ["雾中", "午夜", "绯色", "黑蔷薇", "荆棘", "月下", "暗香", "深巷", "赤羽", "夜航"]
        let suffixes = ["兔", "猫", "渡鸦", "狐狸", "蝴蝶", "小鹿", "玫瑰", "烛火", "星星", "诗人"]
        return (prefixes.randomElement() ?? "雾中") + (suffixes.randomElement() ?? "兔")
    }
}

// MARK: - 步骤（票 30 将在此扩展 04–08）

enum ProfileSetupStep: Int, CaseIterable, Hashable {
    case basic = 0
    case hiddenAttr = 1
    case avatar = 2
    // 票 30：roles = 3、measure = 4、interests = 5、purpose = 6、hometown = 7
}

// MARK: - ViewModel

@MainActor
final class ProfileSetupViewModel: ObservableObject {

    @Published var loading = true
    @Published var loadError: String?
    @Published var options: ProfileOptionsResp?
    @Published var step: ProfileSetupStep = .basic
    @Published var saving = false
    @Published var error: String?
    @Published var done = false
    @Published var genderLocked = false

    // 01 完善资料
    @Published var sex: Int?
    @Published var nickname = ""
    @Published var originalNickname = ""
    @Published var birthday: Date = ProfileSetupDate.defaultBirthday()
    @Published var originalBirthday: Date?
    @Published var birthdayTouched = false

    // 02 隐藏属性
    @Published var hiddenAttr: String?

    // 03 精美头像
    @Published var avatar: String?

    private var loadInFlight = false

    var age: Int {
        ProfileSetupDate.age(of: birthday)
    }

    // MARK: - 加载（options + status，失败显示错误可重试）

    func load() {
        guard !loadInFlight else { return }
        loadInFlight = true
        loading = true
        loadError = nil
        Task { [weak self] in
            guard let self else { return }
            do {
                let loadedOptions = try await ProfileSetupAPI.options()
                let status = try await ProfileSetupAPI.status()
                self.applyLoaded(options: loadedOptions, status: status)
                self.loading = false
                self.loadInFlight = false
            } catch let caught {
                self.loading = false
                self.loadInFlight = false
                let message = caught.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
                self.loadError = message.isEmpty ? "加载失败" : message
            }
        }
    }

    private func applyLoaded(options: ProfileOptionsResp, status: ProfileSetupResp) {
        let profile = status.profile
        let parsedBirthday = ProfileSetupDate.parse(profile?.birthday)
        let resolvedBirthday = parsedBirthday ?? ProfileSetupDate.defaultBirthday()
        let rawNickname = profile?.nickname ?? ""
        let resolvedNickname = ProfileSetupRules.isDefaultNickname(rawNickname) ? "" : rawNickname
        let mappedSex: Int? = {
            if let value = profile?.sex, value == 1 || value == 2 { return value }
            return nil
        }()
        // 已存属性若不在 options 或与当前性别不兼容（历史异常数据），按未选处理，避免保存被后端拒绝
        let resolvedHiddenAttr: String? = {
            guard let code = profile?.hiddenAttr, !code.isEmpty else { return nil }
            guard let attr = options.hiddenAttrs.first(where: { $0.code == code }),
                  attr.allowedFor(sex: mappedSex) else { return nil }
            return code
        }()
        let startStep: ProfileSetupStep = {
            let missing = Set(status.missing)
            if missing.contains("sex") || missing.contains("nickname") || missing.contains("birthday") {
                return .basic
            }
            if missing.contains("hiddenAttr") { return .hiddenAttr }
            if missing.contains("avatar") { return .avatar }
            // 票 29 阶段仅 01–03；服务端 missing 为其它项/空时落到 03 安全完成。
            // 票 30 接入 04–08 时在此按 missing 映射到对应步骤。
            return .avatar
        }()
        let resolvedAvatar: String? = {
            guard let value = profile?.avatar,
                  !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return value
        }()

        self.options = options
        self.step = startStep
        self.genderLocked = status.genderLocked
        self.sex = mappedSex
        self.nickname = resolvedNickname
        self.originalNickname = rawNickname
        self.birthday = resolvedBirthday
        self.originalBirthday = parsedBirthday
        self.birthdayTouched = false
        self.hiddenAttr = resolvedHiddenAttr
        self.avatar = resolvedAvatar
        self.error = nil
        self.done = false
        self.saving = false
    }

    // MARK: - 01–03 输入

    func setSex(_ value: Int) {
        guard !genderLocked else { return }
        sex = value
        error = nil
    }

    func setNickname(_ value: String) {
        nickname = ProfileSetupRules.filterNickname(value)
        error = nil
    }

    func setBirthday(_ value: Date) {
        birthday = value
        birthdayTouched = true
        error = nil
    }

    func setHiddenAttr(_ code: String) {
        hiddenAttr = code
        error = nil
    }

    func setAvatar(url: String) {
        avatar = url
        error = nil
    }

    func setError(_ message: String) {
        error = message
    }

    func clearError() {
        error = nil
    }

    func back() {
        guard !saving else { return }
        guard let previous = ProfileSetupStep(rawValue: step.rawValue - 1) else { return }
        step = previous
        error = nil
    }

    // MARK: - 下一步（校验 → PUT 本页字段 → 成功推进/完成）

    func next() {
        guard !saving else { return }
        if let message = validate() {
            error = message
            return
        }
        let request = buildRequest()
        let currentStep = step
        saving = true
        error = nil
        Task { [weak self] in
            guard let self else { return }
            do {
                _ = try await ProfileSetupAPI.save(request)
                self.saving = false
                // 01 保存成功后性别即锁定（与后端「设置后不可更换」一致）
                if currentStep == .basic { self.genderLocked = true }
                if let nextStep = ProfileSetupStep(rawValue: currentStep.rawValue + 1) {
                    self.step = nextStep
                } else {
                    // 票 29 阶段 03 保存成功后完成流程落主页；票 30 接入 04–08 后由 .hometown 完成
                    self.done = true
                }
            } catch let caught {
                self.saving = false
                let message = caught.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
                self.error = message.isEmpty ? "保存失败，请重试" : message
            }
        }
    }

    private func validate() -> String? {
        switch step {
        case .basic:
            if sex != 1 && sex != 2 { return "请选择性别" }
            if !ProfileSetupRules.nicknameValid(nickname) { return "昵称需为 2-12 个字，且不能包含数字或符号" }
            if age < 18 { return "未满 18 岁禁止使用" }
            return nil
        case .hiddenAttr:
            let value = (hiddenAttr ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if value.isEmpty { return "请选择隐藏属性（可选中「无」）" }
            return nil
        case .avatar:
            let value = (avatar ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if value.isEmpty { return "请上传头像" }
            return nil
        }
    }

    private func buildRequest() -> ProfileSetupSaveReq {
        switch step {
        case .basic:
            return ProfileSetupSaveReq(
                sex: sex,
                nickname: nickname.trimmingCharacters(in: .whitespacesAndNewlines),
                birthday: ProfileSetupDate.format(birthday)
            )
        case .hiddenAttr:
            return ProfileSetupSaveReq(hiddenAttr: hiddenAttr)
        case .avatar:
            return ProfileSetupSaveReq(avatar: avatar)
        }
    }
}

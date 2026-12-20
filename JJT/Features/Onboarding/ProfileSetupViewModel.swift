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

    /// 自定义标签校验（对齐安卓 ProfileSetupViewModel.validateCustomTag 与后端 138 批口径）：
    /// 总数上限 6、trim 后 2–10 字、仅中文/字母/数字/间隔点且至少含一个字母类字符、去重。
    /// 返回错误文案；nil 表示通过。
    static func validateCustomTag(_ text: String, existing: [String], total: Int) -> String? {
        let tag = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if total >= 6 { return "最多选择 6 个" }
        let chars = Array(tag)
        if chars.count < 2 || chars.count > 10 { return "标签需为 2-10 个字" }
        let allowed = chars.allSatisfy { $0.isLetter || $0.isNumber || $0 == "·" }
        let hasLetter = chars.contains { $0.isLetter }
        if !allowed || !hasLetter { return "标签只能包含中文、字母、数字" }
        if existing.contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines) == tag }) {
            return "标签已存在"
        }
        return nil
    }
}

// MARK: - 步骤（8 步，rawValue 与安卓 step 0..7 一致）

enum ProfileSetupStep: Int, CaseIterable, Hashable {
    case basic = 0
    case hiddenAttr = 1
    case avatar = 2
    case roles = 3
    case measure = 4
    case interests = 5
    case purpose = 6
    case hometown = 7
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

    // 04 角色偏好
    @Published var roles: [String] = []

    // 05 身高体重
    @Published var height: Int = 174
    @Published var weight: Int = 60
    @Published var careerCode: String?
    @Published var incomeCode: String?
    @Published var originalHeight: Int?
    @Published var originalWeight: Int?
    @Published var measureTouched = false

    // 06 兴趣标签（已知 code + 自定义文本）
    @Published var interests: Set<String> = []
    @Published var customInterests: [String] = []
    /// 载入时库里的兴趣总数（已知+自定义），用于区分「本来就没填」与「被用户清空」
    @Published var originalInterestTotal = 0

    // 07 交友目的（单选）+ 想一起做的事（已知 code + 自定义文本）
    @Published var purpose: String?
    @Published var activities: Set<String> = []
    @Published var customActivities: [String] = []

    // 08 家乡
    @Published var provinceId: Int?
    @Published var cityId: Int?
    @Published var originalCityId: Int?
    @Published var cityTouched = false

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
            // 服务端 missing 为其它项/空时落到 04（角色偏好），继续走完剩余可跳过步骤
            return .roles
        }()
        let resolvedAvatar: String? = {
            guard let value = profile?.avatar,
                  !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return value
        }()
        let resolvedRoles = profile?.roles ?? []
        let resolvedHeight = profile?.height ?? 174
        let resolvedWeight = profile?.weight ?? 60
        let resolvedCareerCode = profile?.careerCode
        let resolvedIncomeCode = profile?.incomeCode
        let resolvedOriginalHeight = profile?.height
        let resolvedOriginalWeight = profile?.weight
        let resolvedInterests = Set(profile?.interests ?? [])
        let resolvedCustomInterests = profile?.customInterests ?? []
        let resolvedPurpose = profile?.purpose
        let resolvedActivities = Set(profile?.activities ?? [])
        let resolvedCustomActivities = profile?.customActivities ?? []
        // 家乡回显：按 hometownAreaId 在省份树定位；无匹配/未填回退首个省份及其首个城市
        let resolvedOriginalCityId = profile?.hometownAreaId
        let resolvedProvince: OptionProvince? = {
            if let areaId = profile?.hometownAreaId,
               let matched = options.provinces.first(where: { prov in
                   prov.cities.contains(where: { $0.code == String(areaId) })
               }) {
                return matched
            }
            return options.provinces.first
        }()
        let resolvedProvinceId = resolvedProvince?.id
        let resolvedCityId: Int? = {
            if let areaId = profile?.hometownAreaId,
               let province = resolvedProvince,
               province.cities.contains(where: { $0.code == String(areaId) }) {
                return areaId
            }
            if let firstCode = resolvedProvince?.cities.first?.code {
                return Int(firstCode)
            }
            return nil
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
        self.roles = resolvedRoles
        self.height = resolvedHeight
        self.weight = resolvedWeight
        self.careerCode = resolvedCareerCode
        self.incomeCode = resolvedIncomeCode
        self.originalHeight = resolvedOriginalHeight
        self.originalWeight = resolvedOriginalWeight
        self.measureTouched = false
        self.interests = resolvedInterests
        self.customInterests = resolvedCustomInterests
        self.originalInterestTotal = resolvedInterests.count + resolvedCustomInterests.count
        self.purpose = resolvedPurpose
        self.activities = resolvedActivities
        self.customActivities = resolvedCustomActivities
        self.provinceId = resolvedProvinceId
        self.cityId = resolvedCityId
        self.originalCityId = resolvedOriginalCityId
        self.cityTouched = false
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

    // MARK: - 04–08 输入（对齐安卓 ProfileSetupViewModel）

    func toggleRole(_ code: String) {
        if roles.contains(code) {
            roles.removeAll { $0 == code }
        } else if roles.count < 3 {
            roles.append(code)
        }
        error = nil
    }

    func setHeight(_ value: Int) {
        height = value
        measureTouched = true
        error = nil
    }

    func setWeight(_ value: Int) {
        weight = value
        measureTouched = true
        error = nil
    }

    func setCareer(_ code: String?) {
        careerCode = code
        error = nil
    }

    func setIncome(_ code: String?) {
        incomeCode = code
        error = nil
    }

    func toggleInterest(_ code: String) {
        let total = interests.count + customInterests.count
        if interests.contains(code) {
            interests.remove(code)
        } else if total < 6 {
            interests.insert(code)
        }
        error = nil
    }

    /// 新增自定义兴趣；返回错误文案（nil=成功）
    func addCustomInterest(_ text: String) -> String? {
        let tabs = options?.interestTabs ?? []
        let knownLabels = tabs.flatMap { $0.items }.map { $0.label }
        let existing = customInterests + knownLabels
        let total = interests.count + customInterests.count
        if let message = ProfileSetupRules.validateCustomTag(text, existing: existing, total: total) {
            return message
        }
        customInterests.append(text.trimmingCharacters(in: .whitespacesAndNewlines))
        error = nil
        return nil
    }

    func removeCustomInterest(_ text: String) {
        customInterests.removeAll { $0 == text }
        error = nil
    }

    func setPurpose(_ code: String) {
        purpose = code
        error = nil
    }

    func toggleActivity(_ code: String) {
        let total = activities.count + customActivities.count
        if activities.contains(code) {
            activities.remove(code)
        } else if total < 6 {
            activities.insert(code)
        }
        error = nil
    }

    /// 新增自定义活动；返回错误文案（nil=成功）
    func addCustomActivity(_ text: String) -> String? {
        let knownLabels = (options?.activities ?? []).map { $0.label }
        let existing = customActivities + knownLabels
        let total = activities.count + customActivities.count
        if let message = ProfileSetupRules.validateCustomTag(text, existing: existing, total: total) {
            return message
        }
        customActivities.append(text.trimmingCharacters(in: .whitespacesAndNewlines))
        error = nil
        return nil
    }

    func removeCustomActivity(_ text: String) {
        customActivities.removeAll { $0 == text }
        error = nil
    }

    func selectProvince(_ provinceId: Int) {
        let province = options?.provinces.first(where: { $0.id == provinceId })
        self.provinceId = provinceId
        if let firstCity = province?.cities.first, let value = Int(firstCity.code) {
            self.cityId = value
        } else {
            self.cityId = nil
        }
        cityTouched = true
        error = nil
    }

    func selectCity(_ cityId: Int) {
        self.cityId = cityId
        cityTouched = true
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

    /// 04–08 的「以后再说」：只前进不 PUT；08 上等于结束流程，不保存家乡（对齐安卓 skip）
    func skip() {
        guard !saving, step.rawValue >= 3 else { return }
        if step.rawValue >= 7 {
            done = true
            error = nil
        } else if let nextStep = ProfileSetupStep(rawValue: step.rawValue + 1) {
            step = nextStep
            error = nil
        }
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
                    // 03 保存成功进入 04（roles）；其余按顺序推进
                    self.step = nextStep
                } else {
                    // 仅 08（hometown）保存成功才完成流程落主页
                    self.done = true
                }
            } catch let caught {
                self.saving = false
                let message = caught.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
                self.error = message.isEmpty ? "保存失败，请重试" : message
            }
        }
    }

    // MARK: - 编辑资料（一次性提交所有已填字段）

    /// 编辑资料：一次性提交所有已填字段（未填的传 null，不覆盖/不清空）。
    /// 校验顺序与文案对齐安卓 ProfileSetupViewModel.saveAll。
    func saveAll() {
        guard !saving else { return }
        let trimmedNickname = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedNickname != originalNickname && !ProfileSetupRules.nicknameValid(nickname) {
            error = "昵称需为 2-12 个字，且不能包含数字或符号"
            return
        }
        let interestTotal = interests.count + customInterests.count
        // 兴趣服务端要求 2-6；原本有值被清空时明确报错，避免发 null 造成「保存成功但没改」
        if interestTotal == 0 && originalInterestTotal > 0 {
            error = "兴趣标签不能全部清空，请保留 2-6 个"
            return
        }
        if (1...5).contains(interestTotal) || interestTotal > 6 {
            error = "兴趣标签需选择 2-6 个（当前 \(interestTotal) 个，请删减后保存）"
            return
        }
        let activityTotal = activities.count + customActivities.count
        if (1...5).contains(activityTotal) || activityTotal > 6 {
            error = "想一起做的事需选择 2-6 个（当前 \(activityTotal) 个，请删减后保存）"
            return
        }
        if roles.count > 3 {
            error = "角色偏好最多选择 3 项"
            return
        }
        let request = buildEditRequest()
        saving = true
        error = nil
        Task { [weak self] in
            guard let self else { return }
            do {
                _ = try await ProfileSetupAPI.save(request)
                self.saving = false
                self.done = true
            } catch let caught {
                self.saving = false
                let message = caught.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
                self.error = message.isEmpty ? "保存失败，请重试" : message
            }
        }
    }

    /// 编辑资料请求体：逐项对齐安卓 buildEditRequest（未涉及字段为 nil，不覆盖/不清空）
    private func buildEditRequest() -> ProfileSetupSaveReq {
        let trimmedNickname = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        let interestTotal = interests.count + customInterests.count
        let activityTotal = activities.count + customActivities.count
        let validSex: Int? = {
            guard let sexValue = sex, sexValue == 1 || sexValue == 2 else { return nil }
            return sexValue
        }()
        let nicknameChanged = trimmedNickname != originalNickname
        let nicknameValue: String? = (nicknameChanged && ProfileSetupRules.nicknameValid(trimmedNickname)) ? trimmedNickname : nil
        let birthdayValue: String? = (originalBirthday != nil || birthdayTouched) ? ProfileSetupDate.format(birthday) : nil
        let hiddenAttrValue: String? = {
            guard let raw = hiddenAttr,
                  !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return raw
        }()
        let rolesValue: [String]? = (1...3).contains(roles.count) ? roles : nil
        let heightValue: Int? = (originalHeight != nil || measureTouched) ? height : nil
        let weightValue: Int? = (originalWeight != nil || measureTouched) ? weight : nil
        // 0 且原本为空 = 不传；2-6 = 覆盖；清空已有值 / 1 / 7+ 在 saveAll 已拦
        let interestsValue: [String]? = (2...6).contains(interestTotal) ? Array(interests) : nil
        let customInterestsValue: [String]? = (2...6).contains(interestTotal) ? customInterests : nil
        let purposeValue: String? = {
            guard let raw = purpose,
                  !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return raw
        }()
        // 想一起做的事允许清空（0 个时显式传空数组）
        let activitiesList: [String] = activityTotal == 0 ? [] : Array(activities)
        let customActivitiesList: [String] = activityTotal == 0 ? [] : customActivities
        let hometownValue: Int? = (originalCityId != nil || cityTouched) ? cityId : nil
        let avatarValue: String? = {
            guard let raw = avatar,
                  !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return raw
        }()
        return ProfileSetupSaveReq(
            sex: validSex,
            nickname: nicknameValue,
            birthday: birthdayValue,
            hiddenAttr: hiddenAttrValue,
            roles: rolesValue,
            height: heightValue,
            weight: weightValue,
            careerCode: careerCode,
            incomeCode: incomeCode,
            interests: interestsValue,
            customInterests: customInterestsValue,
            purpose: purposeValue,
            activities: activitiesList,
            customActivities: customActivitiesList,
            hometownAreaId: hometownValue,
            avatar: avatarValue
        )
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
        case .roles:
            if roles.isEmpty || roles.count > 3 { return "请选择 1-3 个角色偏好" }
            return nil
        case .measure:
            if height < 140 || height > 210 { return "身高需在 140-210cm 之间" }
            if weight < 35 || weight > 125 { return "体重需在 35-125kg 之间" }
            return nil
        case .interests:
            let total = interests.count + customInterests.count
            if total < 2 || total > 6 { return "兴趣标签需选择 2-6 个（当前 \(total) 个）" }
            return nil
        case .purpose:
            let total = activities.count + customActivities.count
            if total == 1 { return "想一起做的事需选择 2-6 个（当前 1 个），或全部不选" }
            if total > 6 { return "想一起做的事最多选择 6 个（当前 \(total) 个）" }
            let purposeBlank = (purpose ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if purposeBlank && total == 0 { return "请选择交友目的，或选择 2-6 个想一起做的事" }
            return nil
        case .hometown:
            if cityId == nil { return "请选择家乡城市" }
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
        case .roles:
            return ProfileSetupSaveReq(roles: roles)
        case .measure:
            return ProfileSetupSaveReq(
                height: height,
                weight: weight,
                careerCode: careerCode,
                incomeCode: incomeCode
            )
        case .interests:
            return ProfileSetupSaveReq(
                interests: Array(interests),
                customInterests: customInterests
            )
        case .purpose:
            return ProfileSetupSaveReq(
                purpose: purpose,
                activities: Array(activities),
                customActivities: customActivities
            )
        case .hometown:
            return ProfileSetupSaveReq(hometownAreaId: cityId)
        }
    }
}

import Foundation

// MARK: - 完善资料 DTO（对齐安卓 ui/onboarding/ProfileSetupApi.kt）

/// 完善资料门禁状态 + 回显（GET/PUT /app-api/member/user/profile-setup）
/// 宽容解码：缺省 needSetup=false、genderLocked=false、missing=[]
struct ProfileSetupResp: Decodable {
    let needSetup: Bool
    let enabled: Bool?
    let genderLocked: Bool
    let missing: [String]
    let profile: SetupProfile?

    private enum CodingKeys: String, CodingKey {
        case needSetup, enabled, genderLocked, missing, profile
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        needSetup = (try? c.decodeIfPresent(Bool.self, forKey: .needSetup)) ?? false
        enabled = try? c.decodeIfPresent(Bool.self, forKey: .enabled)
        genderLocked = (try? c.decodeIfPresent(Bool.self, forKey: .genderLocked)) ?? false
        missing = (try? c.decodeIfPresent([String].self, forKey: .missing)) ?? []
        profile = try? c.decodeIfPresent(SetupProfile.self, forKey: .profile)
    }
}

/// 已填写资料的只读回显（01–03 用到的字段 + 04–08 预留，票 30/31 复用）
struct SetupProfile: Decodable {
    let nickname: String?
    let avatar: String?
    let sex: Int?
    let birthday: String?
    let hiddenAttr: String?
    let roles: [String]
    let height: Int?
    let weight: Int?
    let careerCode: String?
    let incomeCode: String?
    let interests: [String]
    let customInterests: [String]
    let purpose: String?
    let activities: [String]
    let customActivities: [String]
    let hometownAreaId: Int?
    let hometownProvince: String?
    let hometownCity: String?
    let profileSetupVersion: Int?

    private enum CodingKeys: String, CodingKey {
        case nickname, avatar, sex, birthday, hiddenAttr, roles, height, weight
        case careerCode, incomeCode, interests, customInterests, purpose
        case activities, customActivities, hometownAreaId, hometownProvince, hometownCity
        case profileSetupVersion
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        nickname = try? c.decodeIfPresent(String.self, forKey: .nickname)
        avatar = try? c.decodeIfPresent(String.self, forKey: .avatar)
        sex = try? c.decodeIfPresent(Int.self, forKey: .sex)
        birthday = Self.decodeBirthday(c)
        hiddenAttr = try? c.decodeIfPresent(String.self, forKey: .hiddenAttr)
        roles = (try? c.decodeIfPresent([String].self, forKey: .roles)) ?? []
        height = try? c.decodeIfPresent(Int.self, forKey: .height)
        weight = try? c.decodeIfPresent(Int.self, forKey: .weight)
        careerCode = try? c.decodeIfPresent(String.self, forKey: .careerCode)
        incomeCode = try? c.decodeIfPresent(String.self, forKey: .incomeCode)
        interests = (try? c.decodeIfPresent([String].self, forKey: .interests)) ?? []
        customInterests = (try? c.decodeIfPresent([String].self, forKey: .customInterests)) ?? []
        purpose = try? c.decodeIfPresent(String.self, forKey: .purpose)
        activities = (try? c.decodeIfPresent([String].self, forKey: .activities)) ?? []
        customActivities = (try? c.decodeIfPresent([String].self, forKey: .customActivities)) ?? []
        hometownAreaId = try? c.decodeIfPresent(Int.self, forKey: .hometownAreaId)
        hometownProvince = try? c.decodeIfPresent(String.self, forKey: .hometownProvince)
        hometownCity = try? c.decodeIfPresent(String.self, forKey: .hometownCity)
        profileSetupVersion = try? c.decodeIfPresent(Int.self, forKey: .profileSetupVersion)
    }

    /// birthday 正常为字符串 yyyy-MM-dd；兼容 Jackson LocalDate 历史数组 [2001,11,21] 序列化
    private static func decodeBirthday(_ c: KeyedDecodingContainer<CodingKeys>) -> String? {
        if let s = try? c.decodeIfPresent(String.self, forKey: .birthday), !s.isEmpty {
            return s
        }
        if let arr = try? c.decodeIfPresent([Int].self, forKey: .birthday), arr.count == 3 {
            return String(format: "%04d-%02d-%02d", arr[0], arr[1], arr[2])
        }
        return nil
    }
}

/// 分步保存（PUT /profile-setup）：只赋当前页字段，其余 nil；
/// Swift 合成的 Encodable 对 nil 走 encodeIfPresent，不会把未提交页字段覆盖/清空。
struct ProfileSetupSaveReq: Encodable {
    var sex: Int? = nil
    var nickname: String? = nil
    var birthday: String? = nil
    var hiddenAttr: String? = nil
    var roles: [String]? = nil
    var height: Int? = nil
    var weight: Int? = nil
    var careerCode: String? = nil
    var incomeCode: String? = nil
    var interests: [String]? = nil
    var customInterests: [String]? = nil
    var purpose: String? = nil
    var activities: [String]? = nil
    var customActivities: [String]? = nil
    var hometownAreaId: Int? = nil
    var avatar: String? = nil
}

/// 选项下发（GET /profile-options）；全字段宽容解码，票 30/31 复用
struct ProfileOptionsResp: Decodable {
    let version: Int
    let hiddenAttrs: [OptionHiddenAttr]
    let roles: [OptionRole]
    let interestTabs: [OptionInterestTab]
    let careers: [OptionCareerGroup]
    let incomes: [OptionItem]
    let purposes: [OptionItem]
    let activities: [OptionItem]
    let provinces: [OptionProvince]

    private enum CodingKeys: String, CodingKey {
        case version, hiddenAttrs, roles, interestTabs, careers, incomes
        case purposes, activities, provinces
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = (try? c.decodeIfPresent(Int.self, forKey: .version)) ?? 1
        hiddenAttrs = (try? c.decodeIfPresent([OptionHiddenAttr].self, forKey: .hiddenAttrs)) ?? []
        roles = (try? c.decodeIfPresent([OptionRole].self, forKey: .roles)) ?? []
        interestTabs = (try? c.decodeIfPresent([OptionInterestTab].self, forKey: .interestTabs)) ?? []
        careers = (try? c.decodeIfPresent([OptionCareerGroup].self, forKey: .careers)) ?? []
        incomes = (try? c.decodeIfPresent([OptionItem].self, forKey: .incomes)) ?? []
        purposes = (try? c.decodeIfPresent([OptionItem].self, forKey: .purposes)) ?? []
        activities = (try? c.decodeIfPresent([OptionItem].self, forKey: .activities)) ?? []
        provinces = (try? c.decodeIfPresent([OptionProvince].self, forKey: .provinces)) ?? []
    }
}

struct OptionHiddenAttr: Decodable {
    let code: String
    let label: String
    let tip: String?
    let sexScope: [Int]?

    private enum CodingKeys: String, CodingKey {
        case code, label, tip, sexScope
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = (try? c.decodeIfPresent(String.self, forKey: .code)) ?? ""
        label = (try? c.decodeIfPresent(String.self, forKey: .label)) ?? ""
        tip = try? c.decodeIfPresent(String.self, forKey: .tip)
        sexScope = try? c.decodeIfPresent([Int].self, forKey: .sexScope)
    }

    /// 对齐安卓 OptionHiddenAttr.allowedFor：
    /// sexScope nil → 全部；sex 1/2 → scope 为空或包含该性别；
    /// 性别未定 → 仅展示男女通用（scope 同时含 1 和 2）的属性。
    func allowedFor(sex: Int?) -> Bool {
        guard let scope = sexScope else { return true }
        if let s = sex, s == 1 || s == 2 {
            return scope.isEmpty || scope.contains(s)
        }
        return scope.contains(1) && scope.contains(2)
    }
}

struct OptionRole: Decodable {
    let code: String
    let label: String
    let desc: String?

    private enum CodingKeys: String, CodingKey {
        case code, label, desc
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = (try? c.decodeIfPresent(String.self, forKey: .code)) ?? ""
        label = (try? c.decodeIfPresent(String.self, forKey: .label)) ?? ""
        desc = try? c.decodeIfPresent(String.self, forKey: .desc)
    }
}

struct OptionInterestTab: Decodable {
    let code: String
    let label: String
    let items: [OptionItem]

    private enum CodingKeys: String, CodingKey {
        case code, label, items
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = (try? c.decodeIfPresent(String.self, forKey: .code)) ?? ""
        label = (try? c.decodeIfPresent(String.self, forKey: .label)) ?? ""
        items = (try? c.decodeIfPresent([OptionItem].self, forKey: .items)) ?? []
    }
}

struct OptionCareerGroup: Decodable {
    let code: String
    let label: String
    let items: [OptionItem]

    private enum CodingKeys: String, CodingKey {
        case code, label, items
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = (try? c.decodeIfPresent(String.self, forKey: .code)) ?? ""
        label = (try? c.decodeIfPresent(String.self, forKey: .label)) ?? ""
        items = (try? c.decodeIfPresent([OptionItem].self, forKey: .items)) ?? []
    }
}

struct OptionItem: Decodable {
    let code: String
    let label: String

    private enum CodingKeys: String, CodingKey {
        case code, label
    }

    init(code: String, label: String) {
        self.code = code
        self.label = label
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = (try? c.decodeIfPresent(String.self, forKey: .code)) ?? ""
        label = (try? c.decodeIfPresent(String.self, forKey: .label)) ?? ""
    }
}

struct OptionProvince: Decodable {
    let id: Int
    let name: String
    let cities: [OptionItem]

    private enum CodingKeys: String, CodingKey {
        case id, name, cities
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(Int.self, forKey: .id)) ?? 0
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        cities = (try? c.decodeIfPresent([OptionItem].self, forKey: .cities)) ?? []
    }
}

// MARK: - API

enum ProfileSetupAPI {
    /// 门禁状态 + 资料回显
    static func status() async throws -> ProfileSetupResp {
        try await APIClient.shared.get("app-api/member/user/profile-setup")
    }

    /// 分步保存（只提交当前页字段，返回同 status 结构）
    static func save(_ req: ProfileSetupSaveReq) async throws -> ProfileSetupResp {
        try await APIClient.shared.put("app-api/member/user/profile-setup", body: req)
    }

    /// 选项下发（属性/角色/兴趣/职业/收入/目的/活动/省市）
    static func options() async throws -> ProfileOptionsResp {
        try await APIClient.shared.get("app-api/member/user/profile-options")
    }
}

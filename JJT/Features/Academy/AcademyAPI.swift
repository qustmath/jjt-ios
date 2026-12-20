import Foundation

// MARK: - 学园 DTO（对齐后端 AppAcademyController / AcademyAppService 实际返回结构与 Android AcademyApi.kt）

/// 筛选元数据 + 开关；缺省/解码失败一律 fail-close（enabled=false）
struct AcademyFilters: Decodable {
    let enabled: Bool
    let categories: [AcademyCategory]
    let levels: [AcademyLevel]

    private enum CodingKeys: String, CodingKey {
        case enabled, categories, levels
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        enabled = (try? container.decode(Bool.self, forKey: .enabled)) ?? false
        categories = (try? container.decode([AcademyCategory].self, forKey: .categories)) ?? []
        levels = (try? container.decode([AcademyLevel].self, forKey: .levels)) ?? []
    }
}

struct AcademyCategory: Decodable {
    let id: Int64?
    let name: String?
    let code: String?
    let description: String?
    let sort: Int?
    let status: Int?
    let courseCount: Int?
}

struct AcademyLevel: Decodable {
    let id: Int64?
    let name: String?
    let code: String?
    let rank: Int?
    let color: String?
    let sort: Int?
    let status: Int?
}

/// 用户通用结构（老师 / 合作绳模共用，字段平铺对齐 MemberUserRespDTO）
struct AcademyUser: Decodable {
    let id: Int64?
    let nickname: String?
    let avatar: String?
    let avatarFrame: String?
    let avatarFrameScale: Double?
    let levelTier: Int?
    let levelInTier: Int?
    let vipLevel: String?
    let vipLevelColor: String?
    let teacherRole: Int?
    let teacherStatus: Int?
    let teacherBio: String?
    let teacherCity: String?
    let teacherPriceFrom: Int?
}

struct AcademyCourse: Decodable {
    let id: Int64?
    let teacherUserId: Int64?
    let title: String?
    let categoryCode: String?
    let levelRank: Int?
    let coverImage: String?
    let description: String?
    let tags: String?
    let packagePrice: Int?
    let lessonPrice: Int?
    let status: Int?
    let sort: Int?
}

struct AcademyPartnerLink: Decodable {
    let id: Int64?
    let teacherUserId: Int64?
    let partnerUserId: Int64?
    let focus: String?
    let since: String?
    let sessionCount: Int?
    let sort: Int?
}

struct AcademyPartnerItem: Decodable {
    let user: AcademyUser?
    let link: AcademyPartnerLink?
}

struct AcademyTeacherListItem: Decodable {
    let teacher: AcademyUser?
    let courses: [AcademyCourse]?
    let partners: [AcademyPartnerItem]?
    let eventCount: Int?
}

struct AcademyTeacherListResult: Decodable {
    let list: [AcademyTeacherListItem]?
    let total: Int?
}

// MARK: - 票 42/43 共用 DTO（字段对齐 AcademyApi.kt）

struct AcademyLesson: Decodable {
    let id: Int64?
    let courseId: Int64?
    let title: String?
    let sort: Int?
    let duration: String?
    let videoUrl: String?
    let poster: String?
    let isFree: Int?
    let price: Int?
}

struct AcademyLessonItem: Decodable {
    let lesson: AcademyLesson?
    let price: Int?
    let unlocked: Bool?
    let favorited: Bool?
}

struct AcademyCourseItem: Decodable {
    let course: AcademyCourse?
    let lessons: [AcademyLessonItem]?
    let ownedAll: Bool?
    let favorited: Bool?
}

struct AcademyEventLink: Decodable {
    let id: Int64?
    let teacherUserId: Int64?
    let eventId: Int64?
    let sort: Int?
}

/// 组局只读展示结构；eventTime 后端 LocalDateTime 序列化为毫秒时间戳数字，用宽容解码转字符串
struct AcademyGroupEvent: Decodable {
    let id: Int64?
    let title: String?
    let coverImage: String?
    let eventTime: String?
    let location: String?
    let currentCount: Int?
    let participantLimit: Int?
    let rabbitCoinPrice: Int?
    let status: Int?

    private enum CodingKeys: String, CodingKey {
        case id, title, coverImage, eventTime, location, currentCount, participantLimit, rabbitCoinPrice, status
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try? container.decode(Int64.self, forKey: .id)
        title = try? container.decode(String.self, forKey: .title)
        coverImage = try? container.decode(String.self, forKey: .coverImage)
        var time: String?
        if let value = try? container.decodeLenientString(forKey: .eventTime) {
            time = value
        }
        eventTime = time
        location = try? container.decode(String.self, forKey: .location)
        currentCount = try? container.decode(Int.self, forKey: .currentCount)
        participantLimit = try? container.decode(Int.self, forKey: .participantLimit)
        rabbitCoinPrice = try? container.decode(Int.self, forKey: .rabbitCoinPrice)
        status = try? container.decode(Int.self, forKey: .status)
    }
}

struct AcademyEventItem: Decodable {
    let link: AcademyEventLink?
    let event: AcademyGroupEvent?
}

struct AcademyTeacherDetail: Decodable {
    let teacher: AcademyUser?
    let courses: [AcademyCourseItem]?
    let partners: [AcademyPartnerItem]?
    let events: [AcademyEventItem]?
}

struct AcademyCourseDetail: Decodable {
    let course: AcademyCourse?
    let lessons: [AcademyLessonItem]?
    let ownedAll: Bool?
    let favorited: Bool?
    let singleTotal: Int?
    let saving: Int?
}

struct AcademyUnlockRecord: Decodable {
    let id: Int64?
    let userId: Int64?
    let teacherUserId: Int64?
    let courseId: Int64?
    let lessonId: Int64?
    let amount: Int?
    let revenueTeacher: Int64?
    let revenuePlatform: Int64?
}

struct AcademyUnlockItem: Decodable {
    let record: AcademyUnlockRecord?
    let course: AcademyCourse?
}

struct AcademyFavoriteRecord: Decodable {
    let id: Int64?
    let userId: Int64?
    let courseId: Int64?
    let lessonId: Int64?
}

struct AcademyFavoriteItem: Decodable {
    let favorite: AcademyFavoriteRecord?
    let course: AcademyCourse?
}

struct AcademyUnlockReq: Encodable {
    let courseId: Int64
    let lessonId: Int64
    let payPassword: String
}

struct AcademyFavoriteReq: Encodable {
    let courseId: Int64
    let lessonId: Int64
}

// MARK: - API

enum AcademyAPI {

    /// 筛选元数据 + 学园开关
    static func filters() async throws -> AcademyFilters {
        try await APIClient.shared.get("app-api/social/academy/filters")
    }

    /// 学园首页老师列表
    /// 注意：APIClient query 为 [String: String]，列表参数按 Spring 逗号绑定约定拼接
    static func teacherList(
        keyword: String?,
        categoryCodes: [String],
        levelRanks: [Int],
        pageNo: Int,
        pageSize: Int
    ) async throws -> AcademyTeacherListResult {
        var query: [String: String] = [
            "pageNo": String(pageNo),
            "pageSize": String(pageSize)
        ]
        if let keyword {
            let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                query["keyword"] = trimmed
            }
        }
        if !categoryCodes.isEmpty {
            query["categoryCodes"] = categoryCodes.joined(separator: ",")
        }
        if !levelRanks.isEmpty {
            query["levelRanks"] = levelRanks.map { String($0) }.joined(separator: ",")
        }
        return try await APIClient.shared.get("app-api/social/academy/teacher/list", query: query)
    }

    /// 教室页聚合：老师资料 + 课程分类（含视频/解锁/收藏态）+ 合作绳模 + 合作约场
    /// 路径与 Android `AcademyApi.teacherDetail` 一致；业务错误（如 ACADEMY_DISABLED / ACADEMY_TEACHER_NOT_EXISTS）原样抛出由 VM 展示服务端文案
    static func teacherDetail(teacherUserId: Int64) async throws -> AcademyTeacherDetail {
        try await APIClient.shared.get("app-api/social/academy/teacher/\(teacherUserId)")
    }

    // MARK: - 课程播放 / 付费解锁 / 收藏（票 43）

    /// 课程详情（播放页）：服务端已把整套已购合成进每个 lesson.unlocked，并算好 price / singleTotal / saving，客户端只渲染
    /// 业务错误（课程不存在/未购买且已下架等）原样抛出由 VM 展示服务端文案
    static func courseDetail(courseId: Int64) async throws -> AcademyCourseDetail {
        try await APIClient.shared.get("app-api/social/academy/course/\(courseId)")
    }

    /// 解锁课程内容：lessonId=0 整套、>0 单视频；扣兔币并给老师 50% 分账（服务端单事务）
    /// 失败抛业务错误（支付密码错误/未设置/已解锁/无需付费/余额不足），交给 PayPasswordGuard 弹窗内展示服务端文案
    static func unlock(courseId: Int64, lessonId: Int64, payPassword: String) async throws -> Bool {
        try await APIClient.shared.post(
            "app-api/social/academy/unlock",
            body: AcademyUnlockReq(courseId: courseId, lessonId: lessonId, payPassword: payPassword)
        )
    }

    /// 收藏 / 取消收藏（幂等 toggle，后端原位复活语义）
    /// 返回 true=已收藏，false=已取消收藏
    static func toggleFavorite(courseId: Int64, lessonId: Int64) async throws -> Bool {
        try await APIClient.shared.post(
            "app-api/social/academy/favorite",
            body: AcademyFavoriteReq(courseId: courseId, lessonId: lessonId)
        )
    }

    /// 批量查收藏态：返回集合中 0 表示整套课程收藏，>0 表示对应 lessonId 收藏
    static func checkFavorited(courseId: Int64, lessonIds: [Int64]? = nil) async throws -> Set<Int64> {
        var query: [String: String] = ["courseId": String(courseId)]
        if let lessonIds, !lessonIds.isEmpty {
            query["lessonIds"] = lessonIds.map { String($0) }.joined(separator: ",")
        }
        let list: [Int64] = try await APIClient.shared.get("app-api/social/academy/favorite/check", query: query)
        return Set(list)
    }

    /// 我的收藏（kind=all|category|lesson；category 为 lessonId==0 的课程分类收藏，lesson 为 lessonId>0 的单视频收藏）
    static func favoriteList(kind: String = "all") async throws -> [AcademyFavoriteItem] {
        try await APIClient.shared.get("app-api/social/academy/favorite/list", query: ["kind": kind])
    }

    /// 我的已购：后端联表带出课程标题/封面，含下架课程（保留已购用户回看）
    static func unlockList(courseId: Int64? = nil) async throws -> [AcademyUnlockItem] {
        var query: [String: String]?
        if let courseId {
            query = ["courseId": String(courseId)]
        } else {
            query = nil
        }
        return try await APIClient.shared.get("app-api/social/academy/unlock/list", query: query)
    }
}

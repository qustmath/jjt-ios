import Foundation

// MARK: - 心软的神（心愿）常量（对齐安卓 WishConst / 后端契约）

enum WishConst {
    static let pageSize = 5
    static let myPageSize = 20
    static let optionPageSize = 20
    static let noteMaxLength = 80

    static let statusOpen = 0
    static let statusCompleted = 1
    static let statusCancelled = 2

    static let deliveryExpress = 1
    static let deliveryPickUp = 2

    static let productTypeVirtual = 1
}

// MARK: - 模型（对齐安卓 AppWishRespVO / WishCreateReq / WishUpdateReq / WishOptionItem）

/// 心愿响应（AppWishRespVO）：全部字段宽容解码，priceFen 缺省按 0，createTime 兼容字符串/毫秒时间戳
struct WishInfo: Decodable, Identifiable {
    let id: Int64
    let ownerUserId: Int64?
    let ownerNickname: String?
    let ownerAvatar: String?
    let ownerCity: String?
    let spuId: Int64?
    let skuId: Int64?
    let productName: String?
    let skuSpecText: String?
    let picUrl: String?
    let priceFen: Int
    let requiredRabbitCoin: Int?
    let deliveryType: Int?
    let receiverName: String?
    let receiverMobile: String?
    let receiverAreaId: Int?
    let receiverAreaName: String?
    let receiverDetailAddress: String?
    let pickUpStoreId: Int64?
    let pickUpStoreName: String?
    let note: String?
    let status: Int
    let completedByUserId: Int64?
    let completedAt: String?
    let orderId: Int64?
    let productAvailable: Bool?
    let createTime: String?

    private enum CodingKeys: String, CodingKey {
        case id, ownerUserId, ownerNickname, ownerAvatar, ownerCity
        case spuId, skuId, productName, skuSpecText, picUrl, priceFen, requiredRabbitCoin
        case deliveryType, receiverName, receiverMobile, receiverAreaId, receiverAreaName, receiverDetailAddress
        case pickUpStoreId, pickUpStoreName, note, status, completedByUserId, completedAt, orderId
        case productAvailable, createTime
    }

    /// 完整构造（用于完成接口成功后详情查询失败时的服务端确认兜底，不本地伪造）
    init(
        id: Int64,
        ownerUserId: Int64?,
        ownerNickname: String?,
        ownerAvatar: String?,
        ownerCity: String?,
        spuId: Int64?,
        skuId: Int64?,
        productName: String?,
        skuSpecText: String?,
        picUrl: String?,
        priceFen: Int,
        requiredRabbitCoin: Int?,
        deliveryType: Int?,
        receiverName: String?,
        receiverMobile: String?,
        receiverAreaId: Int?,
        receiverAreaName: String?,
        receiverDetailAddress: String?,
        pickUpStoreId: Int64?,
        pickUpStoreName: String?,
        note: String?,
        status: Int,
        completedByUserId: Int64?,
        completedAt: String?,
        orderId: Int64?,
        productAvailable: Bool?,
        createTime: String?
    ) {
        self.id = id
        self.ownerUserId = ownerUserId
        self.ownerNickname = ownerNickname
        self.ownerAvatar = ownerAvatar
        self.ownerCity = ownerCity
        self.spuId = spuId
        self.skuId = skuId
        self.productName = productName
        self.skuSpecText = skuSpecText
        self.picUrl = picUrl
        self.priceFen = priceFen
        self.requiredRabbitCoin = requiredRabbitCoin
        self.deliveryType = deliveryType
        self.receiverName = receiverName
        self.receiverMobile = receiverMobile
        self.receiverAreaId = receiverAreaId
        self.receiverAreaName = receiverAreaName
        self.receiverDetailAddress = receiverDetailAddress
        self.pickUpStoreId = pickUpStoreId
        self.pickUpStoreName = pickUpStoreName
        self.note = note
        self.status = status
        self.completedByUserId = completedByUserId
        self.completedAt = completedAt
        self.orderId = orderId
        self.productAvailable = productAvailable
        self.createTime = createTime
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(Int64.self, forKey: .id) ?? 0
        ownerUserId = try c.decodeIfPresent(Int64.self, forKey: .ownerUserId)
        ownerNickname = try c.decodeIfPresent(String.self, forKey: .ownerNickname)
        ownerAvatar = try c.decodeIfPresent(String.self, forKey: .ownerAvatar)
        ownerCity = try c.decodeIfPresent(String.self, forKey: .ownerCity)
        spuId = try c.decodeIfPresent(Int64.self, forKey: .spuId)
        skuId = try c.decodeIfPresent(Int64.self, forKey: .skuId)
        productName = try c.decodeIfPresent(String.self, forKey: .productName)
        skuSpecText = try c.decodeIfPresent(String.self, forKey: .skuSpecText)
        picUrl = try c.decodeIfPresent(String.self, forKey: .picUrl)
        priceFen = try c.decodeIfPresent(Int.self, forKey: .priceFen) ?? 0
        requiredRabbitCoin = try c.decodeIfPresent(Int.self, forKey: .requiredRabbitCoin)
        deliveryType = try c.decodeIfPresent(Int.self, forKey: .deliveryType)
        receiverName = try c.decodeIfPresent(String.self, forKey: .receiverName)
        receiverMobile = try c.decodeIfPresent(String.self, forKey: .receiverMobile)
        receiverAreaId = try c.decodeIfPresent(Int.self, forKey: .receiverAreaId)
        receiverAreaName = try c.decodeIfPresent(String.self, forKey: .receiverAreaName)
        receiverDetailAddress = try c.decodeIfPresent(String.self, forKey: .receiverDetailAddress)
        pickUpStoreId = try c.decodeIfPresent(Int64.self, forKey: .pickUpStoreId)
        pickUpStoreName = try c.decodeIfPresent(String.self, forKey: .pickUpStoreName)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        status = try c.decodeIfPresent(Int.self, forKey: .status) ?? WishConst.statusOpen
        completedByUserId = try c.decodeIfPresent(Int64.self, forKey: .completedByUserId)
        completedAt = try c.decodeLenientString(forKey: .completedAt)
        orderId = try c.decodeIfPresent(Int64.self, forKey: .orderId)
        productAvailable = try c.decodeIfPresent(Bool.self, forKey: .productAvailable)
        createTime = try c.decodeLenientString(forKey: .createTime)
    }
}

extension WishInfo {
    /// 完成接口成功后详情查询失败的服务端确认兜底：
    /// 状态/订单/完成人/完成时间/所需兔币来自 complete 响应 + 旧详情，不本地凭空伪造。
    func applyingServerConfirmedCompletion(_ response: WishCompleteResp) -> WishInfo {
        WishInfo(
            id: id,
            ownerUserId: response.ownerUserId ?? ownerUserId,
            ownerNickname: ownerNickname,
            ownerAvatar: ownerAvatar,
            ownerCity: ownerCity,
            spuId: spuId,
            skuId: skuId,
            productName: productName,
            skuSpecText: skuSpecText,
            picUrl: picUrl,
            priceFen: priceFen,
            requiredRabbitCoin: response.requiredRabbitCoin ?? requiredRabbitCoin,
            deliveryType: deliveryType,
            receiverName: receiverName,
            receiverMobile: receiverMobile,
            receiverAreaId: receiverAreaId,
            receiverAreaName: receiverAreaName,
            receiverDetailAddress: receiverDetailAddress,
            pickUpStoreId: pickUpStoreId,
            pickUpStoreName: pickUpStoreName,
            note: note,
            status: WishConst.statusCompleted,
            completedByUserId: response.completedByUserId ?? completedByUserId,
            completedAt: response.completedAt ?? completedAt,
            orderId: response.orderId ?? orderId,
            productAvailable: productAvailable,
            createTime: createTime
        )
    }
}

/// 完成心愿响应（AppWishCompleteRespVO）：可选宽容解码，完成/扣款状态全部以服务端为准
struct WishCompleteResp: Decodable {
    let wishId: Int64?
    let orderId: Int64?
    let orderNo: String?
    let ownerUserId: Int64?
    let requiredRabbitCoin: Int?
    let completedAt: String?
    let completedByUserId: Int64?

    private enum CodingKeys: String, CodingKey {
        case wishId, orderId, orderNo, ownerUserId, requiredRabbitCoin, completedAt, completedByUserId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        wishId = try c.decodeIfPresent(Int64.self, forKey: .wishId)
        orderId = try c.decodeIfPresent(Int64.self, forKey: .orderId)
        orderNo = try c.decodeIfPresent(String.self, forKey: .orderNo)
        ownerUserId = try c.decodeIfPresent(Int64.self, forKey: .ownerUserId)
        requiredRabbitCoin = try c.decodeIfPresent(Int.self, forKey: .requiredRabbitCoin)
        completedAt = try c.decodeLenientString(forKey: .completedAt)
        completedByUserId = try c.decodeIfPresent(Int64.self, forKey: .completedByUserId)
    }
}

/// 发起心愿请求（快递不传 pickUpStoreId；Swift 合成 Encodable 对 nil 走 encodeIfPresent）
struct WishCreateReq: Encodable {
    let spuId: Int64
    let skuId: Int64
    let deliveryType: Int
    let pickUpStoreId: Int64?
    let note: String
}

/// 编辑心愿请求（创建字段 + id）
struct WishUpdateReq: Encodable {
    let id: Int64
    let spuId: Int64
    let skuId: Int64
    let deliveryType: Int
    let pickUpStoreId: Int64?
    let note: String
}

/// 心愿可选商品项（AppProductSpuWishOptionRespVO）
struct WishOptionItem: Decodable, Identifiable {
    let id: Int64
    let name: String?
    let picUrl: String?
    let price: Int?
    let deliveryTypes: [Int]?
    let productType: Int?
    /// 服务端契约未下发时缺省 nil；若后续下发则用于前端防御性过滤失效商品
    let productAvailable: Bool?

    private enum CodingKeys: String, CodingKey {
        case id, name, picUrl, price, deliveryTypes, productType, productAvailable
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(Int64.self, forKey: .id) ?? 0
        name = try c.decodeIfPresent(String.self, forKey: .name)
        picUrl = try c.decodeIfPresent(String.self, forKey: .picUrl)
        price = try c.decodeIfPresent(Int.self, forKey: .price)
        deliveryTypes = try c.decodeIfPresent([Int].self, forKey: .deliveryTypes)
        productType = try c.decodeIfPresent(Int.self, forKey: .productType)
        productAvailable = try c.decodeIfPresent(Bool.self, forKey: .productAvailable)
    }
}

// MARK: - 心愿 API（路径与安卓 WishApi / WishOptionApi 一致）

enum WishAPI {

    /// 公开心愿墙（open + completed，按创建时间倒序）
    static func page(pageNo: Int, pageSize: Int = WishConst.pageSize) async throws -> PageResult<WishInfo> {
        try await APIClient.shared.get(
            "app-api/trade/wish/page",
            query: ["pageNo": "\(pageNo)", "pageSize": "\(pageSize)"]
        )
    }

    /// 我的心愿（本人 open + completed）
    static func my(pageNo: Int, pageSize: Int = WishConst.myPageSize) async throws -> PageResult<WishInfo> {
        try await APIClient.shared.get(
            "app-api/trade/wish/my",
            query: ["pageNo": "\(pageNo)", "pageSize": "\(pageSize)"]
        )
    }

    /// 心愿详情（已删除/已取消返回业务错误）
    static func get(id: Int64) async throws -> WishInfo {
        try await APIClient.shared.get(
            "app-api/trade/wish/get",
            query: ["id": "\(id)"]
        )
    }

    /// 聊天「＋→心愿」选择器：当前登录用户本人 open 且商品有效心愿（无参）
    static func openList() async throws -> [WishInfo] {
        try await APIClient.shared.get("app-api/trade/wish/open-list")
    }

    /// 发起心愿（快递地址由服务端取发起人默认地址，不传地址 id）
    static func create(_ req: WishCreateReq) async throws -> Int64 {
        try await APIClient.shared.post("app-api/trade/wish/create", body: req)
    }

    /// 编辑心愿（仅本人且 open）
    static func update(_ req: WishUpdateReq) async throws -> Bool {
        try await APIClient.shared.put("app-api/trade/wish/update", body: req)
    }

    /// 取消心愿（仅本人且 open，释放名额）
    static func cancel(id: Int64) async throws -> Bool {
        try await APIClient.shared.post(
            "app-api/trade/wish/cancel",
            query: ["id": "\(id)"]
        )
    }

    /// 删除心愿（仅本人，软删并释放名额）
    static func delete(id: Int64) async throws -> Bool {
        try await APIClient.shared.delete(
            "app-api/trade/wish/delete",
            query: ["id": "\(id)"]
        )
    }

    /// 完成心愿（仅非本人 B 对 open 心愿；成功同事务生成正式心愿订单并扣 B 兔币；幂等）
    static func complete(id: Int64) async throws -> WishCompleteResp {
        try await APIClient.shared.post(
            "app-api/trade/wish/complete",
            query: ["id": "\(id)"]
        )
    }

    /// 心愿可选商品（全部上架商品，含 only_radish / 组局商品）
    static func wishOptions(
        keyword: String?,
        pageNo: Int = 1,
        pageSize: Int = WishConst.optionPageSize
    ) async throws -> PageResult<WishOptionItem> {
        var query: [String: String] = [
            "pageNo": "\(pageNo)",
            "pageSize": "\(pageSize)"
        ]
        if let keyword {
            let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { query["keyword"] = trimmed }
        }
        return try await APIClient.shared.get("app-api/product/spu/wish-options", query: query)
    }

    /// 自提门店列表（复用既有解析模型 PickUpStore，按商品 pickUpStoreIds 过滤在客户端完成）
    static func pickUpStoreList() async throws -> [PickUpStore] {
        try await APIClient.shared.get("app-api/trade/delivery/pick-up-store/list")
    }
}

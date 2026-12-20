import Foundation

// MARK: - 商城模型（对齐安卓 MallApi.kt；价格统一是「分」）

struct SpuListItem: Decodable, Identifiable {
    let id: Int64
    let name: String?
    let introduction: String?
    let categoryId: Int64?
    let picUrl: String?
    let sliderPicUrls: [String]?
    let specType: Bool?
    let price: Int?           // 分
    let marketPrice: Int?     // 分
    let stock: Int?
    let salesCount: Int?
    let deliveryTypes: [Int]?
    let productType: Int?     // 0实物 1虚拟
    // 组局券字段（V2 选品过滤）
    let groupEventEnabled: Bool?
    let groupEventStoreScope: Int?
    let groupEventStoreIds: [Int64]?
}

/// 商品分页 v2 列表项（对齐安卓 `MallApi.kt` 的 SpuV2ListItem / AppProductSpuV2RespVO）
struct SpuV2ListItem: Decodable, Identifiable {
    let id: Int64
    let name: String?
    let introduction: String?
    let categoryId: Int64?
    let categoryName: String?
    let picUrl: String?
    let sliderPicUrls: [String]?
    let productType: Int?             // 0实物 1虚拟
    let radishCoinDeductMaxRate: Int?
    let specType: Bool?
    let price: Int?                   // 分（萝贝池=所需萝贝数）
    let marketPrice: Int?             // 分
    let stock: Int?
    let salesCount: Int?              // 已含虚拟销量的总销量
    let deliveryTypes: [Int]?         // 1快递发货(邮寄) 2用户自提(自提)
    let pickUpStoreIds: [Int64]?
    let groupEventEnabled: Bool?
    let groupEventStoreScope: Int?
    let groupEventStoreIds: [Int64]?
    let onlyRadish: Bool?
    let radishLimited: Bool?
    let hasCoupon: Bool?
    let createTime: String?           // LocalDateTime 宽容解码（字符串或毫秒时间戳）

    private enum CodingKeys: String, CodingKey {
        case id, name, introduction, categoryId, categoryName, picUrl, sliderPicUrls
        case productType, radishCoinDeductMaxRate, specType, price, marketPrice
        case stock, salesCount, deliveryTypes, pickUpStoreIds
        case groupEventEnabled, groupEventStoreScope, groupEventStoreIds
        case onlyRadish, radishLimited, hasCoupon, createTime
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int64.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        introduction = try c.decodeIfPresent(String.self, forKey: .introduction)
        categoryId = try c.decodeIfPresent(Int64.self, forKey: .categoryId)
        categoryName = try c.decodeIfPresent(String.self, forKey: .categoryName)
        picUrl = try c.decodeIfPresent(String.self, forKey: .picUrl)
        sliderPicUrls = try c.decodeIfPresent([String].self, forKey: .sliderPicUrls)
        productType = try c.decodeIfPresent(Int.self, forKey: .productType)
        radishCoinDeductMaxRate = try c.decodeIfPresent(Int.self, forKey: .radishCoinDeductMaxRate)
        specType = try c.decodeIfPresent(Bool.self, forKey: .specType)
        price = try c.decodeIfPresent(Int.self, forKey: .price)
        marketPrice = try c.decodeIfPresent(Int.self, forKey: .marketPrice)
        stock = try c.decodeIfPresent(Int.self, forKey: .stock)
        salesCount = try c.decodeIfPresent(Int.self, forKey: .salesCount)
        deliveryTypes = try c.decodeIfPresent([Int].self, forKey: .deliveryTypes)
        pickUpStoreIds = try c.decodeIfPresent([Int64].self, forKey: .pickUpStoreIds)
        groupEventEnabled = try c.decodeIfPresent(Bool.self, forKey: .groupEventEnabled)
        groupEventStoreScope = try c.decodeIfPresent(Int.self, forKey: .groupEventStoreScope)
        groupEventStoreIds = try c.decodeIfPresent([Int64].self, forKey: .groupEventStoreIds)
        onlyRadish = try c.decodeIfPresent(Bool.self, forKey: .onlyRadish)
        radishLimited = try c.decodeIfPresent(Bool.self, forKey: .radishLimited)
        hasCoupon = try c.decodeIfPresent(Bool.self, forKey: .hasCoupon)
        createTime = try c.decodeLenientString(forKey: .createTime)
    }
}

/// 商城首页全局搜索分组响应（三组不混池）
struct MallSearchResp: Decodable {
    let online: [SpuV2ListItem]?
    let party: [SpuV2ListItem]?
    let radish: [SpuV2ListItem]?
}

struct SkuProperty: Decodable {
    let propertyId: Int64?
    let propertyName: String?
    let valueId: Int64?
    let valueName: String?
}

struct SpuDetailSku: Decodable, Identifiable {
    let id: Int64
    let properties: [SkuProperty]?
    let price: Int?
    let marketPrice: Int?
    let vipPrice: Int?
    let picUrl: String?
    let stock: Int?
}

struct SpuDetail: Decodable {
    let id: Int64
    let name: String?
    let introduction: String?
    let description: String?  // HTML
    let categoryId: Int64?
    let picUrl: String?
    let sliderPicUrls: [String]?
    let specType: Bool?
    let price: Int?
    let marketPrice: Int?
    let stock: Int?
    let skus: [SpuDetailSku]?
    let salesCount: Int?
    let deliveryTypes: [Int]?
    let pickUpStoreIds: [Int64]?
    let productType: Int?
    let radishCoinDeductMaxRate: Int?
}

struct MallCategory: Decodable, Identifiable {
    let id: Int64
    let parentId: Int64?
    let name: String?
    let picUrl: String?
}

struct CartAddReq: Encodable {
    let skuId: Int64
    let count: Int
}

// MARK: - 商城 API

enum MallAPI {

    /// 商品分页（sortField: price/salesCount）
    static func spuPage(pageNo: Int, pageSize: Int = 10, categoryId: Int64? = nil, keyword: String? = nil, sortField: String? = nil, sortAsc: Bool? = nil) async throws -> PageResult<SpuListItem> {
        var query = ["pageNo": "\(pageNo)", "pageSize": "\(pageSize)"]
        if let categoryId { query["categoryId"] = "\(categoryId)" }
        if let keyword, !keyword.isEmpty { query["keyword"] = keyword }
        if let sortField { query["sortField"] = sortField }
        if let sortAsc { query["sortAsc"] = "\(sortAsc)" }
        return try await APIClient.shared.get("app-api/product/spu/page", query: query)
    }

    /// 商品分页 v2（三池 online / party / radish；筛选/排序/有券；只传非 nil query）
    static func spuPageV2(
        pool: String,
        pageNo: Int = 1,
        pageSize: Int = 10,
        keyword: String? = nil,
        minPrice: Int? = nil,
        maxPrice: Int? = nil,
        hasCoupon: Bool? = nil,
        radishDeduct: Bool? = nil,
        inStock: Bool? = nil,
        radishLimited: Bool? = nil,
        deliveryType: Int? = nil,
        sortField: String? = nil,
        sortAsc: Bool? = nil
    ) async throws -> PageResult<SpuV2ListItem> {
        var query: [String: String] = ["pool": pool, "pageNo": "\(pageNo)", "pageSize": "\(pageSize)"]
        if let keyword { query["keyword"] = keyword }
        if let minPrice { query["minPrice"] = "\(minPrice)" }
        if let maxPrice { query["maxPrice"] = "\(maxPrice)" }
        if let hasCoupon { query["hasCoupon"] = "\(hasCoupon)" }
        if let radishDeduct { query["radishDeduct"] = "\(radishDeduct)" }
        if let inStock { query["inStock"] = "\(inStock)" }
        if let radishLimited { query["radishLimited"] = "\(radishLimited)" }
        if let deliveryType { query["deliveryType"] = "\(deliveryType)" }
        if let sortField { query["sortField"] = sortField }
        if let sortAsc { query["sortAsc"] = "\(sortAsc)" }
        return try await APIClient.shared.get("app-api/product/spu/page/v2", query: query)
    }

    /// 商城首页全局搜索（三组：线上商品 / 门店套餐券 / 萝贝商品）
    static func mallSearch(keyword: String) async throws -> MallSearchResp {
        try await APIClient.shared.get("app-api/product/spu/mall-search", query: ["keyword": keyword])
    }

    static func spuDetail(id: Int64) async throws -> SpuDetail {
        try await APIClient.shared.get("app-api/product/spu/get-detail", query: ["id": "\(id)"])
    }

    /// 批量获得商品 SPU 列表（已购券门店白名单校验用，对齐安卓 spuListByIds）
    static func spuListByIds(_ ids: [Int64]) async throws -> [SpuListItem] {
        guard !ids.isEmpty else { return [] }
        return try await APIClient.shared.get(
            "app-api/product/spu/list-by-ids",
            query: ["ids": ids.map { String($0) }.joined(separator: ",")]
        )
    }

    static func categoryList() async throws -> [MallCategory] {
        try await APIClient.shared.get("app-api/product/category/list")
    }

    /// 加购物车
    static func cartAdd(skuId: Int64, count: Int) async throws -> Bool {
        try await APIClient.shared.post("app-api/trade/cart/add", body: CartAddReq(skuId: skuId, count: count))
    }

    /// 购物车数量（角标）
    static func cartCount() async throws -> Int {
        try await APIClient.shared.get("app-api/trade/cart/get-count")
    }
}

// MARK: - 工具

/// 分 → 元字符串（对齐安卓 fenToYuan）
func fenToYuan(_ fen: Int?) -> String {
    let f = fen ?? 0
    if f % 100 == 0 { return "\(f / 100)" }
    return String(format: "%.2f", Double(f) / 100).replacingOccurrences(of: #"0+$"#, with: "", options: .regularExpression).replacingOccurrences(of: #"\.$"#, with: "", options: .regularExpression)
}

/// 萝贝价展示：整数千分位（1 分 = 1 萝贝，不做除法/汇率换算；例 12345 → "12,345"）。
/// 对齐安卓 `RadishExchangeLogic.kt` 的 `formatRadishPrice`，供票 24 复用。
func formatRadishPrice(_ price: Int?) -> String {
    let value = price ?? 0
    let digits = String(value.magnitude)
    var result = ""
    for (index, ch) in digits.enumerated() {
        if index > 0, (digits.count - index) % 3 == 0 {
            result.append(",")
        }
        result.append(ch)
    }
    return value < 0 ? "-\(result)" : result
}

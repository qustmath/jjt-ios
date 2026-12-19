import SwiftUI
import PhotosUI
import UIKit

// MARK: - 日期工具（与后端 @JsonFormat "yyyy-MM-dd HH:mm" 对齐）

enum PartyDateTime {
    private static func parser(_ pattern: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = pattern
        return f
    }

    static func parse(_ raw: String) -> Date? {
        guard !raw.isEmpty else { return nil }
        for pattern in ["yyyy-MM-dd HH:mm", "yyyy-MM-dd HH:mm:ss"] {
            let text = String(raw.prefix(pattern.count))
            guard text.count == pattern.count else { continue }
            if let date = parser(pattern).date(from: text) { return date }
        }
        return nil
    }

    static func format(_ date: Date) -> String {
        parser("yyyy-MM-dd HH:mm").string(from: date)
    }

    static func isOver30Days(_ raw: String, now: Date = Date()) -> Bool {
        guard let date = parse(raw) else { return false }
        return date.timeIntervalSince(now.addingTimeInterval(30 * 24 * 3600)) > 0
    }
}

// MARK: - 券模型（对齐安卓 VoucherPick / CatalogItem / BoughtVoucherItem）

struct VoucherPick: Identifiable, Equatable {
    let key: String
    let source: String          // catalog / bought
    let spuId: Int64?
    let orderId: Int64?
    let title: String
    let cover: String?
    let unitAmount: Int         // 兔币
    var quantity: Int = 1

    var amount: Int { unitAmount * quantity }
    var id: String { key }
}

struct CatalogItem: Identifiable {
    let spuId: Int64
    let title: String
    let cover: String?
    let price: Int              // 兔币
    let stock: Int?

    var id: Int64 { spuId }
}

struct BoughtVoucherItem: Identifiable {
    let orderId: Int64
    let title: String
    let cover: String?
    let amount: Int             // 兔币
    let lockEventId: Int64?

    var id: Int64 { orderId }
}

// MARK: - ViewModel（对齐安卓 CreateGroupEventV2ViewModel）

@MainActor
final class CreateGroupEventV2ViewModel: ObservableObject {

    @Published var draftId: Int64?
    @Published var resubmitId: Int64?
    @Published var mode = 1                       // 1 金主局 2 AA
    @Published var title = ""
    @Published var coverUrl: String?
    @Published var coverUploading = false
    @Published var cityCode: Int?
    @Published var cityName = ""
    @Published var cityOptions: [EventCityInfo] = []
    @Published var storeId: Int64?
    @Published var storeName = ""
    @Published var storeMallPickupId: Int64?
    @Published var storeOptions: [StoreOption] = []
    @Published var eventTime = ""
    @Published var recruitDeadline = ""
    @Published var participantLimit = "6"
    @Published var depositRatio = 15
    @Published var approvalMode = false
    @Published var remark = ""
    @Published var description = ""
    @Published var vouchers: [VoucherPick] = []
    @Published var catalog: [CatalogItem] = []
    @Published var catalogLoading = false
    @Published var bought: [BoughtVoucherItem] = []
    @Published var boughtLoading = false
    @Published var voucherSheetVisible = false
    @Published var voucherTab = 1                 // 1 购买（默认） / 0 已购套餐券
    @Published var loadingDraft = false
    @Published var submitting = false
    @Published var saved = false
    @Published var error: String?
    @Published var showError = false

    /// 保存/发布/重审成功后的局 id（供页面回调使用）
    var savedEventId: Int64?

    private var didSetup = false

    var totalAmount: Int { vouchers.reduce(0) { $0 + $1.amount } }
    var deductedAmount: Int { vouchers.filter { $0.source == "bought" }.reduce(0) { $0 + $1.amount } }
    var cashAmount: Int { max(totalAmount - deductedAmount, 0) }
    var limit: Int { Int(participantLimit) ?? 0 }
    var aaShare: Int {
        guard limit >= 2 else { return 0 }
        return Int(ceil(Double(cashAmount) / Double(limit)))
    }
    var deposit: Int {
        max(10, Int(ceil(Double(totalAmount) * Double(depositRatio) / 100.0)))
    }
    var isEventTimeOver30Days: Bool { PartyDateTime.isOver30Days(eventTime) }
    var isRecruitDeadlineOver30Days: Bool { PartyDateTime.isOver30Days(recruitDeadline) }

    // MARK: - 初始化 / 草稿回显

    func setup(draftId: Int64?, resubmitId: Int64?) {
        guard !didSetup else { return }
        didSetup = true
        Task { await self.loadCities() }
        if let draftId {
            self.draftId = draftId
            loadExisting(draftId)
        }
        if let resubmitId {
            self.resubmitId = resubmitId
            loadExisting(resubmitId)
        }
    }

    private func loadCities() async {
        do {
            let raw = try await SocialAPI.eventCities()
            // 地点去重：城市编码唯一（服务端可能按门店返回重复城市行）
            var seen = Set<Int>()
            var result: [EventCityInfo] = []
            for city in raw {
                let name = city.cityName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty, seen.insert(city.cityCode).inserted else { continue }
                result.append(city)
            }
            cityOptions = result
        } catch {
            // 城市加载失败不打断页面（与安卓一致静默）
        }
    }

    private func loadExisting(_ id: Int64) {
        loadingDraft = true
        Task {
            do {
                let detail = try await GroupEventAPI.v2Detail(id: id)
                let allVouchers = detail.vouchers ?? []

                let catalogPicks: [VoucherPick] = allVouchers
                    .filter { ($0.source ?? 1) != 2 }
                    .map { v in
                        let keyPart: String
                        if let vid = v.id {
                            keyPart = String(vid)
                        } else if let spu = v.spuId {
                            keyPart = String(spu)
                        } else {
                            keyPart = v.title ?? "套餐券"
                        }
                        return VoucherPick(
                            key: "c:\(keyPart)",
                            source: "catalog",
                            spuId: v.spuId,
                            orderId: nil,
                            title: v.title ?? "套餐券",
                            cover: v.cover,
                            unitAmount: v.price ?? 0,
                            quantity: v.quantity ?? 1
                        )
                    }

                // 已购券按整单聚合（服务端快照按订单项拆行，不能逐行当独立券）
                let boughtRows = allVouchers.filter { $0.source == 2 }
                var orderKeys: [Int64?] = []
                var grouped: [Int64?: [GroupEventVoucherInfo]] = [:]
                for row in boughtRows {
                    if grouped[row.mallOrderId] == nil {
                        orderKeys.append(row.mallOrderId)
                    }
                    grouped[row.mallOrderId, default: []].append(row)
                }
                let boughtPicks: [VoucherPick] = orderKeys.compactMap { orderId in
                    guard let rows = grouped[orderId], let first = rows.first else { return nil }
                    let amount = rows.reduce(0) { $0 + ($1.price ?? 0) * ($1.quantity ?? 1) }
                    return VoucherPick(
                        key: "b:\(orderId.map { String($0) } ?? "0")",
                        source: "bought",
                        spuId: nil,
                        orderId: orderId,
                        title: first.title ?? "已购套餐券",
                        cover: first.cover,
                        unitAmount: amount,
                        quantity: 1
                    )
                }

                self.mode = detail.mode ?? 1
                self.title = detail.title ?? ""
                self.coverUrl = detail.coverImage
                self.cityCode = detail.cityCode
                self.cityName = detail.location ?? ""
                self.storeId = detail.storeId
                self.storeName = detail.storeName ?? ""
                self.eventTime = detail.eventTime ?? ""
                self.recruitDeadline = detail.recruitDeadline ?? ""
                self.participantLimit = String(detail.participantLimit ?? 6)
                self.depositRatio = detail.depositRatio ?? 15
                self.approvalMode = detail.approvalMode == 1
                self.remark = detail.remark ?? ""
                self.description = detail.description ?? ""
                self.vouchers = catalogPicks + boughtPicks
                self.loadingDraft = false
                if let code = detail.cityCode {
                    await self.loadStores(code)
                }
            } catch {
                self.loadingDraft = false
                self.error = error.localizedDescription
                self.showError = true
            }
        }
    }

    // MARK: - 字段 setter（长度限制对齐安卓）

    func setMode(_ value: Int) { mode = value }
    func setTitle(_ value: String) { title = String(value.prefix(64)) }
    func setLimit(_ value: String) { participantLimit = String(value.filter(\.isNumber).prefix(2)) }
    func setDepositRatio(_ value: Int) { depositRatio = value }
    func setApproval(_ value: Bool) { approvalMode = value }
    func setRemark(_ value: String) { remark = String(value.prefix(120)) }
    func setDescription(_ value: String) { description = String(value.prefix(1000)) }
    func setEventTime(_ value: String) { eventTime = value }
    func setRecruitDeadline(_ value: String) { recruitDeadline = value }

    // MARK: - 城市 / 门店

    func chooseCity(code: Int, name: String) {
        cityCode = code
        cityName = name
        storeId = nil
        storeName = ""
        storeMallPickupId = nil
        storeOptions = []
        catalog = []
        bought = []
        Task { await self.loadStores(code) }
    }

    private func loadStores(_ cityCode: Int) async {
        do {
            let raw = try await GroupEventAPI.storesByCity(cityCode)
            // 地点去重：门店 id 唯一，同名同地址的重复行只保留一条
            var seenIds = Set<Int64>()
            var seenKeys = Set<String>()
            var result: [StoreOption] = []
            for store in raw {
                let name = store.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty, seenIds.insert(store.id).inserted else { continue }
                let key = name + "|" + (store.detailAddress ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard seenKeys.insert(key).inserted else { continue }
                result.append(store)
            }
            guard self.cityCode == cityCode else { return }
            storeOptions = result
            if let sid = storeId, let match = result.first(where: { $0.id == sid }) {
                storeMallPickupId = match.mallPickupStoreId
                if storeName.isEmpty { storeName = match.name }
            }
        } catch {
            // 门店加载失败不打断页面（与安卓一致静默）
        }
    }

    func chooseStore(_ store: StoreOption) {
        storeId = store.id
        storeName = store.name
        storeMallPickupId = store.mallPickupStoreId
        catalog = []
        bought = []
    }

    // MARK: - 选券数据源（按门店/社区域过滤）

    /// 单店券可见性：scope=2 官方全门店 → 任何门店可见；
    /// scope=1 → SPU 白名单（groupEventStoreIds）必须包含当前社区域门店 ID（social_store.id）。
    private func isSpuVisibleAtStore(_ spu: SpuListItem, socialStoreId: Int64?) -> Bool {
        if spu.groupEventStoreScope == 2 { return true }
        guard let socialStoreId else { return false }
        return (spu.groupEventStoreIds ?? []).contains(socialStoreId)
    }

    /// 已购券可见性，与服务端 validateBoughtOrder 完全对齐：
    /// 1) 订单自提门店必须等于该局门店绑定的自提门店（订单真伪绑定）；
    /// 2) SPU 白名单按社区域门店 ID 校验（scope=2 放行）；SPU 查询失败按不可见处理。
    private func isBoughtVisibleAtStore(
        spu: SpuListItem?,
        orderPickUpStoreId: Int64?,
        socialStoreId: Int64?,
        mallPickupStoreId: Int64?
    ) -> Bool {
        guard let spu,
              let orderPickUpStoreId,
              let mallPickupStoreId,
              orderPickUpStoreId == mallPickupStoreId else {
            return false
        }
        if spu.groupEventStoreScope == 2 { return true }
        guard let socialStoreId else { return false }
        return (spu.groupEventStoreIds ?? []).contains(socialStoreId)
    }

    private func loadCatalog() {
        guard !catalogLoading else { return }
        let socialStoreId = storeId
        catalogLoading = true
        Task {
            do {
                let page = try await MallAPI.spuPage(pageNo: 1, pageSize: 100)
                let list: [CatalogItem] = (page.list ?? [])
                    .filter { spu in
                        spu.groupEventEnabled == true && spu.productType == 1 &&
                            (spu.price ?? 0) > 0 && (spu.price ?? 0) % 10 == 0 &&
                            self.isSpuVisibleAtStore(spu, socialStoreId: socialStoreId)
                    }
                    .map { spu in
                        CatalogItem(
                            spuId: spu.id,
                            title: spu.name ?? "",
                            cover: spu.picUrl,
                            price: Int(ceil(Double(spu.price ?? 0) / 10.0)),
                            stock: spu.stock
                        )
                    }
                guard self.storeId == socialStoreId else {
                    self.catalogLoading = false
                    return
                }
                self.catalog = list
                self.catalogLoading = false
            } catch {
                self.catalogLoading = false
                self.error = error.localizedDescription
                self.showError = true
            }
        }
    }

    private func loadBought() {
        guard !boughtLoading else { return }
        let socialStore = storeId
        let mallPickupStore = storeMallPickupId
        boughtLoading = true
        Task {
            do {
                let page = try await OrderAPI.orderPage(pageNo: 1, pageSize: 20, status: 10)
                var candidates: [(order: OrderDetail, spuId: Int64?)] = []
                for item in (page.list ?? []).prefix(10) {
                    guard let d = try? await OrderAPI.detail(id: item.id) else { continue }
                    let eligible = d.payStatus == true && d.status == 10 && d.refundStatus == 0 &&
                        d.deliveryType == 2 && d.groupEventLockId == nil && d.wishId == nil &&
                        (d.useRabbitCoin ?? 0) > 0 && (d.payPrice ?? 0) == 0 &&
                        (d.useRadishCoin ?? 0) == 0 && (d.couponPrice ?? 0) == 0 &&
                        (d.pointPrice ?? 0) == 0 && (d.vipPrice ?? 0) == 0 &&
                        (d.deliveryPrice ?? 0) == 0 && (d.adjustPrice ?? 0) == 0
                    if eligible {
                        candidates.append((d, d.items?.first?.spuId))
                    }
                }

                let spuIds = Array(Set(candidates.compactMap { $0.spuId }))
                var spuMap: [Int64: SpuListItem] = [:]
                if !spuIds.isEmpty, let spus = try? await MallAPI.spuListByIds(spuIds) {
                    for spu in spus { spuMap[spu.id] = spu }
                }

                var result: [BoughtVoucherItem] = []
                for (d, spuId) in candidates {
                    let spu = spuId.flatMap { spuMap[$0] }
                    guard self.isBoughtVisibleAtStore(
                        spu: spu,
                        orderPickUpStoreId: d.pickUpStoreId,
                        socialStoreId: socialStore,
                        mallPickupStoreId: mallPickupStore
                    ) else { continue }
                    let firstItem = d.items?.first
                    result.append(BoughtVoucherItem(
                        orderId: d.id,
                        title: firstItem?.spuName ?? "已购套餐券",
                        cover: firstItem?.picUrl,
                        amount: d.useRabbitCoin ?? 0,
                        lockEventId: d.groupEventLockId
                    ))
                }
                guard self.storeId == socialStore else {
                    self.boughtLoading = false
                    return
                }
                self.bought = result
                self.boughtLoading = false
            } catch {
                self.boughtLoading = false
                self.error = error.localizedDescription
                self.showError = true
            }
        }
    }

    /// 打开选券弹窗：默认「购买」tab，按需加载商城选品；已购 tab 首次切到再拉
    func showVoucherSheet(_ show: Bool) {
        voucherSheetVisible = show
        if show {
            voucherTab = 1
            if catalog.isEmpty && !catalogLoading { loadCatalog() }
        }
    }

    func setVoucherTab(_ tab: Int) {
        voucherTab = tab
        switch tab {
        case 0:
            if bought.isEmpty && !boughtLoading { loadBought() }
        case 1:
            if catalog.isEmpty && !catalogLoading { loadCatalog() }
        default:
            break
        }
    }

    /// 选券弹窗内点选/再点取消（两个 tab 共用同一已选集合）
    func isCatalogSelected(_ spuId: Int64) -> Bool {
        vouchers.contains { $0.source == "catalog" && $0.spuId == spuId }
    }

    func isBoughtSelected(_ orderId: Int64) -> Bool {
        vouchers.contains { $0.source == "bought" && $0.orderId == orderId }
    }

    func toggleCatalog(_ item: CatalogItem) {
        if let existing = vouchers.first(where: { $0.source == "catalog" && $0.spuId == item.spuId }) {
            removeVoucher(existing.key)
            return
        }
        let pick = VoucherPick(
            key: "c:\(item.spuId)",
            source: "catalog",
            spuId: item.spuId,
            orderId: nil,
            title: item.title,
            cover: item.cover,
            unitAmount: item.price,
            quantity: 1
        )
        vouchers.append(pick)
    }

    func toggleBought(_ item: BoughtVoucherItem) {
        if let existing = vouchers.first(where: { $0.source == "bought" && $0.orderId == item.orderId }) {
            removeVoucher(existing.key)
            return
        }
        let pick = VoucherPick(
            key: "b:\(item.orderId)",
            source: "bought",
            spuId: nil,
            orderId: item.orderId,
            title: item.title,
            cover: item.cover,
            unitAmount: item.amount,
            quantity: 1
        )
        vouchers.append(pick)
    }

    func removeVoucher(_ key: String) {
        vouchers.removeAll { $0.key == key }
    }

    // MARK: - 封面上传（复用 ImageCompression）

    func uploadCover(_ item: PhotosPickerItem) {
        coverUploading = true
        Task {
            defer { self.coverUploading = false }
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else {
                    throw APIError.business(code: -1, message: "读取图片失败")
                }
                let uploadData: Data
                let ext: String
                let mime: String
                if let prepared = ImageCompression.prepareForUpload(image) {
                    uploadData = prepared.data
                    ext = prepared.ext
                    mime = prepared.mime
                } else if let jpeg = image.jpegData(compressionQuality: 0.85) {
                    uploadData = jpeg
                    ext = "jpg"
                    mime = "image/jpeg"
                } else {
                    throw APIError.business(code: -1, message: "读取图片失败")
                }
                let url = try await APIClient.shared.uploadFile(
                    data: uploadData,
                    filename: "event_cover_\(Int(Date().timeIntervalSince1970)).\(ext)",
                    mime: mime
                )
                self.coverUrl = url
            } catch {
                self.error = error.localizedDescription
                self.showError = true
            }
        }
    }

    // MARK: - 校验 / 请求体

    func clearError() {
        error = nil
        showError = false
    }

    /// 发布前本地校验：失败直接弹窗，不进入支付密码
    func precheck() -> Bool {
        if let err = validate() {
            error = err
            showError = true
            return false
        }
        return true
    }

    private func validate() -> String? {
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "请填写组局名称" }
        if storeId == nil { return "请选择活动门店" }
        if eventTime.isEmpty { return "请选择活动开始时间" }
        if recruitDeadline.isEmpty { return "请选择招募截止时间" }
        if recruitDeadline >= eventTime { return "招募截止需早于活动开始" }
        if limit < 2 { return "参与人数至少 2 人（含发起人）" }
        if isEventTimeOver30Days { return "组局日期最长不超过30天" }
        if vouchers.isEmpty { return "请至少选择一个套餐券" }
        if mode == 2 && cashAmount <= 0 { return "AA 局需至少一个现金券，不能全部用已购券抵扣" }
        return nil
    }

    private func buildReq() -> GroupEventV2SaveReq {
        let remarkValue = remark.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : remark
        let descriptionValue = description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : description
        let voucherReqs = vouchers.enumerated().map { index, v in
            GroupEventV2VoucherReq(
                source: v.source,
                spuId: v.spuId,
                skuId: nil,
                quantity: v.source == "catalog" ? v.quantity : nil,
                isMain: index == 0,
                orderId: v.orderId
            )
        }
        return GroupEventV2SaveReq(
            id: draftId,
            title: title,
            eventType: 1,
            eventTime: eventTime,
            storeId: storeId,
            cityCode: cityCode,
            location: cityName,
            participantLimit: limit,
            mode: mode,
            recruitDeadline: recruitDeadline,
            depositRatio: mode == 1 ? depositRatio : nil,
            approvalMode: (mode == 1 && approvalMode) ? 1 : 0,
            remark: remarkValue,
            description: descriptionValue,
            coverImage: coverUrl,
            images: nil,
            vouchers: voucherReqs,
            autoGroup: true
        )
    }

    // MARK: - 保存草稿 / 发布 / 重审

    /// 保存草稿（失败抛异常给 UI 弹窗）
    func saveDraft() async throws {
        // 草稿允许不完整（后端发布时才统一校验）
        submitting = true
        do {
            let req = buildReq()
            let info: GroupEventInfo
            if draftId == nil {
                info = try await GroupEventAPI.v2Create(req)
            } else {
                info = try await GroupEventAPI.v2UpdateDraft(req)
            }
            if draftId == nil { draftId = info.id }
            savedEventId = draftId ?? info.id
            submitting = false
            saved = true
        } catch {
            submitting = false
            self.error = error.localizedDescription
            showError = true
            throw error
        }
    }

    /// 保存并发布（支付密码由 PayPasswordGuard 传入；失败抛异常留在密码弹窗）
    func publish(payPassword: String?) async throws {
        if let err = validate() {
            error = err
            showError = true
            throw APIError.business(code: -1, message: err)
        }
        submitting = true
        do {
            let req = buildReq()
            let info: GroupEventInfo
            if draftId == nil {
                info = try await GroupEventAPI.v2Create(req)
            } else {
                info = try await GroupEventAPI.v2UpdateDraft(req)
            }
            let id = draftId ?? info.id
            draftId = id
            _ = try await GroupEventAPI.v2Publish(id: id, payPassword: payPassword)
            savedEventId = id
            submitting = false
            saved = true
        } catch {
            submitting = false
            // 密码弹窗路径由 PayPasswordGuard 在弹窗内展示错误；0 元直接发布路径才弹全局提示
            if payPassword == nil {
                self.error = error.localizedDescription
                showError = true
            }
            throw error
        }
    }

    func submitResubmit() async throws {
        guard let id = resubmitId else { return }
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let msg = "请填写组局名称"
            error = msg
            showError = true
            throw APIError.business(code: -1, message: msg)
        }
        submitting = true
        do {
            let desc = description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : description
            let req = GroupEventV2ResubmitAuditReq(
                id: id,
                title: title,
                coverImage: coverUrl,
                description: desc,
                images: nil
            )
            _ = try await GroupEventAPI.v2ResubmitAudit(req)
            savedEventId = id
            submitting = false
            saved = true
        } catch {
            submitting = false
            self.error = error.localizedDescription
            showError = true
            throw error
        }
    }
}

// MARK: - 创建 / 编辑草稿 / 重审页（对齐安卓 CreateGroupEventV2Screen）

/// `draftId` 非空 = 编辑草稿；`resubmitId` 非空 = 拒审后重新提交（票 13 复用）。
/// 成功后：未注入 `onCreated` 时默认关闭页面（返回列表/上一页刷新）；票 12/13 可注入回调接管跳转。
struct CreateGroupEventV2View: View {

    var draftId: Int64? = nil
    var resubmitId: Int64? = nil
    var onBack: (() -> Void)? = nil
    var onCreated: ((Int64) -> Void)? = nil
    var onNeedPaySettings: (() -> Void)? = nil

    @StateObject private var vm = CreateGroupEventV2ViewModel()
    @StateObject private var payGuard = PayPasswordGuard()
    @Environment(\.dismiss) private var dismiss

    @State private var coverItem: PhotosPickerItem?
    @State private var pickerKind: PickKind?
    @State private var dateField: DateField?
    @State private var showPayConfirm = false
    @State private var showPaySettings = false

    private enum PickKind: String, Identifiable {
        case city, store
        var id: String { rawValue }
    }

    private enum DateField: String, Identifiable {
        case recruitDeadline, eventTime
        var id: String { rawValue }
    }

    private var isResubmit: Bool { resubmitId != nil }
    private var pageTone: PartyTone {
        vm.mode == 2 ? PartyCreateTokens.pageViolet : PartyCreateTokens.pageRose
    }
    private var headerTitle: String {
        if isResubmit { return "重新提交审核" }
        return draftId != nil ? "编辑组局" : "发起组局"
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(noirHex: 0x100D15), Color(noirHex: 0x08090E), Color(noirHex: 0x100A11)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                PartyCreateHeader(
                    title: headerTitle,
                    subtitle: isResubmit ? "RESUBMIT" : "CREATE A GATHERING",
                    tone: pageTone
                ) {
                    goBack()
                }
                Rectangle()
                    .fill(Color.white.opacity(0.065))
                    .frame(height: 1)

                if vm.loadingDraft {
                    Spacer()
                    ProgressView().tint(Noir.crimson)
                    Spacer()
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            if isResubmit {
                                resubmitContent
                            } else {
                                createContent
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 90)
                    }
                    .scrollDismissesKeyboard(.interactively)

                    bottomBar
                }
            }

            if showPayConfirm {
                payConfirmDialog
            }
        }
        .onAppear { vm.setup(draftId: draftId, resubmitId: resubmitId) }
        .onChange(of: coverItem) { _, item in
            guard let item else { return }
            vm.uploadCover(item)
            coverItem = nil
        }
        .onChange(of: vm.saved) { _, saved in
            if saved { finish() }
        }
        .alert("提示", isPresented: Binding(
            get: { vm.showError },
            set: { if !$0 { vm.clearError() } }
        )) {
            Button("知道了") { vm.clearError() }
        } message: {
            Text(vm.error ?? "")
        }
        .payPasswordGuard(payGuard) {
            if let onNeedPaySettings { onNeedPaySettings() } else { showPaySettings = true }
        }
        .fullScreenCover(isPresented: $showPaySettings) {
            PayPasswordSettingsView()
        }
        .sheet(item: $pickerKind) { kind in
            switch kind {
            case .city:
                PartyPickSheet(
                    title: "选择城市",
                    options: vm.cityOptions.map { PartyPickOption(id: String($0.cityCode), name: $0.cityName) }
                ) { picked in
                    if let code = Int(picked), let city = vm.cityOptions.first(where: { $0.cityCode == code }) {
                        vm.chooseCity(code: city.cityCode, name: city.cityName)
                    }
                }
            case .store:
                PartyPickSheet(
                    title: "选择门店",
                    options: vm.storeOptions.map { PartyPickOption(id: String($0.id), name: $0.name) }
                ) { picked in
                    if let sid = Int64(picked), let store = vm.storeOptions.first(where: { $0.id == sid }) {
                        vm.chooseStore(store)
                    }
                }
            }
        }
        .sheet(item: $dateField) { field in
            switch field {
            case .recruitDeadline:
                DateTimePickerSheet(
                    title: "选择招募截止时间",
                    initial: vm.recruitDeadline,
                    tone: pageTone
                ) { vm.setRecruitDeadline($0) }
            case .eventTime:
                DateTimePickerSheet(
                    title: "选择活动开始时间",
                    initial: vm.eventTime,
                    tone: pageTone
                ) { vm.setEventTime($0) }
            }
        }
        .sheet(isPresented: Binding(
            get: { vm.voucherSheetVisible },
            set: { if !$0 { vm.showVoucherSheet(false) } }
        )) {
            VoucherPickerSheet(vm: vm)
        }
        .jjtPageGestures()
    }

    // MARK: - 路由回调

    private func goBack() {
        if let onBack { onBack() } else { dismiss() }
    }

    private func finish() {
        vm.saved = false
        let id = vm.savedEventId ?? vm.draftId ?? vm.resubmitId ?? 0
        if let onCreated {
            onCreated(id)
        } else {
            dismiss()
        }
    }

    // MARK: - 创建主内容

    private var createContent: some View {
        VStack(spacing: 0) {
            introAndMode
            sectionNameCover
            sectionTimePlace.padding(.top, 14)
            sectionVouchers.padding(.top, 14)
            sectionPeople.padding(.top, 14)
            if vm.mode != 2 {
                sectionDeposit.padding(.top, 14)
            }
            sectionRemark.padding(.top, 14)
            PartyBottomNote(text: "所有规则将在发起前再次展示给参与人")
            Spacer().frame(height: 16)
        }
    }

    private var introAndMode: some View {
        VStack(spacing: 0) {
            PartyCreateIntro(
                tone: pageTone,
                title: "让同频的人，在此相遇",
                sub: "选择组局方式，写下这次相聚的坐标"
            )
            HStack(spacing: 11) {
                PartyModeCard(
                    title: "全额买单局",
                    sub: "局头请客 · 全员履约",
                    iconName: "ic_lucide_crown",
                    selected: vm.mode == 1,
                    accentRgb: Color(noirHex: 0xC19149),
                    accent: Color(noirHex: 0xE6C58A)
                ) { vm.setMode(1) }
                PartyModeCard(
                    title: "AA众筹局",
                    sub: "共同预交 · 自动试算",
                    iconName: "ic_lucide_users",
                    selected: vm.mode == 2,
                    accentRgb: Color(noirHex: 0x7953A3),
                    accent: Color(noirHex: 0xC3A3E3)
                ) { vm.setMode(2) }
            }
            Spacer().frame(height: 15)
        }
    }

    private var sectionNameCover: some View {
        PartySection(tone: PartyCreateTokens.rose) {
            PartyLabel("组局名称", "必填", PartyCreateTokens.rose)
            PartyField(
                value: vm.title,
                onChange: { vm.setTitle($0) },
                placeholder: "例如：午夜丝绒餐桌计划",
                tone: PartyCreateTokens.rose,
                iconName: "ic_lucide_sparkles",
                trailing: "\(vm.title.count)/64"
            )
            Spacer().frame(height: 18)
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)
            Spacer().frame(height: 17)
            HStack(spacing: 9) {
                Text("组局封面")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color(noirHex: 0xF8E7DF))
                Text("上传一张图片，将同步展示在组局大厅")
                    .font(.system(size: 9))
                    .lineSpacing(2)
                    .foregroundStyle(Color.white.opacity(0.38))
            }
            Spacer().frame(height: 11)
            coverPicker
        }
    }

    private var coverPicker: some View {
        let hasCover = !(vm.coverUrl ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return PhotosPicker(selection: $coverItem, matching: .images) {
            ZStack {
                if hasCover {
                    WebImage(url: webImageURL(vm.coverUrl), contentMode: .fill) {
                        Color.clear
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 0) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Noir.crimson.opacity(0.16))
                            LucideIcon(name: "ic_lucide_image_plus", size: 26, color: Color(noirHex: 0xED9AAC))
                        }
                        .frame(width: 48, height: 48)
                        Spacer().frame(height: 9)
                        Text(vm.coverUploading ? "封面上传中…" : "上传一张组局封面")
                            .font(.system(size: 13))
                            .foregroundStyle(Color(noirHex: 0xF1C4CC))
                        Text("支持常见图片格式 · 单张 · 8MB 以内")
                            .font(.system(size: 9))
                            .foregroundStyle(Color.white.opacity(0.35))
                            .padding(.top, 4)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: hasCover ? 154 : 142)
            .background(
                LinearGradient(
                    colors: [Noir.crimson.opacity(0.08), Color.white.opacity(0.025)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(
                        hasCover ? Color.white.opacity(0.12) : Color(noirHex: 0xE88EA0).opacity(0.42),
                        lineWidth: 1
                    )
            )
            .overlay(alignment: .bottomTrailing) {
                if hasCover {
                    HStack(spacing: 6) {
                        LucideIcon(name: "ic_lucide_image_plus", size: 16, color: .white)
                        Text("更换封面")
                            .font(.system(size: 11))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.55), in: Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1))
                    .padding(11)
                }
            }
            .overlay {
                if vm.coverUploading && hasCover {
                    ZStack {
                        Color.black.opacity(0.35)
                        ProgressView().tint(Noir.gold)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var sectionTimePlace: some View {
        PartySection(tone: PartyCreateTokens.blue) {
            PartySectionTitle(
                index: "02",
                iconName: "ic_lucide_calendar_days",
                title: "约定时间与地点",
                sub: "只需设置招募截止与活动开始时间",
                tone: PartyCreateTokens.blue
            )
            PartyLabel("活动地点", "必填", PartyCreateTokens.blue)
            HStack(spacing: 8) {
                PartyPicker(
                    text: vm.cityName,
                    placeholder: "选择城市",
                    tone: PartyCreateTokens.blue,
                    iconName: "ic_lucide_map_pin"
                ) { pickerKind = .city }
                PartyPicker(
                    text: vm.storeName,
                    placeholder: "选择门店",
                    tone: PartyCreateTokens.blue
                ) { pickerKind = .store }
            }
            Spacer().frame(height: 16)
            dateBlock(
                label: "招募截止时间",
                hint: "到点停止报名",
                text: vm.recruitDeadline,
                placeholder: "选择招募截止时间",
                overLimit: vm.isRecruitDeadlineOver30Days
            ) { dateField = .recruitDeadline }
            Spacer().frame(height: 16)
            dateBlock(
                label: "活动开始时间",
                hint: "准时赴约",
                text: vm.eventTime,
                placeholder: "选择活动开始时间",
                overLimit: vm.isEventTimeOver30Days
            ) { dateField = .eventTime }
        }
    }

    private func dateBlock(
        label: String,
        hint: String,
        text: String,
        placeholder: String,
        overLimit: Bool,
        onTap: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            PartyLabel(label, hint, PartyCreateTokens.blue)
            PartyPicker(
                text: text,
                placeholder: placeholder,
                tone: PartyCreateTokens.blue,
                iconName: "ic_lucide_calendar_days",
                onClick: onTap
            )
            if overLimit {
                Text("组局日期最长不超过30天")
                    .font(.system(size: 11))
                    .foregroundStyle(Noir.crimsonHot)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 6)
            }
        }
    }

    private var sectionVouchers: some View {
        PartySection(tone: PartyCreateTokens.gold) {
            PartySectionTitle(
                index: "03",
                iconName: "ic_lucide_ticket",
                title: "选择本场套餐券",
                sub: "已购与商城购买集中在这里，可自由组合多张",
                tone: PartyCreateTokens.gold
            )
            ForEach(vm.vouchers.indices, id: \.self) { index in
                selectedVoucherRow(vm.vouchers[index], isMain: index == 0)
                Spacer().frame(height: 9)
            }
            Button {
                vm.showVoucherSheet(true)
            } label: {
                HStack(spacing: 0) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color(noirHex: 0xE6C588).opacity(0.45), lineWidth: 1)
                        LucideIcon(name: "ic_lucide_ticket", size: 23, color: Color(noirHex: 0xE6C588))
                    }
                    .frame(width: 45, height: 45)
                    Spacer().frame(width: 12)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(vm.vouchers.isEmpty ? "选择套餐券" : "已选 \(vm.vouchers.count) 张套餐券")
                            .font(.system(size: 14))
                            .foregroundStyle(Color(noirHex: 0xF1E2C6))
                        Text(vm.vouchers.isEmpty ? "点击后选择已购券或前往商城购买" : "实付合计 \(vm.totalAmount) 兔币")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.white.opacity(0.4))
                            .padding(.top, 5)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    LucideIcon(name: "ic_lucide_chevron_right", size: 19, color: Color(noirHex: 0xD9B978))
                }
                .padding(14)
                .background(
                    LinearGradient(
                        colors: [Noir.gold.opacity(0.12), Color.black.opacity(0.18)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Noir.gold.opacity(0.3), lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
            Spacer().frame(height: 10)
            PartyOutlineButton(text: "选择套餐券") {
                vm.showVoucherSheet(true)
            }
            if vm.totalAmount > 0 {
                Text("合计 \(vm.totalAmount) 兔币 · 券抵扣 \(vm.deductedAmount) · 现金应付 \(vm.cashAmount)")
                    .font(.system(size: 10))
                    .foregroundStyle(Noir.goldLight)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 10)
            }
        }
    }

    private func selectedVoucherRow(_ voucher: VoucherPick, isMain: Bool) -> some View {
        HStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Noir.gold.opacity(0.4), lineWidth: 1)
                VStack(spacing: 0) {
                    LucideIcon(name: "ic_lucide_ticket", size: 21, color: Color(noirHex: 0xE6C588))
                    Text(isMain ? "主券" : "套餐券")
                        .font(.system(size: 8))
                        .foregroundStyle(Color(noirHex: 0xE6C588))
                        .padding(.top, 5)
                }
            }
            .frame(width: 48, height: 60)
            Spacer().frame(width: 12)
            VStack(alignment: .leading, spacing: 0) {
                Text(voucher.title)
                    .font(.system(size: 12))
                    .foregroundStyle(Color(noirHex: 0xF0E7DC))
                    .lineLimit(1)
                Text("\(voucher.amount) 兔币")
                    .font(.system(size: 17, weight: .bold, design: .serif))
                    .foregroundStyle(Color(noirHex: 0xE6C588))
                    .padding(.top, 5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                vm.removeVoucher(voucher.key)
            } label: {
                Text("移除")
                    .font(.system(size: 10))
                    .foregroundStyle(Noir.goldLight)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .overlay(Capsule().stroke(Noir.gold.opacity(0.35), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(13)
        .background(
            LinearGradient(
                colors: [Noir.gold.opacity(0.06), Color.white.opacity(0.015)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Noir.gold.opacity(0.3), lineWidth: 1)
        )
    }

    private var sectionPeople: some View {
        PartySection(tone: PartyCreateTokens.violet) {
            PartySectionTitle(
                index: "04",
                iconName: "ic_lucide_users",
                title: vm.mode == 2 ? "人数与预交试算" : "目标人数",
                sub: vm.mode == 2 ? "系统按券面实付总额优先给出建议" : "确认这场相聚的席位数量",
                tone: PartyCreateTokens.violet
            )
            PartyLabel("目标人数", "2—99 人", PartyCreateTokens.violet)
            PartyStepper(
                value: vm.limit,
                onChange: { vm.setLimit(String($0)) },
                tone: PartyCreateTokens.violet
            )
            if vm.mode == 2 {
                Spacer().frame(height: 17)
                Rectangle()
                    .fill(PartyCreateTokens.violet.rgb.opacity(0.16))
                    .frame(height: 1)
                Spacer().frame(height: 17)
                PartyFormulaPanel(
                    total: vm.cashAmount,
                    people: max(vm.limit, 2),
                    perPerson: vm.aaShare,
                    tone: PartyCreateTokens.violet
                )
                Spacer().frame(height: 12)
                Text("建议金额随套餐券和人数自动更新；局头调低后，补差责任由局头承担。")
                    .font(.system(size: 9))
                    .lineSpacing(3)
                    .foregroundStyle(Color.white.opacity(0.35))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var sectionDeposit: some View {
        PartySection(tone: PartyCreateTokens.teal) {
            PartySectionTitle(
                index: "05",
                iconName: "ic_lucide_shield_check",
                title: "履约保证金",
                sub: "按套餐券实付兔币总额计算，不是固定金额",
                tone: PartyCreateTokens.teal
            )
            HStack(spacing: 0) {
                Text("计费基数")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.45))
                Spacer()
                Text("\(vm.cashAmount)")
                    .font(.system(size: 20, weight: .bold, design: .serif))
                    .foregroundStyle(PartyCreateTokens.teal.accent)
                Text(" 兔币")
                    .font(.system(size: 8))
                    .foregroundStyle(PartyCreateTokens.teal.accent)
            }
            .padding(13)
            .background(Color.black.opacity(0.18))
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(PartyCreateTokens.teal.rgb.opacity(0.17), lineWidth: 1)
            )
            Spacer().frame(height: 12)
            PartyDepositRates(
                selected: vm.depositRatio,
                onSelect: { vm.setDepositRatio($0) },
                tone: PartyCreateTokens.teal
            )
            Spacer().frame(height: 13)
            HStack(spacing: 9) {
                LucideIcon(name: "ic_lucide_shield_check", size: 17, color: PartyCreateTokens.teal.accent)
                VStack(alignment: .leading, spacing: 0) {
                    Text("发起人与每位参与人分别冻结")
                        .font(.system(size: 10))
                        .foregroundStyle(PartyCreateTokens.teal.accent)
                    Text("预计每人 \(vm.deposit) 兔币")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(PartyCreateTokens.teal.accent)
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity)
            .background(PartyCreateTokens.teal.rgb.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            Spacer().frame(height: 11)
            Text("计算公式：已选套餐券实付兔币总额 × 所选比例。仅冻结兔币，不可提现。")
                .font(.system(size: 9))
                .lineSpacing(3)
                .foregroundStyle(Color.white.opacity(0.34))
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(height: 10)
            HStack(spacing: 0) {
                Text("报名需发起人审批")
                    .font(.system(size: 13))
                    .foregroundStyle(Noir.ivory)
                Spacer()
                PartySwitch(isOn: vm.approvalMode, tone: PartyCreateTokens.teal) { vm.setApproval($0) }
            }
        }
    }

    private var sectionRemark: some View {
        PartySection(tone: PartyCreateTokens.gold) {
            PartySectionTitle(
                index: "06",
                iconName: "ic_lucide_notebook_pen",
                title: "组局备注",
                sub: "成局或接近成局时，填写门店预定桌位号等信息",
                tone: PartyCreateTokens.gold
            )
            PartyLabel("门店预定与桌位信息", "可随时补充", PartyCreateTokens.gold)
            PartyField(
                value: vm.remark,
                onChange: { vm.setRemark($0) },
                placeholder: "例如：已联系门店，预定 B1 桌，保留至 20:30",
                tone: PartyCreateTokens.gold,
                singleLine: false,
                minHeight: 116
            )
            Text("\(vm.remark.count)/120 · 保存后同步显示在组局大厅")
                .font(.system(size: 9))
                .foregroundStyle(Color.white.opacity(0.32))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 7)
            Spacer().frame(height: 16)
            PartyLabel("组局介绍", "最多 1000 字", PartyCreateTokens.gold)
            PartyField(
                value: vm.description,
                onChange: { vm.setDescription($0) },
                placeholder: "介绍这场相聚的主题、着装要求与注意事项…",
                tone: PartyCreateTokens.gold,
                singleLine: false,
                minHeight: 116
            )
        }
    }

    // MARK: - 重审内容（仅名称/封面/介绍可改）

    private var resubmitContent: some View {
        VStack(spacing: 0) {
            PartySection(tone: PartyCreateTokens.rose) {
                PartySectionTitle(
                    index: "01",
                    iconName: "ic_lucide_clipboard_list",
                    title: "重新提交审核",
                    sub: "仅可修改名称、封面与介绍；已付首份不会重复扣款",
                    tone: PartyCreateTokens.rose
                )
                PartyLabel("组局名称", "必填", PartyCreateTokens.rose)
                PartyField(
                    value: vm.title,
                    onChange: { vm.setTitle($0) },
                    placeholder: "组局名称",
                    tone: PartyCreateTokens.rose,
                    iconName: "ic_lucide_sparkles"
                )
                Spacer().frame(height: 16)
                PartyLabel("组局介绍", "最多 1000 字", PartyCreateTokens.rose)
                PartyField(
                    value: vm.description,
                    onChange: { vm.setDescription($0) },
                    placeholder: "组局介绍",
                    tone: PartyCreateTokens.rose,
                    singleLine: false,
                    minHeight: 116
                )
                Spacer().frame(height: 16)
                PartyLabel("组局封面", nil, PartyCreateTokens.rose)
                resubmitCoverPicker
            }
            Spacer().frame(height: 16)
        }
    }

    private var resubmitCoverPicker: some View {
        let hasCover = !(vm.coverUrl ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return PhotosPicker(selection: $coverItem, matching: .images) {
            ZStack {
                if hasCover {
                    WebImage(url: webImageURL(vm.coverUrl), contentMode: .fill) {
                        Color.clear
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Text("＋ 上传封面")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.45))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 142)
            .background(Noir.crimson.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color(noirHex: 0xE88EA0).opacity(0.42), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 底部操作

    private var bottomBar: some View {
        VStack(spacing: 0) {
            if isResubmit {
                PartyPrimaryButton(
                    text: "提交重审",
                    tone: pageTone,
                    enabled: !vm.submitting,
                    showArrow: true
                ) {
                    Task { try? await vm.submitResubmit() }
                }
            } else {
                PartyPrimaryButton(
                    text: vm.submitting
                        ? "提交中…"
                        : "确认发起" + (vm.mode == 1 ? "全额买单局" : "AA众筹局"),
                    tone: pageTone,
                    enabled: !vm.submitting,
                    showArrow: true
                ) {
                    handleConfirmTap()
                }
                Spacer().frame(height: 10)
                PartyOutlineButton(text: "保存草稿", enabled: !vm.submitting) {
                    Task { try? await vm.saveDraft() }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity)
        .background {
            LinearGradient(
                stops: [
                    .init(color: Color.clear, location: 0),
                    .init(color: Color(noirHex: 0x0A0A0D).opacity(0.92), location: 0.5),
                    .init(color: Color(noirHex: 0x0A0A0D), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
        }
    }

    private func handleConfirmTap() {
        guard vm.precheck() else { return }
        let payTotal = vm.mode == 2 ? vm.aaShare : vm.cashAmount + vm.deposit
        if payTotal > 0 {
            showPayConfirm = true
        } else {
            Task { try? await vm.publish(payPassword: nil) }
        }
    }

    private var payConfirmDialog: some View {
        let payTotal = vm.mode == 2 ? vm.aaShare : vm.cashAmount + vm.deposit
        var lines: [PaymentRowItem] = []
        if vm.mode == 2 {
            lines.append(PaymentRowItem(label: "AA 首份（发起人）", value: "\(vm.aaShare) 兔币"))
        } else {
            lines.append(PaymentRowItem(
                label: "套餐券现金",
                value: vm.cashAmount > 0 ? "\(vm.cashAmount) 兔币" : "已购券全额抵扣"
            ))
            lines.append(PaymentRowItem(
                label: "履约保证金",
                value: "\(vm.deposit) 兔币/人",
                note: "成局核销后退还"
            ))
        }
        if vm.deductedAmount > 0 {
            lines.append(PaymentRowItem(label: "已购券抵扣", value: "-\(vm.deductedAmount) 兔币"))
        }
        return PaymentConfirmDialog(
            lines: lines,
            total: payTotal,
            onDismiss: { showPayConfirm = false },
            onConfirm: {
                showPayConfirm = false
                payGuard.require { pwd in
                    try await vm.publish(payPassword: pwd)
                }
            }
        )
    }
}

// MARK: - 选券弹层（对齐安卓 VoucherPickerSheet）

private struct VoucherPickerSheet: View {

    @ObservedObject var vm: CreateGroupEventV2ViewModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("PACKAGE TICKETS")
                        .font(.system(size: 9))
                        .tracking(2.6)
                        .foregroundStyle(PartyCreateTokens.gold.accent.opacity(0.9))
                    Text("选择套餐券")
                        .font(.system(size: 24, weight: .bold, design: .serif))
                        .tracking(1)
                        .foregroundStyle(Color(noirHex: 0xF4EEE8))
                        .padding(.top, 6)
                    Text("可组合多张，不限制一场用券数量")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.white.opacity(0.45))
                        .padding(.top, 6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 48)

                Button {
                    vm.showVoucherSheet(false)
                } label: {
                    ZStack {
                        Circle().fill(Color.white.opacity(0.05))
                        Circle().stroke(Color.white.opacity(0.14), lineWidth: 1)
                        LucideIcon(name: "ic_lucide_x", size: 16, color: Color.white.opacity(0.65))
                    }
                    .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("关闭")
            }
            Spacer().frame(height: 16)

            HStack(spacing: 10) {
                VoucherSheetTab(text: "购买", selected: vm.voucherTab == 1) {
                    vm.setVoucherTab(1)
                }
                VoucherSheetTab(text: "已购套餐券 (\(vm.bought.count))", selected: vm.voucherTab == 0) {
                    vm.setVoucherTab(0)
                }
            }
            Spacer().frame(height: 12)

            ScrollView {
                LazyVStack(spacing: 9) {
                    if vm.voucherTab == 0 {
                        if vm.boughtLoading {
                            VoucherSheetLoading()
                        } else if vm.bought.isEmpty {
                            VoucherSheetEmpty(text: "暂无可用的已购套餐券")
                        } else {
                            ForEach(vm.bought) { item in
                                VoucherSheetRow(
                                    title: item.title,
                                    sub: "已购套餐券 · 未使用",
                                    amount: item.amount,
                                    selected: vm.isBoughtSelected(item.orderId)
                                ) {
                                    vm.toggleBought(item)
                                }
                            }
                        }
                    } else {
                        if vm.catalogLoading {
                            VoucherSheetLoading()
                        } else if vm.catalog.isEmpty {
                            VoucherSheetEmpty(text: "暂无可用组局商品，请先在后台开通")
                        } else {
                            ForEach(vm.catalog) { item in
                                VoucherSheetRow(
                                    title: item.title,
                                    sub: (vm.storeName.isEmpty ? "商城" : vm.storeName) + " · 未使用",
                                    amount: item.price,
                                    selected: vm.isCatalogSelected(item.spuId)
                                ) {
                                    vm.toggleCatalog(item)
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)

            Spacer().frame(height: 14)

            PartyPrimaryButton(
                text: "选好 \(vm.vouchers.count) 张券 · 完成",
                tone: PartyCreateTokens.gold
            ) {
                vm.showVoucherSheet(false)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(
            LinearGradient(
                colors: [Color(noirHex: 0x14111A), Color(noirHex: 0x0A090D)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .presentationDetents([.fraction(0.78)])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(28)
        .presentationBackground(Color(noirHex: 0x0C0B10))
    }
}

private struct VoucherSheetTab: View {

    let text: String
    let selected: Bool
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            Text(text)
                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? Noir.goldLight : Color.white.opacity(0.5))
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(selected ? Noir.gold.opacity(0.12) : Color.white.opacity(0.03))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(selected ? Noir.gold.opacity(0.6) : Color.white.opacity(0.08), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

private struct VoucherSheetRow: View {

    let title: String
    let sub: String
    let amount: Int
    let selected: Bool
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 0) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Noir.gold.opacity(0.4), lineWidth: 1)
                    VStack(spacing: 0) {
                        LucideIcon(name: "ic_lucide_ticket", size: 21, color: Color(noirHex: 0xE6C588))
                        Text("套餐券")
                            .font(.system(size: 8))
                            .foregroundStyle(Color(noirHex: 0xE6C588))
                            .padding(.top, 5)
                    }
                }
                .frame(width: 48, height: 60)
                Spacer().frame(width: 12)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.system(size: 12))
                        .foregroundStyle(Color(noirHex: 0xF0E7DC))
                        .lineLimit(1)
                    Text(sub)
                        .font(.system(size: 9))
                        .foregroundStyle(Color.white.opacity(0.4))
                        .lineLimit(1)
                        .padding(.top, 5)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(width: 8)
                Text("\(amount)")
                    .font(.system(size: 18, weight: .bold, design: .serif))
                    .foregroundStyle(Color(noirHex: 0xE6C588))
                Text(" 兔币")
                    .font(.system(size: 8))
                    .foregroundStyle(Color(noirHex: 0xE6C588).opacity(0.8))
                if selected {
                    Spacer().frame(width: 8)
                    ZStack {
                        Circle().fill(Noir.gold.opacity(0.9))
                        LucideIcon(name: "ic_lucide_check", size: 12, color: Color(noirHex: 0x17120A))
                    }
                    .frame(width: 20, height: 20)
                }
            }
            .padding(12)
            .background(
                LinearGradient(
                    colors: selected
                        ? [Noir.gold.opacity(0.10), Color.white.opacity(0.015)]
                        : [Color.white.opacity(0.03), Color.white.opacity(0.012)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(selected ? Noir.gold.opacity(0.45) : Color.white.opacity(0.07), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

private struct VoucherSheetLoading: View {
    var body: some View {
        ProgressView()
            .tint(Noir.gold)
            .frame(maxWidth: .infinity)
            .frame(height: 140)
    }
}

private struct VoucherSheetEmpty: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(Color.white.opacity(0.42))
            .frame(maxWidth: .infinity)
            .frame(height: 120)
    }
}

// MARK: - 城市 / 门店选择弹层（对齐安卓 PickDialog）

private struct PartyPickOption: Identifiable {
    let id: String
    let name: String
}

private struct PartyPickSheet: View {

    let title: String
    let options: [PartyPickOption]
    let onPick: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color(noirHex: 0x14111A).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                Rectangle().fill(Noir.goldLine).frame(height: 1)
                HStack {
                    Text(title)
                        .font(.system(size: 16, weight: .bold, design: .serif))
                        .foregroundStyle(Noir.ivory)
                    Spacer()
                    Button("取消") { dismiss() }
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.45))
                }
                .padding(.top, 16)
                .padding(.bottom, 10)

                if options.isEmpty {
                    Text("暂无可选项")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.35))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(options) { opt in
                                Button {
                                    onPick(opt.id)
                                    dismiss()
                                } label: {
                                    HStack(spacing: 0) {
                                        Text(opt.name)
                                            .font(.system(size: 13.5))
                                            .foregroundStyle(Noir.ivory)
                                        Spacer()
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 14)
                                    .frame(maxWidth: .infinity)
                                    .background(Noir.noir2)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Color(noirHex: 0x14111A))
    }
}

// MARK: - 日期时间选择弹层（对齐安卓 DatePickerDialog → TimePickerDialog）

private struct DateTimePickerSheet: View {

    let title: String
    let tone: PartyTone
    let onConfirm: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var time: Date

    init(title: String, initial: String, tone: PartyTone, onConfirm: @escaping (String) -> Void) {
        self.title = title
        self.tone = tone
        self.onConfirm = onConfirm
        let base = PartyDateTime.parse(initial) ?? Date()
        _date = State(initialValue: base)
        _time = State(initialValue: base)
    }

    var body: some View {
        ZStack {
            Color(noirHex: 0x14111A).ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Text(title)
                        .font(.system(size: 16, weight: .bold, design: .serif))
                        .foregroundStyle(Noir.ivory)
                    Spacer()
                    Button("取消") { dismiss() }
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.45))
                }
                .padding(.top, 16)
                .padding(.bottom, 8)

                ScrollView {
                    VStack(spacing: 12) {
                        DatePicker("", selection: $date, displayedComponents: .date)
                            .datePickerStyle(.graphical)
                            .labelsHidden()
                            .tint(Noir.gold)
                            .environment(\.colorScheme, .dark)

                        HStack(spacing: 10) {
                            LucideIcon(name: "ic_lucide_calendar_days", size: 16, color: Noir.goldLight)
                            Text("时间")
                                .font(.system(size: 13))
                                .foregroundStyle(Color.white.opacity(0.75))
                            Spacer()
                            DatePicker("", selection: $time, displayedComponents: .hourAndMinute)
                                .labelsHidden()
                                .tint(Noir.gold)
                                .environment(\.colorScheme, .dark)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.04))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }

                PartyPrimaryButton(text: "确定", tone: tone) {
                    confirm()
                }
                .padding(.top, 10)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Color(noirHex: 0x14111A))
    }

    private func confirm() {
        let cal = Calendar.current
        var comps = cal.dateComponents([.year, .month, .day], from: date)
        let t = cal.dateComponents([.hour, .minute], from: time)
        comps.hour = t.hour
        comps.minute = t.minute
        comps.second = 0
        let final = cal.date(from: comps) ?? date
        onConfirm(PartyDateTime.format(final))
        dismiss()
    }
}

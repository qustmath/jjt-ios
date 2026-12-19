import SwiftUI

/// 提现 — 金额 + 费率试算 + 选卡 + 支付密码（对齐安卓 WithdrawScreen）
struct WithdrawView: View {

    var onBack: (() -> Void)? = nil

    @StateObject private var vm = WithdrawViewModel()
    @StateObject private var payGuard = PayPasswordGuard()
    @Environment(\.dismiss) private var dismiss
    @State private var amountText = ""
    @State private var showPaySettings = false
    @State private var showCardManager = false
    @State private var didAppear = false
    @State private var signURL: URL?
    @State private var showSign = false

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                ScrollView {
                    VStack(spacing: 14) {
                        balanceCard
                        amountSection
                        cardSection
                        if vm.needsSign {
                            signGuideCard
                        }
                        ruleText
                        submitButton
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                    .padding(.bottom, 32)
                }
            }
            .alert("提示", isPresented: Binding(
                get: { vm.signRequiredPrompt != nil },
                set: { if !$0 { vm.clearSignRequiredPrompt() } }
            )) {
                Button("去签约") {
                    vm.clearSignRequiredPrompt()
                    openSignFlow()
                }
                Button("刷新状态") {
                    vm.clearSignRequiredPrompt()
                    refreshSignStatus()
                }
                Button("取消", role: .cancel) { vm.clearSignRequiredPrompt() }
            } message: {
                Text(vm.signRequiredPrompt ?? "请先完成提现签约")
            }
        }
        .jjtPageGestures()
        .onAppear {
            guard !didAppear else { return }
            didAppear = true
            vm.load()
            // 进入页面拉取签约状态（不强制向渠道复查，尊重服务端换卡/4509 置未签约结果）
            vm.loadSignStatus()
            // 进入页面即检查：未设置支付密码直接弹「去设置」引导
            Task {
                if let status = try? await PayPasswordAPI.status(), status.hasPayPassword == false {
                    payGuard.showNotSetGuide = true
                }
            }
        }
        .onChange(of: vm.success) { _, ok in
            if ok {
                jjtShowToast("提现申请已提交，等待处理")
                if let onBack { onBack() } else { dismiss() }
            }
        }
        .alert("提示", isPresented: Binding(
            get: { vm.error != nil },
            set: { if !$0 { vm.clearError() } }
        )) {
            Button("知道了") { vm.clearError() }
        } message: {
            Text(vm.error ?? "")
        }
        // 支付密码守卫（密码弹层 + 未设置引导）
        .payPasswordGuard(payGuard, hint: "本次提现 ¥\(amountText)") {
            showPaySettings = true
        }
        .sheet(isPresented: Binding(
            get: { vm.showCardPicker },
            set: { if !$0 { vm.dismissCardPicker() } }
        )) {
            cardPickerSheet
                .presentationDetents([.medium])
                .presentationBackground(Color(red: 0x14/255, green: 0x14/255, blue: 0x1A/255))
        }
        .fullScreenCover(isPresented: $showPaySettings) {
            PayPasswordSettingsView()
        }
        .fullScreenCover(isPresented: $showCardManager, onDismiss: {
            // 绑卡/换卡/删卡后：重新拉卡并按服务端最新签约状态刷新引导（未签重置/提示重签）
            vm.reloadCards()
            vm.loadSignStatus()
        }) {
            BankCardView()
        }
        .fullScreenCover(isPresented: $showSign, onDismiss: {
            signURL = nil
            // 签约回跳后强制复查并轮询（回调可能晚于回跳 1~2 秒）
            vm.refreshAfterSign()
        }) {
            if let signURL {
                YzhSignWebView(url: signURL, onClose: { showSign = false })
            }
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                if let onBack { onBack() } else { dismiss() }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Noir.goldLight)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.05))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Noir.hairlineGold, lineWidth: 1))
            }
            Spacer()
            Text("提现")
                .font(.system(size: 16, weight: .semibold, design: .serif))
                .tracking(4)
                .foregroundStyle(Noir.goldText)
            Spacer()
            Button("银行卡") { showCardManager = true }
                .font(.system(size: 13))
                .foregroundStyle(Noir.crimsonHot)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    private var balanceCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("可提现余额（元）")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.5))
            Text(fenToYuan(vm.balance))
                .font(.system(size: 28, weight: .bold, design: .serif))
                .foregroundStyle(Noir.goldText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Noir.noir2)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Noir.hairlineGold, lineWidth: 1))
    }

    private var amountSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("提现金额")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.5))
            HStack(spacing: 8) {
                Text("¥")
                    .font(.system(size: 20, weight: .bold, design: .serif))
                    .foregroundStyle(Noir.goldLight)
                TextField("0.00", text: $amountText)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 20, weight: .bold, design: .serif))
                    .foregroundStyle(Noir.ivory)
                Button("全部提现") {
                    amountText = fenToYuan(vm.balance)
                }
                .font(.system(size: 11))
                .foregroundStyle(Noir.gold)
            }
            .padding(14)
            .background(Noir.noir2)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Noir.hairlineGold, lineWidth: 1))

            // 费率试算（服务费口径对齐安卓当前实现）
            if let cfg = vm.config, let yuan = Double(amountText), yuan > 0 {
                let cent = Int64((yuan * 100).rounded())
                let fee = cfg.feeOf(cent)
                let actual = cent - fee
                if actual > 0 {
                    VStack(spacing: 4) {
                        feeRow("服务费", "-¥\(fenToYuan(fee))")
                        feeRow("预计到账", "¥\(fenToYuan(actual))")
                    }
                    .padding(12)
                    .background(Color.white.opacity(0.03))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    Text("扣除服务费后无可到账金额")
                        .font(.system(size: 11))
                        .foregroundStyle(Noir.crimsonHot)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func feeRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.4))
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Noir.goldLight)
        }
    }

    private var cardSection: some View {
        Button { vm.showCardPickerSheet() } label: {
            HStack {
                Image(systemName: "building.columns")
                    .font(.system(size: 16))
                    .foregroundStyle(Noir.goldLight)
                if let card = vm.selectedCard {
                    Text("\(card.bankName ?? "银行卡")（尾号 \(card.cardNo?.suffix(4) ?? "----")）")
                        .font(.system(size: 13.5))
                        .foregroundStyle(Noir.ivory)
                } else {
                    Text("选择到账银行卡")
                        .font(.system(size: 13.5))
                        .foregroundStyle(.white.opacity(0.45))
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.25))
            }
            .padding(14)
            .background(Noir.noir2)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Noir.hairlineGold, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var signGuideCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("提现前需完成签约")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Noir.crimsonHot)
            Text("签约需进行一次人脸识别（由云账户提供），用于合规收款与代扣个税。")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.55))
            HStack(spacing: 10) {
                Button { openSignFlow() } label: {
                    HStack(spacing: 6) {
                        if vm.signURLLoading {
                            ProgressView().tint(.white).scaleEffect(0.7)
                        }
                        Text("去签约")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .background(LinearGradient(colors: [Noir.crimson, Noir.crimsonDeep, Noir.wine],
                                               startPoint: .topLeading, endPoint: .bottomTrailing))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(vm.signURLLoading || vm.signLoading)

                Button { refreshSignStatus() } label: {
                    HStack(spacing: 6) {
                        if vm.signLoading {
                            ProgressView().tint(Noir.goldLight).scaleEffect(0.7)
                        }
                        Text("刷新状态")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Noir.goldLight)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .background(Color.white.opacity(0.05))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Noir.hairlineGold, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(vm.signLoading || vm.signURLLoading)
            }
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(red: 0x3A/255, green: 0x1E/255, blue: 0x28/255))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Noir.crimson.opacity(0.25), lineWidth: 1))
    }

    private var ruleText: some View {
        Text(withdrawRuleText)
            .font(.system(size: 10.5))
            .foregroundStyle(.white.opacity(0.3))
            .frame(maxWidth: .infinity, alignment: .leading)
            .lineSpacing(3)
    }

    /// 提现说明：与安卓 WithdrawScreen 末尾文案逐字对齐（服务费 + 个税由平台代缴 + 各限额）
    private var withdrawRuleText: String {
        var text = "提现说明：提现申请提交后 1-3 个工作日到账。"
        if let cfg = vm.config {
            text += "。服务费 \(ratePercentText(cfg.taxRate))%"
            if let fixed = cfg.fixedFee, fixed > 0 {
                text += " + 单笔 \(fenToYuanPlain(fixed)) 元"
            }
            text += "，个人所得税由平台代缴。"
            if let minAmt = cfg.minAmount, minAmt > 0 {
                text += "最低提现 \(fenToYuanPlain(minAmt)) 元。"
            }
            if let maxAmt = cfg.maxSingleAmount, maxAmt > 0 {
                text += "单笔上限 \(fenToYuanPlain(maxAmt)) 元。"
            }
            if let maxCnt = cfg.maxDailyCount, maxCnt > 0 {
                text += "每日最多 \(maxCnt) 次。"
            }
            if let maxMonth = cfg.maxMonthlyAmount, maxMonth > 0 {
                text += "每月累计上限 \(fenToYuanPlain(maxMonth)) 元。"
            }
        }
        return text
    }

    private var canSubmit: Bool {
        !vm.submitting
            && !amountText.trimmingCharacters(in: .whitespaces).isEmpty
            && !vm.needsSign
    }

    private var submitButton: some View {
        Button {
            guard !vm.needsSign else { return }
            guard vm.precheck(amountYuan: amountText) else { return }
            payGuard.require { pwd in
                try await vm.applyWithPassword(amountYuan: amountText, payPassword: pwd)
            }
        } label: {
            Text(vm.submitting ? "提交中…" : "确认提现")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(canSubmit ? .white : .white.opacity(0.35))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(canSubmit
                    ? AnyShapeStyle(LinearGradient(colors: [Color(red: 0xD9/255, green: 0x04/255, blue: 0x29/255), Noir.crimsonDeep, Noir.wine],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing))
                    : AnyShapeStyle(Color.white.opacity(0.08)))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!canSubmit)
        .padding(.top, 6)
    }

    private func openSignFlow() {
        Task {
            if let url = await vm.fetchSignURL() {
                signURL = url
                showSign = true
            }
        }
    }

    private func refreshSignStatus() {
        Task {
            let ok = await vm.manualRefreshSignStatus()
            if ok {
                jjtShowToast(vm.needsSign ? "当前仍需完成签约" : "签约状态已更新")
            }
        }
    }

    private var cardPickerSheet: some View {
        VStack(spacing: 12) {
            Rectangle().fill(Noir.goldLine).frame(height: 1)
            HStack {
                Text("选择银行卡")
                    .font(.system(size: 16, weight: .bold, design: .serif))
                    .foregroundStyle(Noir.ivory)
                Spacer()
                Button { vm.dismissCardPicker() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.5))
                        .frame(width: 30, height: 30)
                        .background(Color.white.opacity(0.05))
                        .clipShape(Circle())
                }
            }
            if vm.cardsLoading {
                ProgressView().tint(Noir.gold).padding(30)
            } else if vm.cards.isEmpty {
                Text("暂无绑定银行卡")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.35))
                    .padding(30)
            } else {
                ForEach(vm.cards) { card in
                    Button { vm.selectCard(card) } label: {
                        HStack {
                            Text("\(card.bankName ?? "银行卡")（尾号 \(card.cardNo?.suffix(4) ?? "----")）")
                                .font(.system(size: 13.5))
                                .foregroundStyle(Noir.ivory)
                            Spacer()
                            if vm.selectedCard?.id == card.id {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Noir.gold)
                            }
                        }
                        .padding(14)
                        .background(Noir.noir2)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
            }
            Button {
                vm.dismissCardPicker()
                showCardManager = true
            } label: {
                Text("管理银行卡")
                    .font(.system(size: 13))
                    .foregroundStyle(Noir.gold)
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
    }
}

// MARK: - ViewModel（对齐安卓 WithdrawViewModel）

@MainActor
final class WithdrawViewModel: ObservableObject {

    @Published var balance: Int64 = 0              // 收益余额（分）
    @Published var config: WithdrawConfig?
    @Published var cards: [BankCardInfo] = []
    @Published var cardsLoading = false
    @Published var selectedCard: BankCardInfo?
    @Published var showCardPicker = false
    @Published var signStatus: YzhSignStatus?      // 云账户签约状态
    @Published var signLoading = false             // 手动刷新状态中
    @Published var signURLLoading = false          // 正在获取签约页地址
    @Published var signRequiredPrompt: String?     // 提现报未签约/4509 时的引导弹窗
    @Published var submitting = false
    @Published var error: String?
    @Published var success = false

    private var signStatusTask: Task<Void, Never>?

    /// 是否需要签约：优先用 sign/status 的 required；未返回时用 config.signRequired 兜底
    /// （渠道未启用/不在白名单时后端返回 required=false；status=2 已解约时 required=true）
    var needsSign: Bool {
        if let required = signStatus?.required { return required }
        if let status = signStatus?.status { return status != 1 }
        if let signed = signStatus?.signed { return !signed }
        return config?.signRequired ?? false
    }

    func load() {
        Task {
            balance = (try? await WalletAPI.getWallet("earnings").availableAmount) ?? 0
        }
        Task {
            config = try? await WithdrawAPI.config()
        }
        reloadCards()
    }

    /// 拉取签约状态（不强制 refresh）：进入页面、银行卡绑卡/换卡/删卡返回后调用，
    /// 尊重服务端「换卡置未签 / 4509 置未签」的本地状态
    func loadSignStatus() {
        signStatusTask?.cancel()
        signStatusTask = Task { [weak self] in
            guard let self else { return }
            do {
                let data = try await WithdrawAPI.signStatus()
                if Task.isCancelled { return }
                self.signStatus = data
            } catch {
                // 拉取失败保留当前状态；提现提交时由服务端兜底校验
            }
        }
    }

    /// 签约页回跳后刷新：签约回调可能比回跳晚 1~2 秒，
    /// 强制复查 + 最多重试 4 次（间隔 1.5 秒，共约 5 秒），避免提示消不掉
    func refreshAfterSign() {
        signStatusTask?.cancel()
        signStatusTask = Task { [weak self] in
            guard let self else { return }
            for attempt in 0..<4 {
                if attempt > 0 {
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    if Task.isCancelled { return }
                }
                do {
                    let data = try await WithdrawAPI.signStatus(refresh: true)
                    if Task.isCancelled { return }
                    self.signStatus = data
                    if data.required != true { return }
                } catch {
                    // 网络抖动继续重试
                }
            }
        }
    }

    /// 手动点「刷新状态」：强制向渠道复查并反馈结果
    @discardableResult
    func manualRefreshSignStatus() async -> Bool {
        signStatusTask?.cancel()
        signLoading = true
        defer { signLoading = false }
        do {
            let data = try await WithdrawAPI.signStatus(refresh: true)
            signStatus = data
            return true
        } catch {
            self.error = errorMessage(error)
            return false
        }
    }

    /// 取签约页 URL；返回 nil 表示已签约（已刷新状态）或获取失败（错误已写入 error）
    func fetchSignURL() async -> URL? {
        guard !signURLLoading else { return nil }
        signURLLoading = true
        defer { signURLLoading = false }
        do {
            let resp = try await WithdrawAPI.signUrl()
            if resp.signed == true {
                signStatusTask?.cancel()
                if let data = try? await WithdrawAPI.signStatus() {
                    signStatus = data
                }
                return nil
            }
            guard let raw = resp.url?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty,
                  let url = URL(string: raw) else {
                error = "获取签约页失败"
                return nil
            }
            return url
        } catch {
            self.error = errorMessage(error)
            return nil
        }
    }

    func clearSignRequiredPrompt() { signRequiredPrompt = nil }

    func reloadCards() {
        Task {
            guard let list = try? await WithdrawAPI.cards() else { return }
            cards = list
            // 已选卡若被删除则回退默认卡/首张，避免继续用失效卡提交
            if let selected = selectedCard {
                selectedCard = list.first { $0.id == selected.id }
            }
            if selectedCard == nil {
                selectedCard = list.first { $0.isDefault == true } ?? list.first
            }
        }
    }

    func showCardPickerSheet() {
        showCardPicker = true
        cardsLoading = true
        Task {
            if let list = try? await WithdrawAPI.cards() {
                cards = list
                if let selected = selectedCard {
                    selectedCard = list.first { $0.id == selected.id }
                }
                if selectedCard == nil {
                    selectedCard = list.first { $0.isDefault == true } ?? list.first
                }
            }
            cardsLoading = false
        }
    }

    func dismissCardPicker() { showCardPicker = false }
    func selectCard(_ card: BankCardInfo) {
        selectedCard = card
        showCardPicker = false
    }

    /// 本地校验（对齐安卓 precheck），通过后由 UI 弹支付密码
    func precheck(amountYuan: String) -> Bool {
        guard selectedCard != nil else { error = "请选择银行卡"; return false }
        guard let yuan = Double(amountYuan), yuan > 0 else { error = "金额格式错误"; return false }
        let cent = Int64((yuan * 100).rounded())
        if let cfg = config {
            if let minAmt = cfg.minAmount, minAmt > 0, cent < minAmt {
                error = "最低提现金额为 \(fenToYuan(minAmt)) 元"; return false
            }
            if let maxAmt = cfg.maxSingleAmount, maxAmt > 0, cent > maxAmt {
                error = "单笔提现上限为 \(fenToYuan(maxAmt)) 元"; return false
            }
            if cent - cfg.feeOf(cent) <= 0 {
                error = "扣除税费与手续费后无可到账金额"; return false
            }
        }
        if cent > balance {
            error = "提现金额不能超过可提现余额"; return false
        }
        return true
    }

    /// 支付密码确认后调用（普通失败抛异常交给 PayPasswordGuard 展示；
    /// 未签约/4509 等签约类错误：关闭密码弹层并引导去签约/刷新状态）
    func applyWithPassword(amountYuan: String, payPassword: String) async throws {
        guard let card = selectedCard, let yuan = Double(amountYuan) else { return }
        let cent = Int64((yuan * 100).rounded())
        submitting = true
        defer { submitting = false }
        do {
            _ = try await WithdrawAPI.apply(WithdrawReq(amount: cent, bankAccountId: card.id, payPassword: payPassword))
            success = true
        } catch {
            if isSignRequiredError(error) {
                signRequiredPrompt = errorMessage(error)
                // 先本地置为需签约，随后向服务端刷新最新状态（服务端 4509 已置未签）
                signStatus = YzhSignStatus(
                    required: true,
                    signed: false,
                    status: signStatus?.status ?? 0,
                    signedAt: signStatus?.signedAt
                )
                loadSignStatus()
            } else {
                throw error
            }
        }
    }

    private func isSignRequiredError(_ error: Error) -> Bool {
        guard let apiError = error as? APIError else { return false }
        guard case .business(let code, let message) = apiError else { return false }
        if code == WITHDRAW_SIGN_REQUIRED_CODE || code == YZH_BANK_CARD_MISMATCH_CODE {
            return true
        }
        return message.contains("重新签约")
            || message.contains("先完成提现签约")
            || message.contains("签约收款卡")
            || message.contains("签约账号")
    }

    private func errorMessage(_ error: Error) -> String {
        if let api = error as? APIError {
            return api.errorDescription ?? "操作失败"
        }
        return error.localizedDescription
    }

    func clearError() { error = nil }
}

/// 分 → 元文案（去尾零，对齐安卓 BigDecimal stripTrailingZeros）
private func fenToYuanPlain(_ fen: Int64) -> String {
    if fen % 100 == 0 { return String(fen / 100) }
    var text = String(format: "%.2f", Double(fen) / 100.0)
    while text.hasSuffix("0") { text.removeLast() }
    if text.hasSuffix(".") { text.removeLast() }
    return text
}

/// 税率百分比文案（0.07 → "7"，对齐安卓 BigDecimal multiply(100).stripTrailingZeros）
private func ratePercentText(_ rate: FlexibleDecimal?) -> String {
    guard let raw = rate?.value, let value = Double(raw) else { return "0" }
    let pct = value * 100
    if pct == pct.rounded() { return String(format: "%.0f", pct) }
    var text = String(format: "%.4f", pct)
    while text.hasSuffix("0") { text.removeLast() }
    if text.hasSuffix(".") { text.removeLast() }
    return text
}

import SwiftUI

/// 找回支付密码（忘记原密码）— 对齐安卓 PayPasswordResetScreen（PayPasswordSettingsScreen.kt）
/// 流程：实名二要素（姓名 + 身份证号）→ 短信验证码 → 新支付密码 → 确认新支付密码。
/// 实名信息须与已认证记录一致（后端比对，不重复调阿里云）；短信 scene=6 发至绑定手机号。
struct PayPasswordResetView: View {

    var onBack: (() -> Void)? = nil
    /// 重设成功回调（父页面据此失效旧「修改支付密码」流程状态）
    var onResetSuccess: (() -> Void)? = nil

    @StateObject private var vm = PayPasswordResetViewModel()
    @Environment(\.dismiss) private var dismiss

    // 步骤：0 实名核验 → 1 短信验证 → 2 新密码 → 3 确认新密码
    @State private var step = 0
    @State private var realName = ""
    @State private var idCard = ""
    @State private var smsCode = ""
    @State private var newPwd = ""
    /// 本地校验提示（两次密码不一致）；服务端错误走 vm.error
    @State private var localError: String?
    @State private var showResetSuccess = false

    private var errorMessage: String? { vm.error ?? localError }

    private var canSubmitRealname: Bool {
        !realName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && idCard.count == 18
            && !vm.submitting
    }

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                Rectangle()
                    .fill(Noir.goldLine)
                    .frame(height: 1)
                if vm.loading {
                    ProgressView()
                        .tint(Noir.crimson)
                        .scaleEffect(1.4)
                        .padding(.top, 28)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            if step == 0 {
                                realnameStep
                            } else if step == 1 {
                                smsStep
                            } else {
                                passwordStep
                            }

                            if vm.submitting {
                                Spacer().frame(height: 20)
                                ProgressView()
                                    .tint(Noir.gold)
                                    .scaleEffect(0.9)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 28)
                        .padding(.bottom, 24)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .jjtPageGestures()
        .onAppear { vm.load() }
        .onDisappear { vm.cancelPending() }
        .onChange(of: vm.done) { _, done in
            if done {
                onResetSuccess?()
                showResetSuccess = true
            }
        }
        .alert("提示", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { clearError() } }
        )) {
            Button("知道了") { clearError() }
        } message: {
            Text(errorMessage ?? "")
        }
        .alert("支付密码已重置", isPresented: $showResetSuccess) {
            Button("确定") { closeAfterSuccess() }
        }
    }

    // MARK: - 顶栏（对齐安卓 NoirPage：圆形返回钮 + 鎏金标题 + 英文副标 + 鎏金线）

    private var topBar: some View {
        HStack(spacing: 0) {
            Button {
                if let onBack { onBack() } else { dismiss() }
            } label: {
                ZStack {
                    Circle().fill(Color.white.opacity(0.05))
                    LucideIcon(name: "ic_lucide_chevron_left", size: 18, color: Color.white.opacity(0.7))
                }
                .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            Spacer()
            VStack(spacing: 0) {
                Text("找回支付密码")
                    .font(.system(size: 16, weight: .semibold, design: .serif))
                    .tracking(4)
                    .foregroundStyle(Noir.goldText)
                Text("RESET PAY PASSWORD")
                    .font(.system(size: 8.5, design: .serif).italic())
                    .tracking(2.5)
                    .foregroundStyle(Color.white.opacity(0.3))
            }
            Spacer()
            Color.clear.frame(width: 36, height: 36)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    // MARK: - 步骤 1：实名二要素

    private var realnameStep: some View {
        VStack(spacing: 0) {
            stepTitle("实名身份核验")
            Spacer().frame(height: 6)
            stepSubtitle("请输入实名认证时的姓名与身份证号")
            Spacer().frame(height: 24)

            resetInputField("真实姓名", text: $realName)
                .onChange(of: realName) { _, v in
                    if v.count > 30 { realName = String(v.prefix(30)) }
                }
            Spacer().frame(height: 12)
            resetInputField("身份证号", text: $idCard, capitalization: .characters)
                .onChange(of: idCard) { _, v in
                    let filtered = String(String(v.filter { $0.isLetter || $0.isNumber }).uppercased().prefix(18))
                    if filtered != v { idCard = filtered }
                }

            Spacer().frame(height: 28)
            ResetStepButton(text: "下一步", enabled: canSubmitRealname) {
                // 先做实名预校验（后端比对已认证记录），通过才进短信步
                vm.checkResetRealname(
                    realName: realName.trimmingCharacters(in: .whitespacesAndNewlines),
                    idCard: idCard
                ) {
                    step = 1
                }
            }
        }
    }

    // MARK: - 步骤 2：短信验证码

    private var smsStep: some View {
        VStack(spacing: 0) {
            stepTitle("验证绑定手机号")
            Spacer().frame(height: 6)
            stepSubtitle("验证码将发送至 \(maskPayMobile(vm.mobile))")
            Spacer().frame(height: 24)
            sendCodeButton
            Spacer().frame(height: 24)
            SixDigitCodeInput(
                enabled: !vm.submitting,
                hasError: vm.error != nil,
                length: 4,
                onComplete: { digits in
                    vm.clearError()
                    smsCode = digits
                    step = 2
                }
            )
            .id(step)
        }
    }

    private var sendCodeButton: some View {
        let disabled = vm.countdown > 0 || vm.smsSending
        let title = vm.smsSending ? "发送中…" : (vm.countdown > 0 ? "\(vm.countdown)s 后重发" : "获取验证码")
        return Button {
            vm.sendSmsCode()
        } label: {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(disabled ? Color.white.opacity(0.3) : Noir.gold)
                .padding(.horizontal, 22)
                .padding(.vertical, 8)
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .stroke(disabled ? Color.white.opacity(0.1) : Noir.gold.opacity(0.6), lineWidth: 1)
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    // MARK: - 步骤 3/4：新密码 + 确认

    private var passwordStep: some View {
        VStack(spacing: 0) {
            stepTitle(step == 3 ? "请再次输入新密码" : "请设置新的 6 位支付密码")
            Spacer().frame(height: 6)
            stepSubtitle("用于提现、发红包、兔币消费等资金操作")
            Spacer().frame(height: 28)
            SixDigitCodeInput(
                enabled: !vm.submitting,
                hasError: vm.error != nil,
                length: 6,
                onComplete: { digits in
                    vm.clearError()
                    if step == 2 {
                        newPwd = digits
                        step = 3
                    } else {
                        if digits != newPwd {
                            localError = "两次输入的密码不一致，请重新输入"
                            step = 2
                        } else {
                            vm.reset(
                                newPassword: digits,
                                smsCode: smsCode,
                                realName: realName.trimmingCharacters(in: .whitespacesAndNewlines),
                                idCard: idCard
                            )
                        }
                    }
                }
            )
            .id(step)
        }
    }

    // MARK: - 通用件

    private func stepTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Noir.ivory)
    }

    private func stepSubtitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(Color.white.opacity(0.35))
    }

    private func resetInputField(
        _ placeholder: String,
        text: Binding<String>,
        capitalization: TextInputAutocapitalization = .never
    ) -> some View {
        ZStack(alignment: .leading) {
            if text.wrappedValue.isEmpty {
                Text(placeholder)
                    .font(.system(size: 14))
                    .foregroundStyle(Color.white.opacity(0.25))
                    .allowsHitTesting(false)
            }
            TextField("", text: text)
                .font(.system(size: 14))
                .foregroundStyle(Noir.ivory)
                .tint(Noir.gold)
                .textInputAutocapitalization(capitalization)
                .autocorrectionDisabled()
                .textFieldStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }

    private func maskPayMobile(_ mobile: String) -> String {
        if mobile.count >= 7 {
            return "\(mobile.prefix(3))****\(mobile.suffix(4))"
        }
        return mobile.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "绑定手机号" : mobile
    }

    private func clearError() {
        vm.clearError()
        localError = nil
    }

    private func closeAfterSuccess() {
        if let onBack { onBack() } else { dismiss() }
    }
}

// MARK: - 子组件（对齐安卓 SixDigitInput / ResetStepButton）

/// 数字输入格（resetKey 变化时重建清空；短信验证码 4 位、支付密码 6 位）
private struct SixDigitCodeInput: View {

    let enabled: Bool
    let hasError: Bool
    var length: Int = 6
    let onComplete: (String) -> Void

    @State private var digits = ""
    @State private var lastCompleted = ""
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            TextField("", text: $digits)
                .keyboardType(.numberPad)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focused)
                .frame(width: 1, height: 1)
                .opacity(0.01)
                .disabled(!enabled)
                .onChange(of: digits) { _, newValue in
                    let filtered = String(newValue.filter(\.isNumber).prefix(length))
                    if filtered != newValue {
                        digits = filtered
                        return
                    }
                    if filtered.count < length {
                        lastCompleted = ""
                    }
                    guard enabled else { return }
                    if filtered.count == length, filtered != lastCompleted {
                        lastCompleted = filtered
                        onComplete(filtered)
                    }
                }

            HStack(spacing: 10) {
                ForEach(0..<length, id: \.self) { idx in
                    let filled = idx < digits.count
                    let isNext = idx == digits.count
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.white.opacity(0.05))
                        .frame(width: 46, height: 46)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(
                                    hasError ? Noir.crimsonHot.opacity(0.7)
                                        : isNext ? Noir.gold.opacity(0.7)
                                        : Color.white.opacity(0.12),
                                    lineWidth: 1
                                )
                        )
                        .overlay(
                            Circle()
                                .fill(filled ? Noir.ivory : Color.clear)
                                .frame(width: 10, height: 10)
                        )
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
        }
        .onAppear {
            if enabled { focused = true }
        }
        .onChange(of: enabled) { _, nowEnabled in
            if nowEnabled { focused = true }
        }
        .onChange(of: hasError) { _, nowError in
            if nowError {
                digits = ""
            } else if enabled {
                focused = true
            }
        }
    }
}

/// 找回流程的「下一步」按钮（暗夜鎏金风）
private struct ResetStepButton: View {

    let text: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: 14, weight: .semibold))
                .tracking(2)
                .foregroundStyle(enabled ? Color.white : Color.white.opacity(0.3))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    enabled
                        ? AnyShapeStyle(LinearGradient(colors: [Noir.crimson, Noir.wine],
                                                       startPoint: .leading, endPoint: .trailing))
                        : AnyShapeStyle(Color.white.opacity(0.06))
                )
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

// MARK: - ViewModel（对齐安卓 PayPasswordSettingsViewModel 找回相关部分）

@MainActor
final class PayPasswordResetViewModel: ObservableObject {

    @Published var loading = true
    @Published var hasPayPassword = false
    @Published var mobile = ""
    @Published var submitting = false
    @Published var smsSending = false
    @Published var countdown = 0
    @Published var error: String?
    @Published var done = false

    private var countdownTask: Task<Void, Never>?
    private var submitTask: Task<Void, Never>?

    func load() {
        Task {
            do {
                let status = try await PayPasswordAPI.status()
                hasPayPassword = status.hasPayPassword == true
            } catch {
                self.error = error.localizedDescription
            }
            // 加载绑定手机号（用于展示与发码）
            if let user = try? await UserAPI.getUserInfo(), let m = user.mobile, !m.isEmpty {
                mobile = m
            }
            loading = false
        }
    }

    /// 发送短信验证码（scene=6，后端强制发至绑定手机号）
    func sendSmsCode() {
        guard countdown == 0, !smsSending else { return }
        smsSending = true
        error = nil
        Task {
            do {
                _ = try await PayPasswordAPI.sendSmsCode(mobile: mobile)
                smsSending = false
                if Task.isCancelled { return }
                startCountdown()
            } catch {
                smsSending = false
                if Task.isCancelled { return }
                self.error = error.localizedDescription
            }
        }
    }

    private func startCountdown() {
        countdownTask?.cancel()
        countdown = 60
        countdownTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { break }
                guard let self, self.countdown > 0 else { break }
                self.countdown -= 1
            }
        }
    }

    /// 找回第一步：实名身份预校验（后端比对已认证记录），通过后回调进入短信步
    func checkResetRealname(realName: String, idCard: String, onPassed: @escaping () -> Void) {
        guard !submitting else { return }
        submitting = true
        error = nil
        submitTask?.cancel()
        submitTask = Task {
            do {
                _ = try await PayPasswordAPI.checkResetRealname(realName: realName, idCard: idCard)
                submitting = false
                onPassed()
            } catch {
                if Task.isCancelled {
                    submitting = false
                    return
                }
                submitting = false
                self.error = error.localizedDescription
            }
        }
    }

    /// 找回最后一步：提交重置（新密码 + 短信验证码 + 实名二要素）
    func reset(newPassword: String, smsCode: String, realName: String, idCard: String) {
        guard !submitting else { return }
        submitting = true
        error = nil
        submitTask?.cancel()
        submitTask = Task {
            do {
                _ = try await PayPasswordAPI.reset(newPassword: newPassword, smsCode: smsCode,
                                                  realName: realName, idCard: idCard)
                submitting = false
                done = true
            } catch {
                if Task.isCancelled {
                    submitting = false
                    return
                }
                submitting = false
                self.error = error.localizedDescription
            }
        }
    }

    func clearError() { error = nil }

    /// 页面退出/取消时取消倒计时与在途提交，避免残留状态或延迟回调
    func cancelPending() {
        countdownTask?.cancel()
        countdownTask = nil
        submitTask?.cancel()
        submitTask = nil
    }
}

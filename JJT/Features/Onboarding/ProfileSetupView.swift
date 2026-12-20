import SwiftUI
import PhotosUI
import UIKit

/// 完善资料流程（登录/注册成功后门禁进入；完整 01–08 共 8 步）
///
/// 入口只由 AppState 在登录成功时刻触发；已登录冷启动不进入。
/// 01–03 必填（无跳过）；04–08 可跳过（「以后再说」只前进不保存，08 跳过即结束流程）；
/// 每页「下一步」PUT 本页字段，成功才前进；step 0 返回二次确认退出。
struct ProfileSetupView: View {
    let onDone: () -> Void
    let onExit: () -> Void

    @StateObject private var vm = ProfileSetupViewModel()
    @State private var showExitConfirm = false

    var body: some View {
        Group {
            if vm.loading {
                loadingView
            } else if let message = vm.loadError {
                loadErrorView(message)
            } else {
                stepContainer
            }
        }
        .onAppear { vm.load() }
        .onChange(of: vm.done) { _, isDone in
            if isDone { onDone() }
        }
        .alert("退出完善资料？", isPresented: $showExitConfirm) {
            Button("退出", role: .destructive) { onExit() }
            Button("继续填写", role: .cancel) { }
        } message: {
            Text("资料仍未完善，退出后可在「我的 - 编辑资料」继续完善。")
        }
    }

    private var loadingView: some View {
        ZStack {
            RegBackground(tone: RegRed)
            ProgressView()
                .progressViewStyle(.circular)
                .tint(RegRed.accent)
            loadingBackOverlay
        }
    }

    private func loadErrorView(_ message: String) -> some View {
        ZStack {
            RegBackground(tone: RegRed)
            VStack(spacing: 18) {
                Text(message)
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                RegPrimaryButton(text: "重试", tone: RegRed, onClick: { vm.load() })
                    .frame(width: 180)
            }
            .padding(.horizontal, 32)
            loadingBackOverlay
        }
    }

    /// 加载中/加载失败也可返回退出（对齐安卓 BackHandler 在 loading/loadError 时同样生效）
    private var loadingBackOverlay: some View {
        VStack {
            HStack {
                RegBackButton(action: handleBack)
                Spacer()
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
    }

    private var stepContainer: some View {
        ZStack {
            stepView
                .id(vm.step)
                .transition(
                    .asymmetric(
                        insertion: AnyTransition.regSlideFade(offset: JJTMetrics.screenWidth / 3, opacity: 0),
                        removal: AnyTransition.regSlideFade(offset: -JJTMetrics.screenWidth / 4, opacity: 0)
                    )
                )
        }
        .animation(.easeOut(duration: 0.26), value: vm.step)
    }

    @ViewBuilder
    private var stepView: some View {
        switch vm.step {
        case .basic:
            FirstStepView(vm: vm, onBack: handleBack)
        case .hiddenAttr:
            HiddenStepView(vm: vm, onBack: handleBack)
        case .avatar:
            AvatarStepView(vm: vm, onBack: handleBack)
        case .roles:
            RolesStepView(vm: vm, onBack: handleBack)
        case .measure:
            MeasureStepView(vm: vm, onBack: handleBack)
        case .interests:
            InterestsStepView(vm: vm, onBack: handleBack)
        case .purpose:
            PurposeStepView(vm: vm, onBack: handleBack)
        case .hometown:
            HometownStepView(vm: vm, onBack: handleBack)
        }
    }

    private func handleBack() {
        if vm.saving { return }
        if vm.step == .basic {
            showExitConfirm = true
        } else {
            vm.back()
        }
    }
}

private struct RegSlideFadeModifier: ViewModifier {
    let offset: CGFloat
    let opacity: Double

    func body(content: Content) -> some View {
        content
            .offset(x: offset)
            .opacity(opacity)
    }
}

extension AnyTransition {
    static func regSlideFade(offset: CGFloat, opacity: Double) -> AnyTransition {
        .modifier(
            active: RegSlideFadeModifier(offset: offset, opacity: opacity),
            identity: RegSlideFadeModifier(offset: 0, opacity: 1)
        )
    }
}

// MARK: - 01 完善资料

private struct FirstStepView: View {
    @ObservedObject var vm: ProfileSetupViewModel
    let onBack: () -> Void

    private var tone: RegTone {
        if vm.sex == 1 { return RegBlue }
        if vm.sex == 2 { return RegRose }
        return RegRed
    }

    private var minYear: Int { ProfileSetupDate.components(Date()).year - 100 }
    private var maxYear: Int { ProfileSetupDate.components(Date()).year - 18 }
    private var yearList: [Int] { (0...82).map { maxYear - $0 } }

    private var birthdayParts: (year: Int, month: Int, day: Int) {
        ProfileSetupDate.components(vm.birthday)
    }
    private var safeYear: Int { min(max(birthdayParts.year, minYear), maxYear) }
    private var safeMonth: Int { min(max(birthdayParts.month, 1), 12) }
    private var maxDay: Int { ProfileSetupDate.daysInMonth(year: safeYear, month: safeMonth) }
    private var safeDay: Int { min(max(birthdayParts.day, 1), maxDay) }
    private var safeBirthday: Date {
        ProfileSetupDate.date(year: safeYear, month: safeMonth, day: safeDay) ?? vm.birthday
    }
    private var birthdayKey: String { ProfileSetupDate.format(safeBirthday) }
    private var yearIndex: Int { yearList.firstIndex(of: safeYear) ?? 0 }
    private var dayList: [Int] { Array(1...maxDay) }

    var body: some View {
        ZStack {
            RegBackground(tone: tone)
            VStack(spacing: 0) {
                topBar
                ScrollView(.vertical, showsIndicators: false) {
                    scrollContent
                }
                .scrollDismissesKeyboard(.interactively)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                footer
            }
            .padding(.horizontal, 24)
        }
        .onAppear { syncBirthdayIfNeeded() }
        .onChange(of: birthdayKey) { _, _ in syncBirthdayIfNeeded() }
    }

    private var topBar: some View {
        HStack {
            RegBackButton(action: onBack)
            Spacer()
        }
        .padding(.top, 12)
    }

    private var scrollContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            RegHeading(
                tone: tone,
                eyebrow: "YOUR FIRST IMPRESSION",
                title: "完善资料",
                subtitle: "让同频的人更快找到你"
            )
            genderSection
            Text("性别选择后不可更换")
                .font(.system(size: 10))
                .foregroundStyle(Color.white.opacity(0.4))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
            nicknameSection
            birthdaySection
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 8)
    }

    private var genderSection: some View {
        HStack(spacing: 10) {
            RegGenderCard(
                isMale: true,
                selected: vm.sex == 1,
                locked: vm.genderLocked,
                onClick: { vm.setSex(1) }
            )
            .frame(maxWidth: .infinity)
            RegGenderCard(
                isMale: false,
                selected: vm.sex == 2,
                locked: vm.genderLocked,
                onClick: { vm.setSex(2) }
            )
            .frame(maxWidth: .infinity)
        }
        .padding(.top, 18)
    }

    private var nicknameSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            RegNicknameField(
                value: vm.nickname,
                tone: tone,
                onValueChange: { vm.setNickname($0) },
                onRandom: { vm.setNickname(ProfileSetupRules.randomNickname()) }
            )
            Text("请勿输入数字或符号")
                .font(.system(size: 10))
                .foregroundStyle(Color.white.opacity(0.4))
                .padding(.top, 6)
                .padding(.leading, 2)
        }
    }

    private var birthdaySection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("生日")
                .font(.system(size: 11))
                .tracking(1)
                .foregroundStyle(Color.white.opacity(0.48))
                .padding(.top, 14)
                .padding(.bottom, 8)
            HStack(spacing: 8) {
                yearWheelBox
                monthWheelBox
                dayWheelBox
            }
            Text("未满 18 岁禁止使用")
                .font(.system(size: 10))
                .foregroundStyle(tone.accent)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
                .padding(.bottom, 8)
        }
    }

    private var yearWheelBox: some View {
        let years = yearList
        return RegWheelBox {
            RegWheel(
                values: years.map { String($0) },
                selectedIndex: yearIndex,
                onSelected: { index in
                    guard years.indices.contains(index) else { return }
                    let newYear = years[index]
                    let lastDay = ProfileSetupDate.daysInMonth(year: newYear, month: safeMonth)
                    if let picked = ProfileSetupDate.date(
                        year: newYear,
                        month: safeMonth,
                        day: min(safeDay, lastDay)
                    ) {
                        vm.setBirthday(picked)
                    }
                },
                unit: "年",
                tone: tone
            )
        }
        .frame(maxWidth: .infinity)
    }

    private var monthWheelBox: some View {
        RegWheelBox {
            RegWheel(
                values: (1...12).map { String($0) },
                selectedIndex: safeMonth - 1,
                onSelected: { index in
                    let newMonth = index + 1
                    let lastDay = ProfileSetupDate.daysInMonth(year: safeYear, month: newMonth)
                    if let picked = ProfileSetupDate.date(
                        year: safeYear,
                        month: newMonth,
                        day: min(safeDay, lastDay)
                    ) {
                        vm.setBirthday(picked)
                    }
                },
                unit: "月",
                tone: tone
            )
        }
        .frame(maxWidth: .infinity)
    }

    private var dayWheelBox: some View {
        let days = dayList
        return RegWheelBox {
            RegWheel(
                values: days.map { String($0) },
                selectedIndex: safeDay - 1,
                onSelected: { index in
                    let newDay = index + 1
                    guard days.indices.contains(index), (1...maxDay).contains(newDay) else { return }
                    if let picked = ProfileSetupDate.date(
                        year: safeYear,
                        month: safeMonth,
                        day: newDay
                    ) {
                        vm.setBirthday(picked)
                    }
                },
                unit: "日",
                tone: tone
            )
        }
        .frame(maxWidth: .infinity)
    }

    private var footer: some View {
        VStack(spacing: 0) {
            RegError(message: vm.error)
            RegPrimaryButton(
                text: "下一步",
                tone: tone,
                enabled: (vm.sex == 1 || vm.sex == 2) && vm.age >= 18,
                loading: vm.saving,
                onClick: { vm.next() }
            )
        }
        .padding(.bottom, 16)
    }

    private func syncBirthdayIfNeeded() {
        let clamped = safeBirthday
        if !ProfileSetupDate.sameDay(clamped, vm.birthday) {
            vm.setBirthday(clamped)
        }
    }
}

// MARK: - 02 隐藏属性

private struct HiddenStepView: View {
    @ObservedObject var vm: ProfileSetupViewModel
    let onBack: () -> Void

    private var tone: RegTone {
        guard let attrs = vm.options?.hiddenAttrs,
              let code = vm.hiddenAttr,
              let index = attrs.firstIndex(where: { $0.code == code }) else {
            return RegViolet
        }
        return RegTones[index % RegTones.count]
    }

    private var hasSelection: Bool {
        guard let hiddenAttr = vm.hiddenAttr else { return false }
        return !hiddenAttr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        RegScaffold(
            tone: tone,
            eyebrow: "ONLY FOR MATCHING",
            title: "隐藏属性",
            subtitle: "仅用于同好匹配，将对外保密展示",
            onBack: onBack,
            footer: {
                RegError(message: vm.error)
                RegPrimaryButton(
                    text: "下一步",
                    tone: tone,
                    enabled: hasSelection,
                    loading: vm.saving,
                    onClick: { vm.next() }
                )
            },
            content: {
                if let options = vm.options {
                    RegAttributeGrid(
                        attrs: options.hiddenAttrs,
                        selected: vm.hiddenAttr,
                        sex: vm.sex,
                        tone: tone,
                        onSelect: { vm.setHiddenAttr($0) }
                    )
                }
            }
        )
    }
}

// MARK: - 03 精美头像

private struct AvatarStepView: View {
    @ObservedObject var vm: ProfileSetupViewModel
    let onBack: () -> Void

    @State private var avatarItem: PhotosPickerItem?
    @State private var uploading = false

    private var hasAvatar: Bool {
        guard let avatar = vm.avatar else { return false }
        return !avatar.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        RegScaffold(
            tone: RegGold,
            eyebrow: "YOUR PORTRAIT",
            title: "精美头像",
            subtitle: "请使用本人照片，能获得更多青睐",
            onBack: onBack,
            footer: {
                RegError(message: vm.error)
                RegPrimaryButton(
                    text: "下一步",
                    tone: RegGold,
                    enabled: hasAvatar && !uploading,
                    loading: vm.saving || uploading,
                    onClick: { vm.next() }
                )
            },
            content: {
                RegAvatarPicker(
                    avatar: vm.avatar,
                    tone: RegGold,
                    uploading: uploading,
                    pickerItem: $avatarItem
                )
                RegAvatarExamples(tone: RegGold)
            }
        )
        .onChange(of: avatarItem) { _, picked in
            guard let item = picked else { return }
            avatarItem = nil
            uploadAvatar(item)
        }
    }

    private func uploadAvatar(_ item: PhotosPickerItem) {
        guard !uploading else { return }
        uploading = true
        vm.clearError()
        Task { @MainActor in
            defer { uploading = false }
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else {
                    vm.setError("上传失败，请重试")
                    return
                }
                let uploadData: Data
                let ext: String
                let mime: String
                if let prepared = ImageCompression.prepareForUpload(image, maxEdge: 1280) {
                    uploadData = prepared.data
                    ext = prepared.ext
                    mime = prepared.mime
                } else if let jpeg = image.jpegData(compressionQuality: 0.85) {
                    uploadData = jpeg
                    ext = "jpg"
                    mime = "image/jpeg"
                } else {
                    vm.setError("上传失败，请重试")
                    return
                }
                let url = try await APIClient.shared.uploadFile(
                    data: uploadData,
                    filename: "avatar_\(Int(Date().timeIntervalSince1970)).\(ext)",
                    mime: mime
                )
                if url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    vm.setError("上传失败，请重试")
                } else {
                    vm.setAvatar(url: url)
                }
            } catch let caught {
                // uploadFile 的 401 不走 APIClient.request 的刷新/通知链路：这里补发既有未授权通知回登录页
                if let apiError = caught as? APIError, case .unauthorized = apiError {
                    TokenManager.shared.clear()
                    NotificationCenter.default.post(name: .jjtUnauthorized, object: nil)
                    return
                }
                let message = caught.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
                vm.setError(message.isEmpty ? "上传失败，请重试" : message)
            }
        }
    }
}

#Preview {
    ProfileSetupView(onDone: {}, onExit: {})
}

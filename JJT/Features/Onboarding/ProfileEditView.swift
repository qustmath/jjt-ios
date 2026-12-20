import SwiftUI
import PhotosUI
import UIKit

/// 编辑资料（我的 → 更多服务 → 编辑资料）
/// 复用完善资料的选项/校验与 Reg* 组件，单页分组编辑；不走步骤门禁（加载不依赖 step）。
/// 性别只读；生日/身高体重/家乡/职业/收入用弹窗避免页面纵向滚动嵌套。
struct ProfileEditView: View {
    let onDone: () -> Void
    let onBack: () -> Void

    @StateObject private var vm = ProfileSetupViewModel()

    var body: some View {
        Group {
            if vm.loading {
                loadingView
            } else if let message = vm.loadError {
                loadErrorView(message)
            } else if let options = vm.options {
                ProfileEditContent(vm: vm, options: options, onBack: onBack)
            } else {
                loadErrorView("加载失败")
            }
        }
        .onAppear { vm.load() }
        .onChange(of: vm.done) { _, isDone in
            if isDone { onDone() }
        }
    }

    private var loadingView: some View {
        ZStack {
            RegBackground(tone: RegGold)
            ProgressView()
                .progressViewStyle(.circular)
                .tint(RegGold.accent)
            loadingBackOverlay
        }
    }

    private func loadErrorView(_ message: String) -> some View {
        ZStack {
            RegBackground(tone: RegGold)
            VStack(spacing: 18) {
                Text(message)
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                RegPrimaryButton(text: "重试", tone: RegGold, onClick: { vm.load() })
                    .frame(width: 180)
            }
            .padding(.horizontal, 32)
            loadingBackOverlay
        }
    }

    /// 加载中/加载失败也可返回（对齐安卓 BackHandler 与票 29 ProfileSetupView）
    private var loadingBackOverlay: some View {
        VStack {
            HStack {
                RegBackButton(action: onBack)
                Spacer()
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
    }
}

// MARK: - 编辑内容

private struct ProfileEditContent: View {
    @ObservedObject var vm: ProfileSetupViewModel
    let options: ProfileOptionsResp
    let onBack: () -> Void

    @State private var avatarItem: PhotosPickerItem?
    @State private var uploading = false
    @State private var tabIndex = 0
    @State private var showBirthday = false
    @State private var showMeasure = false
    @State private var showHometown = false
    @State private var showCareer = false
    @State private var showIncome = false
    @State private var showCustomInterest = false
    @State private var showCustomActivity = false
    @State private var infoAttr: OptionHiddenAttr?

    private var interestTotal: Int {
        vm.interests.count + vm.customInterests.count
    }

    private var activityTotal: Int {
        vm.activities.count + vm.customActivities.count
    }

    /// 兴趣服务端要求 2-6；原本就没填过的 0 视为「不改动」，允许保存
    private var interestsValid: Bool {
        (2...6).contains(interestTotal) ||
            (interestTotal == 0 && vm.originalInterestTotal == 0)
    }

    /// 想一起做的事允许清空（0 个）或 2-6 个
    private var activitiesValid: Bool {
        activityTotal == 0 || (2...6).contains(activityTotal)
    }

    private var sexLabel: String {
        if vm.sex == 1 { return "男生" }
        if vm.sex == 2 { return "女生" }
        return "未设置"
    }

    private var careerLabel: String {
        guard let code = vm.careerCode, !code.isEmpty else { return "未设置" }
        return options.careers.flatMap { $0.items }
            .first(where: { $0.code == code })?.label ?? "未设置"
    }

    private var incomeLabel: String {
        guard let code = vm.incomeCode, !code.isEmpty else { return "未设置" }
        return options.incomes.first(where: { $0.code == code })?.label ?? "未设置"
    }

    private var province: OptionProvince? {
        options.provinces.first(where: { $0.id == vm.provinceId }) ?? options.provinces.first
    }

    private var city: OptionItem? {
        guard let currentProvince = province, let cityId = vm.cityId else { return nil }
        return currentProvince.cities.first(where: { $0.code == String(cityId) })
    }

    private var hometownLabel: String {
        let parts: [String?] = [province?.name, city?.label]
        let joined = parts.compactMap { $0 }.joined(separator: " ")
        return joined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未设置" : joined
    }

    var body: some View {
        ZStack {
            RegScaffold(
                tone: RegGold,
                eyebrow: "PRIVATE PROFILE",
                title: "编辑资料",
                subtitle: "修改后点底部保存",
                onBack: onBack,
                footer: { footer },
                content: { content }
            )
            dialogs
        }
        .onChange(of: avatarItem) { _, picked in
            guard let item = picked else { return }
            avatarItem = nil
            uploadAvatar(item)
        }
    }

    private var footer: some View {
        VStack(spacing: 0) {
            RegError(message: vm.error)
            if !interestsValid || !activitiesValid {
                Text("兴趣需保留 2-6 个（当前 \(interestTotal) 个）；想一起做的事需为 0 个或 2-6 个（当前 \(activityTotal) 个）")
                    .font(.system(size: 11))
                    .foregroundStyle(RegPalette.error)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 6)
            }
            GeometryReader { geo in
                let spacing: CGFloat = 12
                let available = max(geo.size.width - spacing, 0)
                HStack(spacing: spacing) {
                    RegSecondaryButton(text: "取消", onClick: onBack)
                        .frame(width: available / 2.4)
                    RegPrimaryButton(
                        text: "保存",
                        tone: RegGold,
                        enabled: interestsValid && activitiesValid,
                        loading: vm.saving || uploading,
                        onClick: { vm.saveAll() }
                    )
                    .frame(width: available * 1.4 / 2.4)
                }
            }
            .frame(height: 54)
        }
    }

    @ViewBuilder private var content: some View {
        basicSection
        hiddenAttrSection
        rolesSection
        interestsSection
        purposeSection
        hometownSection
        Spacer().frame(height: 8)
    }

    // MARK: - 分组

    private var basicSection: some View {
        EditSection("基本资料") {
            RegAvatarPicker(
                avatar: vm.avatar,
                tone: RegGold,
                uploading: uploading,
                pickerItem: $avatarItem,
                compact: true
            )
            RegNicknameField(
                value: vm.nickname,
                tone: RegGold,
                onValueChange: { vm.setNickname($0) },
                onRandom: { vm.setNickname(ProfileSetupRules.randomNickname()) }
            )
            EditValueRow("生日", formatBirthday(vm.birthday), onClick: { showBirthday = true })
            EditValueRow("性别", sexLabel, enabled: false)
            EditValueRow(
                "身高 / 体重",
                "\(vm.height) cm / \(vm.weight) kg",
                onClick: { showMeasure = true }
            )
            EditValueRow("职业", careerLabel, onClick: { showCareer = true })
            EditValueRow("收入", incomeLabel, onClick: { showIncome = true })
        }
    }

    private var hiddenAttrSection: some View {
        EditSection("隐藏属性") {
            RegAttributeGrid(
                attrs: options.hiddenAttrs,
                selected: vm.hiddenAttr,
                sex: vm.sex,
                tone: RegGold,
                onSelect: { vm.setHiddenAttr($0) },
                onShowTip: { infoAttr = $0 }
            )
            Text("仅用于同好匹配，不会在他人主页展示")
                .font(.system(size: 10))
                .foregroundStyle(Color.white.opacity(0.35))
                .padding(.top, 8)
        }
    }

    private var rolesSection: some View {
        EditSection("角色偏好（1-3 项）") {
            RegChipFlow(
                items: options.roles.map { OptionItem(code: $0.code, label: $0.label) },
                selected: Set(vm.roles),
                tone: RegGold,
                totalSelected: vm.roles.count,
                maxSelected: 3,
                onToggle: { vm.toggleRole($0) }
            )
        }
    }

    private var interestsSection: some View {
        EditSection("兴趣标签（2-6 个）") {
            RegInterestGrid(
                tabs: options.interestTabs,
                tabIndex: tabIndex,
                selected: vm.interests,
                totalSelected: interestTotal,
                maxSelected: 6,
                tone: RegGold,
                onTab: { tabIndex = $0 },
                onToggle: { vm.toggleInterest($0) }
            )
            Text("自定义标签")
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.48))
                .padding(.top, 12)
                .padding(.bottom, 6)
            RegChipFlow(
                items: [],
                selected: [],
                tone: RegGold,
                totalSelected: interestTotal,
                maxSelected: 6,
                custom: vm.customInterests,
                onAddCustom: { showCustomInterest = true },
                onRemoveCustom: { vm.removeCustomInterest($0) },
                onToggle: { _ in }
            )
        }
    }

    private var purposeSection: some View {
        EditSection("交友目的") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(options.purposes.enumerated()), id: \.offset) { _, purpose in
                    RegSelectCard(
                        label: purpose.label,
                        selected: vm.purpose == purpose.code,
                        tone: RegGold,
                        trailingDot: true,
                        onClick: { vm.setPurpose(purpose.code) }
                    )
                }
            }
            Text("想一起做的事（2-6 个，含自定义）")
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.48))
                .padding(.top, 12)
                .padding(.bottom, 8)
            RegChipFlow(
                items: options.activities,
                selected: vm.activities,
                tone: RegGold,
                totalSelected: activityTotal,
                maxSelected: 6,
                custom: vm.customActivities,
                onAddCustom: { showCustomActivity = true },
                onRemoveCustom: { vm.removeCustomActivity($0) },
                onToggle: { vm.toggleActivity($0) }
            )
        }
    }

    private var hometownSection: some View {
        EditSection("你的家乡") {
            EditValueRow("家乡", hometownLabel, onClick: { showHometown = true })
        }
    }

    // MARK: - 弹层

    @ViewBuilder private var dialogs: some View {
        if showBirthday {
            BirthdayDialog(vm: vm, onDismiss: { showBirthday = false })
        }
        if showMeasure {
            MeasureDialog(vm: vm, onDismiss: { showMeasure = false })
        }
        if showHometown {
            HometownDialog(vm: vm, options: options, onDismiss: { showHometown = false })
        }
        if showCareer {
            CareerDialog(vm: vm, options: options, onDismiss: { showCareer = false })
        }
        if showIncome {
            IncomeDialog(vm: vm, options: options, onDismiss: { showIncome = false })
        }
        if showCustomInterest {
            RegCustomTagDialog(
                title: "自定义兴趣标签",
                onDismiss: { showCustomInterest = false },
                onConfirm: { text in vm.addCustomInterest(text) }
            )
        }
        if showCustomActivity {
            RegCustomTagDialog(
                title: "自定义想一起做的事",
                onDismiss: { showCustomActivity = false },
                onConfirm: { text in vm.addCustomActivity(text) }
            )
        }
        if let attr = infoAttr {
            RegInfoDialog(
                title: "属性说明",
                label: attr.label,
                text: attr.tip ?? "",
                onDismiss: { infoAttr = nil }
            )
        }
    }

    // MARK: - 头像上传（沿用票 29 03 页压缩 + 上传 + 401 处理）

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

    private func formatBirthday(_ date: Date) -> String {
        let c = ProfileSetupDate.components(date)
        return "\(c.year)年\(c.month)月\(c.day)日"
    }
}

// MARK: - 分组与行

/// 分组标题 + 卡片容器（对齐安卓 ProfileEditScreen.EditSection）
private struct EditSection<Content: View>: View {
    let title: String
    private let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .tracking(1)
                .foregroundStyle(RegGold.accent)
                .padding(.top, 14)
                .padding(.bottom, 8)
            VStack(alignment: .leading, spacing: 8) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Color.white.opacity(0.03))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.07), lineWidth: 1)
            )
        }
    }
}

/// 可点击值行（生日/性别只读/身高体重/职业/收入/家乡，对齐安卓 EditValueRow）
private struct EditValueRow: View {
    let label: String
    let value: String
    let enabled: Bool
    let onClick: () -> Void

    init(_ label: String, _ value: String, enabled: Bool = true, onClick: @escaping () -> Void = {}) {
        self.label = label
        self.value = value
        self.enabled = enabled
        self.onClick = onClick
    }

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 0) {
                Text(label)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.45))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(value)
                    .font(.system(size: 13))
                    .foregroundStyle(enabled ? RegPalette.ivory : Color.white.opacity(0.4))
                if enabled {
                    Text("›")
                        .font(.system(size: 18))
                        .foregroundStyle(Color.white.opacity(0.3))
                        .padding(.leading, 6)
                }
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

// MARK: - 弹窗底座（暗色卡片：遮罩 #CC000000 点外关闭、#1C1B20、圆角 20、标题 ivory、确定 accent）

private struct EditDialogShell<Content: View>: View {
    let title: String
    let onDismiss: () -> Void
    private let content: Content

    init(title: String, onDismiss: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.title = title
        self.onDismiss = onDismiss
        self.content = content()
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.8)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(RegPalette.ivory)
                content
                    .padding(.top, 14)
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Button(action: onDismiss) {
                        Text("确定")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(RegGold.accent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 10)
            }
            .padding(20)
            .background(Color(red: 0x1C/255, green: 0x1B/255, blue: 0x20/255))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
            .padding(.horizontal, 28)
        }
    }
}

private struct EditDialogScrollHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// 弹窗内可滚动内容：内容不足时按实际高度，最高 420（对齐安卓 heightIn(max = 420.dp)）
private struct EditScrollArea<Content: View>: View {
    private let content: Content
    @State private var contentHeight: CGFloat = 0

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    GeometryReader { geo in
                        Color.clear.preference(key: EditDialogScrollHeightKey.self, value: geo.size.height)
                    }
                )
        }
        .frame(height: min(max(contentHeight, 1), 420))
        .onPreferenceChange(EditDialogScrollHeightKey.self) { height in
            contentHeight = height
        }
    }
}

// MARK: - 生日弹窗（年月日三滚轮）

private struct BirthdayDialog: View {
    @ObservedObject var vm: ProfileSetupViewModel
    let onDismiss: () -> Void

    private var years: [Int] {
        let currentYear = ProfileSetupDate.components(Date()).year
        return (0...82).map { currentYear - 18 - $0 }
    }

    private var parts: (year: Int, month: Int, day: Int) {
        ProfileSetupDate.components(vm.birthday)
    }

    private var safeYear: Int {
        let list = years
        let minYear = list.last ?? 1900
        let maxYear = list.first ?? 2000
        return min(max(parts.year, minYear), maxYear)
    }

    private var safeMonth: Int {
        min(max(parts.month, 1), 12)
    }

    private var maxDay: Int {
        ProfileSetupDate.daysInMonth(year: safeYear, month: safeMonth)
    }

    private var safeDay: Int {
        min(max(parts.day, 1), maxDay)
    }

    private var yearIndex: Int {
        years.firstIndex(of: safeYear) ?? 0
    }

    private var dayValues: [String] {
        (1...maxDay).map { String($0) }
    }

    var body: some View {
        EditDialogShell(title: "生日", onDismiss: onDismiss) {
            HStack(alignment: .top, spacing: 8) {
                yearWheel
                monthWheel
                dayWheel
            }
        }
    }

    private var yearWheel: some View {
        let list = years
        return RegWheel(
            values: list.map { String($0) },
            selectedIndex: yearIndex,
            onSelected: { index in
                guard list.indices.contains(index) else { return }
                let newYear = list[index]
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
            tone: RegGold,
            height: 150,
            rowHeight: 42
        )
        .frame(maxWidth: .infinity)
    }

    private var monthWheel: some View {
        RegWheel(
            values: (1...12).map { String($0) },
            selectedIndex: safeMonth - 1,
            onSelected: { index in
                let newMonth = index + 1
                guard (1...12).contains(newMonth) else { return }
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
            tone: RegGold,
            height: 150,
            rowHeight: 42
        )
        .frame(maxWidth: .infinity)
    }

    private var dayWheel: some View {
        RegWheel(
            values: dayValues,
            selectedIndex: safeDay - 1,
            onSelected: { index in
                let newDay = index + 1
                guard (1...maxDay).contains(newDay) else { return }
                if let picked = ProfileSetupDate.date(
                    year: safeYear,
                    month: safeMonth,
                    day: newDay
                ) {
                    vm.setBirthday(picked)
                }
            },
            unit: "日",
            tone: RegGold,
            height: 150,
            rowHeight: 42
        )
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 身高体重弹窗（左右双滚轮）

private struct MeasureDialog: View {
    @ObservedObject var vm: ProfileSetupViewModel
    let onDismiss: () -> Void

    private static let heightValues = (140...210).map { String($0) }
    private static let weightValues = (35...125).map { String($0) }

    private var heightIndex: Int {
        min(max(vm.height - 140, 0), 70)
    }

    private var weightIndex: Int {
        min(max(vm.weight - 35, 0), 90)
    }

    var body: some View {
        EditDialogShell(title: "身高与体重", onDismiss: onDismiss) {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 0) {
                    Text("身高")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.5))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                    RegWheel(
                        values: Self.heightValues,
                        selectedIndex: heightIndex,
                        onSelected: { index in
                            guard Self.heightValues.indices.contains(index) else { return }
                            vm.setHeight(140 + index)
                        },
                        unit: "cm",
                        tone: RegGold,
                        height: 150,
                        rowHeight: 42
                    )
                    .padding(.top, 6)
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 0) {
                    Text("体重")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.5))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                    RegWheel(
                        values: Self.weightValues,
                        selectedIndex: weightIndex,
                        onSelected: { index in
                            guard Self.weightValues.indices.contains(index) else { return }
                            vm.setWeight(35 + index)
                        },
                        unit: "kg",
                        tone: RegGold,
                        height: 150,
                        rowHeight: 42
                    )
                    .padding(.top, 6)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

// MARK: - 家乡弹窗（省市双滚轮）

private struct HometownDialog: View {
    @ObservedObject var vm: ProfileSetupViewModel
    let options: ProfileOptionsResp
    let onDismiss: () -> Void

    private var provinceIndex: Int {
        guard !options.provinces.isEmpty else { return 0 }
        let found = options.provinces.firstIndex(where: { $0.id == vm.provinceId }) ?? 0
        return min(max(found, 0), options.provinces.count - 1)
    }

    private var province: OptionProvince? {
        guard options.provinces.indices.contains(provinceIndex) else { return nil }
        return options.provinces[provinceIndex]
    }

    private var cities: [OptionItem] {
        province?.cities ?? []
    }

    private var cityIndex: Int {
        guard !cities.isEmpty else { return 0 }
        let target = vm.cityId.map { String($0) } ?? ""
        let found = cities.firstIndex(where: { $0.code == target }) ?? 0
        return min(max(found, 0), cities.count - 1)
    }

    var body: some View {
        EditDialogShell(title: "你的家乡", onDismiss: onDismiss) {
            if options.provinces.isEmpty {
                Text("暂无可选地区，请稍后重试")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    RegWheel(
                        values: options.provinces.map { $0.name },
                        selectedIndex: provinceIndex,
                        onSelected: { index in
                            guard options.provinces.indices.contains(index) else { return }
                            vm.selectProvince(options.provinces[index].id)
                        },
                        tone: RegGold,
                        height: 150,
                        rowHeight: 42
                    )
                    .frame(maxWidth: .infinity)

                    RegWheel(
                        values: cities.map { $0.label },
                        selectedIndex: cityIndex,
                        onSelected: { index in
                            guard cities.indices.contains(index),
                                  let cityValue = Int(cities[index].code) else { return }
                            vm.selectCity(cityValue)
                        },
                        tone: RegGold,
                        height: 150,
                        rowHeight: 42
                    )
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

// MARK: - 职业弹窗

private struct CareerDialog: View {
    @ObservedObject var vm: ProfileSetupViewModel
    let options: ProfileOptionsResp
    let onDismiss: () -> Void

    private var unsetSelected: Set<String> {
        vm.careerCode == "" ? [""] : []
    }

    private var groupSelected: Set<String> {
        guard let code = vm.careerCode, !code.isEmpty else { return [] }
        return [code]
    }

    private var groupTotalSelected: Int {
        vm.careerCode != nil ? 1 : 0
    }

    var body: some View {
        EditDialogShell(title: "职业", onDismiss: onDismiss) {
            EditScrollArea {
                VStack(alignment: .leading, spacing: 12) {
                    Text("未设置")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.45))
                    RegChipFlow(
                        items: [OptionItem(code: "", label: "未设置")],
                        selected: unsetSelected,
                        tone: RegGold,
                        totalSelected: vm.careerCode != nil ? 1 : 0,
                        maxSelected: 1,
                        singleSelect: true,
                        onToggle: { _ in vm.setCareer("") }
                    )
                    ForEach(Array(options.careers.enumerated()), id: \.offset) { _, group in
                        Text(group.label)
                            .font(.system(size: 11))
                            .foregroundStyle(Color.white.opacity(0.45))
                        RegChipFlow(
                            items: group.items,
                            selected: groupSelected,
                            tone: RegGold,
                            totalSelected: groupTotalSelected,
                            maxSelected: 1,
                            singleSelect: true,
                            onToggle: { code in vm.setCareer(code) }
                        )
                    }
                }
            }
        }
    }
}

// MARK: - 收入弹窗

private struct IncomeDialog: View {
    @ObservedObject var vm: ProfileSetupViewModel
    let options: ProfileOptionsResp
    let onDismiss: () -> Void

    private var items: [OptionItem] {
        [OptionItem(code: "", label: "未设置")] + options.incomes
    }

    private var selected: Set<String> {
        guard let code = vm.incomeCode else { return [] }
        return [code]
    }

    var body: some View {
        EditDialogShell(title: "收入", onDismiss: onDismiss) {
            EditScrollArea {
                RegChipFlow(
                    items: items,
                    selected: selected,
                    tone: RegGold,
                    totalSelected: vm.incomeCode != nil ? 1 : 0,
                    maxSelected: 1,
                    singleSelect: true,
                    onToggle: { code in vm.setIncome(code) }
                )
            }
        }
    }
}

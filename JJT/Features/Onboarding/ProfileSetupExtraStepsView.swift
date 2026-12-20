import SwiftUI

// MARK: - 04 角色偏好

struct RolesStepView: View {
    @ObservedObject var vm: ProfileSetupViewModel
    let onBack: () -> Void

    @State private var infoRole: OptionRole? = nil

    private var tone: RegTone {
        guard let roles = vm.options?.roles,
              let lastIndex = roles.lastIndex(where: { vm.roles.contains($0.code) }) else {
            return RegViolet
        }
        return RegTones[lastIndex % RegTones.count]
    }

    var body: some View {
        ZStack {
            RegScaffold(
                tone: tone,
                eyebrow: "PRIVATE PROFILE",
                title: "你的角色偏好",
                subtitle: "选择 1-3 项最贴合你的相处角色（已选 \(vm.roles.count) 项）",
                progress: (1, 5),
                onBack: onBack,
                footer: {
                    RegSkipNextFooter(
                        tone: tone,
                        error: vm.error,
                        primaryText: "下一步",
                        primaryEnabled: !vm.roles.isEmpty,
                        loading: vm.saving,
                        onSkip: { vm.skip() },
                        onNext: { vm.next() }
                    )
                },
                content: {
                    rolesContent
                }
            )
            if let role = infoRole {
                RegInfoDialog(
                    title: "角色说明",
                    label: role.label,
                    text: role.desc ?? "",
                    onDismiss: { infoRole = nil }
                )
            }
        }
    }

    @ViewBuilder private var rolesContent: some View {
        if let options = vm.options {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(options.roles.enumerated()), id: \.offset) { index, role in
                    RegSelectCard(
                        label: role.label,
                        selected: vm.roles.contains(role.code),
                        tone: RegTones[index % RegTones.count],
                        desc: role.desc,
                        muted: vm.roles.count >= 3 && !vm.roles.contains(role.code),
                        info: { infoRole = role },
                        onClick: { vm.toggleRole(role.code) }
                    )
                }
            }
        }
    }
}

// MARK: - 05 身高体重

struct MeasureStepView: View {
    @ObservedObject var vm: ProfileSetupViewModel
    let onBack: () -> Void

    private static let heightValues = (140...210).map { String($0) }
    private static let weightValues = (35...125).map { String($0) }

    private var careerItems: [OptionItem] {
        let groups = vm.options?.careers ?? []
        let grouped = groups.flatMap { group in
            group.items.map { item in
                OptionItem(code: item.code, label: "\(group.label)·\(item.label)")
            }
        }
        return [OptionItem(code: "", label: "未设置")] + grouped
    }

    private var incomeItems: [OptionItem] {
        [OptionItem(code: "", label: "未设置")] + (vm.options?.incomes ?? [])
    }

    private var careerSelected: Set<String> {
        guard let code = vm.careerCode else { return [] }
        return [code]
    }

    private var incomeSelected: Set<String> {
        guard let code = vm.incomeCode else { return [] }
        return [code]
    }

    private var heightIndex: Int {
        min(max(vm.height - 140, 0), 70)
    }

    private var weightIndex: Int {
        min(max(vm.weight - 35, 0), 90)
    }

    var body: some View {
        RegScaffold(
            tone: RegGold,
            eyebrow: "PRIVATE PROFILE",
            title: "身高与体重",
            subtitle: "真实数据让匹配更精准",
            progress: (2, 5),
            onBack: onBack,
            footer: {
                RegSkipNextFooter(
                    tone: RegGold,
                    error: vm.error,
                    primaryText: "下一步",
                    primaryEnabled: true,
                    loading: vm.saving,
                    onSkip: { vm.skip() },
                    onNext: { vm.next() }
                )
            },
            content: {
                measurePanel
                hintRow
                Spacer().frame(height: 18)
                careerIncomePanel
            }
        )
    }

    private var measurePanel: some View {
        RegPanel(tone: RegGold) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 0) {
                    Spacer(minLength: 0)
                    RegMeasureValue(value: vm.height, unit: "cm", tone: RegGold)
                    Rectangle()
                        .fill(RegGold.rgb.opacity(0.25))
                        .frame(width: 1, height: 24)
                        .padding(.horizontal, 22)
                    RegMeasureValue(value: vm.weight, unit: "kg", tone: RegGold)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity)
                HStack(alignment: .top, spacing: 16) {
                    measureWheelColumn(
                        title: "身高",
                        values: Self.heightValues,
                        selectedIndex: heightIndex,
                        unit: "cm",
                        onSelected: { index in vm.setHeight(140 + index) }
                    )
                    measureWheelColumn(
                        title: "体重",
                        values: Self.weightValues,
                        selectedIndex: weightIndex,
                        unit: "kg",
                        onSelected: { index in vm.setWeight(35 + index) }
                    )
                }
                .padding(.top, 14)
            }
            .padding(16)
        }
    }

    private func measureWheelColumn(
        title: String,
        values: [String],
        selectedIndex: Int,
        unit: String,
        onSelected: @escaping (Int) -> Void
    ) -> some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.45))
                .frame(maxWidth: .infinity)
            RegWheel(
                values: values,
                selectedIndex: selectedIndex,
                onSelected: onSelected,
                unit: unit,
                tone: RegGold
            )
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
    }

    private var hintRow: some View {
        Text("上下滑动刻度 · 松手自动吸附")
            .font(.system(size: 10))
            .tracking(1)
            .foregroundStyle(Color.white.opacity(0.28))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 14)
    }

    private var careerIncomePanel: some View {
        RegPanel(tone: RegGold) {
            VStack(alignment: .leading, spacing: 0) {
                Text("职业 / 收入（可选，可跳过）")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.white.opacity(0.45))
                RegChipFlow(
                    items: careerItems,
                    selected: careerSelected,
                    tone: RegGold,
                    totalSelected: vm.careerCode == nil ? 0 : 1,
                    maxSelected: 1,
                    singleSelect: true,
                    onToggle: { code in vm.setCareer(code) }
                )
                .padding(.top, 10)
                RegChipFlow(
                    items: incomeItems,
                    selected: incomeSelected,
                    tone: RegGold,
                    totalSelected: vm.incomeCode == nil ? 0 : 1,
                    maxSelected: 1,
                    singleSelect: true,
                    onToggle: { code in vm.setIncome(code) }
                )
                .padding(.top, 10)
            }
            .padding(16)
        }
    }
}

private struct RegMeasureValue: View {
    let value: Int
    let unit: String
    let tone: RegTone

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            Text("\(value)")
                .font(.system(size: 26, weight: .medium, design: .serif))
                .foregroundStyle(tone.accent)
            Text(unit)
                .font(.system(size: 10))
                .foregroundStyle(Color.white.opacity(0.32))
                .padding(.leading, 3)
                .padding(.bottom, 3)
        }
    }
}

// MARK: - 06 兴趣标签

struct InterestsStepView: View {
    @ObservedObject var vm: ProfileSetupViewModel
    let onBack: () -> Void

    @State private var tabIndex = 0
    @State private var showCustom = false

    private var allItems: [OptionItem] {
        (vm.options?.interestTabs ?? []).flatMap { $0.items }
    }

    private var tone: RegTone {
        guard let lastIndex = allItems.lastIndex(where: { vm.interests.contains($0.code) }) else {
            return RegRed
        }
        return RegTones[lastIndex % RegTones.count]
    }

    private var total: Int {
        vm.interests.count + vm.customInterests.count
    }

    var body: some View {
        ZStack {
            RegScaffold(
                tone: tone,
                eyebrow: "PRIVATE PROFILE",
                title: "兴趣标签",
                subtitle: "最少 2 个，最多 6 个（已选 \(total) 个）",
                progress: (3, 5),
                onBack: onBack,
                footer: {
                    RegSkipNextFooter(
                        tone: tone,
                        error: vm.error,
                        primaryText: "下一步",
                        primaryEnabled: (2...6).contains(total),
                        loading: vm.saving,
                        onSkip: { vm.skip() },
                        onNext: { vm.next() }
                    )
                },
                content: {
                    interestsContent
                }
            )
            if showCustom {
                RegCustomTagDialog(
                    title: "自定义兴趣标签",
                    onDismiss: { showCustom = false },
                    onConfirm: { text in vm.addCustomInterest(text) }
                )
            }
        }
    }

    @ViewBuilder private var interestsContent: some View {
        if let options = vm.options {
            RegInterestGrid(
                tabs: options.interestTabs,
                tabIndex: tabIndex,
                selected: vm.interests,
                totalSelected: total,
                maxSelected: 6,
                tone: tone,
                onTab: { tabIndex = $0 },
                onToggle: { vm.toggleInterest($0) }
            )
        }
        Text("自定义标签")
            .font(.system(size: 11))
            .tracking(1)
            .foregroundStyle(Color.white.opacity(0.48))
            .padding(.top, 16)
            .padding(.bottom, 8)
        RegChipFlow(
            items: [],
            selected: [],
            tone: tone,
            totalSelected: total,
            maxSelected: 6,
            custom: vm.customInterests,
            onAddCustom: { showCustom = true },
            onRemoveCustom: { tag in vm.removeCustomInterest(tag) },
            onToggle: { _ in }
        )
    }
}

// MARK: - 07 交友目的

struct PurposeStepView: View {
    @ObservedObject var vm: ProfileSetupViewModel
    let onBack: () -> Void

    @State private var showCustom = false

    private var tone: RegTone {
        guard let purposes = vm.options?.purposes,
              let index = purposes.firstIndex(where: { $0.code == vm.purpose }) else {
            return RegRed
        }
        return RegTones[index % RegTones.count]
    }

    private var total: Int {
        vm.activities.count + vm.customActivities.count
    }

    private var primaryEnabled: Bool {
        (total == 0 && vm.purpose != nil) || (2...6).contains(total)
    }

    var body: some View {
        ZStack {
            RegScaffold(
                tone: tone,
                eyebrow: "PRIVATE PROFILE",
                title: "交友目的",
                subtitle: "你希望以什么方式认识新朋友",
                progress: (4, 5),
                onBack: onBack,
                footer: {
                    RegSkipNextFooter(
                        tone: tone,
                        error: vm.error,
                        primaryText: "下一步",
                        primaryEnabled: primaryEnabled,
                        loading: vm.saving,
                        onSkip: { vm.skip() },
                        onNext: { vm.next() }
                    )
                },
                content: {
                    purposeContent
                }
            )
            if showCustom {
                RegCustomTagDialog(
                    title: "自定义想一起做的事",
                    onDismiss: { showCustom = false },
                    onConfirm: { text in vm.addCustomActivity(text) }
                )
            }
        }
    }

    @ViewBuilder private var purposeContent: some View {
        if let options = vm.options {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(options.purposes.enumerated()), id: \.offset) { index, purpose in
                    RegSelectCard(
                        label: purpose.label,
                        selected: vm.purpose == purpose.code,
                        tone: RegTones[index % RegTones.count],
                        trailingDot: true,
                        onClick: { vm.setPurpose(purpose.code) }
                    )
                }
            }
            Text("想一起做的事 · 选填，填就选 2-6 个（已选 \(total) 个）")
                .font(.system(size: 11))
                .tracking(1)
                .foregroundStyle(Color.white.opacity(0.48))
                .padding(.top, 16)
                .padding(.bottom, 10)
            RegChipFlow(
                items: options.activities,
                selected: vm.activities,
                tone: tone,
                totalSelected: total,
                maxSelected: 6,
                custom: vm.customActivities,
                onAddCustom: { showCustom = true },
                onRemoveCustom: { tag in vm.removeCustomActivity(tag) },
                onToggle: { code in vm.toggleActivity(code) }
            )
        }
    }
}

// MARK: - 08 你的家乡

struct HometownStepView: View {
    @ObservedObject var vm: ProfileSetupViewModel
    let onBack: () -> Void

    private var provinces: [OptionProvince] {
        vm.options?.provinces ?? []
    }

    var body: some View {
        RegScaffold(
            tone: RegGold,
            eyebrow: "PRIVATE PROFILE",
            title: "你的家乡",
            subtitle: "同乡的人，总多一份亲切",
            progress: (5, 5),
            scrollable: false,
            onBack: onBack,
            footer: {
                RegSkipNextFooter(
                    tone: RegGold,
                    error: vm.error,
                    primaryText: "确 定",
                    primaryEnabled: vm.cityId != nil,
                    loading: vm.saving,
                    onSkip: { vm.skip() },
                    onNext: { vm.next() }
                )
            },
            content: {
                hometownContent
            }
        )
    }

    @ViewBuilder private var hometownContent: some View {
        if provinces.isEmpty {
            Text("暂无可选地区，请稍后重试")
                .font(.system(size: 12))
                .foregroundStyle(Color.white.opacity(0.5))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, 20)
        } else {
            RegHometownWheels(
                provinces: provinces,
                provinceId: vm.provinceId,
                cityId: vm.cityId,
                tone: RegGold,
                onSelectProvince: { id in vm.selectProvince(id) },
                onSelectCity: { id in vm.selectCity(id) }
            )
        }
    }
}

private struct RegHometownWheels: View {
    let provinces: [OptionProvince]
    let provinceId: Int?
    let cityId: Int?
    let tone: RegTone
    let onSelectProvince: (Int) -> Void
    let onSelectCity: (Int) -> Void

    private var provinceIndex: Int {
        provinces.firstIndex(where: { $0.id == provinceId }) ?? 0
    }

    private var selectedCities: [OptionItem] {
        guard provinces.indices.contains(provinceIndex) else { return [] }
        return provinces[provinceIndex].cities
    }

    private var cityIndex: Int {
        guard let selectedCityCode = cityId.map({ String($0) }) else { return 0 }
        return selectedCities.firstIndex(where: { $0.code == selectedCityCode }) ?? 0
    }

    var body: some View {
        RegPanel(tone: tone) {
            HStack(alignment: .top, spacing: 14) {
                RegWheel(
                    values: provinces.map { $0.name },
                    selectedIndex: provinceIndex,
                    onSelected: { index in
                        guard provinces.indices.contains(index) else { return }
                        onSelectProvince(provinces[index].id)
                    },
                    tone: tone
                )
                .frame(maxWidth: .infinity)
                RegWheel(
                    values: selectedCities.map { $0.label },
                    selectedIndex: cityIndex,
                    onSelected: { index in
                        guard selectedCities.indices.contains(index),
                              let cityValue = Int(selectedCities[index].code) else { return }
                        onSelectCity(cityValue)
                    },
                    tone: tone
                )
                .frame(maxWidth: .infinity)
            }
            .padding(16)
        }
    }
}

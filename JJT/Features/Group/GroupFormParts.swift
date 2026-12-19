import SwiftUI

/// 群资料表单公共规则与零件（建群页 / 群聊信息页共用，对齐安卓 GroupFormParts.kt）
enum GroupFormRules {
    static let tagMin = 2
    static let tagMax = 8
    static let tagMaxLen = 12

    /// 标签是否满足「2~8 个」（allowEmpty=true 时空列表视为清空，允许）
    static func tagsValid(_ tags: [String], allowEmpty: Bool) -> Bool {
        if allowEmpty && tags.isEmpty { return true }
        return tags.count >= tagMin && tags.count <= tagMax
    }
}

struct GroupJoinOption: Identifiable {
    let label: String
    let value: Int
    var id: Int { value }
}

/// 加入方式常量（与后端 ImGroupJoinTypeEnum 对齐）
enum GroupJoinType {
    static let publicJoin = 0
    static let approval = 1
    static let inviteOnly = 2

    static let options: [GroupJoinOption] = [
        GroupJoinOption(label: "公开加入", value: publicJoin),
        GroupJoinOption(label: "审核加入", value: approval),
        GroupJoinOption(label: "仅邀请", value: inviteOnly),
    ]

    static func hint(_ type: Int) -> String {
        switch type {
        case publicJoin: return "任何人都能在群聊大厅看到并直接加入"
        case approval: return "加入需要群主或管理员审核"
        default: return "不出现在群聊大厅，只能由成员邀请进来"
        }
    }
}

/// 群标签色板（对齐安卓 GroupHallScreen TAG_COLORS：fg 文字色 / accent 描边底色）
let groupTagColors: [(fg: Color, accent: Color)] = [
    (jjtColor(0xFF9BAD), jjtColor(0xC41230)),
    (jjtColor(0xE8CF9A), jjtColor(0xC9A45C)),
    (jjtColor(0xC7A4FF), jjtColor(0x8B5CF6)),
    (jjtColor(0x82D7C5), jjtColor(0x2D9D89)),
    (jjtColor(0x91B9FF), jjtColor(0x4C7DC9)),
    (jjtColor(0xFFAD7D), jjtColor(0xD06937)),
    (jjtColor(0xE6A6DC), jjtColor(0xB84F9C)),
    (jjtColor(0xB7CE79), jjtColor(0x809742)),
]

/// 标签编辑器（对齐安卓 GroupTagEditor）：输入 + 空格/按钮确认，已选标签可点掉
struct GroupTagEditor: View {

    let tags: [String]
    let onAdd: (String) -> Void
    let onRemove: (String) -> Void
    let onError: (String) -> Void

    @State private var input = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                TextField("", text: $input)
                    .font(.system(size: 13))
                    .foregroundStyle(Noir.ivory)
                    .tint(Noir.goldLight)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit { commit(input) }
                    .onChange(of: input) { _, newValue in
                        if newValue.hasSuffix(" ") || newValue.hasSuffix("\n") {
                            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                            input = trimmed
                            commit(trimmed)
                        }
                    }
                    .overlay(alignment: .leading) {
                        if input.isEmpty {
                            Text("加标签，空格确认（如 读书会）")
                                .font(.system(size: 12.5))
                                .foregroundStyle(.white.opacity(0.3))
                                .allowsHitTesting(false)
                        }
                    }
                if !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button {
                        commit(input)
                    } label: {
                        Text("添加")
                            .font(.system(size: 11))
                            .foregroundStyle(Noir.goldLight)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .background(Noir.noir2)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Noir.hairlineGold, lineWidth: 1))

            if !tags.isEmpty {
                FlowRow(spacing: 6) {
                    ForEach(tags, id: \.self) { tag in
                        Button {
                            onRemove(tag)
                        } label: {
                            Text("#\(tag) ✕")
                                .font(.system(size: 10))
                                .foregroundStyle(Noir.goldLight)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Noir.gold.opacity(0.12))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 8)
            }

            Spacer().frame(height: 4)
            Text("最少 \(GroupFormRules.tagMin) 个、最多 \(GroupFormRules.tagMax) 个 · 已选 \(tags.count)")
                .font(.system(size: 10))
                .foregroundStyle((tags.count >= GroupFormRules.tagMin && tags.count <= GroupFormRules.tagMax)
                                 ? Color.white.opacity(0.3)
                                 : Noir.crimsonHot.opacity(0.8))
        }
    }

    private func commit(_ raw: String) {
        var tag = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if tag.hasPrefix("#") { tag.removeFirst() }
        // 逗号是服务端的分隔符，绝不能进标签
        tag = tag.replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "，", with: "")
        if tag.trimmingCharacters(in: .whitespaces).isEmpty { return }
        if tag.count > GroupFormRules.tagMaxLen {
            onError("单个标签不超过 \(GroupFormRules.tagMaxLen) 字")
            return
        }
        if tags.count >= GroupFormRules.tagMax {
            onError("最多添加 \(GroupFormRules.tagMax) 个标签")
            return
        }
        if tags.contains(tag) {
            onError("这个标签已经添加")
            return
        }
        onAdd(tag)
        input = ""
    }
}

/// 加入方式三选（带说明文案，对齐安卓 JoinTypeSelector）
struct JoinTypeSelector: View {

    let value: Int
    let onChange: (Int) -> Void
    var showHint: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ForEach(GroupJoinType.options) { option in
                    let selected = value == option.value
                    Button {
                        onChange(option.value)
                    } label: {
                        Text(option.label)
                            .font(.system(size: 11))
                            .foregroundStyle(selected ? jjtColor(0xEAD7AA) : jjtColor(0xB98D91))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(selected ? Noir.crimsonDeep.opacity(0.4) : jjtColor(0x1C1016))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(selected ? Noir.gold.opacity(0.6) : jjtColor(0x7D1B30, opacity: 0.5),
                                        lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            if showHint {
                Spacer().frame(height: 6)
                Text(GroupJoinType.hint(value))
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.3))
            }
        }
    }
}

/// 好友选择行（对齐安卓 FriendSelectRow；建群页 / 邀请群友页共用）
struct FriendSelectRow: View {

    let friend: FollowUser
    let selected: Bool
    let onToggle: () -> Void

    private var subText: String {
        if let vip = friend.vipLevel?.trimmingCharacters(in: .whitespacesAndNewlines), !vip.isEmpty {
            return "\(vip) · Lv.\(friend.levelInTier ?? 1)"
        }
        if let mark = friend.mark?.trimmingCharacters(in: .whitespacesAndNewlines), !mark.isEmpty {
            return mark
        }
        return "圈友"
    }

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 0) {
                AppAvatar(url: friend.avatar, size: 44,
                          frameURL: friend.avatarFrame,
                          frameScale: friend.avatarFrameScale ?? 1.0)
                    .frame(width: 44, height: 44)
                Spacer().frame(width: 12)
                VStack(alignment: .leading, spacing: 2) {
                    Text(friend.nickname ?? "用户\(friend.userId)")
                        .font(.system(size: 13, weight: selected ? .semibold : .regular))
                        .foregroundStyle(selected ? Noir.ivory : Color.white.opacity(0.8))
                        .lineLimit(1)
                    Text(subText)
                        .font(.system(size: 10))
                        .foregroundStyle(jjtColor(0xA67879))
                        .lineLimit(1)
                }
                Spacer().frame(width: 10)
                Spacer(minLength: 0)
                ZStack {
                    Circle()
                        .fill(selected ? Noir.crimsonDeep : Color.clear)
                    Circle()
                        .stroke(selected ? Noir.gold : jjtColor(0x743047), lineWidth: 1)
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Noir.goldLight)
                    }
                }
                .frame(width: 24, height: 24)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

import SwiftUI
import PhotosUI

/// 建群（对齐安卓 CreateGroupScreen）
/// 封面（必填）+ 群名称 + 群聊介绍（必填）+ 标签（2~8）+ 加入方式三选 + 邀请圈友（至少 1 人）；
/// 创建前查实名，创建成功直入群聊。
struct CreateGroupView: View {

    var onBack: (() -> Void)? = nil
    /// 创建成功回调（imGroupId, name），默认 nil 时内部打开聊天页
    var onCreated: ((_ imGroupId: String, _ name: String) -> Void)? = nil
    /// 从单聊「发起群聊」进入时预选当前聊天对象（对齐安卓 initialMemberIds）
    var initialMemberIds: Set<Int64> = []

    @StateObject private var vm = CreateGroupViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var chatTarget: ChatTarget?
    @State private var showRealname = false
    @State private var tagInput = ""
    @State private var coverItem: PhotosPickerItem?

    struct ChatTarget: Identifiable {
        let id: String
        let title: String
    }

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                Rectangle().fill(Noir.goldLine).frame(height: 1)
                ScrollView {
                    VStack(spacing: 0) {
                        coverCard
                            .padding(.horizontal, 16)
                            .padding(.top, 16)
                        formCard
                            .padding(.horizontal, 16)
                            .padding(.top, 18)
                        inviteCard
                            .padding(.horizontal, 16)
                            .padding(.top, 18)
                        createButton
                            .padding(.horizontal, 16)
                            .padding(.top, 24)
                        Spacer(minLength: 28)
                    }
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .jjtPageGestures()
        .onAppear {
            vm.preselect(initialMemberIds)
            vm.load()
        }
        .onChange(of: coverItem) { _, item in
            guard let item else { return }
            vm.uploadCover(item)
            coverItem = nil
        }
        .alert("提示", isPresented: Binding(
            get: { vm.error != nil },
            set: { if !$0 { vm.clearError() } }
        )) {
            Button("确定") { vm.clearError() }
        } message: {
            Text(vm.error ?? "")
        }
        .alert("需要实名认证", isPresented: Binding(
            get: { vm.needRealname },
            set: { if !$0 { vm.needRealname = false } }
        )) {
            Button("去认证") {
                vm.needRealname = false
                showRealname = true
            }
            Button("取消", role: .cancel) { vm.needRealname = false }
        } message: {
            Text("创建群聊需要先完成实名认证，是否前往认证？")
        }
        .fullScreenCover(isPresented: $showRealname) {
            // 认证成功 → 关认证页并复查实名（通过后 needRealname 不再弹）
            RealnameVerifyView(onVerified: {
                showRealname = false
                vm.checkRealname()
            })
        }
        .fullScreenCover(item: $chatTarget) { target in
            ChatView(peerId: target.id, isGroup: true, title: target.title)
        }
        .onChange(of: vm.created) { _, created in
            guard created else { return }
            if let imGroupId = vm.createdImGroupId, !imGroupId.isEmpty {
                if let onCreated {
                    onCreated(imGroupId, vm.groupName)
                } else {
                    // 创建成功直入群聊（聊天页覆盖在建群页之上，返回键两层退出）
                    chatTarget = ChatTarget(id: imGroupId, title: vm.groupName)
                }
            } else if let onBack {
                onBack()
            } else {
                dismiss()
            }
        }
    }

    // MARK: - 顶栏

    private var topBar: some View {
        HStack {
            Button {
                if let onBack { onBack() } else { dismiss() }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Noir.goldLight)
                    .frame(width: 36, height: 36)
                    .background(jjtColor(0x2B111B))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(jjtColor(0x7D1B30, opacity: 0.7), lineWidth: 1))
            }
            .buttonStyle(.plain)
            Spacer()
            Text("创建群聊")
                .font(.system(size: 18, weight: .semibold, design: .serif))
                .foregroundStyle(Noir.goldText)
            Spacer()
            Color.clear.frame(width: 36, height: 36)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    // MARK: - 群封面（大图卡）

    private var coverCard: some View {
        PhotosPicker(selection: $coverItem, matching: .images) {
            ZStack(alignment: .bottomTrailing) {
                if !vm.coverImage.isEmpty, let url = webImageURL(vm.coverImage) {
                    WebImage(url: url, contentMode: .fill) { jjtColor(0x180D14) }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 0) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(jjtColor(0x8B0A1E, opacity: 0.1))
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Noir.gold.opacity(0.4),
                                              style: StrokeStyle(lineWidth: 1, dash: [6, 5]))
                            Image(systemName: "photo.badge.plus")
                                .font(.system(size: 24))
                                .foregroundStyle(Noir.gold)
                        }
                        .frame(width: 56, height: 56)
                        Spacer().frame(height: 12)
                        Text("从相册添加群聊封面")
                            .font(.system(size: 14, design: .serif))
                            .foregroundStyle(Noir.gold)
                        Spacer().frame(height: 4)
                        Text("封面为必填项")
                            .font(.system(size: 10))
                            .foregroundStyle(jjtColor(0xA67879))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                HStack(spacing: 6) {
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 12))
                        .foregroundStyle(Noir.goldLight)
                    Text(vm.uploadingCover ? "上传中…" : (vm.coverImage.isEmpty ? "选择图片" : "更换封面"))
                        .font(.system(size: 11))
                        .foregroundStyle(jjtColor(0xEAD7AA))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(jjtColor(0x2B111B, opacity: 0.92))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Noir.gold.opacity(0.4), lineWidth: 1))
                .padding(12)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 192)
            .background(jjtColor(0x180D14))
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(jjtColor(0x7D1B30, opacity: 0.65), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 群名称 / 介绍 / 标签 / 加入方式

    private var formCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            CreateGroupLabel("群聊名称")
            CreateGroupField(placeholder: "给同好们一个相聚的名字", text: $vm.groupName)
            Spacer().frame(height: 18)
            CreateGroupLabel("群聊介绍")
            CreateGroupField(placeholder: "写下这个群聊的主题与约定",
                             text: $vm.description, singleLine: false, minHeight: 96)
            Spacer().frame(height: 18)
            CreateGroupLabel("群聊标签")
            HStack(spacing: 8) {
                CreateGroupField(
                    placeholder: "输入自定义标签",
                    text: $tagInput,
                    singleLine: true,
                    minHeight: 48,
                    onSubmit: {
                        vm.addTag(tagInput)
                        tagInput = ""
                    }
                )
                .onChange(of: tagInput) { _, newValue in
                    if newValue.hasSuffix(" ") || newValue.hasSuffix("\n") {
                        vm.addTag(newValue.trimmingCharacters(in: .whitespacesAndNewlines))
                        tagInput = ""
                    }
                }
                Button {
                    vm.addTag(tagInput)
                    tagInput = ""
                } label: {
                    Text("添加")
                        .font(.system(size: 12))
                        .foregroundStyle(jjtColor(0xEAD7AA))
                        .frame(height: 48)
                        .padding(.horizontal, 16)
                        .background(Noir.crimsonDeep.opacity(0.35))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Noir.gold.opacity(0.45), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            HStack {
                Text("最少2个，最多8个")
                    .font(.system(size: 10))
                    .foregroundStyle(jjtColor(0xA67879))
                Spacer()
                Text("\(vm.tags.count)/8")
                    .font(.system(size: 10))
                    .foregroundStyle(jjtColor(0xA67879))
            }
            .padding(.top, 8)
            if !vm.tags.isEmpty {
                FlowRow(spacing: 6) {
                    ForEach(vm.tags, id: \.self) { tag in
                        HStack(spacing: 5) {
                            Text("#\(tag)")
                                .font(.system(size: 11))
                                .foregroundStyle(Noir.goldLight)
                            Button {
                                vm.removeTag(tag)
                            } label: {
                                Text("✕")
                                    .font(.system(size: 10))
                                    .foregroundStyle(Noir.goldLight)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Noir.gold.opacity(0.12))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Noir.gold.opacity(0.3), lineWidth: 1))
                    }
                }
                .padding(.top, 10)
            }
            Spacer().frame(height: 18)
            CreateGroupLabel("加入方式")
            JoinTypeSelector(value: vm.joinType, onChange: { vm.joinType = $0 }, showHint: false)
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [jjtColor(0x410E1C, opacity: 0.42), jjtColor(0x120A0F, opacity: 0.96)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
            .stroke(jjtColor(0x7D1B30, opacity: 0.6), lineWidth: 1))
    }

    // MARK: - 邀请圈友

    private var inviteCard: some View {
        VStack(spacing: 0) {
            HStack {
                Text("邀请圈友")
                    .font(.system(size: 14, weight: .semibold, design: .serif))
                    .foregroundStyle(Noir.gold)
                Spacer()
                Text("至少1人 · 已选 \(vm.selectedIds.count) 人")
                    .font(.system(size: 10))
                    .foregroundStyle(vm.selectedIds.isEmpty
                                     ? Noir.crimsonHot.opacity(0.8)
                                     : jjtColor(0xB98568))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            Rectangle().fill(jjtColor(0x7D1B30, opacity: 0.45)).frame(height: 1)
            if vm.isLoading {
                ProgressView()
                    .tint(Noir.gold)
                    .frame(maxWidth: .infinity)
                    .frame(height: 80)
            } else if vm.friends.isEmpty {
                Text("暂无可邀请的好友")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.35))
                    .frame(maxWidth: .infinity)
                    .frame(height: 80)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(vm.friends.enumerated()), id: \.element.id) { index, friend in
                        FriendSelectRow(
                            friend: friend,
                            selected: vm.selectedIds.contains(friend.userId),
                            onToggle: { vm.toggle(friend.userId) }
                        )
                        if index != vm.friends.count - 1 {
                            Rectangle()
                                .fill(jjtColor(0x7D1B30, opacity: 0.3))
                                .frame(height: 1)
                                .padding(.leading, 72)
                        }
                    }
                }
            }
        }
        .background(jjtColor(0x160D13))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
            .stroke(jjtColor(0x7D1B30, opacity: 0.6), lineWidth: 1))
    }

    // MARK: - 创建并进入

    private var createButton: some View {
        Button {
            vm.create()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(jjtColor(0x2A1C06))
                Text("创建并进入群聊")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(jjtColor(0x2A1C06))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(LinearGradient(colors: [Noir.goldPale, Noir.gold],
                                       startPoint: .leading, endPoint: .trailing))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(vm.creating)
    }
}

// MARK: - 表单零件

private struct CreateGroupLabel: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold, design: .serif))
            .foregroundStyle(Noir.gold)
            .padding(.bottom, 9)
    }
}

private struct CreateGroupField: View {
    let placeholder: String
    @Binding var text: String
    var singleLine: Bool = true
    var minHeight: CGFloat = 48
    var onSubmit: (() -> Void)? = nil

    var body: some View {
        Group {
            if singleLine {
                TextField("", text: $text)
                    .onSubmit { onSubmit?() }
            } else {
                TextField("", text: $text, axis: .vertical)
                    .lineLimit(4)
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(Noir.ivory)
        .tint(Noir.goldLight)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: minHeight,
               alignment: singleLine ? .leading : .topLeading)
        .background(jjtColor(0x1C1016))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(jjtColor(0x7D1B30, opacity: 0.6), lineWidth: 1))
        .overlay(alignment: singleLine ? .leading : .topLeading) {
            if text.isEmpty {
                Text(placeholder)
                    .font(.system(size: 12.5))
                    .foregroundStyle(jjtColor(0x805B67))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .allowsHitTesting(false)
            }
        }
    }
}

// MARK: - ViewModel（对齐安卓 CreateGroupViewModel）

@MainActor
final class CreateGroupViewModel: ObservableObject {

    @Published var friends: [FollowUser] = []
    @Published var selectedIds: Set<Int64> = []
    @Published var groupName = ""
    @Published var coverImage = ""
    @Published var description = ""
    @Published var tags: [String] = []
    /// 0 公开加入 / 1 审核加入 / 2 仅邀请
    @Published var joinType = 0
    @Published var uploadingCover = false
    @Published var isLoading = false
    @Published var creating = false
    @Published var needRealname = false
    @Published var created = false
    @Published var createdImGroupId: String?
    @Published var error: String?

    func load() {
        isLoading = true
        Task {
            friends = (try? await FollowAPI.friends())?.list ?? []
            isLoading = false
        }
        checkRealname()
    }

    /// 创建前查实名（对齐安卓 LaunchedEffect 检查）
    func checkRealname() {
        Task {
            if let user = try? await UserAPI.getUserInfo(), user.realnameStatus != 1 {
                needRealname = true
            }
        }
    }

    func toggle(_ userId: Int64) {
        if selectedIds.contains(userId) { selectedIds.remove(userId) }
        else { selectedIds.insert(userId) }
    }

    /// 从单聊「发起群聊」进入时预选当前聊天对象
    func preselect(_ userIds: Set<Int64>) {
        guard !userIds.isEmpty else { return }
        selectedIds.formUnion(userIds)
    }

    // MARK: - 封面

    func uploadCover(_ item: PhotosPickerItem?) {
        guard let item else { return }
        uploadingCover = true
        Task {
            defer { uploadingCover = false }
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let ui = UIImage(data: data) else {
                    error = "读取图片失败"
                    return
                }
                let uploadData: Data
                let ext: String
                let mime: String
                if let prepared = ImageCompression.prepareForUpload(ui, maxEdge: 1280) {
                    uploadData = prepared.data
                    ext = prepared.ext
                    mime = prepared.mime
                } else if let jpeg = ui.jpegData(compressionQuality: 0.85) {
                    uploadData = jpeg
                    ext = "jpg"
                    mime = "image/jpeg"
                } else {
                    error = "读取图片失败"
                    return
                }
                let url = try await APIClient.shared.uploadFile(
                    data: uploadData,
                    filename: "group_cover_\(Int(Date().timeIntervalSince1970)).\(ext)",
                    mime: mime
                )
                coverImage = url
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    // MARK: - 标签（2~8 个，单个 ≤12 字，不允许逗号）

    func addTag(_ raw: String) {
        var tag = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if tag.hasPrefix("#") { tag.removeFirst() }
        tag = tag.replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "，", with: "")
        if tag.trimmingCharacters(in: .whitespaces).isEmpty { return }
        if tag.count > GroupFormRules.tagMaxLen {
            error = "单个标签不超过 \(GroupFormRules.tagMaxLen) 字"
            return
        }
        if tags.count >= GroupFormRules.tagMax {
            error = "最多添加 \(GroupFormRules.tagMax) 个标签"
            return
        }
        if tags.contains(tag) { return }
        tags.append(tag)
    }

    func removeTag(_ tag: String) {
        tags.removeAll { $0 == tag }
    }

    // MARK: - 创建

    func create() {
        guard !creating else { return }
        let name = groupName.trimmingCharacters(in: .whitespacesAndNewlines)
        // 与 v156 建群页口径一致：封面、名称、介绍必填
        guard !coverImage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            error = "请先从相册选择群聊封面"; return
        }
        guard !name.isEmpty else { error = "请输入群名称"; return }
        let desc = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !desc.isEmpty else { error = "请填写群聊介绍"; return }
        // 用户 2026-11-16 拍板：2 人即可成群（创建者 + 1 位好友）
        guard !selectedIds.isEmpty else { error = "至少邀请1位好友"; return }
        // 标签下限：建群必须至少 2 个（与后端校验一致）
        guard GroupFormRules.tagsValid(tags, allowEmpty: false) else {
            error = "请至少添加 \(GroupFormRules.tagMin) 个群聊标签"; return
        }
        creating = true
        Task {
            do {
                let info = try await GroupAPI.create(
                    name: name,
                    memberUserIds: Array(selectedIds),
                    coverImage: coverImage.trimmingCharacters(in: .whitespacesAndNewlines),
                    description: desc,
                    tags: tags,
                    joinType: joinType
                )
                creating = false
                createdImGroupId = info.imGroupId
                created = true
            } catch {
                creating = false
                self.error = error.localizedDescription
            }
        }
    }

    func clearError() { error = nil }
}

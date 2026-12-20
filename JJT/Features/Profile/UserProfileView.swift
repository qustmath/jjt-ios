import SwiftUI
import PhotosUI

/// 个人主页（Space）— 对齐安卓 UserProfileScreen.kt 当前一期实现（本人 / 他人共用）
/// 结构：封面 + 身份区（头像/纹章/昵称/位置/标签/双 Tab）+ 动态双列图流 / 资料 Tab + 他人底部固定操作栏
/// 票 33 活动入口卡与活动足迹页、票 34 隐私相册已接入；票 35 风物集仅保留挂点。
struct UserProfileView: View {

    let userId: Int64
    var onBack: (() -> Void)? = nil

    @StateObject private var vm = UserProfileViewModel()
    @Environment(\.dismiss) private var dismiss

    @State private var tab = "posts"
    @State private var avatarItem: PhotosPickerItem?
    @State private var coverItem: PhotosPickerItem?
    @State private var isUploading = false
    @State private var editingField: EditField?
    @State private var editInput = ""
    @State private var pendingDeletePost: PostInfo?
    @State private var deletingPostId: Int64?
    @State private var detailPostId: Int64?
    @State private var showGiftPanel = false
    @State private var showGiftWall = false
    @State private var showChat = false
    @State private var showFrameSheet = false
    @State private var showEditProfile = false
    @State private var showMemberCenter = false
    @State private var showRealname = false
    @State private var showActivityFootprint = false
    @State private var showAlbum = false
    @State private var showFengwuji = false
    /// 动态列表底部哨兵全局 y（自动翻页：滚到真实底部才请求）
    @State private var bottomMarkerMinY: CGFloat = .greatestFiniteMagnitude

    private enum EditField: Identifiable {
        case nickname, mark
        var id: Int { hashValue }
        var title: String { self == .nickname ? "修改昵称" : "编辑签名" }
    }

    private var isSelf: Bool { vm.isSelf }

    /// 官方号（1001 荆棘兔 / 1002 客服 / 1003 VIP客服）：不能关注/加好友/送礼，仅可聊天私信
    private var isOfficialUser: Bool { jjtIsOfficialUserId(userId) }

    /// 礼物墙目标用户：本人（nil = 我的礼物墙）/ 他人
    private var giftWallTargetUserId: Int64? {
        isSelf ? nil : userId
    }

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()

            if vm.isLoading {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(Noir.crimson)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        coverHeader
                        headerContent
                        if tab == "posts" {
                            postsSection
                        }
                    }
                    .padding(.bottom, isSelf ? 40 : 104)
                }
                .onPreferenceChange(ProfileBottomMarkerKey.self) { y in
                    bottomMarkerMinY = y
                }
                .onChange(of: bottomMarkerMinY) { _, y in
                    guard tab == "posts" else { return }
                    guard y <= JJTMetrics.screenHeight else { return }
                    guard vm.hasMore, !vm.isLoadingMore, !vm.loadMoreError,
                          !vm.postsLoading, !vm.postsError, !vm.posts.isEmpty else { return }
                    vm.loadMore(userId: userId)
                }

                // 底部固定操作栏（仅他人；官方号只保留 Hi / 私信）
                if !isSelf, let profile = vm.profile {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        SpaceBottomBar(
                            isFollowing: profile.isFollowing == true,
                            saving: vm.followSaving,
                            isOfficial: isOfficialUser,
                            onToggleFollow: { vm.toggleFollow() },
                            onHi: { showChat = true }
                        )
                    }
                }
            }
        }
        .onAppear { vm.load(userId: userId) }
        // 彩蛋「无名之辈」：点开一位 TA 的资料（资料加载后判定，对齐安卓）
        .onChange(of: vm.profile?.id) { _, id in
            if id != nil, !vm.isSelf { EggTrigger.report("stranger") }
        }
        .alert("提示", isPresented: Binding(
            get: { vm.error != nil },
            set: { if !$0 { vm.clearError() } }
        )) {
            Button("知道了") { vm.clearError() }
        } message: {
            Text(vm.error ?? "")
        }
        .alert(editingField?.title ?? "", isPresented: Binding(
            get: { editingField != nil },
            set: { if !$0 { editingField = nil } }
        )) {
            TextField("请输入", text: $editInput)
            Button("保存") { commitEdit() }
            Button("取消", role: .cancel) { editingField = nil }
        }
        .alert("删除帖子", isPresented: Binding(
            get: { pendingDeletePost != nil },
            set: { if !$0 { pendingDeletePost = nil } }
        )) {
            Button("删除", role: .destructive) {
                if let post = pendingDeletePost {
                    pendingDeletePost = nil
                    deletingPostId = post.id
                    vm.deletePost(post.id, onComplete: { deletingPostId = nil })
                }
            }
            Button("取消", role: .cancel) { pendingDeletePost = nil }
        } message: {
            Text("删除后不可恢复，帖子的图片/视频也会一并删除。")
        }
        .fullScreenCover(isPresented: Binding(
            get: { detailPostId != nil },
            set: { if !$0 { detailPostId = nil } }
        )) {
            if let id = detailPostId {
                PostDetailView(postId: id)
            }
        }
        // 送礼面板（底部弹层）
        .sheet(isPresented: $showGiftPanel) {
            GiftPanelSheet(
                receiverId: vm.profile?.id ?? userId,
                toName: vm.profile?.nickname ?? "TA",
                onClose: { showGiftPanel = false }
            )
            .presentationDetents([.medium])
            .presentationBackground(Color(red: 0x14/255, green: 0x14/255, blue: 0x1A/255))
        }
        // 宠爱礼物箱「查看全部」（本人看自己的礼物墙；他人看对方礼物墙）
        .fullScreenCover(isPresented: $showGiftWall) {
            GiftWallView(userId: giftWallTargetUserId)
        }
        // 私信
        .fullScreenCover(isPresented: $showChat) {
            ChatView(peerId: String(userId), isGroup: false, title: vm.profile?.nickname)
        }
        // 头像框更换（本人点头像唤起，对齐安卓 AvatarFrameSheet）
        .sheet(isPresented: $showFrameSheet) {
            AvatarFramePickerSheet(
                options: vm.frameOptions,
                saving: vm.frameSaving,
                onSelect: { vm.selectFrame(url: $0) },
                onClose: { showFrameSheet = false }
            )
            .presentationDetents([.medium, .large])
            .presentationBackground(Color(red: 0x14/255, green: 0x14/255, blue: 0x1A/255))
        }
        // 编辑资料（本人点「基本资料」标题进入；票 31 页面）
        .fullScreenCover(isPresented: $showEditProfile, onDismiss: { vm.load(userId: userId) }) {
            ProfileEditView(
                onDone: { showEditProfile = false },
                onBack: { showEditProfile = false }
            )
        }
        // 会员中心（本人点纹章进入）
        .fullScreenCover(isPresented: $showMemberCenter, onDismiss: { vm.load(userId: userId) }) {
            MemberCenterView()
        }
        // 实名认证（本人未实名点实名条进入）
        .fullScreenCover(isPresented: $showRealname, onDismiss: { vm.load(userId: userId) }) {
            RealnameVerifyView()
        }
        // 活动足迹（票 33：动态 Tab 入口卡点击进入；本人/他人共用）
        .fullScreenCover(isPresented: $showActivityFootprint) {
            ActivityFootprintView(userId: userId, selfHint: isSelf)
        }
        // 隐私相册（票 34：资料 Tab 区块进入；返回后重拉 profile 刷新区块/顺序/数量）
        .fullScreenCover(isPresented: $showAlbum, onDismiss: { vm.load(userId: userId) }) {
            ProfileAlbumView(userId: userId, selfHint: isSelf)
        }
        // 风物集星系（票 35：动态 Tab 入口卡点击进入；返回后重拉主页刷新计数）
        .fullScreenCover(isPresented: $showFengwuji, onDismiss: { vm.load(userId: userId) }) {
            FengwujiGalaxyView(userId: userId)
        }
        .jjtPageGestures()
    }

    // MARK: - 封面

    private var coverHeader: some View {
        ProfileCoverHeader(
            profileBg: vm.profile?.profileBg,
            isSelf: isSelf,
            isUploading: isUploading,
            coverItem: $coverItem,
            onBack: {
                if let onBack { onBack() } else { dismiss() }
            },
            onUpload: { item in
                uploadPicked(item) { UpdateUserReq(profileBg: $0) }
            }
        )
    }

    // MARK: - 头部内容（整体上移 56 与封面交叠并回收布局高度）

    private var headerContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            avatarRow
            nicknameRow
            locationRow
            tagsRow
            tabRow
            if tab == "posts" {
                activityEntryHook
                fengwujiHook
            }
            Spacer().frame(height: 20)
            if !isSelf, let profile = vm.profile, !isOfficialUser {
                otherTopActions(profile)
            }
            if tab == "profile" {
                profileTabContent
            } else {
                morePostsHeader
            }
        }
        .padding(.horizontal, 20)
        .offset(y: -56)
        .padding(.bottom, -56)
    }

    // MARK: - 头像 + 会员纹章

    private var avatarRow: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                // 头像框优先级：自选 avatarFrame > TierFrame(level.tier) > 基础圆框（AppAvatar 内置）；
                // 不 clip 外层，避免切掉头像框溢出部分；level == nil 不伪造 V1
                AppAvatar(
                    url: vm.profile?.avatar,
                    size: 112,
                    frameURL: vm.profile?.avatarFrame,
                    frameScale: CGFloat(vm.profile?.avatarFrameScale ?? 1),
                    tier: vm.profile?.level?.tier
                )
                .frame(width: 112, height: 112)
                .background(Circle().fill(Noir.noir))
                .contentShape(Circle())
                .onTapGesture {
                    guard isSelf else { return }
                    EggTrigger.report("third-ear")
                    if vm.frameOptions == nil { vm.loadFrameOptions() }
                    showFrameSheet = true
                }

                // 编辑头像入口（本人；点头像则是换头像框，两个入口并存）
                if isSelf {
                    PhotosPicker(selection: $avatarItem, matching: .images) {
                        ZStack {
                            Circle()
                                .fill(LinearGradient(
                                    colors: [
                                        Color(red: 0xD9/255, green: 0x04/255, blue: 0x29/255),
                                        Noir.crimsonDeep,
                                        Noir.wine
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ))
                            if isUploading {
                                ProgressView()
                                    .progressViewStyle(.circular)
                                    .tint(.white)
                                    .scaleEffect(0.5)
                            } else {
                                LucideIcon(name: "ic_lucide_camera", size: 12, color: .white)
                            }
                        }
                        .frame(width: 26, height: 26)
                        .clipShape(Circle())
                    }
                    .disabled(isUploading)
                    .offset(x: 2, y: 2)
                    .onChange(of: avatarItem) { _, item in
                        guard let item else { return }
                        avatarItem = nil
                        uploadPicked(item) { UpdateUserReq(avatar: $0) }
                    }
                }
            }
            Spacer(minLength: 0)
            if let level = vm.profile?.level {
                ProfileTierColumn(level: level, isSelf: isSelf) {
                    showMemberCenter = true
                }
            }
        }
    }

    // MARK: - 昵称 + 性别

    private var nicknameRow: some View {
        HStack(spacing: 0) {
            Text(vm.profile?.nickname ?? "用户")
                .font(.system(size: 28, weight: .bold, design: .serif))
                .foregroundStyle(Noir.ivory)
                .lineLimit(1)
                .truncationMode(.tail)
            if let sex = vm.profile?.sex, sex == 1 || sex == 2 {
                Text(sex == 1 ? "♂" : "♀")
                    .font(.system(size: 14))
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(sex == 1 ? SpacePalette.maleBlue : SpacePalette.femalePink))
                    .padding(.leading, 6)
            }
            if isSelf {
                Spacer().frame(width: 6)
                LucideIcon(name: "ic_lucide_pencil", size: 13, color: .white.opacity(0.3))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture {
            guard isSelf else { return }
            editInput = vm.profile?.nickname ?? ""
            editingField = .nickname
        }
    }

    // MARK: - 城市 · 年龄 · 星座

    /// 城市取 areaName 末段（与 hometownName 区分）
    private var cityName: String? {
        guard let raw = vm.profile?.areaName else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let parts = trimmed.split(whereSeparator: { $0.isWhitespace })
        guard let last = parts.last, !last.isEmpty else { return nil }
        return String(last)
    }

    private var locationText: String? {
        var parts: [String] = []
        if let city = cityName { parts.append(city) }
        if let age = vm.profile?.age { parts.append("\(age)岁") }
        if let zodiac = nonBlankText(vm.profile?.zodiac) { parts.append(zodiac) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var locationRow: some View {
        if let text = locationText {
            HStack(spacing: 6) {
                LucideIcon(name: "ic_lucide_map_pin", size: 15, color: Noir.gold)
                Text(text)
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.65))
            }
            .padding(.top, 10)
        }
    }

    // MARK: - 标签：MBTI / 属性 / 在线 / IP 属地

    private var tagsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if let mbti = nonBlankText(vm.profile?.mbtiTag) {
                    TagChipView(
                        text: mbti,
                        textColor: SpacePalette.mbtiText,
                        accent: SpacePalette.mbtiAccent
                    )
                }
                if let attr = nonBlankText(vm.profile?.attrTag) {
                    TagChipView(
                        text: attr,
                        textColor: SpacePalette.attrText,
                        accent: SpacePalette.attrAccent
                    )
                }
                // 静态「在线」绿点（Android 12-07 增量，暂未接真实 presence 数据）
                HStack(spacing: 6) {
                    Circle()
                        .fill(SpacePalette.onlineGreen)
                        .frame(width: 8, height: 8)
                    Text("在线")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(SpacePalette.onlineGreen)
                }
                if let ip = nonBlankText(vm.profile?.ipLocationName) {
                    Text("IP：\(ip)")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 12)
    }

    // MARK: - 动态 / 资料 双 Tab（不吸顶、无切换动画）

    private var tabRow: some View {
        HStack(spacing: 4) {
            Button {
                tab = "posts"
            } label: {
                HStack(spacing: 4) {
                    Text("动态")
                        .font(.system(size: 15, weight: .bold))
                    Text("\(vm.profile?.postCount ?? 0)")
                        .font(.system(size: 12))
                        .opacity(0.6)
                }
                .foregroundStyle(tab == "posts" ? SpacePalette.surface : SpacePalette.muted)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(
                    Capsule().fill(tab == "posts" ? SpacePalette.pillSelected : Color.clear)
                )
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)

            Button {
                tab = "profile"
            } label: {
                Text("资料")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(tab == "profile" ? SpacePalette.surface : SpacePalette.muted)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(
                        Capsule().fill(tab == "profile" ? SpacePalette.pillSelected : Color.clear)
                    )
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(4)
        .background(Capsule().fill(SpacePalette.surface))
        .padding(.top, 20)
    }

    // MARK: - 票 33/34/35 接入点

    /// 票 33 接入点：活动入口卡（仅动态 Tab；profile-features.activityEntryEnabled 门控；0 项也渲染空态卡）
    @ViewBuilder
    private var activityEntryHook: some View {
        if vm.features?.activityEntryEnabled == true, let activities = vm.activities {
            Spacer().frame(height: 24)
            ActivityEntryCardView(
                activities: activities,
                fallbackCover: vm.profile?.profileBg
            ) {
                showActivityFootprint = true
            }
        }
    }

    /// 票 35 接入点：风物集大卡（仅动态 Tab；profile-features.fengwujiEnabled 门控）
    /// 开关为 true 时聚合数据缺失/失败仍展示静态封面卡（只隐藏动态计数）。
    @ViewBuilder
    private var fengwujiHook: some View {
        if vm.features?.fengwujiEnabled == true {
            Spacer().frame(height: 24)
            FengwujiEntryCardView(data: vm.fengwuji) {
                showFengwuji = true
            }
        }
    }

    /// 票 34：隐私相册（资料 Tab；profile-features.albumEnabled 门控；只渲染服务端返回数据）
    @ViewBuilder
    private var profileAlbumHook: some View {
        if vm.features?.albumEnabled == true,
           isSelf || albumCount > 0 || !albumImages.isEmpty {
            Spacer().frame(height: 20)
            ProfileAlbumSectionView(
                albumCount: albumCount,
                images: albumImages,
                isSelf: isSelf
            ) {
                showAlbum = true
            }
        }
    }

    private var albumImages: [ProfileAlbumImage] {
        vm.profile?.albumImages ?? []
    }

    private var albumCount: Int {
        vm.profile?.albumCount ?? albumImages.count
    }

    // MARK: - 他人顶部操作（送礼 + 加好友；官方号不显示）

    private func otherTopActions(_ profile: UserProfileInfo) -> some View {
        HStack(spacing: 10) {
            ProfileOutlineButton(label: "送礼", gold: true) {
                showGiftPanel = true
            }
            FriendApplyButton(targetUserId: profile.id)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 更多动态标题

    private var morePostsHeader: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer().frame(height: 24)
            HStack(alignment: .bottom, spacing: 0) {
                Text("更多动态")
                    .font(.system(size: 16, weight: .semibold, design: .serif))
                    .foregroundStyle(SpacePalette.titleText)
                Spacer(minLength: 0)
                Text("\(vm.profile?.postCount ?? 0) 篇")
                    .font(.system(size: 11))
                    .foregroundStyle(SpacePalette.muted)
            }
            Spacer().frame(height: 10)
        }
    }

    // MARK: - 资料 Tab（顺序严格对齐安卓：签名 → 基本资料 → 想一起做的事 → 相册挂点 → 宠爱礼物箱 → 实名条）

    private var profileTabContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            bioRow
            Spacer().frame(height: 20)
            basicInfoSection
            activitiesSection
            profileAlbumHook
            giftBoxSection
            realnameSection
        }
    }

    private var bioText: String {
        if let mark = nonBlankText(vm.profile?.mark) {
            return mark
        }
        var parts: [String] = []
        if let purpose = nonBlankText(vm.profile?.purposeLabel) {
            parts.append(purpose)
        }
        let labels = Array(activityLabels.prefix(3))
        let joined = labels.joined(separator: "、")
        if !joined.isEmpty {
            parts.append("想一起\(joined)")
        }
        let combined = parts.joined(separator: " · ")
        return combined.isEmpty ? "这个人很神秘，什么都没留下" : combined
    }

    private var bioRow: some View {
        HStack(spacing: 6) {
            Text("“\(bioText)”")
                .font(.system(size: 14, design: .serif))
                .foregroundStyle(.white.opacity(0.72))
                .lineSpacing(7)
                .tracking(0.4)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
            if isSelf {
                LucideIcon(name: "ic_lucide_pencil", size: 11, color: .white.opacity(0.3))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
        .contentShape(Rectangle())
        .onTapGesture {
            guard isSelf else { return }
            editInput = vm.profile?.mark ?? ""
            editingField = .mark
        }
    }

    private var basicsValues: [String] {
        let height = vm.profile?.height.map { "\($0)cm" } ?? "—"
        let weight = vm.profile?.weight.map { "\($0)kg" } ?? "—"
        let sexValue = vm.profile?.sex
        let sexText: String
        if sexValue == 1 {
            sexText = "小哥哥"
        } else if sexValue == 2 {
            sexText = "小姐姐"
        } else {
            sexText = "—"
        }
        let career = nonBlankText(vm.profile?.careerLabel) ?? "—"
        let income = nonBlankText(vm.profile?.incomeLabel) ?? "—"
        let city = cityName ?? "—"
        return [height, weight, sexText, career, income, city]
    }

    private var basicInfoTitleTap: (() -> Void)? {
        guard isSelf else { return nil }
        return { showEditProfile = true }
    }

    private var basicInfoSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProfileSectionTitleView(
                title: "基本资料",
                onClick: basicInfoTitleTap
            )
            Spacer().frame(height: 10)
            VStack(spacing: 8) {
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: 8) {
                        ForEach(0..<3, id: \.self) { col in
                            basicInfoCell(basicsValues[row * 3 + col])
                        }
                    }
                }
            }
        }
    }

    private func basicInfoCell(_ value: String) -> some View {
        Text(value)
            .font(.system(size: 13))
            .foregroundStyle(SpacePalette.cellText)
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(SpacePalette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var activityLabels: [String] {
        (vm.profile?.activityLabels ?? []).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    @ViewBuilder
    private var activitiesSection: some View {
        if !activityLabels.isEmpty {
            Spacer().frame(height: 20)
            ProfileSectionTitleView(title: "想一起做的事")
            Spacer().frame(height: 10)
            FlowLayout(spacing: 8) {
                ForEach(Array(activityLabels.enumerated()), id: \.offset) { _, item in
                    Text(item)
                        .font(.system(size: 11))
                        .foregroundStyle(Noir.goldLight)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Noir.gold.opacity(0.10)))
                        .overlay(Capsule().stroke(Noir.gold.opacity(0.25), lineWidth: 1))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var wallGiftCells: [GiftWallItem] {
        Array(vm.wallGifts.prefix(4))
    }

    @ViewBuilder
    private var giftBoxSection: some View {
        if !wallGiftCells.isEmpty {
            Spacer().frame(height: 20)
            ProfileSectionTitleView(
                title: isSelf ? "我的宠爱礼物箱" : "Ta 的宠爱礼物箱",
                action: "查看全部",
                onAction: { showGiftWall = true }
            )
            Spacer().frame(height: 10)
            HStack(spacing: 8) {
                ForEach(wallGiftCells) { gift in
                    giftCellView(gift)
                }
                if wallGiftCells.count < 4 {
                    ForEach(0..<(4 - wallGiftCells.count), id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private func giftCellView(_ gift: GiftWallItem) -> some View {
        VStack(spacing: 0) {
            GiftIconView(
                icon: giftDisplayIcon(gift.icon, gift.animationUrl),
                size: 44,
                scale: CGFloat(gift.iconScale ?? 100) / 100
            )
            Spacer().frame(height: 6)
            Text(gift.name)
                .font(.system(size: 10))
                .foregroundStyle(SpacePalette.cellText)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, 4)
            Text("x\(gift.totalCount ?? gift.quantity ?? 0)")
                .font(.system(size: 10))
                .foregroundStyle(SpacePalette.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(SpacePalette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var realnameSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer().frame(height: 20)
            HStack(spacing: 8) {
                LucideIcon(name: "ic_lucide_shield_check", size: 16, color: SpacePalette.followedText)
                Text(vm.profile?.isRealname == true ? "已实名" : "未实名")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(SpacePalette.cellText)
                if isSelf, vm.profile?.isRealname != true {
                    Spacer(minLength: 0)
                    Text("去认证")
                        .font(.system(size: 12))
                        .foregroundStyle(Noir.goldLight)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SpacePalette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
            .onTapGesture {
                if isSelf, vm.profile?.isRealname != true {
                    showRealname = true
                }
            }
            Spacer().frame(height: 20)
        }
    }

    // MARK: - 动态 Tab（双列瀑布流）

    private var leftPosts: [PostInfo] {
        vm.posts.enumerated().filter { $0.offset % 2 == 0 }.map { $0.element }
    }

    private var rightPosts: [PostInfo] {
        vm.posts.enumerated().filter { $0.offset % 2 == 1 }.map { $0.element }
    }

    @ViewBuilder
    private var postsSection: some View {
        if vm.posts.isEmpty {
            postsEmptyState
        } else {
            postsWaterfall
        }
    }

    private var postsEmptyState: some View {
        VStack(spacing: 0) {
            if vm.postsLoading {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(Noir.crimson)
                    .frame(width: 22, height: 22)
            } else if vm.postsError {
                Text("加载失败")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.45))
                Spacer().frame(height: 10)
                Button {
                    vm.load(userId: userId)
                } label: {
                    Text("重试")
                        .font(.system(size: 12))
                        .foregroundStyle(Noir.goldLight)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .overlay(Capsule().stroke(Noir.gold.opacity(0.5), lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            } else {
                Text("暂无动态")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.35))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(40)
    }

    private var postsWaterfall: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                LazyVStack(spacing: 12) {
                    ForEach(leftPosts) { post in
                        PostMasonryCard(
                            post: post,
                            deleting: deletingPostId == post.id,
                            onTap: { detailPostId = post.id },
                            onDelete: deleteAction(for: post)
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .top)

                LazyVStack(spacing: 12) {
                    ForEach(rightPosts) { post in
                        PostMasonryCard(
                            post: post,
                            deleting: deletingPostId == post.id,
                            onTap: { detailPostId = post.id },
                            onDelete: deleteAction(for: post)
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .padding(.horizontal, 20)

            if vm.isLoadingMore {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(Noir.crimson)
                    .frame(width: 24, height: 24)
                    .frame(maxWidth: .infinity)
                    .padding(16)
            } else if vm.loadMoreError {
                Button {
                    vm.loadMore(userId: userId)
                } label: {
                    Text("加载失败，点击重试")
                        .font(.system(size: 12))
                        .foregroundStyle(Noir.goldLight)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .overlay(Capsule().stroke(Noir.gold.opacity(0.5), lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .padding(16)
            } else if vm.hasMore {
                // 底部哨兵：仅当滚动到真实底部（y 进入屏幕）才自动翻页；
                // 失败由 vm.loadMoreError 切换到手动重试按钮，禁止自动重试
                GeometryReader { geo in
                    Color.clear.preference(
                        key: ProfileBottomMarkerKey.self,
                        value: geo.frame(in: .global).minY
                    )
                }
                .frame(height: 1)
            }
        }
    }

    // MARK: - 动作

    private func deleteAction(for post: PostInfo) -> (() -> Void)? {
        guard isSelf else { return nil }
        return { pendingDeletePost = post }
    }

    private func commitEdit() {
        guard let field = editingField else { return }
        let value = editInput.trimmingCharacters(in: .whitespacesAndNewlines)
        editingField = nil
        switch field {
        case .nickname:
            guard !value.isEmpty, value != vm.profile?.nickname else { return }
            vm.updateSelf(UpdateUserReq(nickname: value))
        case .mark:
            guard value != vm.profile?.mark else { return }
            vm.updateSelf(UpdateUserReq(mark: value))
        }
    }

    private func uploadPicked(_ item: PhotosPickerItem, makeReq: @escaping (String) -> UpdateUserReq) {
        isUploading = true
        Task { @MainActor in
            defer { isUploading = false }
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let uiImage = UIImage(data: data),
                      let jpeg = uiImage.jpegData(compressionQuality: 0.82) else { return }
                let url = try await APIClient.shared.uploadFile(
                    data: jpeg,
                    filename: "profile_\(Int(Date().timeIntervalSince1970)).jpg",
                    mime: "image/jpeg"
                )
                vm.updateSelf(makeReq(url))
            } catch {
                vm.error = error.localizedDescription
            }
        }
    }
}

// MARK: - 封面（高 224；无 ID 徽章 / 分享按钮）

private struct ProfileCoverHeader: View {
    let profileBg: String?
    let isSelf: Bool
    let isUploading: Bool
    @Binding var coverItem: PhotosPickerItem?
    let onBack: () -> Void
    let onUpload: (PhotosPickerItem) -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            coverImage

            // 渐变蒙版：black 50%@0 → clear@0.45 → Noir@1
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.5), location: 0),
                    .init(color: .clear, location: 0.45),
                    .init(color: Noir.noir, location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(width: JJTMetrics.screenWidth, height: 224)

            // 返回
            Button {
                onBack()
            } label: {
                LucideIcon(name: "ic_lucide_chevron_left", size: 18, color: .white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.black.opacity(0.45)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .padding(.leading, 16)
            .padding(.top, 16)
        }
        .frame(width: JJTMetrics.screenWidth, height: 224)
        .clipped()
        .overlay(alignment: .bottomTrailing) {
            // 更换封面（本人）
            if isSelf {
                PhotosPicker(selection: $coverItem, matching: .images) {
                    HStack(spacing: 6) {
                        if isUploading {
                            ProgressView()
                                .progressViewStyle(.circular)
                                .tint(.white)
                                .scaleEffect(0.6)
                                .frame(width: 13, height: 13)
                        } else {
                            LucideIcon(name: "ic_lucide_image_plus", size: 13, color: .white.opacity(0.8))
                        }
                        Text("更换封面")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.45)))
                    .contentShape(Capsule())
                }
                .disabled(isUploading)
                .padding(.trailing, 16)
                .padding(.bottom, 52)
            }
        }
        .onChange(of: coverItem) { _, item in
            guard let item else { return }
            coverItem = nil
            onUpload(item)
        }
    }

    private var coverImage: some View {
        Group {
            if let bg = nonBlankText(profileBg) {
                WebImage(url: webImageURL(bg)) { coverFallback }
            } else {
                coverFallback
            }
        }
        .frame(width: JJTMetrics.screenWidth, height: 224)
        .clipped()
    }

    private var coverFallback: some View {
        LinearGradient(
            colors: [
                Color(red: 0x3A/255, green: 0x0A/255, blue: 0x16/255),
                Color(red: 0x10/255, green: 0x06/255, blue: 0x0A/255),
                Noir.noir
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

// MARK: - 会员纹章列

private struct ProfileTierColumn: View {
    let level: UserLevelInfo
    let isSelf: Bool
    let onTap: () -> Void

    private var tier: Int { level.tier ?? 1 }

    var body: some View {
        VStack(spacing: 0) {
            TierEmblem(tier: tier, size: 94, animated: true)
            Text("V\(tier) · \(level.name ?? "")")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(MemberTierTheme.color(hex: level.color, tier: tier))
            Text("LV\(level.levelInTier ?? 1) · 查看身份")
                .font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.45))
        }
        .frame(width: 116)
        .offset(x: 4)
        .contentShape(Rectangle())
        .onTapGesture {
            if isSelf { onTap() }
        }
        .accessibilityLabel("V\(tier) · \(level.name ?? "")，LV\(level.levelInTier ?? 1) · 查看身份")
    }
}

// MARK: - 标签胶囊

private struct TagChipView: View {
    let text: String
    let textColor: Color
    let accent: Color

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(textColor)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(accent.opacity(0.15)))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(accent.opacity(0.4), lineWidth: 1))
    }
}

// MARK: - 他人顶部操作按钮（送礼）

private struct ProfileOutlineButton: View {
    let label: String
    var gold: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(gold ? Noir.goldLight : Color.white.opacity(0.85))
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .background(Capsule().fill(Color.white.opacity(0.04)))
                .overlay(
                    Capsule().stroke(
                        gold ? Noir.gold.opacity(0.5) : Color.white.opacity(0.15),
                        lineWidth: 1
                    )
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 资料 Tab 分区标题

private struct ProfileSectionTitleView: View {
    let title: String
    var action: String? = nil
    var onAction: () -> Void = {}
    var onClick: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 0) {
            Text(title)
                .font(.system(size: 15, weight: .semibold, design: .serif))
                .foregroundStyle(SpacePalette.titleText)
            Spacer(minLength: 0)
            if let action = action {
                Button {
                    onAction()
                } label: {
                    HStack(spacing: 0) {
                        Text(action)
                            .font(.system(size: 11))
                            .foregroundStyle(SpacePalette.muted)
                        LucideIcon(name: "ic_lucide_chevron_right", size: 13, color: SpacePalette.muted)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture {
            onClick?()
        }
        .accessibilityLabel(onClick != nil ? "\(title)，点击编辑" : title)
    }
}

// MARK: - 流式换行布局（想一起做的事 chips）

private struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxRowWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0, currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + spacing
                rowHeight = 0
            }
            currentX += size.width
            maxRowWidth = max(maxRowWidth, currentX)
            currentX += spacing
            rowHeight = max(rowHeight, size.height)
        }
        let width = maxWidth.isFinite ? min(maxRowWidth, maxWidth) : maxRowWidth
        return CGSize(width: width, height: currentY + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0, currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: bounds.minX + currentX, y: bounds.minY + currentY),
                proposal: ProposedViewSize(width: size.width, height: size.height)
            )
            currentX += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - 动态卡片（高保真对齐安卓 PostMasonryCard）

private struct PostMasonryCard: View {
    let post: PostInfo
    let deleting: Bool
    let onTap: () -> Void
    let onDelete: (() -> Void)?

    private var paidLocked: Bool { post.isPaidLocked }

    private var coverURL: String? {
        if post.mediaType == "video" {
            return nonBlankText(post.videoCover)
        }
        return nonBlankText(post.images?.first)
    }

    private var titleText: String {
        if let title = nonBlankText(post.title) { return title }
        return post.content ?? ""
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 0) {
                mediaView
                titleView
                statsView
            }
            .contentShape(Rectangle())
            .onTapGesture {
                guard !deleting else { return }
                onTap()
            }
            .onLongPressGesture {
                guard !deleting, let onDelete else { return }
                onDelete()
            }
            .allowsHitTesting(!deleting)

            // 右上角：审核中 + 删除（仅本人）。作为同级覆盖层，避免点删除时触发整卡点击
            HStack(spacing: 6) {
                if post.auditStatus == 0 {
                    Text("审核中")
                        .font(.system(size: 9))
                        .foregroundStyle(Noir.gold)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.black.opacity(0.55)))
                        .overlay(Capsule().stroke(Noir.gold.opacity(0.6), lineWidth: 1))
                }
                if let onDelete = onDelete {
                    Button {
                        onDelete()
                    } label: {
                        LucideIcon(name: "ic_lucide_trash_2", size: 13, color: .white.opacity(0.9))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Color.black.opacity(0.55)))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)
            .allowsHitTesting(!deleting)
        }
        .overlay {
            if deleting {
                Color.black.opacity(0.6)
                    .overlay {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(Noir.gold)
                            .frame(width: 28, height: 28)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {}
            }
        }
    }

    private var mediaView: some View {
        Rectangle()
            .fill(SpacePalette.surface)
            .aspectRatio(0.8, contentMode: .fit)
            .overlay {
                mediaOverlay
            }
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(Color.white.opacity(0.05), lineWidth: 1)
            )
    }

    private var mediaOverlay: some View {
        ZStack {
            if let coverURL = coverURL {
                WebImage(url: webImageURL(coverURL)) { Color.clear }
                    .blur(radius: paidLocked ? 12 : 0)
            } else if let content = nonBlankText(post.content) {
                Text(content)
                    .font(.system(size: 11))
                    .lineSpacing(3)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(7)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(10)
            } else {
                Text("暂无图片")
                    .font(.system(size: 10))
                    .foregroundStyle(Noir.textFaint)
            }

            // 底部黑 35% 竖向渐变
            LinearGradient(
                colors: [.clear, .black.opacity(0.35)],
                startPoint: .top,
                endPoint: .bottom
            )

            // 付费未解锁：虚化 + 锁定叠加层（对齐安卓 PaidLockOverlay）
            if paidLocked {
                ZStack {
                    Color.black.opacity(0.25)
                    VStack(spacing: 6) {
                        LucideIcon(name: "ic_lucide_lock", size: 22, color: Noir.gold)
                        Text("解锁后查看")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }
            }
        }
    }

    private var titleView: some View {
        Text(titleText)
            .font(.system(size: 13))
            .foregroundStyle(Noir.ivory)
            .lineSpacing(2.5)
            .lineLimit(2)
            .truncationMode(.tail)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
            .padding(.top, 12)
            .padding(.horizontal, 4)
    }

    private var statsView: some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                LucideIcon(
                    name: post.liked == true ? "ic_lucide_heart_filled" : "ic_lucide_heart",
                    size: 11,
                    color: post.liked == true ? Noir.crimson : Color.white.opacity(0.45)
                )
                Text(Self.formatCount(post.likeCount ?? 0))
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
            }
            HStack(spacing: 4) {
                LucideIcon(name: "ic_lucide_message_circle", size: 11, color: .white.opacity(0.45))
                Text(Self.formatCount(post.commentCount ?? 0))
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 8)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static func formatCount(_ value: Int) -> String {
        if value > 999 {
            return String(format: "%.1fk", Double(value) / 1000.0)
        }
        return "\(value)"
    }
}

// MARK: - 他人底部固定操作栏（关注 + Hi 打招呼；官方号仅 Hi 整宽）

private struct SpaceBottomBar: View {
    let isFollowing: Bool
    let saving: Bool
    let isOfficial: Bool
    let onToggleFollow: () -> Void
    let onHi: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                barContent(width: geo.size.width)
            }
            .frame(height: 44)
        }
        .padding(.top, 12)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity)
        .background {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: Noir.noir.opacity(0.7), location: 0.35),
                    .init(color: Noir.noir, location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
        }
    }

    private func barContent(width: CGFloat) -> some View {
        let horizontal: CGFloat = 20
        let spacing: CGFloat = 12
        let contentWidth = max(width - horizontal * 2, 0)
        let available = max(contentWidth - spacing, 0)
        let followWidth = available * (1.0 / 2.3)
        let hiWidth = available * (1.3 / 2.3)
        return HStack(spacing: spacing) {
            if !isOfficial {
                followButton
                    .frame(width: followWidth)
            }
            hiButton
                .frame(width: isOfficial ? contentWidth : hiWidth)
        }
        .padding(.horizontal, horizontal)
        .frame(width: width, height: 44, alignment: .center)
    }

    private var followButton: some View {
        Button {
            onToggleFollow()
        } label: {
            HStack(spacing: 6) {
                LucideIcon(
                    name: "ic_lucide_user_plus",
                    size: 16,
                    color: isFollowing ? SpacePalette.followedText : SpacePalette.surface
                )
                Text(isFollowing ? "已关注" : "关注")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isFollowing ? SpacePalette.followedText : SpacePalette.surface)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(
                Capsule().fill(isFollowing ? SpacePalette.pillFollowed : SpacePalette.pillSelected)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(saving)
    }

    private var hiButton: some View {
        Button {
            onHi()
        } label: {
            HStack(spacing: 6) {
                LucideIcon(name: "ic_lucide_hand_heart", size: 16, color: SpacePalette.titleText)
                Text("Hi 打招呼")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(SpacePalette.titleText)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(Capsule().fill(SpacePalette.hiButton))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 底部哨兵 PreferenceKey

private struct ProfileBottomMarkerKey: PreferenceKey {
    static var defaultValue: CGFloat = .greatestFiniteMagnitude
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = min(value, nextValue())
    }
}

// MARK: - 配色与工具

private enum SpacePalette {
    static let surface = Color(red: 0x27/255, green: 0x27/255, blue: 0x23/255)       // #272723
    static let muted = Color(red: 0x8A/255, green: 0x8A/255, blue: 0x80/255)         // #8A8A80
    static let cellText = Color(red: 0xD8/255, green: 0xD5/255, blue: 0xCD/255)      // #D8D5CD
    static let pillSelected = Color(red: 0xE8/255, green: 0xE4/255, blue: 0xD9/255)  // #E8E4D9
    static let pillFollowed = Color(red: 0x35/255, green: 0x33/255, blue: 0x2F/255)  // #35332F
    static let hiButton = Color(red: 0x8F/255, green: 0x24/255, blue: 0x38/255)      // #8F2438
    static let followedText = Color(red: 0xB9/255, green: 0xB6/255, blue: 0xAD/255)  // #B9B6AD
    static let titleText = Color(red: 0xF5/255, green: 0xF5/255, blue: 0xF0/255)     // #F5F5F0
    static let onlineGreen = Color(red: 0x34/255, green: 0xD3/255, blue: 0x99/255)   // #34D399
    static let mbtiText = Color(red: 0xFF/255, green: 0x8F/255, blue: 0xB8/255)      // #FF8FB8
    static let mbtiAccent = Color(red: 0xFF/255, green: 0x5F/255, blue: 0x9E/255)    // #FF5F9E
    static let attrText = Color(red: 0xC3/255, green: 0x9B/255, blue: 0xF0/255)      // #C39BF0
    static let attrAccent = Color(red: 0x9B/255, green: 0x5D/255, blue: 0xE5/255)    // #9B5DE5
    static let maleBlue = Color(red: 0x1C/255, green: 0x5A/255, blue: 0xA8/255)      // #1C5AA8
    static let femalePink = Color(red: 0xD4/255, green: 0x2A/255, blue: 0x5E/255)    // #D42A5E
}

private func nonBlankText(_ raw: String?) -> String? {
    guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
    return raw
}

#Preview {
    UserProfileView(userId: 1)
}

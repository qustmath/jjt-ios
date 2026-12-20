import SwiftUI
import PhotosUI
import UIKit

/// 隐私相册（票 34）：资料 Tab 区块 + 相册管理/预览页。
/// 高保真对齐 Android ProfileAlbumSection.kt / ProfileAlbumScreen.kt；
/// 数据与权限全部以服务端返回为准（他人非 VIP 服务端只下发 albumCount，不下发 url）。

// MARK: - 配色（对齐 Android 字面色值）

private enum AlbumPalette {
    static let surface = Color(red: 0x27/255, green: 0x27/255, blue: 0x23/255)       // #272723
    static let titleText = Color(red: 0xF5/255, green: 0xF5/255, blue: 0xF0/255)     // #F5F5F0
    static let muted = Color(red: 0x8A/255, green: 0x8A/255, blue: 0x80/255)         // #8A8A80
    static let gold = Color(red: 0xC9/255, green: 0xA4/255, blue: 0x5C/255)          // #C9A45C
    static let goldLight = Color(red: 0xE8/255, green: 0xCF/255, blue: 0x9A/255)     // #E8CF9A
    static let deleteRed = Color(red: 0xD4/255, green: 0x2A/255, blue: 0x5E/255)     // #D42A5E
    static let cellTop = Color(red: 0x27/255, green: 0x27/255, blue: 0x23/255)       // #272723
    static let cellBottom = Color(red: 0x1B/255, green: 0x1B/255, blue: 0x19/255)    // #1B1B19
    static let lockedTop = Color(red: 0x2A/255, green: 0x22/255, blue: 0x28/255)     // #2A2228
    static let lockedBottom = Color(red: 0x16/255, green: 0x10/255, blue: 0x14/255)  // #161014
    static let sheetTop = Color(red: 0x25/255, green: 0x10/255, blue: 0x18/255)      // #251018
    static let sheetBottom = Color(red: 0x0D/255, green: 0x0B/255, blue: 0x0E/255)   // #0D0B0E
}

private func albumBottomSafeInset() -> CGFloat {
    let scene = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .first
    guard let scene else { return 0 }
    let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first
    return window?.safeAreaInsets.bottom ?? 0
}

// MARK: - ViewModel（对齐 Android ProfileAlbumViewModel）

@MainActor
final class ProfileAlbumViewModel: ObservableObject {

    @Published var images: [ProfileAlbumImage] = []
    @Published var count = 0
    @Published var isSelf = false
    @Published var loading = true
    @Published var error = false
    @Published var uploading = false
    @Published var saving = false

    private var loadGeneration = 0
    private var loadTask: Task<Void, Never>?

    func load(userId: Int64) {
        loadGeneration += 1
        let generation = loadGeneration
        loadTask?.cancel()
        // 清旧用户数据（防切换用户时闪现上一用户相册）；加载中由 loading 态兜底
        images = []
        count = 0
        isSelf = false
        uploading = false
        loading = true
        error = false
        loadTask = Task { [weak self] in
            guard let self else { return }
            guard generation == self.loadGeneration else { return }
            _ = await self.refresh(userId: userId)
        }
    }

    /// 拉取资料并刷新相册状态；返回是否成功（保存成功后刷新失败不影响保存结果）
    func refresh(userId: Int64) async -> Bool {
        let generation = loadGeneration
        do {
            let profile = try await UserAPI.getProfile(userId: userId)
            guard !Task.isCancelled, generation == loadGeneration else { return false }
            let list = profile.albumImages ?? []
            images = list
            count = profile.albumCount ?? list.count
            isSelf = profile.isSelf == true
            loading = false
            error = false
            return true
        } catch is CancellationError {
            return false
        } catch {
            if Task.isCancelled { return false }
            guard generation == loadGeneration else { return false }
            self.loading = false
            self.error = true
            return false
        }
    }

    /// 保存上传。saving 期间再次调用返回 false（由调用方保持入口禁用，不静默丢弃）
    func add(userId: Int64, url: String) async -> Bool {
        guard !saving else { return false }
        saving = true
        defer { saving = false }
        do {
            _ = try await UserAPI.addAlbumImage(url: url)
            _ = await refresh(userId: userId)
            return true
        } catch {
            return false
        }
    }

    func delete(userId: Int64, id: Int64) async -> Bool {
        guard !saving else { return false }
        saving = true
        defer { saving = false }
        do {
            _ = try await UserAPI.deleteAlbumImage(id: id)
            _ = await refresh(userId: userId)
            return true
        } catch {
            return false
        }
    }

    func sort(userId: Int64, ids: [Int64]) async -> Bool {
        guard !saving else { return false }
        saving = true
        defer { saving = false }
        do {
            _ = try await UserAPI.sortAlbum(ids: ids)
            _ = await refresh(userId: userId)
            return true
        } catch {
            return false
        }
    }

    func setUploading(_ value: Bool) {
        uploading = value
    }
}

// MARK: - 隐私相册页

struct ProfileAlbumView: View {

    let userId: Int64
    var selfHint: Bool = false
    var onBack: (() -> Void)? = nil

    @StateObject private var vm = ProfileAlbumViewModel()
    @Environment(\.dismiss) private var dismiss

    @State private var previewUrl: String?
    @State private var actionIndex: Int?
    @State private var deleteTarget: ProfileAlbumImage?
    @State private var pickerItem: PhotosPickerItem?
    @State private var localToast: String?

    /// Android 首帧避免标题闪错：加载中沿用调用方提供的 selfHint
    private var isSelf: Bool {
        vm.isSelf || (vm.loading && selfHint)
    }

    private var subtitleText: String {
        if isSelf {
            return "\(vm.images.count)/9 · 长按照片可调整顺序或删除"
        }
        return vm.images.isEmpty ? "仅 VIP 可见" : "仅 VIP 可见 · 轻触查看大图"
    }

    private var gridColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
    }

    private var deleteAlertPresented: Binding<Bool> {
        Binding(
            get: { deleteTarget != nil },
            set: { presented in
                if !presented { deleteTarget = nil }
            }
        )
    }

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                Rectangle()
                    .fill(AlbumPalette.gold.opacity(0.4))
                    .frame(height: 1)
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            previewOverlay
            actionSheetOverlay
            toastOverlay
        }
        .onAppear {
            vm.load(userId: userId)
        }
        .onChange(of: userId) { _, newUserId in
            previewUrl = nil
            actionIndex = nil
            deleteTarget = nil
            pickerItem = nil
            localToast = nil
            vm.load(userId: newUserId)
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            pickerItem = nil
            uploadPicked(item)
        }
        .alert(
            "删除这张照片？",
            isPresented: deleteAlertPresented,
            presenting: deleteTarget
        ) { target in
            Button("删除", role: .destructive) {
                deleteTarget = nil
                if let id = target.id {
                    Task { @MainActor in
                        let ok = await vm.delete(userId: userId, id: id)
                        if !ok {
                            showLocalToast("删除失败，请重试")
                        }
                    }
                }
            }
            .disabled(vm.saving)
            Button("取消", role: .cancel) {
                deleteTarget = nil
            }
        } message: { _ in
            Text("删除后无法恢复。")
        }
        .jjtPageGestures()
    }

    // MARK: - 顶栏

    private var topBar: some View {
        HStack(spacing: 12) {
            Button(action: handleBack) {
                LucideIcon(
                    name: "ic_lucide_chevron_left",
                    size: 19,
                    color: .white.opacity(0.75)
                )
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.white.opacity(0.05)))
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("返回")

            VStack(alignment: .leading, spacing: 0) {
                Text(isSelf ? "隐私相册" : "TA 的隐私相册")
                    .font(.system(size: 19, weight: .semibold, design: .serif))
                    .foregroundStyle(Noir.ivory)
                    .lineLimit(1)
                Text(subtitleText)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.4))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
    }

    private func handleBack() {
        if let onBack {
            onBack()
        } else {
            dismiss()
        }
    }

    // MARK: - 状态分支（严格按 Android 顺序）

    @ViewBuilder
    private var content: some View {
        if vm.loading {
            ProgressView()
                .progressViewStyle(.circular)
                .tint(Noir.crimson)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if vm.error {
            AlbumEmptyView(
                title: "加载失败",
                subtitle: "请稍后重试",
                action: "重试",
                onAction: { vm.load(userId: userId) }
            )
        } else if vm.images.isEmpty && !isSelf {
            AlbumEmptyView(
                title: vm.count > 0 ? "仅 VIP 可见" : "暂无相册",
                subtitle: vm.count > 0
                    ? "Ta 上传了 \(vm.count) 张照片，开通 VIP 后可查看"
                    : "对方还没有上传照片"
            )
        } else {
            albumGrid
        }
    }

    private var albumGrid: some View {
        ScrollView(showsIndicators: false) {
            LazyVGrid(columns: gridColumns, spacing: 8) {
                if isSelf && vm.images.count < 9 {
                    uploadCell
                }
                ForEach(Array(vm.images.enumerated()), id: \.offset) { index, image in
                    photoCell(image: image, index: index)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 40 + albumBottomSafeInset())
        }
    }

    // MARK: - 上传入口（仅本人且 < 9 张）

    private var uploadCell: some View {
        PhotosPicker(selection: $pickerItem, matching: .images) {
            AlbumUploadCellView(uploading: vm.uploading, showsUploadingState: true)
        }
        .buttonStyle(.plain)
        .disabled(vm.uploading || vm.saving)
        .accessibilityLabel("上传照片")
    }

    // MARK: - 图片格（点击预览；本人长按管理）

    private func photoCell(image: ProfileAlbumImage, index: Int) -> some View {
        ZStack {
            AlbumPalette.surface
            WebImage(url: webImageURL(image.url), contentMode: .fill) { Color.clear }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 112)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .onTapGesture {
            previewUrl = image.url
        }
        .onLongPressGesture {
            if isSelf { actionIndex = index }
        }
        .accessibilityLabel("相册照片 \(index + 1)")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - 上传链路（复用票 29/31 压缩 + 上传 + 401 处理）

    private func uploadPicked(_ item: PhotosPickerItem) {
        guard !vm.uploading, !vm.saving else { return }
        // uploading 覆盖「压缩+上传+保存」全程；期间上传入口禁用，避免第二次选择被静默丢弃
        vm.setUploading(true)
        Task { @MainActor in
            defer { vm.setUploading(false) }
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else {
                    showLocalToast("上传失败，请重试")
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
                    showLocalToast("上传失败，请重试")
                    return
                }
                let url = try await APIClient.shared.uploadFile(
                    data: uploadData,
                    filename: "album_\(Int(Date().timeIntervalSince1970)).\(ext)",
                    mime: mime
                )
                guard !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    showLocalToast("上传失败，请重试")
                    return
                }
                let saved = await vm.add(userId: userId, url: url)
                if !saved {
                    showLocalToast("保存失败，请重试")
                }
            } catch let caught {
                // uploadFile 的 401 不走 APIClient.request 的刷新/通知链路：补发既有未授权通知回登录页
                if let apiError = caught as? APIError, case .unauthorized = apiError {
                    TokenManager.shared.clear()
                    NotificationCenter.default.post(name: .jjtUnauthorized, object: nil)
                    return
                }
                if caught is CancellationError { return }
                showLocalToast("上传失败，请重试")
            }
        }
    }

    // MARK: - 全屏大图预览（本人 / VIP 他人）

    @ViewBuilder
    private var previewOverlay: some View {
        if let previewUrl {
            ZStack {
                Color.black.opacity(0.94)
                    .ignoresSafeArea()

                AlbumFitImageView(
                    url: webImageURL(previewUrl),
                    accessibilityText: "查看大图"
                )

                VStack {
                    HStack {
                        Spacer(minLength: 0)
                        Button {
                            self.previewUrl = nil
                        } label: {
                            LucideIcon(
                                name: "ic_lucide_x",
                                size: 22,
                                color: .white.opacity(0.8)
                            )
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(Color.black.opacity(0.35)))
                            .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("关闭")
                    }
                    .padding(20)
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture {
                self.previewUrl = nil
            }
            .zIndex(30)
        }
    }

    // MARK: - 长按管理弹层（仅本人）

    @ViewBuilder
    private var actionSheetOverlay: some View {
        if let index = actionIndex, index >= 0, index < vm.images.count {
            albumActionSheet(index: index)
                .zIndex(20)
        }
    }

    private func albumActionSheet(index: Int) -> some View {
        AlbumActionSheet(
            canMoveLeft: index > 0,
            canMoveRight: index < vm.images.count - 1,
            saving: vm.saving,
            onMoveLeft: {
                performMove(from: index, to: index - 1)
            },
            onMoveRight: {
                performMove(from: index, to: index + 1)
            },
            onDelete: {
                actionIndex = nil
                if index >= 0, index < vm.images.count {
                    deleteTarget = vm.images[index]
                }
            },
            onClose: {
                if !vm.saving { actionIndex = nil }
            }
        )
    }

    private func performMove(from: Int, to: Int) {
        Task { @MainActor in
            let ok = await move(from: from, to: to)
            actionIndex = nil
            if !ok {
                showLocalToast("排序失败，请重试")
            }
        }
    }

    /// 构造新顺序并提交全集 ID；任一图片缺 id 直接失败（不静默丢图）
    private func move(from: Int, to: Int) async -> Bool {
        guard from >= 0, from < vm.images.count,
              to >= 0, to < vm.images.count else { return false }
        var list = vm.images
        let item = list.remove(at: from)
        list.insert(item, at: to)
        let ids = list.compactMap { $0.id }
        guard ids.count == list.count else { return false }
        return await vm.sort(userId: userId, ids: ids)
    }

    // MARK: - 本页 toast（fullScreenCover 下全局 toast 可能被遮挡）

    @ViewBuilder
    private var toastOverlay: some View {
        if let localToast {
            VStack {
                Text(localToast)
                    .font(.system(size: 13))
                    .foregroundStyle(Noir.ivory)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(Noir.noir3.opacity(0.95), in: Capsule())
                    .padding(.top, 20)
                Spacer(minLength: 0)
            }
            .allowsHitTesting(false)
            .zIndex(110)
        }
    }

    private func showLocalToast(_ text: String) {
        withAnimation { localToast = text }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if localToast == text {
                withAnimation { localToast = nil }
            }
        }
    }
}

// MARK: - 资料 Tab 隐私相册区块（对齐 Android ProfileAlbumSection.kt）

struct ProfileAlbumSectionView: View {

    let albumCount: Int
    let images: [ProfileAlbumImage]
    let isSelf: Bool
    let onOpenAll: () -> Void

    private var previews: [ProfileAlbumImage] {
        Array(images.prefix(3))
    }

    private var locked: Bool {
        previews.isEmpty && albumCount > 0
    }

    private var emptySelf: Bool {
        previews.isEmpty && albumCount == 0 && isSelf
    }

    var body: some View {
        if previews.isEmpty && !locked && !emptySelf {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: 0) {
                headerRow
                Spacer().frame(height: 10)
                cellsRow
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var headerRow: some View {
        HStack(spacing: 0) {
            Text("隐私相册")
                .font(.system(size: 15, weight: .semibold, design: .serif))
                .foregroundStyle(AlbumPalette.titleText)
            Spacer(minLength: 0)
            if !previews.isEmpty || emptySelf {
                Button(action: onOpenAll) {
                    Text(emptySelf ? "上传照片" : "查看所有")
                        .font(.system(size: 11))
                        .foregroundStyle(AlbumPalette.muted)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Text("")
                    .font(.system(size: 11))
                    .foregroundStyle(AlbumPalette.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var cellsRow: some View {
        if !previews.isEmpty {
            HStack(spacing: 8) {
                ForEach(Array(previews.enumerated()), id: \.offset) { _, image in
                    Button(action: onOpenAll) {
                        AlbumCellView(imageURL: image.url)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("隐私相册照片，点击查看")
                }
                if previews.count < 3 {
                    ForEach(0..<(3 - previews.count), id: \.self) { _ in
                        AlbumCellView()
                    }
                }
            }
        } else if locked {
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { _ in
                    lockedCell
                }
            }
        } else {
            // 本人空相册：第一格上传入口 + 2 个空占位
            HStack(spacing: 8) {
                Button(action: onOpenAll) {
                    AlbumUploadCellView()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("上传照片")
                ForEach(0..<2, id: \.self) { _ in
                    AlbumCellView()
                }
            }
        }
    }

    private var lockedCell: some View {
        ZStack {
            AlbumCellView(locked: true)
            VStack(spacing: 4) {
                LucideIcon(name: "ic_lucide_lock", size: 16, color: AlbumPalette.gold)
                Text("仅 VIP 可见")
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
    }
}

/// 相册单元格（112 高 / 圆角 20；非锁定态带渐变底，可叠加网络图）
private struct AlbumCellView: View {
    var imageURL: String? = nil
    var locked: Bool = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: locked
                    ? [AlbumPalette.lockedTop, AlbumPalette.lockedBottom]
                    : [AlbumPalette.cellTop, AlbumPalette.cellBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            if !locked, let url = webImageURL(imageURL) {
                WebImage(url: url, contentMode: .fill) { Color.clear }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 112)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .contentShape(RoundedRectangle(cornerRadius: 20))
    }
}

/// 上传入口格（资料 Tab 空态与相册管理页共用；管理页上传中显示 22 金 spinner）
private struct AlbumUploadCellView: View {
    var uploading: Bool = false
    var showsUploadingState: Bool = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20)
                .fill(AlbumPalette.surface)
            RoundedRectangle(cornerRadius: 20)
                .stroke(AlbumPalette.gold.opacity(0.35), lineWidth: 1)
            if showsUploadingState && uploading {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(Noir.gold)
                    .frame(width: 22, height: 22)
            } else {
                VStack(spacing: 6) {
                    LucideIcon(name: "ic_lucide_plus", size: 20, color: AlbumPalette.goldLight)
                    Text("上传照片")
                        .font(.system(size: 10))
                        .foregroundStyle(AlbumPalette.goldLight)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 112)
        .contentShape(RoundedRectangle(cornerRadius: 20))
    }
}

// MARK: - 全屏预览图（fit 完整展示）

/// 全屏预览图：现有 WebImage 忽略 contentMode=.fit（始终 scaledToFill 裁切），
/// 此处复用同一 WebImageCache 与 webImageURL 归一化，按 fit 居中完整展示。
private struct AlbumFitImageView: View {
    let url: URL?
    let accessibilityText: String

    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity)
        .padding(12)
        .accessibilityLabel(accessibilityText)
        .task(id: url) { await load() }
    }

    private func load() async {
        image = nil
        guard let url else { return }
        if let cached = WebImageCache.shared.object(forKey: url as NSURL) {
            image = cached
            return
        }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let img = UIImage(data: data) else { return }
            WebImageCache.shared.setObject(img, forKey: url as NSURL)
            guard !Task.isCancelled else { return }
            image = img
        } catch {
            // 失败静默保持透明底（对齐 WebImage 失败静默）
        }
    }
}

// MARK: - 空态（对齐 Android AlbumEmpty）

private struct AlbumEmptyView: View {
    let title: String
    let subtitle: String
    var action: String? = nil
    var onAction: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            LucideIcon(name: "ic_lucide_lock", size: 30, color: AlbumPalette.gold)
            Spacer().frame(height: 18)
            Text(title)
                .font(.system(size: 18, design: .serif))
                .foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center)
            Spacer().frame(height: 8)
            Text(subtitle)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.4))
                .multilineTextAlignment(.center)
            if let action, let onAction {
                Spacer().frame(height: 16)
                Button(action: onAction) {
                    Text(action)
                        .font(.system(size: 12))
                        .foregroundStyle(AlbumPalette.goldLight)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .overlay(
                            Capsule().stroke(AlbumPalette.gold.opacity(0.5), lineWidth: 1)
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - 本人长按管理弹层（对齐 Android ProfileAlbumScreen.AlbumActionSheet）

private struct AlbumActionSheet: View {

    let canMoveLeft: Bool
    let canMoveRight: Bool
    let saving: Bool
    let onMoveLeft: () -> Void
    let onMoveRight: () -> Void
    let onDelete: () -> Void
    let onClose: () -> Void

    private var sheetShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 30,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: 30
        )
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.7)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    if !saving { onClose() }
                }

            card
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("管理照片")
                .font(.system(size: 17, design: .serif))
                .foregroundStyle(.white)
            Spacer().frame(height: 14)
            AlbumActionButton(
                label: "向左移",
                enabled: canMoveLeft && !saving,
                color: AlbumPalette.goldLight,
                action: onMoveLeft
            )
            AlbumActionButton(
                label: "向右移",
                enabled: canMoveRight && !saving,
                color: AlbumPalette.goldLight,
                action: onMoveRight
            )
            AlbumActionButton(
                label: "删除",
                enabled: !saving,
                color: AlbumPalette.deleteRed,
                action: onDelete
            )
            AlbumActionButton(
                label: "取消",
                enabled: !saving,
                color: .white.opacity(0.6),
                action: onClose
            )
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 20 + albumBottomSafeInset())
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(
                colors: [AlbumPalette.sheetTop, AlbumPalette.sheetBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(sheetShape)
        .overlay(
            sheetShape.stroke(AlbumPalette.gold.opacity(0.45), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {}
    }
}

private struct AlbumActionButton: View {
    let label: String
    let enabled: Bool
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: {
            if enabled { action() }
        }) {
            Text(label)
                .font(.system(size: 15))
                .multilineTextAlignment(.center)
                .foregroundStyle(color.opacity(enabled ? 1 : 0.3))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

import SwiftUI
import PhotosUI

/// 聊天背景（按会话独立保存，只存本机；对齐安卓 ChatBackgroundStore）
///
/// 口径：私聊与群聊统一规则、按会话独立、后台可配置预制图、用户可从相册自定义。
/// 预制图来自 `app-api/im/chat/background-presets`；自定义图压缩后存
/// `Application Support/chat_bg/`，只保存本地路径，不上传、不占服务端存储。
@MainActor
final class ChatBackgroundStore: ObservableObject {

    static let shared = ChatBackgroundStore()

    /// 背景版本号：切换后已打开的聊天页立即重绘（对齐安卓 ChatBackgroundStore.version）
    @Published private(set) var version = 0

    private let defaults = UserDefaults.standard
    private let keyPrefix = "jjt_chat_bg_"

    private init() {}

    /// 返回本地绝对路径、网络 URL 或 res:// 内置图；空串=纯暗夜底
    func get(_ convKey: String) -> String {
        let raw = defaults.string(forKey: keyPrefix + convKey) ?? ""
        // iOS 应用容器路径在更新/恢复后可能变化：本地绝对路径失效时按文件名回退
        if raw.hasPrefix("/"), !FileManager.default.fileExists(atPath: raw) {
            let alt = Self.dir().appendingPathComponent((raw as NSString).lastPathComponent).path
            if FileManager.default.fileExists(atPath: alt) { return alt }
        }
        return raw
    }

    func set(_ convKey: String, _ value: String) {
        defaults.set(value, forKey: keyPrefix + convKey)
        version += 1
    }

    /// 把相册图片写入应用私有目录，返回可长期使用的本地路径（同时清理该会话旧自定义图）
    func saveCustom(convKey: String, data: Data) -> String? {
        guard !data.isEmpty else { return nil }
        let dir = Self.dir()
        let prefix = "bg_\(Self.safeKey(convKey))_"
        let target = dir.appendingPathComponent("\(prefix)\(Int(Date().timeIntervalSince1970 * 1000)).jpg")
        do {
            try data.write(to: target, options: .atomic)
            if let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) {
                for name in files where name.hasPrefix(prefix) && name != target.lastPathComponent {
                    try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
                }
            }
            return target.path
        } catch {
            return nil
        }
    }

    private static func dir() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("chat_bg", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func safeKey(_ key: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-"))
        let mapped = key.unicodeScalars.map { scalar -> String in
            allowed.contains(scalar) ? String(scalar) : "_"
        }.joined()
        return mapped.isEmpty ? "conv" : mapped
    }
}

/// 背景铺满视图：兼容 res:// 内置图、本地路径与网络 URL
struct ChatBackgroundFill: View {

    let path: String

    var body: some View {
        GeometryReader { geo in
            content
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
        }
    }

    @ViewBuilder
    private var content: some View {
        if path.hasPrefix("res://") {
            ChatBackgroundBuiltin(name: String(path.dropFirst("res://".count)))
        } else if path.hasPrefix("/") {
            if let ui = UIImage(contentsOfFile: path) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.clear
            }
        } else if let url = webImageURL(path) {
            WebImage(url: url, contentMode: .fill) { Noir.noir2 }
        } else {
            Color.clear
        }
    }
}

/// 内置预制图兜底（服务端未配置时与 Android 三张内置图同名）：
/// 优先使用 Assets.xcassets 中的 Android 同款原图；资源缺失时退回同色系暗夜渐变。
private struct ChatBackgroundBuiltin: View {

    let name: String

    var body: some View {
        if let ui = UIImage(named: name) {
            Image(uiImage: ui)
                .resizable()
                .scaledToFill()
        } else {
            fallback
        }
    }

    @ViewBuilder
    private var fallback: some View {
        switch name {
        case "chat_bg_velvet":
            ZStack {
                LinearGradient(colors: [jjtColor(0x2A0A14), jjtColor(0x0C080D), jjtColor(0x1A0B12)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [jjtColor(0x8B0A1E, opacity: 0.45), .clear],
                               center: .topTrailing, startRadius: 0, endRadius: 360)
                RadialGradient(colors: [jjtColor(0xC9A45C, opacity: 0.12), .clear],
                               center: .bottomLeading, startRadius: 0, endRadius: 320)
            }
        case "chat_bg_theatre":
            ZStack {
                LinearGradient(colors: [jjtColor(0x1E1208), jjtColor(0x0C080D), jjtColor(0x2A0E16)],
                               startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [jjtColor(0xE8B64C, opacity: 0.28), .clear],
                               center: .top, startRadius: 0, endRadius: 280)
                RadialGradient(colors: [jjtColor(0x8B0A1E, opacity: 0.30), .clear],
                               center: .bottom, startRadius: 0, endRadius: 300)
            }
        case "chat_bg_castle":
            ZStack {
                LinearGradient(colors: [jjtColor(0x0B1020), jjtColor(0x0C080D), jjtColor(0x141022)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [jjtColor(0x3A4A8C, opacity: 0.30), .clear],
                               center: .topTrailing, startRadius: 0, endRadius: 300)
                RadialGradient(colors: [jjtColor(0xC9A45C, opacity: 0.10), .clear],
                               center: .bottomLeading, startRadius: 0, endRadius: 260)
            }
        default:
            Color.clear
        }
    }
}

/// 聊天背景选择器（聊天信息页与群资料页复用）
/// - Parameters:
///   - convKey: 会话标识（单聊=peerId，群聊=imGroupId）
///   - value: 当前背景值（空串=纯暗夜底）
struct ChatBackgroundPicker: View {

    let convKey: String
    @Binding var value: String
    var onChange: ((String) -> Void)? = nil

    @State private var presets: [ChatBackgroundPreset] = []
    @State private var loading = true
    @State private var photoItem: PhotosPickerItem?

    /// 内置预制图（对齐安卓 ChatBackground.BUILTIN_PRESETS）
    private static let builtinPresets: [ChatBackgroundPreset] = [
        ChatBackgroundPreset(name: "丝绒玫瑰", url: "res://chat_bg_velvet"),
        ChatBackgroundPreset(name: "烛光剧场", url: "res://chat_bg_theatre"),
        ChatBackgroundPreset(name: "古堡夜色", url: "res://chat_bg_castle"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("预制背景")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Noir.gold)
                Spacer()
                if !value.isEmpty {
                    Button {
                        apply("")
                    } label: {
                        Text("恢复默认")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Noir.gold.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.bottom, 8)

            if loading {
                Text("加载中…")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.3))
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(Array(presets.enumerated()), id: \.offset) { _, preset in
                            presetItem(preset)
                        }
                    }
                }
            }

            Spacer().frame(height: 10)

            PhotosPicker(selection: $photoItem, matching: .images) {
                HStack(spacing: 6) {
                    Image(systemName: "photo")
                        .font(.system(size: 14))
                        .foregroundStyle(Noir.goldLight)
                    Text("从相册选择背景")
                        .font(.system(size: 12))
                        .foregroundStyle(jjtColor(0xEAD7AA))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Noir.crimsonDeep.opacity(0.22))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Noir.gold.opacity(0.35), lineWidth: 1))
            }
            .buttonStyle(.plain)

            Text("背景仅应用于当前会话并保存在本机，选择后立即生效")
                .font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.28))
                .padding(.top, 8)
        }
        .task { await loadPresets() }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task { await saveCustom(item) }
        }
    }

    private func presetItem(_ preset: ChatBackgroundPreset) -> some View {
        let selected = preset.url == value
        return Button {
            apply(preset.url)
        } label: {
            VStack(spacing: 4) {
                ZStack(alignment: .bottomTrailing) {
                    if preset.url.isEmpty {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Noir.noir2)
                            .overlay(
                                Text("暗夜")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.4))
                            )
                    } else {
                        ChatBackgroundFill(path: preset.url)
                            .frame(width: 78, height: 96)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    if selected {
                        ZStack {
                            Circle().fill(Noir.gold)
                            Image(systemName: "checkmark")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(jjtColor(0x241405))
                        }
                        .frame(width: 16, height: 16)
                        .padding(4)
                    }
                }
                .frame(width: 78, height: 96)
                .background(Noir.noir2)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(selected ? Noir.gold : Color.white.opacity(0.12), lineWidth: 1)
                )
                Text(preset.name)
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
                    .frame(width: 78)
            }
        }
        .buttonStyle(.plain)
    }

    private func loadPresets() async {
        defer { loading = false }
        let remoteAll = (try? await ChatConfigAPI.backgroundPresets()) ?? []
        let remote = remoteAll.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
        if Task.isCancelled { return }
        let hasRemoteImage = remote.contains { !$0.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if hasRemoteImage {
            // 后台配了图 → 完全以后台为准（运营可下架/换图）
            presets = remote
        } else {
            // 后台只有「暗夜默认」或接口失败 → 默认底 + 内置 3 张
            let base = remote.isEmpty ? [ChatBackgroundPreset(name: "暗夜默认", url: "")] : remote
            presets = base + Self.builtinPresets
        }
    }

    private func apply(_ path: String) {
        ChatBackgroundStore.shared.set(convKey, path)
        value = path
        onChange?(path)
    }

    private func saveCustom(_ item: PhotosPickerItem) async {
        defer { photoItem = nil }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let ui = UIImage(data: data) else {
            jjtShowToast("读取图片失败")
            return
        }
        let resized = ImageCompression.resize(ui, maxEdge: 2048)
        guard let jpeg = resized.jpegData(compressionQuality: 0.88),
              let saved = ChatBackgroundStore.shared.saveCustom(convKey: convKey, data: jpeg) else {
            jjtShowToast("背景保存失败")
            return
        }
        apply(saved)
    }
}

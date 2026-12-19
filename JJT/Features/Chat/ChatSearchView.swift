import SwiftUI
import ImSDK_Plus

/// 查找聊天内容（对齐安卓 ChatSearchScreen）
///
/// IM 没有全文检索接口，这里把最近的历史消息拉到本地（上限 MAX_SCAN 条）再过滤，
/// 支持关键词 / 日期 / 图片视频三类模式；结果分页展示，点击结果定位到聊天页或打开图片预览。
struct ChatSearchView: View {

    let peerId: String
    var isGroup: Bool = false
    /// 点击文本/语音/视频结果后回调（父页面关闭查找/信息页，聊天页定位到该消息）
    var onSelectMessage: ((String) -> Void)? = nil

    @StateObject private var vm = ChatSearchViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var expandedDay: String?
    @State private var previewUrl: String?

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                Rectangle().fill(Noir.goldLine).frame(height: 1)
                searchField
                modeRow
                content
            }
        }
        .jjtPageGestures()
        .onAppear { vm.load(peerId: peerId, isGroup: isGroup) }
        .fullScreenCover(isPresented: Binding(
            get: { previewUrl != nil },
            set: { if !$0 { previewUrl = nil } }
        )) {
            if let url = previewUrl {
                ImagePreviewViewer(images: [url], initialIndex: 0)
            }
        }
    }

    // MARK: - 顶栏

    private var topBar: some View {
        HStack(spacing: 10) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 34, height: 34)
                    .background(Color.white.opacity(0.05))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Noir.hairlineGold, lineWidth: 1))
            }
            .buttonStyle(.plain)
            Text("查找聊天内容")
                .font(.system(size: 16, weight: .semibold, design: .serif))
                .foregroundStyle(Noir.goldText)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    // MARK: - 搜索框

    private var searchField: some View {
        TextField("", text: Binding(
            get: { vm.query },
            set: { vm.setQuery($0) }
        ))
        .font(.system(size: 13))
        .foregroundStyle(Noir.ivory)
        .tint(Noir.crimsonHot)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .overlay(alignment: .leading) {
            if vm.query.isEmpty {
                Text("搜索聊天内容")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.25))
                    .allowsHitTesting(false)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.05))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(Noir.hairlineGold, lineWidth: 1))
        .padding(.horizontal, 14)
        .padding(.top, 12)
    }

    // MARK: - 模式切换

    private var modeRow: some View {
        HStack(spacing: 8) {
            ForEach(Array(["关键词", "日期", "图片/视频"].enumerated()), id: \.offset) { index, label in
                let selected = vm.mode == index
                Button {
                    vm.setMode(index)
                    expandedDay = nil
                } label: {
                    Text(label)
                        .font(.system(size: 11))
                        .foregroundStyle(selected ? jjtColor(0x241405) : Color.white.opacity(0.55))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(selected ? Noir.gold : Color.white.opacity(0.05))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        if vm.isLoading {
            Spacer()
            ProgressView().tint(Noir.crimson).scaleEffect(0.9)
            Spacer()
        } else {
            switch vm.mode {
            case 0: keywordContent
            case 1: dateContent
            default: mediaContent
            }
        }
    }

    @ViewBuilder
    private var keywordContent: some View {
        let results = vm.textResults()
        if vm.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            emptyHint("输入关键词搜索文本消息")
        } else if results.isEmpty {
            emptyHint("没有找到相关聊天内容")
        } else {
            let shown = Array(results.prefix(vm.visibleKeywordCount))
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(shown) { item in
                        resultRow(item)
                    }
                    loadMoreButton(showing: shown.count, total: results.count) {
                        vm.visibleKeywordCount += 30
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
        }
    }

    @ViewBuilder
    private var dateContent: some View {
        let groups = vm.dateGroups()
        if groups.isEmpty {
            emptyHint("暂无聊天记录")
        } else {
            let shown = Array(groups.prefix(vm.visibleDateCount))
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(shown) { group in
                        VStack(spacing: 8) {
                            Button {
                                expandedDay = expandedDay == group.day ? nil : group.day
                            } label: {
                                HStack {
                                    Text(group.day)
                                        .font(.system(size: 13))
                                        .foregroundStyle(Noir.ivory)
                                    Spacer()
                                    Text("\(group.count) 条")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.white.opacity(0.35))
                                    Image(systemName: expandedDay == group.day ? "chevron.down" : "chevron.right")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.white.opacity(0.25))
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 12)
                                .background(Color.white.opacity(0.03))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if expandedDay == group.day {
                                VStack(spacing: 8) {
                                    ForEach(group.items) { item in
                                        resultRow(item)
                                    }
                                }
                                .padding(.leading, 8)
                            }
                        }
                    }
                    loadMoreButton(showing: shown.count, total: groups.count) {
                        vm.visibleDateCount += 30
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
        }
    }

    @ViewBuilder
    private var mediaContent: some View {
        let media = vm.mediaItems()
        if media.isEmpty {
            emptyHint("暂无图片或视频")
        } else {
            let shown = Array(media.prefix(vm.visibleMediaCount))
            ScrollView {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3),
                    spacing: 4
                ) {
                    ForEach(shown) { item in
                        mediaCell(item)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 10)
                loadMoreButton(showing: shown.count, total: media.count) {
                    vm.visibleMediaCount += 30
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
        }
    }

    // MARK: - 子视图

    private func emptyHint(_ text: String) -> some View {
        VStack {
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.28))
                .padding(.top, 60)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func resultRow(_ item: ChatSearchItem) -> some View {
        Button {
            handleTap(item)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.text)
                    .font(.system(size: 13))
                    .foregroundStyle(Noir.ivory)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(Self.timeText(item.timestamp))
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.3))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.03))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func mediaCell(_ item: ChatSearchItem) -> some View {
        Button {
            handleTap(item)
        } label: {
            ZStack {
                Noir.noir2
                if item.kind == .image {
                    if let url = item.imageUrl {
                        WebImage(url: webImageURL(url), contentMode: .fill) { Noir.noir2 }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    Text("▶")
                        .font(.system(size: 16))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.35))
                        .clipShape(Capsule())
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func loadMoreButton(showing: Int, total: Int, action: @escaping () -> Void) -> some View {
        if showing < total {
            Button(action: action) {
                Text("加载更多（还有 \(total - showing) 条）")
                    .font(.system(size: 12))
                    .foregroundStyle(Noir.gold.opacity(0.85))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.white.opacity(0.03))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
    }

    private func handleTap(_ item: ChatSearchItem) {
        if item.kind == .image, let url = item.imageUrl, !url.isEmpty {
            previewUrl = url
            return
        }
        if let onSelectMessage {
            onSelectMessage(item.msgId)
        } else {
            dismiss()
        }
    }

    private static func timeText(_ ts: Int64) -> String {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm"
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }
}

// MARK: - 数据模型

enum ChatSearchKind {
    case text
    case image
    case sound
    case video
}

struct ChatSearchItem: Identifiable {
    let msgId: String
    let text: String
    let timestamp: Int64
    let kind: ChatSearchKind
    let imageUrl: String?
    let isMine: Bool

    var id: String { msgId }
}

struct ChatSearchDateGroup: Identifiable {
    let day: String
    let count: Int
    let items: [ChatSearchItem]

    var id: String { day }
}

// MARK: - ViewModel（对齐安卓 ChatSearchViewModel）

@MainActor
final class ChatSearchViewModel: ObservableObject {

    @Published var isLoading = true
    @Published var items: [ChatSearchItem] = []
    @Published var query = ""
    /// 0 关键词 1 日期 2 图片/视频
    @Published var mode = 0
    @Published var visibleKeywordCount = 30
    @Published var visibleDateCount = 30
    @Published var visibleMediaCount = 60

    private let maxScan = 300
    private let pageSize: Int32 = 20
    private var loadedKey = ""

    func load(peerId: String, isGroup: Bool) {
        let key = "\(isGroup ? "g" : "c")_\(peerId)"
        guard loadedKey != key else { return }
        loadedKey = key
        isLoading = true
        Task {
            try? await ImManager.shared.ensureLoggedIn()
            let all = await loadRecent(peerId: peerId, isGroup: isGroup)
            items = all
            isLoading = false
        }
    }

    func setQuery(_ q: String) {
        query = q
        // 输入关键词自动切回关键词模式（对齐安卓 setQuery）
        mode = 0
        visibleKeywordCount = 30
    }

    func setMode(_ m: Int) {
        mode = m
    }

    /// 关键词命中的文本消息
    func textResults() -> [ChatSearchItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        return items.filter {
            $0.kind == .text && $0.text.range(of: q, options: .caseInsensitive) != nil
        }
    }

    /// 按日期分组（有消息的日期，倒序）
    func dateGroups() -> [ChatSearchDateGroup] {
        var map: [String: [ChatSearchItem]] = [:]
        for item in items {
            map[Self.dayKey(item.timestamp), default: []].append(item)
        }
        return map.map { day, list in
            let sorted = list.sorted { $0.timestamp > $1.timestamp }
            return ChatSearchDateGroup(day: day, count: sorted.count, items: sorted)
        }.sorted { $0.day > $1.day }
    }

    /// 图片/视频（语音另有聊天内播放入口，不混进媒体格，对齐安卓）
    func mediaItems() -> [ChatSearchItem] {
        items.filter { $0.kind == .image || $0.kind == .video }
    }

    // MARK: - 历史拉取（分页 20 条/页，最多扫描 300 条）

    private func loadRecent(peerId: String, isGroup: Bool) async -> [ChatSearchItem] {
        var out: [ChatSearchItem] = []
        var cursor: V2TIMMessage?
        var pages = 0
        while out.count < maxScan && pages < 30 {
            let page: [V2TIMMessage]
            if isGroup {
                page = await ImManager.shared.groupHistory(groupId: peerId, count: pageSize, lastMsg: cursor)
            } else {
                page = await ImManager.shared.c2cHistory(peerId: peerId, count: pageSize, lastMsg: cursor)
            }
            if page.isEmpty { break }
            for m in page {
                if let item = parse(m) { out.append(item) }
            }
            cursor = page.last
            pages += 1
            if page.count < Int(pageSize) { break }
        }
        return out.sorted { $0.timestamp > $1.timestamp }
    }

    private func parse(_ msg: V2TIMMessage) -> ChatSearchItem? {
        guard let id = msg.msgID else { return nil }
        if msg.status == .MSG_STATUS_SEND_FAIL || msg.status == .MSG_STATUS_LOCAL_REVOKED { return nil }
        let mine = msg.sender == String(TokenManager.shared.userId ?? 0)
        let ts = Int64(msg.timestamp?.timeIntervalSince1970 ?? 0)
        switch msg.elemType {
        case .ELEM_TYPE_TEXT:
            return ChatSearchItem(msgId: id, text: msg.textElem?.text ?? "", timestamp: ts,
                                  kind: .text, imageUrl: nil, isMine: mine)
        case .ELEM_TYPE_IMAGE:
            var url: String?
            if let img = msg.imageElem, let imgList = img.imageList as? [V2TIMImage] {
                url = imgList.first(where: { $0.type == .IMAGE_TYPE_THUMB })?.url
                    ?? imgList.first?.url
            }
            return ChatSearchItem(msgId: id, text: "[图片]", timestamp: ts,
                                  kind: .image, imageUrl: url, isMine: mine)
        case .ELEM_TYPE_SOUND:
            return ChatSearchItem(msgId: id, text: "[语音]", timestamp: ts,
                                  kind: .sound, imageUrl: nil, isMine: mine)
        case .ELEM_TYPE_VIDEO:
            // 视频封面仅发送方本机有路径；媒体格用通用 ▶ 占位即可（对齐安卓）
            return ChatSearchItem(msgId: id, text: "[视频]", timestamp: ts,
                                  kind: .video, imageUrl: nil, isMine: mine)
        default:
            return nil
        }
    }

    private static func dayKey(_ ts: Int64) -> String {
        let f = DateFormatter()
        f.locale = Locale.current
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }
}

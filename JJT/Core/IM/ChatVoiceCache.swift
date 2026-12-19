import Foundation
import ImSDK_Plus

/// 聊天语音本地缓存（对齐安卓 im/ChatVoiceCache）。
///
/// 为什么需要：`V2TIMSoundElem.getUrl()` / `path` 只对自己发的语音可靠，别人发来的
/// `path` 是发方设备路径、`getUrl()` 常返回空串，接收方必须先 `downloadSound` 到本地再播。
///
/// 策略：**收到即后台下载**——IM 登录成功后注册全局消息监听，只要进来一条语音就悄悄下到
/// `cache/chat_voice/voice_<msgId>.<amr|m4a>`；打开聊天页时 `cachedPath` 直接命中，
/// 无需先点一下再等。点击时地址还没就绪则现场重试下载。
final class ChatVoiceCache {

    static let shared = ChatVoiceCache()

    /// 正在下载的 msgId -> 等待回调。
    /// 同一语音可能被「全局监听」和「聊天页」先后触发：后来的回调必须挂到队列上一起回调，
    /// 不能因为已在下载就直接 return（否则文件下好了、气泡却一直显示未就绪）。
    private struct Waiters {
        var onReady: [(String) -> Void] = []
        var onFailed: [() -> Void] = []
    }

    private let lock = NSLock()
    private var pending: [String: Waiters] = [:]
    private var prefetchObserver: NSObjectProtocol?

    /// 本地缓存目录 `cache/chat_voice`（不存在则创建）
    private let cacheDir: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = base.appendingPathComponent("chat_voice", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private init() {}

    /// 已下载好、可直接播放的本地路径（按实际数据格式落盘为 amr / m4a）；没下好返回 nil
    func cachedPath(_ msgId: String?) -> String? {
        guard let msgId, !msgId.isEmpty else { return nil }
        let id = Self.safeId(msgId)
        for ext in ["amr", "m4a"] {
            let file = cacheDir.appendingPathComponent("voice_\(id).\(ext)")
            let attrs = (try? FileManager.default.attributesOfItem(atPath: file.path)) ?? [:]
            let size = (attrs[.size] as? NSNumber)?.intValue ?? 0
            if size > 0 { return file.path }
        }
        return nil
    }

    /// 后台预取一条消息里的语音（非语音消息直接忽略）
    func prefetch(_ msg: V2TIMMessage, onReady: ((String) -> Void)? = nil) {
        guard msg.elemType == .ELEM_TYPE_SOUND,
              let mid = msg.msgID, !mid.isEmpty,
              let elem = msg.soundElem else { return }
        prefetchElem(msgId: mid, elem: elem, onReady: onReady)
    }

    /// 按 (msgId, elem) 预取。已缓存直接回调；正在下载则挂到等待队列；失败通知等待者（点气泡可重试）。
    func prefetchElem(
        msgId: String,
        elem: V2TIMSoundElem,
        onReady: ((String) -> Void)? = nil,
        onFailed: (() -> Void)? = nil
    ) {
        if let path = cachedPath(msgId) {
            if let onReady {
                DispatchQueue.main.async { onReady(path) }
            }
            return
        }
        lock.lock()
        if var waiters = pending[msgId] {
            if let onReady { waiters.onReady.append(onReady) }
            if let onFailed { waiters.onFailed.append(onFailed) }
            pending[msgId] = waiters
            lock.unlock()
            return
        }
        var waiters = Waiters()
        if let onReady { waiters.onReady.append(onReady) }
        if let onFailed { waiters.onFailed.append(onFailed) }
        pending[msgId] = waiters
        lock.unlock()

        let safeId = Self.safeId(msgId)
        let temp = cacheDir.appendingPathComponent("voice_\(safeId).tmp")
        try? FileManager.default.removeItem(at: temp)
        elem.downloadSound(path: temp.path, progress: { _, _ in }, succ: { [weak self] in
            self?.finishDownload(msgId: msgId, safeId: safeId, temp: temp)
        }, fail: { [weak self] code, desc in
            self?.failDownload(msgId: msgId, temp: temp, code: Int(code), desc: desc)
        })
    }

    /// IM 登录成功后调用：全局监听，收到语音就后台下载。
    /// 这样即使当时不在聊天页（在消息列表/别处），打开聊天时也已经能直接播。
    func startPrefetchListener() {
        lock.lock()
        if prefetchObserver != nil {
            lock.unlock()
            return
        }
        lock.unlock()
        let observer = NotificationCenter.default.addObserver(
            forName: .jjtIMNewMessage, object: nil, queue: .main
        ) { [weak self] note in
            guard let msg = note.object as? V2TIMMessage else { return }
            self?.prefetch(msg)
        }
        lock.lock()
        if prefetchObserver == nil {
            prefetchObserver = observer
            lock.unlock()
        } else {
            lock.unlock()
            NotificationCenter.default.removeObserver(observer)
        }
    }

    // MARK: - 下载回调

    private func finishDownload(msgId: String, safeId: String, temp: URL) {
        let fm = FileManager.default
        let attrs = (try? fm.attributesOfItem(atPath: temp.path)) ?? [:]
        let size = (attrs[.size] as? NSNumber)?.intValue ?? 0
        guard size > 0 else {
            failDownload(msgId: msgId, temp: temp, code: -1, desc: "download ok but file empty")
            return
        }
        let ext = Self.detectExtension(temp)
        let dest = cacheDir.appendingPathComponent("voice_\(safeId).\(ext)")
        do {
            if fm.fileExists(atPath: dest.path) {
                try? fm.removeItem(at: dest)
            }
            try fm.moveItem(at: temp, to: dest)
        } catch {
            failDownload(msgId: msgId, temp: temp, code: -1, desc: error.localizedDescription)
            return
        }
        lock.lock()
        let waiters = pending.removeValue(forKey: msgId)
        lock.unlock()
        let path = dest.path
        DispatchQueue.main.async {
            guard let waiters else { return }
            for cb in waiters.onReady { cb(path) }
        }
    }

    private func failDownload(msgId: String, temp: URL, code: Int, desc: String?) {
        try? FileManager.default.removeItem(at: temp)
        print("[ChatVoice] download failed code=\(code) desc=\(desc ?? "") msgId=\(msgId)")
        lock.lock()
        let waiters = pending.removeValue(forKey: msgId)
        lock.unlock()
        DispatchQueue.main.async {
            guard let waiters else { return }
            for cb in waiters.onFailed { cb() }
        }
    }

    /// 录音端 iOS 是 m4a(AAC)、安卓是 amr；下载到本地后按文件头选扩展名，保证 AVPlayer 正确识别。
    private static func detectExtension(_ url: URL) -> String {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return "m4a" }
        defer { try? handle.close() }
        let head = (try? handle.read(upToCount: 6)) ?? Data()
        if let text = String(data: head, encoding: .ascii), text.hasPrefix("#!AMR") {
            return "amr"
        }
        return "m4a"
    }

    private static func safeId(_ msgId: String) -> String {
        msgId.map { ch -> String in
            if ch.isLetter || ch.isNumber || ch == "-" || ch == "_" { return String(ch) }
            return "_"
        }.joined()
    }
}

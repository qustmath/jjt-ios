import SwiftUI
import WebKit
import AVFoundation
import UIKit

/// 云账户 H5 签约页（WKWebView + 人脸识别，对齐安卓 YzhSignWebViewScreen）
///
/// 要点：
/// 1. 必须放行摄像头：本页前置申请系统相机权限，并在 WKUIDelegate
///    `requestMediaCapturePermissionFor` 中 grant，否则人脸识别页无法调起相机；
/// 2. 签约完成后 H5 会跳到 redirect_url（/app-api/member/withdraw/yzh/sign-done），
///    只认「我们自己的域名 + 回调路径」精确拦截（签约 URL 的 redirect_url 参数里也带该路径，
///    不能用 contains，否则刚打开就会被误判完成直接关闭），拦截后关闭本页由提现页刷新签约状态；
/// 3. 页面加载失败给出明确提示并支持重试；本页不做业务判断。
struct YzhSignWebView: View {

    let url: URL
    var onClose: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @State private var cameraStatus: AVAuthorizationStatus =
        AVCaptureDevice.authorizationStatus(for: .video)
    @State private var requestingCamera = false
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var reloadToken = 0

    private var cameraAuthorized: Bool { cameraStatus == .authorized }

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                if cameraAuthorized {
                    webContent
                } else {
                    cameraPermissionView
                }
            }
        }
        .jjtPageGestures()
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                // 从系统设置返回后重新检查相机权限
                cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
            }
        }
    }

    private var topBar: some View {
        HStack {
            Button { close() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Noir.goldLight)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.05))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Noir.hairlineGold, lineWidth: 1))
            }
            Spacer()
            Text("签约")
                .font(.system(size: 16, weight: .semibold, design: .serif))
                .tracking(4)
                .foregroundStyle(Noir.goldText)
            Spacer()
            Color.clear.frame(width: 36, height: 36)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    private var webContent: some View {
        ZStack {
            YzhSignWebViewRepresentable(
                url: url,
                reloadToken: reloadToken,
                onFinished: { close() },
                onLoadStart: {
                    isLoading = true
                    loadError = nil
                },
                onLoadEnd: {
                    isLoading = false
                },
                onLoadFail: { message in
                    isLoading = false
                    loadError = message
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if isLoading, loadError == nil {
                ProgressView().tint(Noir.gold)
            }

            if let message = loadError {
                VStack(spacing: 12) {
                    Text("签约页面加载失败")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Noir.ivory)
                    Text(message)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.5))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                    Button {
                        self.loadError = nil
                        isLoading = true
                        reloadToken += 1
                    } label: {
                        Text("重新加载")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 9)
                            .background(LinearGradient(
                                colors: [Noir.crimson, Noir.crimsonDeep, Noir.wine],
                                startPoint: .topLeading, endPoint: .bottomTrailing))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Noir.noir.opacity(0.96))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var cameraPermissionView: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "camera.fill")
                .font(.system(size: 34))
                .foregroundStyle(Noir.gold.opacity(0.5))
            Text("签约需要相机权限进行人脸识别")
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.55))
            if cameraStatus == .denied || cameraStatus == .restricted {
                Text("请在系统设置中允许荆棘兔访问相机后重试")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.35))
                Button {
                    openSettings()
                } label: {
                    Text("去设置")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 9)
                        .background(LinearGradient(
                            colors: [Noir.crimson, Noir.crimsonDeep, Noir.wine],
                            startPoint: .topLeading, endPoint: .bottomTrailing))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    requestCameraAccess()
                } label: {
                    Text(requestingCamera ? "请求中…" : "授予权限")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 9)
                        .background(LinearGradient(
                            colors: [Noir.crimson, Noir.crimsonDeep, Noir.wine],
                            startPoint: .topLeading, endPoint: .bottomTrailing))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(requestingCamera)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 24)
    }

    private func requestCameraAccess() {
        guard !requestingCamera else { return }
        requestingCamera = true
        Task { @MainActor in
            let granted = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
                AVCaptureDevice.requestAccess(for: .video) { ok in
                    continuation.resume(returning: ok)
                }
            }
            _ = granted
            requestingCamera = false
            cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
        }
    }

    private func openSettings() {
        guard let settings = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(settings)
    }

    private func close() {
        if let onClose { onClose() } else { dismiss() }
    }
}

// MARK: - WKWebView 包装

private struct YzhSignWebViewRepresentable: UIViewRepresentable {

    let url: URL
    let reloadToken: Int
    let onFinished: () -> Void
    let onLoadStart: () -> Void
    let onLoadEnd: () -> Void
    let onLoadFail: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        // 云账户 H5 靠会话 Cookie 维持流程，统一用默认持久化数据仓
        config.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = false
        context.coordinator.loadedURL = url
        context.coordinator.loadedToken = reloadToken
        context.coordinator.load(url, in: webView)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.loadedURL != url || context.coordinator.loadedToken != reloadToken {
            context.coordinator.loadedURL = url
            context.coordinator.loadedToken = reloadToken
            context.coordinator.reset()
            context.coordinator.load(url, in: webView)
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {

        var parent: YzhSignWebViewRepresentable
        var loadedURL: URL?
        var loadedToken = 0
        private var finished = false

        init(parent: YzhSignWebViewRepresentable) {
            self.parent = parent
        }

        func load(_ url: URL, in webView: WKWebView) {
            webView.load(URLRequest(url: url))
        }

        func reset() {
            finished = false
        }

        private func finishIfNeeded() {
            guard !finished else { return }
            finished = true
            DispatchQueue.main.async { [weak self] in
                self?.parent.onFinished()
            }
        }

        private func handleLoadError(_ error: Error) {
            if finished { return }
            let ns = error as NSError
            if ns.domain == NSURLErrorDomain, ns.code == NSURLErrorCancelled { return }
            parent.onLoadFail(error.localizedDescription)
        }

        // MARK: WKNavigationDelegate

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if let target = navigationAction.request.url, isYzhSignDoneURL(target) {
                decisionHandler(.cancel)
                finishIfNeeded()
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                     decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            if let target = navigationResponse.response.url, isYzhSignDoneURL(target) {
                decisionHandler(.cancel)
                finishIfNeeded()
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView,
                     didReceiveServerRedirectForProvisionalNavigation navigation: WKNavigation!) {
            if let target = webView.url, isYzhSignDoneURL(target) {
                webView.stopLoading()
                finishIfNeeded()
            }
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            if !finished { parent.onLoadStart() }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            if let target = webView.url, isYzhSignDoneURL(target) {
                finishIfNeeded()
                return
            }
            if !finished { parent.onLoadEnd() }
        }

        func webView(_ webView: WKWebView,
                     didFailProvisionalNavigation navigation: WKNavigation!,
                     withError error: Error) {
            handleLoadError(error)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handleLoadError(error)
        }

        // MARK: WKUIDelegate

        /// 人脸签约需要 WebView 内摄像头权限，直接放行（系统相机权限已在本页前置申请）
        func webView(_ webView: WKWebView,
                     requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                     initiatedByFrame frame: WKFrameInfo,
                     type: WKMediaCaptureType,
                     decisionHandler: @escaping (WKPermissionDecision) -> Void) {
            decisionHandler(.grant)
        }

        /// H5 通过 window.open / target=_blank 打开时在当前 WebView 继续加载（对齐安卓单 WebView）
        func webView(_ webView: WKWebView,
                     createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction,
                     windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let target = navigationAction.request.url {
                if isYzhSignDoneURL(target) {
                    finishIfNeeded()
                } else {
                    webView.load(navigationAction.request)
                }
            }
            return nil
        }
    }
}

/// 与后端 signRedirectUrl 保持一致
private let YZH_SIGN_DONE_PATH = "/app-api/member/withdraw/yzh/sign-done"
private let YZH_SIGN_DONE_HOST = "jjtapi.tuxiansheng.online"

/// 精确判断「签约完成回跳」：必须是我们的域名 + 路径，query 允许；查询参数里出现同名字样不算
private func isYzhSignDoneURL(_ url: URL) -> Bool {
    guard url.host?.lowercased() == YZH_SIGN_DONE_HOST else { return false }
    return url.path.hasPrefix(YZH_SIGN_DONE_PATH)
}

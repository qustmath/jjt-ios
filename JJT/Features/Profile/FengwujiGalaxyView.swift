import AVFoundation
import SwiftUI
import UIKit

// MARK: - 配色（对齐安卓 Color(0xAARRGGBB)）

enum FengwujiPalette {
    static func argb(_ hex: UInt32) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: Double((hex >> 24) & 0xFF) / 255.0
        )
    }
}

// MARK: - 五颗星体（对齐安卓 FengwujiNodes.kt / 设计 §5.2）

struct FengwujiNodeSpec: Identifiable {
    let id: String
    let name: String
    /// 相对全屏星系画布的 0..1 比例
    let x: CGFloat
    let y: CGFloat
    /// 名称在星点右侧（门店/集物/勋章）或左侧（知识/属性）
    let labelRight: Bool
    let color: Color
    let deep: Color
    let description: String
    let starAsset: String
}

enum FengwujiNodes {
    static let all: [FengwujiNodeSpec] = [
        FengwujiNodeSpec(
            id: "stores",
            name: "门店足迹",
            x: 0.729,
            y: 0.203,
            labelRight: true,
            color: FengwujiPalette.argb(0xFF79E2C0),
            deep: FengwujiPalette.argb(0xFF071D1B),
            description: "到店、核销与每一次相遇，都留在城市的坐标里。",
            starAsset: "fengwuji_star_stores"
        ),
        FengwujiNodeSpec(
            id: "knowledge",
            name: "知识探索",
            x: 0.292,
            y: 0.329,
            labelRight: false,
            color: FengwujiPalette.argb(0xFFAD94FF),
            deep: FengwujiPalette.argb(0xFF130F28),
            description: "每一次学习解锁，都会留下属于自己的证明。",
            starAsset: "fengwuji_star_knowledge"
        ),
        FengwujiNodeSpec(
            id: "orders",
            name: "集物印记",
            x: 0.748,
            y: 0.589,
            labelRight: true,
            color: FengwujiPalette.argb(0xFFF29A67),
            deep: FengwujiPalette.argb(0xFF271008),
            description: "每一件珍藏与核销盖章，都有可以回望的印记。",
            starAsset: "fengwuji_star_orders"
        ),
        FengwujiNodeSpec(
            id: "medals",
            name: "勋章",
            x: 0.647,
            y: 0.724,
            labelRight: true,
            color: FengwujiPalette.argb(0xFF70BAFF),
            deep: FengwujiPalette.argb(0xFF07152C),
            description: "星光所至，皆为珍藏；每一份荣誉都值得铭记。",
            starAsset: "fengwuji_star_medals"
        ),
        FengwujiNodeSpec(
            id: "tests",
            name: "属性测试",
            x: 0.234,
            y: 0.747,
            labelRight: false,
            color: FengwujiPalette.argb(0xFFEC8FA9),
            deep: FengwujiPalette.argb(0xFF270D19),
            description: "每一次作答，都是认识自己的另一种方式。",
            starAsset: "fengwuji_star_tests"
        )
    ]

    static func node(_ id: String?) -> FengwujiNodeSpec? {
        guard let id = id else { return nil }
        return all.first { $0.id == id }
    }
}

enum FengwujiLayout {
    static let starSize: CGFloat = 64
    static let labelWidth: CGFloat = 72
    static let labelGap: CGFloat = 4
    static let rowWidth: CGFloat = 140
    static let safeMargin: CGFloat = 4
    static let headerSafeTop: CGFloat = 88
    static let bottomSafe: CGFloat = 24
}

/// 星点行左边距：保持星点中心贴近设计位置，同时把「星图+名称」整行钳制在画布安全区内。
/// 对齐安卓 fengwujiNodeRowLeftDp。
func fengwujiNodeRowLeft(centerX: CGFloat, canvasWidth: CGFloat, labelRight: Bool) -> CGFloat {
    let desired: CGFloat
    if labelRight {
        desired = centerX - FengwujiLayout.starSize / 2
    } else {
        desired = centerX - FengwujiLayout.starSize / 2
            - FengwujiLayout.labelWidth - FengwujiLayout.labelGap
    }
    let maxValue = max(
        FengwujiLayout.safeMargin,
        canvasWidth - FengwujiLayout.rowWidth - FengwujiLayout.safeMargin
    )
    return min(max(desired, FengwujiLayout.safeMargin), maxValue)
}

/// 星点行上边距：避开顶部 header、保留底部安全区。对齐安卓 fengwujiNodeRowTopDp。
func fengwujiNodeRowTop(centerY: CGFloat, canvasHeight: CGFloat) -> CGFloat {
    let maxValue = max(
        FengwujiLayout.headerSafeTop,
        canvasHeight - FengwujiLayout.starSize - FengwujiLayout.bottomSafe
    )
    return min(max(centerY - FengwujiLayout.starSize / 2, FengwujiLayout.headerSafeTop), maxValue)
}

/// 矮屏（<700pt）名称降为 12sp（§5.2）。
func fengwujiCompactLabel(canvasHeight: CGFloat) -> Bool {
    canvasHeight < 700
}

// MARK: - ViewModel（对齐安卓 FengwujiViewModel）

@MainActor
final class FengwujiViewModel: ObservableObject {

    @Published var loading = true
    @Published var data: FengwujiResp?
    @Published var error = false

    private var loadGeneration = 0
    private var loadTask: Task<Void, Never>?
    private var lastUserId: Int64?

    /// 取消旧任务并代次守卫；切换 userId 时清 data 防串用户；
    /// 同一用户重试保留旧 data（对齐安卓 load 不清 data），失败 loading=false,error=true。
    func load(userId: Int64) {
        let switchedUser = lastUserId != userId
        lastUserId = userId
        loadTask?.cancel()
        loadGeneration += 1
        let generation = loadGeneration

        if switchedUser {
            data = nil
        }
        loading = true
        error = false

        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let resp = try await UserAPI.getFengwuji(userId: userId)
                guard !Task.isCancelled, generation == self.loadGeneration else { return }
                self.data = resp
                self.loading = false
                self.error = false
            } catch is CancellationError {
                return
            } catch {
                if Task.isCancelled { return }
                guard generation == self.loadGeneration else { return }
                self.loading = false
                self.error = true
            }
        }
    }
}

// MARK: - 星系页

/// 风物集星系（票 35）：银河视频 + poster 兜底 + 5 星点 + 顶栏 + 模块页壳。
///
/// <p>对齐安卓 FengwujiGalaxyScreen.kt；模块内容轮播与共享元素详情由票 36 接入。
struct FengwujiGalaxyView: View {

    let userId: Int64
    var onClose: (() -> Void)? = nil

    @StateObject private var vm = FengwujiViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var selectedId: String?

    private var selectedNode: FengwujiNodeSpec? {
        FengwujiNodes.node(selectedId)
    }

    private var backLabel: String {
        selectedNode == nil ? "封面" : "星系"
    }

    var body: some View {
        ZStack {
            FengwujiPalette.argb(0xFF070508)
                .ignoresSafeArea()

            FengwujiVideoBackgroundView(selected: selectedNode != nil)

            galaxyGradientOverlay

            radialVignetteOverlay

            FengwujiGalaxyCanvasView(selectedId: selectedId) { spec in
                selectedId = spec.id
            }

            if vm.loading {
                galaxyLoadingView
            }

            if let node = selectedNode {
                FengwujiModuleShellView(
                    node: node,
                    data: vm.data,
                    loading: vm.loading,
                    error: vm.error,
                    onBack: { selectedId = nil },
                    onRetry: { vm.load(userId: userId) }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(1)
            }

            headerOverlay
                .zIndex(2)
        }
        .ignoresSafeArea()
        .animation(.easeOut(duration: 0.34), value: selectedId)
        .onAppear { vm.load(userId: userId) }
        .onChange(of: userId) { _, newUserId in
            selectedId = nil
            vm.load(userId: newUserId)
        }
    }

    // MARK: - 覆盖层

    /// 上下 10% 遮罩（0% 黑 85% → 10% clear → 90% clear → 100% 黑 92%）
    private var galaxyGradientOverlay: some View {
        LinearGradient(
            stops: [
                .init(color: Color.black.opacity(0.85), location: 0.0),
                .init(color: Color.clear, location: 0.10),
                .init(color: Color.clear, location: 0.90),
                .init(color: Color.black.opacity(0.92), location: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// 径向 vignette（对齐安卓 radius 1400px；按屏宽比例 ≈ 1.15x 近似）
    private var radialVignetteOverlay: some View {
        GeometryReader { geo in
            RadialGradient(
                colors: [
                    FengwujiPalette.argb(0x14072535),
                    FengwujiPalette.argb(0x9900040A)
                ],
                center: .center,
                startRadius: 0,
                endRadius: geo.size.width * 1.15
            )
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private var galaxyLoadingView: some View {
        ProgressView()
            .progressViewStyle(.circular)
            .tint(FengwujiPalette.argb(0xFFCAA565))
            .scaleEffect(1.4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .allowsHitTesting(false)
    }

    private var headerOverlay: some View {
        VStack(spacing: 0) {
            FengwujiGalaxyHeaderView(
                backLabel: backLabel,
                onBack: {
                    if selectedNode != nil {
                        selectedId = nil
                    } else {
                        close()
                    }
                },
                onClose: { close() }
            )
            .padding(.top, JJTMetrics.topSafeInset)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func close() {
        if let onClose {
            onClose()
        } else {
            dismiss()
        }
    }
}

// MARK: - 顶栏（覆盖层，位于模块页之上）

private struct FengwujiGalaxyHeaderView: View {

    let backLabel: String
    let onBack: () -> Void
    let onClose: () -> Void

    private let ink = FengwujiPalette.argb(0xFFE1F1FC)

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onBack) {
                HStack(spacing: 6) {
                    Text("←")
                        .font(.system(size: 15))
                        .foregroundStyle(ink)
                    Text(backLabel)
                        .font(.system(size: 12))
                        .foregroundStyle(ink.opacity(0.9))
                }
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(Capsule().fill(Color.white.opacity(0.07)))
                .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("返回\(backLabel)")

            Text("风物集")
                .font(.system(size: 17, weight: .semibold, design: .serif))
                .tracking(3.7)
                .foregroundStyle(ink)
                .lineLimit(1)
                .frame(maxWidth: .infinity)

            Button(action: onClose) {
                Text("✕")
                    .font(.system(size: 14))
                    .foregroundStyle(ink)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.white.opacity(0.07)))
                    .overlay(Circle().stroke(Color.white.opacity(0.12), lineWidth: 1))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭风物集")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 星系画布与 5 星点

private struct FengwujiGalaxyCanvasView: View {

    let selectedId: String?
    let onSelect: (FengwujiNodeSpec) -> Void

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                ForEach(FengwujiNodes.all) { spec in
                    FengwujiGalaxyNodeView(
                        spec: spec,
                        compact: fengwujiCompactLabel(canvasHeight: geo.size.height),
                        selectedId: selectedId
                    ) {
                        onSelect(spec)
                    }
                    .frame(width: FengwujiLayout.rowWidth, height: FengwujiLayout.starSize)
                    .position(
                        x: fengwujiNodeRowLeft(
                            centerX: geo.size.width * spec.x,
                            canvasWidth: geo.size.width,
                            labelRight: spec.labelRight
                        ) + FengwujiLayout.rowWidth / 2,
                        y: fengwujiNodeRowTop(
                            centerY: geo.size.height * spec.y,
                            canvasHeight: geo.size.height
                        ) + FengwujiLayout.starSize / 2
                    )
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
    }
}

private struct FengwujiGalaxyNodeView: View {

    let spec: FengwujiNodeSpec
    let compact: Bool
    let selectedId: String?
    let onSelect: () -> Void

    var body: some View {
        Button {
            guard selectedId == nil else { return }
            onSelect()
        } label: {
            HStack(spacing: FengwujiLayout.labelGap) {
                if spec.labelRight {
                    starView
                    nameLabel(rightSide: true)
                } else {
                    nameLabel(rightSide: false)
                    starView
                }
            }
            .frame(width: FengwujiLayout.rowWidth, height: FengwujiLayout.starSize)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(selectedId != nil)
        .accessibilityLabel("探索\(spec.name)")
        .accessibilityHidden(selectedId != nil)
    }

    private var starView: some View {
        Image(spec.starAsset)
            .resizable()
            .scaledToFit()
            .frame(width: FengwujiLayout.starSize, height: FengwujiLayout.starSize)
            .accessibilityHidden(true)
    }

    /// 只有名称/引导线淡出隐藏（0.25s），星图保持可见。
    private func nameLabel(rightSide: Bool) -> some View {
        FengwujiGalaxyNameLabelView(name: spec.name, rightSide: rightSide, compact: compact)
            .frame(width: FengwujiLayout.labelWidth)
            .opacity(selectedId == nil ? 1 : 0)
            .animation(.easeOut(duration: 0.25), value: selectedId)
    }
}

/// 名称：13sp（矮屏 12sp）粗体 + 描边阴影 + 顶部细线 + 38px 斜向引导线。
private struct FengwujiGalaxyNameLabelView: View {

    let name: String
    let rightSide: Bool
    let compact: Bool

    var body: some View {
        VStack(
            alignment: rightSide ? HorizontalAlignment.leading : HorizontalAlignment.trailing,
            spacing: 0
        ) {
            Text(name)
                .font(.system(size: compact ? 12 : 13, weight: .bold))
                .tracking(compact ? 0.72 : 0.78)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .shadow(color: FengwujiPalette.argb(0xCC01070D), radius: 4, x: 0, y: 1)
            Spacer().frame(height: 2)
            guideLine
        }
    }

    private var guideLine: some View {
        Canvas { context, size in
            let lineColor = Color.white.opacity(0.26)
            var path = Path()
            path.move(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: size.width, y: 0))
            let diagonal: CGFloat = 38 * 0.707
            if rightSide {
                path.move(to: CGPoint(x: 0, y: 0))
                path.addLine(to: CGPoint(x: diagonal, y: diagonal))
            } else {
                path.move(to: CGPoint(x: size.width, y: 0))
                path.addLine(to: CGPoint(x: size.width - diagonal, y: diagonal))
            }
            context.stroke(path, with: .color(lineColor), lineWidth: 1)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 28)
    }
}

// MARK: - 模块页壳（票 35；卡片轮播/详情由票 36 接入）

private struct FengwujiModuleShellView: View {

    let node: FengwujiNodeSpec
    let data: FengwujiResp?
    let loading: Bool
    let error: Bool
    let onBack: () -> Void
    let onRetry: () -> Void

    private var accent: Color { node.color }
    private var refreshFailed: Bool { data != nil && error }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [node.deep.opacity(0.96), FengwujiPalette.argb(0xFF070508)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                titleBlock
                    .padding(.horizontal, 28)
                if refreshFailed {
                    retryRefreshButton
                }
                Spacer().frame(height: 14)
                mainArea
                backButtonRow
                Spacer().frame(height: 18)
            }
            .padding(.top, JJTMetrics.topSafeInset + 64)
            .padding(.bottom, fengwujiBottomSafeInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("风物集 · 五颗星体")
                .font(.system(size: 9))
                .tracking(2)
                .foregroundStyle(accent.opacity(0.68))
            Spacer().frame(height: 8)
            Text(node.name)
                .font(.system(size: 28, design: .serif))
                .tracking(1.2)
                .foregroundStyle(accent)
            Spacer().frame(height: 6)
            Text(node.description)
                .font(.system(size: 10))
                .lineSpacing(6)
                .foregroundStyle(Color.white.opacity(0.46))
                .lineLimit(2)
                .truncationMode(.tail)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 刷新失败（保留旧 data）时的可点文字（描述下 / 上距 4）
    private var retryRefreshButton: some View {
        Button(action: onRetry) {
            Text("刷新失败 · 点击重试")
                .font(.system(size: 10))
                .foregroundStyle(accent.opacity(0.8))
                .padding(.horizontal, 28)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var mainArea: some View {
        ZStack {
            if data != nil {
                modulePlaceholder
            } else if error && !loading {
                failurePlaceholder
            } else {
                loadingSpinner
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 票 36 接入模块轮播卡片与详情；本票只保留轻量模块色容器，不伪造卡片数据。
    private var modulePlaceholder: some View {
        // 票 36 接入模块轮播卡片与详情
        RoundedRectangle(cornerRadius: 25)
            .fill(
                LinearGradient(
                    colors: [node.deep.opacity(0.98), FengwujiPalette.argb(0xFF070508)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 25)
                    .stroke(accent.opacity(0.28), lineWidth: 1)
            )
            .padding(.horizontal, 28)
            .padding(.bottom, 16)
    }

    private var loadingSpinner: some View {
        ProgressView()
            .progressViewStyle(.circular)
            .tint(accent)
            .scaleEffect(1.3)
    }

    private var failurePlaceholder: some View {
        VStack(spacing: 0) {
            Text("风物集 · 加载失败")
                .font(.system(size: 9))
                .tracking(1.2)
                .foregroundStyle(accent.opacity(0.65))
            Spacer().frame(height: 6)
            Text("星轨暂时失联")
                .font(.system(size: 24, design: .serif))
                .foregroundStyle(FengwujiPalette.argb(0xFFF0DDBA))
                .multilineTextAlignment(.center)
            Spacer().frame(height: 8)
            Text("网络开小差了，点击下方重新加载")
                .font(.system(size: 10))
                .lineSpacing(5)
                .foregroundStyle(Color.white.opacity(0.42))
                .multilineTextAlignment(.center)
            Spacer().frame(height: 18)
            Button(action: onRetry) {
                Text("重新加载")
                    .font(.system(size: 11))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .overlay(Capsule().stroke(accent.opacity(0.45), lineWidth: 1))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("重新加载")
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var backButtonRow: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            Button(action: onBack) {
                HStack(spacing: 4) {
                    Text("←")
                        .font(.system(size: 12))
                    Text("返回星系")
                        .font(.system(size: 10))
                }
                .foregroundStyle(Color.white.opacity(0.55))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("返回星系")
            Spacer(minLength: 0)
        }
    }
}

private var fengwujiBottomSafeInset: CGFloat {
    let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene
    return scene?.windows.first?.safeAreaInsets.bottom ?? 0
}

// MARK: - 视频背景（对齐安卓 GalaxyVideoBackground）

/// 视频星空：poster 始终垫底；视频层仅在首帧就绪/非缓冲/无错误且前台播放时显示。
/// 减少动效、后台、资源缺失、解码失败均静默降级 poster，不黑屏、不崩溃。
struct FengwujiVideoBackgroundView: View {

    let selected: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                Image("fengwuji_galaxy_poster")
                    .resizable()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .accessibilityHidden(true)

                FengwujiPlayerLayerView(selected: selected)
                    .frame(width: geo.size.width, height: geo.size.height)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// AVPlayerLayer 容器（videoGravity = .resize 对齐安卓 RESIZE_MODE_FILL）。
final class FengwujiPlayerUIView: UIView {

    override class var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        playerLayer.videoGravity = .resize
        playerLayer.backgroundColor = UIColor.clear.cgColor
        playerLayer.opacity = 0
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

struct FengwujiPlayerLayerView: UIViewRepresentable {

    let selected: Bool

    func makeCoordinator() -> FengwujiPlayerCoordinator {
        FengwujiPlayerCoordinator()
    }

    func makeUIView(context: Context) -> FengwujiPlayerUIView {
        let view = FengwujiPlayerUIView()
        context.coordinator.attach(to: view, selected: selected)
        return view
    }

    func updateUIView(_ uiView: FengwujiPlayerUIView, context: Context) {
        context.coordinator.updateSelected(selected)
    }

    static func dismantleUIView(_ uiView: FengwujiPlayerUIView, coordinator: FengwujiPlayerCoordinator) {
        coordinator.teardown()
        uiView.playerLayer.player = nil
    }
}

/// 持有 player/looper/KVO/通知观察；主线程更新视频层 opacity，离开页面完整释放。
final class FengwujiPlayerCoordinator {

    private weak var playerView: FengwujiPlayerUIView?
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?

    private var readyObservation: NSKeyValueObservation?
    private var itemStatusObservation: NSKeyValueObservation?
    private var currentItemObservation: NSKeyValueObservation?
    private var playerStatusObservation: NSKeyValueObservation?
    private var timeControlObservation: NSKeyValueObservation?
    private var failedToEndObserver: NSObjectProtocol?
    private var reduceMotionObserver: NSObjectProtocol?
    private var resignActiveObserver: NSObjectProtocol?
    private var backgroundObserver: NSObjectProtocol?
    private var activeObserver: NSObjectProtocol?

    private var selected = false
    private var reduceMotion = false
    private var isForeground = true
    private var isAttached = false
    private var isReadyForDisplay = false
    private var itemFailed = false

    private var currentRate: Float {
        selected ? 0.25 : 0.8
    }

    deinit {
        teardown()
    }

    /// 挂载视图并注册生命周期/减动效观察；减少动效时不创建视频播放器（只显示 poster）。
    func attach(to view: FengwujiPlayerUIView, selected: Bool) {
        playerView = view
        self.selected = selected
        isAttached = true
        reduceMotion = UIAccessibility.isReduceMotionEnabled
        isForeground = UIApplication.shared.applicationState != .background
        view.playerLayer.videoGravity = .resize
        view.playerLayer.opacity = 0
        registerObservers()
        if isForeground && !reduceMotion {
            configurePlayerIfNeeded()
        }
    }

    /// 总览 0.8x / 选中模块 0.25x；保持 AVPlayerLooper 循环。
    func updateSelected(_ selected: Bool) {
        guard self.selected != selected else { return }
        self.selected = selected
        guard let player, isForeground, !reduceMotion else { return }
        player.playImmediately(atRate: currentRate)
    }

    func teardown() {
        removeNotificationObservers()
        destroyPlayer()
        playerView = nil
        isAttached = false
    }

    // MARK: - 播放器生命周期

    private func configurePlayerIfNeeded() {
        guard isAttached, player == nil, !reduceMotion, isForeground, let view = playerView else { return }
        guard let url = Bundle.main.url(
            forResource: "fengwuji_galaxy",
            withExtension: "mp4",
            subdirectory: "posters"
        ) else {
            // 资源缺失：静默降级 poster
            view.playerLayer.opacity = 0
            return
        }
        let item = AVPlayerItem(url: url)
        let queuePlayer = AVQueuePlayer()
        queuePlayer.isMuted = true
        let playerLooper = AVPlayerLooper(player: queuePlayer, templateItem: item)
        player = queuePlayer
        looper = playerLooper
        isReadyForDisplay = false
        itemFailed = false
        view.playerLayer.player = queuePlayer
        view.playerLayer.videoGravity = .resize
        view.playerLayer.opacity = 0

        failedToEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self else { return }
            guard let currentItem = self.player?.currentItem else { return }
            guard let failedItem = notification.object as? AVPlayerItem,
                  failedItem === currentItem else { return }
            self.itemFailed = true
            self.refreshVideoVisibility()
        }

        observePlayer(queuePlayer)
        if let current = queuePlayer.currentItem {
            observeItem(current)
        }
        queuePlayer.playImmediately(atRate: currentRate)
        refreshVideoVisibility()
    }

    private func observePlayer(_ queuePlayer: AVQueuePlayer) {
        readyObservation = playerView?.playerLayer.observe(\.isReadyForDisplay, options: [.new]) { [weak self] observed, _ in
            let ready = observed.isReadyForDisplay
            DispatchQueue.main.async { [weak self] in
                self?.isReadyForDisplay = ready
                self?.refreshVideoVisibility()
            }
        }
        currentItemObservation = queuePlayer.observe(\.currentItem, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.observeItem(self.player?.currentItem)
                self.refreshVideoVisibility()
            }
        }
        playerStatusObservation = queuePlayer.observe(\.status, options: [.new]) { [weak self] observed, _ in
            guard observed.status == .failed else { return }
            DispatchQueue.main.async { [weak self] in
                self?.itemFailed = true
                self?.refreshVideoVisibility()
            }
        }
        timeControlObservation = queuePlayer.observe(\.timeControlStatus, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { [weak self] in
                self?.refreshVideoVisibility()
            }
        }
    }

    private func observeItem(_ item: AVPlayerItem?) {
        itemStatusObservation?.invalidate()
        itemStatusObservation = nil
        guard let item = item else { return }
        if item.status == .failed || item.error != nil {
            itemFailed = true
        }
        itemStatusObservation = item.observe(\.status, options: [.new]) { [weak self] observed, _ in
            guard observed.status == .failed else { return }
            DispatchQueue.main.async { [weak self] in
                self?.itemFailed = true
                self?.refreshVideoVisibility()
            }
        }
    }

    /// 仅当首帧已就绪、正在播放、前台、未减少动效且 item 无错误时显示视频层（opacity 1）。
    private func refreshVideoVisibility() {
        guard let view = playerView else { return }
        guard let player,
              !reduceMotion,
              isForeground,
              !itemFailed,
              isReadyForDisplay,
              player.status != .failed,
              player.timeControlStatus == .playing else {
            view.playerLayer.opacity = 0
            return
        }
        let itemOK: Bool
        if let item = player.currentItem {
            itemOK = item.status != .failed && item.error == nil
        } else {
            itemOK = false
        }
        view.playerLayer.opacity = itemOK ? 1 : 0
    }

    private func destroyPlayer() {
        readyObservation?.invalidate()
        readyObservation = nil
        itemStatusObservation?.invalidate()
        itemStatusObservation = nil
        currentItemObservation?.invalidate()
        currentItemObservation = nil
        playerStatusObservation?.invalidate()
        playerStatusObservation = nil
        timeControlObservation?.invalidate()
        timeControlObservation = nil

        if let failedToEndObserver {
            NotificationCenter.default.removeObserver(failedToEndObserver)
            self.failedToEndObserver = nil
        }

        looper?.disableLooping()
        player?.pause()
        playerView?.playerLayer.player = nil
        playerView?.playerLayer.opacity = 0
        looper = nil
        player = nil
        isReadyForDisplay = false
        itemFailed = false
    }

    // MARK: - 系统通知

    private func registerObservers() {
        let center = NotificationCenter.default
        reduceMotionObserver = center.addObserver(
            forName: UIAccessibility.reduceMotionStatusDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleReduceMotionChanged()
        }
        resignActiveObserver = center.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.pauseForBackground()
        }
        backgroundObserver = center.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.pauseForBackground()
        }
        activeObserver = center.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleBecameActive()
        }
    }

    private func removeNotificationObservers() {
        for token in [reduceMotionObserver, resignActiveObserver, backgroundObserver, activeObserver] {
            if let token {
                NotificationCenter.default.removeObserver(token)
            }
        }
        reduceMotionObserver = nil
        resignActiveObserver = nil
        backgroundObserver = nil
        activeObserver = nil
    }

    private func pauseForBackground() {
        isForeground = false
        player?.pause()
        refreshVideoVisibility()
    }

    private func handleBecameActive() {
        isForeground = true
        reduceMotion = UIAccessibility.isReduceMotionEnabled
        if reduceMotion {
            destroyPlayer()
        } else if player == nil {
            configurePlayerIfNeeded()
        } else {
            player?.playImmediately(atRate: currentRate)
        }
        refreshVideoVisibility()
    }

    private func handleReduceMotionChanged() {
        reduceMotion = UIAccessibility.isReduceMotionEnabled
        if reduceMotion {
            destroyPlayer()
        } else if isForeground {
            configurePlayerIfNeeded()
        }
        refreshVideoVisibility()
    }
}

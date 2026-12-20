import SwiftUI

// MARK: - 聊天心愿卡配色（v258 WishMiniCard / WishSharePicker 最终覆盖）

fileprivate enum WishChatPalette {
    static let cardBg = Color(red: 0x1C/255, green: 0x11/255, blue: 0x18/255)       // #1C1118
    static let cardBorder = Color(red: 0xC9/255, green: 0xA4/255, blue: 0x5C/255).opacity(0.35)
    static let imageBg = Color(red: 0x2A/255, green: 0x1A/255, blue: 0x20/255)       // #2A1A20
    static let gold = Color(red: 0xC9/255, green: 0xA4/255, blue: 0x5C/255)          // #C9A45C
    static let title = Color(red: 0xF3/255, green: 0xE6/255, blue: 0xCD/255)         // #F3E6CD
    static let moduleText = Color(red: 0xE8/255, green: 0xCF/255, blue: 0x9A/255)    // #E8CF9A
    static let sheetBg = Color(red: 0x14/255, green: 0x0D/255, blue: 0x13/255)       // #140D13
    static let sheetTitle = Color(red: 0xF0/255, green: 0xDF/255, blue: 0xBD/255)    // #F0DFBD
    static let buttonText = Color(red: 0xEA/255, green: 0xD7/255, blue: 0xAA/255)    // #EAD7AA
    static let errorText = Color(red: 0xFF/255, green: 0xB4/255, blue: 0xC0/255)     // #FFB4C0
    static let emptyButtonBg = Color(red: 0x8B/255, green: 0x0A/255, blue: 0x1E/255).opacity(0.45) // #8B0A1E/45
}

// MARK: - 心愿迷你卡（v258 WishMiniCard / 安卓 WishMiniCardView）

/// 宽 238pt、圆角 16、底色 #1C1118、金边 #C9A45C/35、左图 74×78、右文案列。
/// 聊天消息内与选择器行内共用；onClick 为 nil 时不可点击（由外层整行触发）。
struct WishMiniCardView: View {

    let display: WishCardDisplay
    let picUrl: String?
    var onClick: (() -> Void)? = nil

    var body: some View {
        Group {
            if let onClick {
                Button(action: onClick) {
                    cardContent
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(display.moduleLabel) \(display.productName)")
            } else {
                cardContent
            }
        }
    }

    private var cardContent: some View {
        HStack(alignment: .center, spacing: 0) {
            WishMiniCardImage(picUrl: picUrl)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    LucideIcon(name: "ic_lucide_heart_handshake", size: 11, color: WishChatPalette.moduleText)
                    Text(display.moduleLabel)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(WishChatPalette.moduleText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Text(display.productName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(WishChatPalette.title)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(display.metaText)
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.55))
                    .lineLimit(1)
                    .truncationMode(.tail)
                HStack(spacing: 4) {
                    Text(display.actionText)
                        .font(.system(size: 10))
                        .foregroundStyle(display.clickable ? WishChatPalette.gold : WishChatPalette.gold.opacity(0.55))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if display.clickable {
                        LucideIcon(name: "ic_lucide_chevron_right", size: 11, color: WishChatPalette.gold)
                    }
                }
            }
            .padding(.trailing, 12)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 238, alignment: .leading)
        .background(WishChatPalette.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(WishChatPalette.cardBorder, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 16))
    }
}

/// 商品图 74×78（底 #2A1A20，空图/失败显示 heart_handshake 22 金 45% 占位）
private struct WishMiniCardImage: View {

    let picUrl: String?

    var body: some View {
        ZStack {
            WishChatPalette.imageBg
            LucideIcon(name: "ic_lucide_heart_handshake", size: 22, color: WishChatPalette.gold.opacity(0.45))
            if let url = webImageURL(picUrl) {
                WebImage(url: url, contentMode: .fill) {
                    Color.clear
                }
            }
        }
        .frame(width: 74, height: 78)
        .clipped()
    }
}

// MARK: - 聊天消息内心愿卡（按 wishId 拉详情：加载中 / 成功 / 不可用）

/// 消息内心愿卡（对齐安卓 WishChatCard）：
/// - 合法 wishId：未加载/加载中显示紧凑占位；成功后按详情渲染迷你卡；失败/删除显示不可用态，可重试时下方给重试入口
/// - wishId == nil 的非法占位消息：直接渲染不可用卡，不请求详情
struct WishChatCardView: View {

    let wishId: Int64?
    let state: WishCardLoadState?
    var onLoad: (Int64) -> Void = { _ in }
    var onRetry: (Int64) -> Void = { _ in }
    var onClick: (Int64) -> Void = { _ in }

    var body: some View {
        if let wishId, wishId > 0 {
            validCard(wishId)
                .onAppear { onLoad(wishId) }
        } else {
            WishMiniCardView(
                display: WishChatLogic.cardDisplay(wish: nil),
                picUrl: nil,
                onClick: nil
            )
        }
    }

    @ViewBuilder
    private func validCard(_ id: Int64) -> some View {
        if state?.loading ?? true {
            WishChatCardPlaceholderView()
        } else if let wish = state?.wish {
            if WishChatLogic.cardAction(wish: wish) == .unavailable {
                WishMiniCardView(
                    display: WishChatLogic.cardDisplay(wish: wish),
                    picUrl: wish.picUrl,
                    onClick: nil
                )
            } else {
                WishMiniCardView(
                    display: WishChatLogic.cardDisplay(wish: wish),
                    picUrl: wish.picUrl,
                    onClick: { onClick(id) }
                )
            }
        } else {
            VStack(alignment: .leading, spacing: 2) {
                WishMiniCardView(
                    display: WishChatLogic.cardDisplay(wish: nil),
                    picUrl: nil,
                    onClick: nil
                )
                if state?.retryable == true {
                    Button {
                        onRetry(id)
                    } label: {
                        Text(WishChatLogic.cardRetryText)
                            .font(.system(size: 10))
                            .foregroundStyle(WishChatPalette.gold)
                            .lineLimit(1)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .contentShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// 加载中心愿卡占位：同 238 宽/圆角 16/底 #1C1118/金边，图区 74×78 #2A1A20 + 18pt 金色 spinner
private struct WishChatCardPlaceholderView: View {

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            ZStack {
                WishChatPalette.imageBg
                WishSpinner(size: 18, color: WishChatPalette.gold)
            }
            .frame(width: 74, height: 78)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    LucideIcon(name: "ic_lucide_heart_handshake", size: 11, color: WishChatPalette.moduleText)
                    Text(WishChatLogic.moduleName)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(WishChatPalette.moduleText)
                        .lineLimit(1)
                }
                Text(WishChatLogic.loadingText)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(WishChatPalette.title.opacity(0.75))
                    .lineLimit(1)
                Text(WishChatLogic.loadingMetaText)
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.4))
                    .lineLimit(1)
            }
            .padding(.trailing, 12)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 238, alignment: .leading)
        .background(WishChatPalette.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(WishChatPalette.cardBorder, lineWidth: 1)
        )
        .accessibilityLabel("心愿卡加载中")
    }
}

/// 选择器行内展示的心愿迷你卡（无独立点击，由外层行触发发送）
private struct WishPickerMiniCard: View {

    let wish: WishInfo

    var body: some View {
        WishMiniCardView(
            display: WishChatLogic.cardDisplay(wish: wish),
            picUrl: wish.picUrl,
            onClick: nil
        )
    }
}

// MARK: - 「＋→心愿」底部选择器（v258 WishSharePicker / 安卓 WishSharePickerSheet）

/// 高保真自定义底部弹层：底 #140D13、顶部圆角 30、最大宽 430、内容最大高约 560。
/// 只展示服务端 open-list + 当前用户 id 校验后的本人 open 有效心愿；
/// 发送中整行禁用防重复点击，失败保持弹层并在底部提示。
struct WishSharePickerSheet: View {

    @ObservedObject var vm: WishChatViewModel
    let onClose: () -> Void
    let onRetry: () -> Void
    let onSend: (WishInfo) -> Void
    let onGoCreate: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.75)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { onClose() }

            sheetContent
                .frame(maxWidth: 430)
                .background(WishChatPalette.sheetBg)
                .clipShape(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 30,
                        bottomLeadingRadius: 0,
                        bottomTrailingRadius: 0,
                        topTrailingRadius: 30
                    )
                )
                .frame(maxWidth: .infinity)
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private var sheetContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Spacer().frame(height: 20)
            bodyContent
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 32)
    }

    private var header: some View {
        HStack(spacing: 0) {
            Text(WishChatLogic.pickerTitle)
                .font(.system(size: 19, weight: .semibold, design: .serif))
                .foregroundStyle(WishChatPalette.sheetTitle)
                .lineLimit(1)
            Spacer(minLength: 8)
            Button(action: onClose) {
                ZStack {
                    Circle().fill(Color.white.opacity(0.05))
                    LucideIcon(name: "ic_lucide_x", size: 18, color: Color.white.opacity(0.55))
                }
                .frame(width: 34, height: 34)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭心愿分享")
        }
    }

    @ViewBuilder
    private var bodyContent: some View {
        if vm.state.picker.loading || (!vm.state.picker.loaded && vm.state.picker.error == nil) {
            PickerLoadingView()
        } else if let error = vm.state.picker.error {
            PickerErrorView(message: error, onRetry: onRetry)
        } else if vm.state.picker.items.isEmpty {
            PickerEmptyView(onGoCreate: onGoCreate)
        } else {
            pickerList
        }
    }

    private var pickerList: some View {
        let items = vm.state.picker.items
        let sendingId = vm.state.picker.sendingWishId
        let sendError = vm.state.picker.sendError
        let rowHeight: CGFloat = 98
        let rowGap: CGFloat = 12
        let estimated = CGFloat(items.count) * rowHeight + CGFloat(max(items.count - 1, 0)) * rowGap
        let maxListHeight: CGFloat = sendError == nil ? 454 : 424
        return VStack(spacing: 0) {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: rowGap) {
                    ForEach(items) { wish in
                        WishPickerRow(
                            wish: wish,
                            sending: sendingId == wish.id,
                            disabled: sendingId != nil,
                            onClick: { onSend(wish) }
                        )
                        .frame(height: rowHeight)
                    }
                }
            }
            .frame(height: min(estimated, maxListHeight))
            if let sendError {
                Spacer().frame(height: 12)
                Text(sendError)
                    .font(.system(size: 12))
                    .foregroundStyle(WishChatPalette.errorText)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity)
            }
        }
    }
}

private struct WishPickerRow: View {

    let wish: WishInfo
    let sending: Bool
    let disabled: Bool
    let onClick: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            WishPickerMiniCard(wish: wish)
            Spacer().frame(width: 12)
            ZStack {
                if sending {
                    WishSpinner(size: 17, color: WishChatPalette.gold)
                } else {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(disabled ? WishChatPalette.gold.opacity(0.4) : WishChatPalette.gold)
                        .frame(width: 17, height: 17)
                }
            }
            .frame(width: 17, height: 17)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Color.white.opacity(0.025))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.white.opacity(0.07), lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .onTapGesture {
            if !disabled { onClick() }
        }
    }
}

private struct PickerLoadingView: View {

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            WishSpinner(size: 28, color: WishChatPalette.gold)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 40)
    }
}

private struct PickerErrorView: View {

    let message: String
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Text(message)
                .font(.system(size: 13))
                .foregroundStyle(WishChatPalette.sheetTitle)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .truncationMode(.tail)
            Spacer().frame(height: 16)
            Button(action: onRetry) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 15))
                        .foregroundStyle(WishChatPalette.buttonText)
                    Text(WishChatLogic.pickerRetryText)
                        .font(.system(size: 12))
                        .foregroundStyle(WishChatPalette.buttonText)
                        .lineLimit(1)
                }
                .padding(.horizontal, 20)
                .frame(minHeight: 40)
                .overlay(Capsule().stroke(WishChatPalette.gold.opacity(0.45), lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }
}

private struct PickerEmptyView: View {

    let onGoCreate: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            LucideIcon(name: "ic_lucide_heart_handshake", size: 30, color: WishChatPalette.gold)
            Spacer().frame(height: 16)
            Text(WishChatLogic.pickerEmptyText)
                .font(.system(size: 13))
                .foregroundStyle(WishChatPalette.sheetTitle)
                .multilineTextAlignment(.center)
            Spacer().frame(height: 20)
            Button(action: onGoCreate) {
                HStack(spacing: 8) {
                    LucideIcon(name: "ic_lucide_plus", size: 15, color: WishChatPalette.buttonText)
                    Text(WishChatLogic.pickerEmptyAction)
                        .font(.system(size: 12))
                        .foregroundStyle(WishChatPalette.buttonText)
                        .lineLimit(1)
                }
                .padding(.horizontal, 20)
                .frame(minHeight: 44)
                .background(WishChatPalette.emptyButtonBg)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(WishChatPalette.gold.opacity(0.45), lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

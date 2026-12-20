import SwiftUI

/// 单步配置：切到哪个主 Tab、量哪个锚点、文案、高亮洞圆角（pt，对齐安卓 dp）。
struct GuideStep: Equatable {
    let tabIndex: Int
    let anchorKey: String
    let title: String
    let body: String
    let holeRadius: CGFloat
    let isLast: Bool

    var buttonTitle: String { isLast ? "知道了" : "下一步" }
}

/// 4 步首启功能指引（对齐安卓 GuideSteps.kt / 设计文档 §1 拍板口径）。
///
/// iOS MainTabView selection：0 主页 / 1 广场 / 2 消息 / 3 我的。
/// 注意第 1 步 tabIndex=0 停在主页，只高亮底部「广场」Tab。
enum GuideSteps {
    static let anchorTabSquare = "tab_square"
    static let anchorMessagesCards = "messages_cards"
    static let anchorMeWallet = "me_wallet"
    static let anchorMeMall = "me_mall"

    static let steps: [GuideStep] = [
        GuideStep(
            tabIndex: 0,
            anchorKey: anchorTabSquare,
            title: "去广场发现同好",
            body: "点击底部「广场」，看看同频的人正在分享什么。",
            holeRadius: 12,
            isLast: false
        ),
        GuideStep(
            tabIndex: 2,
            anchorKey: anchorMessagesCards,
            title: "消息分类与快捷操作",
            body: "上方四张卡分别是系统消息、打招呼、群聊和组局；下方是私聊会话。长按对话或点右侧「⋮」，可以置顶、标为未读或删除。",
            holeRadius: 25,
            isLast: false
        ),
        GuideStep(
            tabIndex: 3,
            anchorKey: anchorMeWallet,
            title: "查看我的钱包",
            body: "在「我的钱包」查看兔币、萝贝和我的收益，管理银行卡与提现记录。",
            holeRadius: 21,
            isLast: false
        ),
        GuideStep(
            tabIndex: 3,
            anchorKey: anchorMeMall,
            title: "逛商城与查订单",
            body: "从这里进入商城挑选商品，也可以查看我的订单、优惠券和收货地址。",
            holeRadius: 21,
            isLast: true
        ),
    ]

    static var lastIndex: Int { steps.count - 1 }
}

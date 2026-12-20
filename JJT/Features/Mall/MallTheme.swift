import SwiftUI

/// 商城 v258 深色黑红局部主题 token（对齐 Android `MallTab.kt` 顶部定义）。
/// 仅作用于商城相关页面，不修改全局 `Noir` 令牌，避免波及其它模块既有样式。
///
/// 供后续票 23（线上专属/门店专属列表）、票 24（萝贝兑换）复用。
private func mallHexColor(_ hex: UInt32, alpha: Double = 1) -> Color {
    Color(
        .sRGB,
        red: Double((hex >> 16) & 0xFF) / 255,
        green: Double((hex >> 8) & 0xFF) / 255,
        blue: Double(hex & 0xFF) / 255,
        opacity: alpha
    )
}

let MallBg = mallHexColor(0x181617)             // #181617
let MallPanel = mallHexColor(0x282224)          // #282224
let MallCardBg = mallHexColor(0x171416)         // #171416
let MallRed = mallHexColor(0xC51E2A)            // #C51E2A
let MallRedBright = mallHexColor(0xE4404B)      // #E4404B
let MallPrice = mallHexColor(0xF05C6B)          // #F05C6B
let MallInk = mallHexColor(0xF0EAE2)            // #F0EAE2
let MallMuted = mallHexColor(0xC5BFC0)          // #C5BFC0
let MallDim = mallHexColor(0x9E9598)            // #9E9598
let MallSearchBorder = mallHexColor(0xF0EAE2, alpha: Double(0x33) / 255) // 0x33F0EAE2
let MallCardBorder = mallHexColor(0xF0EAE2, alpha: Double(0x1F) / 255)   // 0x1FF0EAE2
let MallBannerBg = mallHexColor(0x0C090B)       // #0C090B
let MallBannerBorder = mallHexColor(0xE4404B, alpha: Double(0x9E) / 255) // 0x9EE4404B
let MallDotIdle = mallHexColor(0x665A5E)        // #665A5E
let MallSearchClearBg = mallHexColor(0x3A3235)  // #3A3235
let MallSearchResultDim = mallHexColor(0xAFA5A8) // #AFA5A8
let MallGroupLine = mallHexColor(0xF0EAE2, alpha: Double(0x21) / 255)     // 0x21F0EAE2
let MallRowLine = mallHexColor(0xF0EAE2, alpha: Double(0x1A) / 255)       // 0x1AF0EAE2

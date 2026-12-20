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

// 商品列表页局部 token（票 23，对齐 Android `MallCatalogScreen.kt` / `CatalogProductCard.kt`）
let CatalogHeaderTitle = mallHexColor(0xF2E9D8)                            // #F2E9D8
let CatalogActiveText = mallHexColor(0xF16672)                             // #F16672
let CatalogPlaceholder = mallHexColor(0x91878A)                            // #91878A
let CatalogSortIdle = mallHexColor(0xAFA5A8)                               // #AFA5A8
let CatalogViewIdle = mallHexColor(0x8E8588)                               // #8E8588
let CatalogCouponLink = mallHexColor(0xD5A2A8)                             // #D5A2A8
let CatalogDescText = mallHexColor(0xAFA5A8)                               // #AFA5A8
let CatalogTagText = mallHexColor(0xEF8994)                                // #EF8994
let CatalogOriginalPrice = mallHexColor(0x8E8588)                          // #8E8588
let CatalogDetailText = mallHexColor(0xD77A85)                             // #D77A85
let CatalogCheckboxIdle = mallHexColor(0x655A5E)                           // #655A5E
let CatalogFilterBg = mallHexColor(0x211D1F)                               // #211D1F
let CatalogCardBorder = mallHexColor(0xF0EAE2, alpha: Double(0x1C) / 255)  // 0x1CF0EAE2
let CatalogSearchBorder = mallHexColor(0xF0EAE2, alpha: Double(0x24) / 255) // 0x24F0EAE2
let CatalogInputBorder = mallHexColor(0xF0EAE2, alpha: Double(0x29) / 255) // 0x29F0EAE2
let CatalogTagBorder = mallHexColor(0xE4404B, alpha: Double(0x59) / 255)   // 0x59E4404B
let CatalogDivider = mallHexColor(0xF0EAE2, alpha: Double(0x1F) / 255)     // 0x1FF0EAE2
let CatalogFilterDivider = mallHexColor(0xF0EAE2, alpha: Double(0x17) / 255) // 0x17F0EAE2
let CatalogActionDivider = mallHexColor(0xF0EAE2, alpha: Double(0x12) / 255) // 0x12F0EAE2
let CatalogSoldOutBg = mallHexColor(0x181617, alpha: Double(0xD6) / 255)   // 0xD6181617

// 萝贝兑换页局部 token（票 24，对齐 Android `RadishExchangeScreen.kt` / `RadishExchangeCard.kt`）
let RadishBalanceBorder = mallHexColor(0xE4404B, alpha: Double(0x59) / 255)      // 0x59E4404B
let RadishFilterSelectedBg = mallHexColor(0x451820)                                // #451820
let RadishFilterSelectedText = mallHexColor(0xFFB5BC)                              // #FFB5BC
let RadishFilterIdleBorder = mallHexColor(0xF0EAE2, alpha: Double(0x21) / 255)     // 0x21F0EAE2
let RadishPriceUnit = mallHexColor(0xD9A1A7)                                       // #D9A1A7
let RadishCategoryBg = mallHexColor(0x181617, alpha: Double(0xDB) / 255)           // 0xDB181617
let RadishCategoryBorder = mallHexColor(0xFFFFFF, alpha: Double(0x1A) / 255)       // 0x1AFFFFFF
let RadishCategoryText = mallHexColor(0xF1C3C8)                                    // #F1C3C8
let RadishImagePlaceholder = mallHexColor(0x4A4144)                                // #4A4144

import SwiftUI

/// 通知跳转兜底页（对齐安卓 NotificationFallbackScreen）：
/// 目标已删除/无对应页面时展示通知原文与「内容已删除或暂不可用」，避免点了没反应。
struct NotificationFallbackView: View {

    let title: String?
    let content: String?
    var onBack: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Button {
                        if let onBack { onBack() } else { dismiss() }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.7))
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.05))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    Text("通知详情")
                        .font(.system(size: 18, weight: .semibold, design: .serif))
                        .foregroundStyle(Noir.ivory)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.top, 12)
                .padding(.bottom, 8)

                VStack(alignment: .leading, spacing: 0) {
                    Image(systemName: "bell.slash")
                        .font(.system(size: 24, weight: .regular))
                        .foregroundStyle(Noir.gold.opacity(0.7))
                    Spacer().frame(height: 14)
                    Text(title ?? "通知")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Noir.ivory)
                    if let content, !content.isEmpty {
                        Spacer().frame(height: 8)
                        Text(content)
                            .font(.system(size: 12))
                            .lineSpacing(6)
                            .foregroundStyle(Color.white.opacity(0.55))
                    }
                    Spacer().frame(height: 14)
                    Text("内容已删除或暂不可用")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.white.opacity(0.3))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .background(Color.white.opacity(0.03))
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .padding(20)

                Spacer()
            }
        }
        .jjtPageGestures()
    }
}

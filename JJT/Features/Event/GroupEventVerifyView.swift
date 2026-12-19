import SwiftUI
import UIKit

/// 组局核销码页 — 对齐安卓 `GroupEventVerifyScreen.kt`（票 13）。
/// 仅发起人在可核销时进入；`GET /v2/verify-code` 失败不泄露订单信息，
/// 页面按「加载中 / 错误 + 重试 / 展示核销码 + 复制」三态处理，不崩溃。
struct GroupEventVerifyView: View {

    let eventId: Int64
    var onBack: (() -> Void)? = nil

    @StateObject private var vm = GroupEventVerifyViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                Rectangle()
                    .fill(Noir.goldLine)
                    .frame(height: 1)
                Spacer(minLength: 0)
                content
                Spacer(minLength: 0)
            }

            // 复制成功轻提示（系统 Toast 在 fullScreenCover 之上不可见，这里用本页浮层对齐）
            if copied {
                VStack {
                    Spacer()
                    Text("核销码已复制")
                        .font(.system(size: 13))
                        .foregroundStyle(Noir.ivory)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Noir.noir3.opacity(0.95), in: Capsule())
                        .padding(.bottom, 80)
                }
                .allowsHitTesting(false)
            }
        }
        .task(id: eventId) { await vm.load(eventId) }
        .jjtPageGestures()
    }

    // MARK: - 顶栏

    private var topBar: some View {
        HStack(spacing: 0) {
            Button {
                if let onBack { onBack() } else { dismiss() }
            } label: {
                LucideIcon(name: "ic_lucide_chevron_left", size: 18, color: .white.opacity(0.7))
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.05))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)

            Spacer().frame(width: 10)

            Text("组局核销码")
                .font(.system(size: 16, weight: .semibold, design: .serif))
                .foregroundStyle(Noir.ivory)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 8)
    }

    // MARK: - 三态内容

    @ViewBuilder
    private var content: some View {
        if vm.isLoading {
            ProgressView()
                .tint(Noir.crimson)
        } else if let code = vm.code, !code.isEmpty {
            codeContent(code)
        } else {
            errorContent
        }
    }

    private func codeContent(_ code: String) -> some View {
        VStack(spacing: 0) {
            Text("向门店/运营出示以下核销码")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.5))

            Text(groupedCode(code))
                .font(.system(size: 34, weight: .bold, design: .monospaced))
                .tracking(4)
                .foregroundStyle(Noir.goldPale)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
                .background(
                    Noir.gold.opacity(0.1),
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Noir.gold.opacity(0.45), lineWidth: 1)
                )
                .padding(.top, 18)

            Button {
                UIPasteboard.general.string = code
                copied = true
                Task {
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    await MainActor.run { copied = false }
                }
            } label: {
                Text("复制核销码")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Noir.goldLight)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 8)

            Text("组局已付清即可核销；组局将在活动开始 24 小时后自动结束，保证金届时按裁决结算。")
                .font(.system(size: 11))
                .lineSpacing(4)
                .foregroundStyle(.white.opacity(0.35))
                .multilineTextAlignment(.center)
                .padding(.top, 12)
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity)
    }

    private var errorContent: some View {
        VStack(spacing: 12) {
            Text(vm.error ?? "核销码暂不可用")
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
            Button {
                Task { await vm.load(eventId) }
            } label: {
                Text("重试")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Noir.goldLight)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 32)
    }

    private func groupedCode(_ raw: String) -> String {
        var parts: [String] = []
        var current = ""
        for ch in raw {
            current.append(ch)
            if current.count == 4 {
                parts.append(current)
                current = ""
            }
        }
        if !current.isEmpty { parts.append(current) }
        return parts.joined(separator: " ")
    }
}

// MARK: - ViewModel

@MainActor
final class GroupEventVerifyViewModel: ObservableObject {

    @Published var code: String?
    @Published var isLoading = true
    @Published var error: String?

    func load(_ id: Int64) async {
        isLoading = true
        error = nil
        do {
            let resp = try await GroupEventAPI.v2VerifyCode(id: id)
            let trimmed = (resp.code ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                code = nil
                error = "核销码暂不可用"
            } else {
                code = trimmed
            }
            isLoading = false
        } catch {
            code = nil
            let message = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            self.error = message.isEmpty ? "核销码暂不可用" : message
            isLoading = false
        }
    }
}

import SwiftUI

/// 活动入口卡（票 33；高保真对齐 Android ActivityEntryCard.kt）
/// 仅动态 Tab 使用（Tab 下 24）：标题 + 计数胶囊 + 3 列预览（参赛作品 → 投票人榜 → 组局）+「查看活动足迹」。
/// 0 项也保留三格空态区域；显隐由调用方按 profile-features 与数据决定。
struct ActivityEntryCardView: View {

    let activities: ProfileActivities
    var fallbackCover: String? = nil
    let onClick: () -> Void

    private var previews: [ActivityEntryPreview] {
        var list: [ActivityEntryPreview] = []
        if let entry = activities.pageantEntries?.first {
            list.append(
                ActivityEntryPreview(
                    id: list.count,
                    image: entry.cover,
                    icon: "ic_lucide_crown",
                    label: "选美投票"
                )
            )
        }
        if activities.pageantVoter != nil {
            list.append(
                ActivityEntryPreview(
                    id: list.count,
                    image: fallbackCover,
                    icon: "ic_lucide_medal",
                    label: "投票人榜"
                )
            )
        }
        for event in activities.groupEvents ?? [] {
            list.append(
                ActivityEntryPreview(
                    id: list.count,
                    image: event.cover,
                    icon: "ic_lucide_calendar_check",
                    label: event.title ?? "组局"
                )
            )
        }
        return Array(list.prefix(3))
    }

    var body: some View {
        Button(action: onClick) {
            VStack(alignment: .leading, spacing: 0) {
                titleRow
                Spacer().frame(height: 12)
                previewRow
                Spacer().frame(height: 12)
                footerRow
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack(alignment: .topTrailing) {
                    LinearGradient(
                        colors: [
                            ActivityFootprintPalette.argb(0xCC520C1F),
                            ActivityFootprintPalette.argb(0xF5240E12),
                            ActivityFootprintPalette.argb(0xB3302210)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    ActivityFootprintPalette.argb(0x29C9A45C),
                                    Color.clear
                                ],
                                center: .center,
                                startRadius: 0,
                                endRadius: 88
                            )
                        )
                        .frame(width: 176, height: 176)
                        .offset(x: 40, y: -64)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 26))
            .overlay(
                RoundedRectangle(cornerRadius: 26)
                    .stroke(ActivityFootprintPalette.gold.opacity(0.38), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 26))
        }
        .buttonStyle(.plain)
    }

    private var titleRow: some View {
        HStack(spacing: 12) {
            Text(activities.isSelf == true ? "我参与的活动" : "TA 参与的活动")
                .font(.system(size: 19, weight: .semibold, design: .serif))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(activities.total ?? previews.count) 项")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(ActivityFootprintPalette.goldTint)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.black.opacity(0.25)))
        }
    }

    @ViewBuilder
    private var previewRow: some View {
        HStack(spacing: 10) {
            if previews.isEmpty {
                // 0 项也保留区域：三格空态
                ForEach(0..<3, id: \.self) { _ in
                    EmptyActivityCellView()
                }
            } else {
                ForEach(previews) { preview in
                    ActivityPreviewCellView(
                        image: preview.image,
                        icon: preview.icon,
                        label: preview.label
                    )
                }
                // 不足 3 项时补占位，保持三列等宽、左对齐
                if previews.count < 3 {
                    ForEach(0..<(3 - previews.count), id: \.self) { _ in
                        Spacer(minLength: 0)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private var footerRow: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            Text("查看活动足迹")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(ActivityFootprintPalette.goldLight)
            LucideIcon(
                name: "ic_lucide_chevron_right",
                size: 14,
                color: ActivityFootprintPalette.goldLight
            )
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

private struct ActivityEntryPreview: Identifiable {
    let id: Int
    let image: String?
    let icon: String
    let label: String
}

/// 0 项空态格：与预览格同尺寸，保持三列布局
private struct EmptyActivityCellView: View {

    var body: some View {
        VStack(spacing: 4) {
            LucideIcon(
                name: "ic_lucide_calendar_check",
                size: 16,
                color: ActivityFootprintPalette.argb(0x66E8CF9A)
            )
            Text("暂无活动")
                .font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.28))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 82)
        .background(ActivityFootprintPalette.surfaceDeep)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.white.opacity(0.06), lineWidth: 1)
        )
    }
}

private struct ActivityPreviewCellView: View {

    let image: String?
    let icon: String
    let label: String

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            ActivityFootprintPalette.surfaceDeep

            if let url = webImageURL(image) {
                WebImage(url: url, contentMode: .fill) { Color.clear }
            } else {
                LinearGradient(
                    colors: [
                        ActivityFootprintPalette.argb(0xFF3A1420),
                        ActivityFootprintPalette.argb(0xFF180C10)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

            LinearGradient(
                colors: [Color.clear, Color.black.opacity(0.9)],
                startPoint: .top,
                endPoint: .bottom
            )

            HStack(spacing: 5) {
                LucideIcon(name: icon, size: 13, color: ActivityFootprintPalette.goldTint)
                Text(label)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 82)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}

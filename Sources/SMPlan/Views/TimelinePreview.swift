// TimelinePreview.swift — 主窗口中部的总体预览条（Gantt 风格 + 当前时刻指针 + 进度条）
import SwiftUI

/// 横向时间线：活动段 + 实时"现在"指针 + 小时刻度 + active 进度条。
struct TimelinePreview: View {
    @Environment(AppState.self) private var appState

    /// Gantt 主体高度。
    private let barHeight: CGFloat = 24

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            header

            GeometryReader { geometry in
                ZStack(alignment: .topLeading) {
                    // 背景轨道
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.secondary.opacity(0.08))
                        .frame(height: barHeight)

                    // 活动段
                    HStack(spacing: 1) {
                        ForEach(Array(appState.viewModel.plan.activities.enumerated()), id: \.element.id) { pair in
                            segment(for: pair.element, width: width(for: pair.element, total: geometry.size.width))
                                .onTapGesture {
                                    appState.viewModel.selectedIndex = pair.offset
                                }
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(height: barHeight)

                    // 现在时刻指针：仅今天显示
                    if let xOffset = nowIndicatorX(totalWidth: geometry.size.width) {
                        nowIndicator
                            .offset(x: xOffset, y: -4)
                    }
                }
            }
            .frame(height: barHeight + 8)

            hourTicks

            // active 进度
            if let index = appState.viewModel.plan.activeIndex,
               appState.viewModel.plan.activities.indices.contains(index) {
                activeProgress(for: appState.viewModel.plan.activities[index])
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    /// 顶部：标题 + 右侧汇总。
    private var header: some View {
        HStack {
            Label("Overview", systemImage: "rectangle.split.3x1")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Text(summaryText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    /// 单个活动的小块：颜色基于状态 + 类型，鼠标悬停展示 tooltip。
    @ViewBuilder
    private func segment(for activity: Activity, width: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(color(for: activity))
            .overlay(alignment: .leading) {
                if width > 40 {
                    Text(activity.name)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                        .padding(.horizontal, 4)
                        .frame(width: width, alignment: .leading)
                }
            }
            .frame(width: max(2, width), height: barHeight)
            .help(tooltip(for: activity))
    }

    /// "12:30 · 25m · Focus" 样式的悬停提示。
    private func tooltip(for activity: Activity) -> String {
        let range = "\(TimeUtils.formatTime(activity.optStart))→\(TimeUtils.formatTime(activity.optEnd))"
        let typeLabel = activity.type == .flexible ? "" : " · \(activity.type.displayLabel)"
        return "\(activity.name) · \(range) · \(activity.optLen)min\(typeLabel)"
    }

    /// 状态 → 颜色映射。
    private func color(for activity: Activity) -> Color {
        switch activity.status {
        case .pending:
            return activity.type.hasFixedStart ? Color.blue.opacity(0.65) : Color.secondary.opacity(0.45)
        case .active:
            return Color.accentColor
        case .done:
            return Color.green.opacity(0.75)
        case .skipped:
            return Color.gray.opacity(0.2)
        }
    }

    /// 按 optLen 比例计算宽度，skipped 给极窄宽度。
    private func width(for activity: Activity, total: CGFloat) -> CGFloat {
        let available = max(1, appState.viewModel.plan.availableMinutes)
        if activity.status == .skipped {
            return 3
        }
        return CGFloat(activity.optLen) / CGFloat(available) * total
    }

    /// 现在时刻指针：红色窄竖线 + 顶端小三角，只在今天且在 dayRange 内才显示。
    private var nowIndicator: some View {
        VStack(spacing: 0) {
            Triangle()
                .fill(Color.red)
                .frame(width: 8, height: 5)
            Rectangle()
                .fill(Color.red.opacity(0.85))
                .frame(width: 1.5, height: barHeight + 4)
        }
    }

    /// 返回当前时刻在时间线上的 x 偏移（nil 表示非今天或越界）。
    private func nowIndicatorX(totalWidth: CGFloat) -> CGFloat? {
        guard appState.viewModel.plan.date == TimeUtils.todayString(),
              let current = TimeUtils.minutes(from: appState.clock, onDay: appState.viewModel.plan.date) else {
            return nil
        }

        let plan = appState.viewModel.plan
        guard current >= plan.dayStart, current <= plan.dayEnd else {
            return nil
        }

        let progress = Double(current - plan.dayStart) / Double(max(1, plan.availableMinutes))
        return CGFloat(progress) * totalWidth - 4  // 减去三角宽度一半，使 tip 对齐
    }

    /// 刻度行：dayStart / 中点 / dayEnd 三个刻度文本。
    private var hourTicks: some View {
        let plan = appState.viewModel.plan
        let midpoint = plan.dayStart + plan.availableMinutes / 2
        return HStack {
            Text(TimeUtils.formatTime(plan.dayStart))
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(.secondary)
            Spacer()
            Text(TimeUtils.formatTime(midpoint))
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(.tertiary)
            Spacer()
            Text(TimeUtils.formatTime(plan.dayEnd))
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }

    /// active 活动的进度条 + 剩余倒计时 / 超时提示。
    @ViewBuilder
    private func activeProgress(for activity: Activity) -> some View {
        let remaining = remainingSeconds(for: activity)
        let progress = progressFraction(for: activity)
        let isOvertime = remaining < 0

        HStack(spacing: 8) {
            Image(systemName: "play.fill")
                .font(.caption)
                .foregroundStyle(isOvertime ? Color.red : Color.accentColor)
            Text(activity.name)
                .font(.caption.weight(.medium))
                .lineLimit(1)

            ProgressView(value: min(1.2, progress))
                .progressViewStyle(.linear)
                .tint(isOvertime ? .red : .accentColor)
                .frame(maxWidth: .infinity)

            Text(remainingLabel(seconds: remaining))
                .font(.caption.monospacedDigit())
                .foregroundStyle(isOvertime ? Color.red : .secondary)
        }
    }

    private func remainingSeconds(for activity: Activity) -> Int {
        guard let start = activity.actualStart else {
            return activity.optLen * 60
        }
        let end = start.addingTimeInterval(TimeInterval(activity.optLen * 60))
        return Int(end.timeIntervalSince(appState.clock))
    }

    private func progressFraction(for activity: Activity) -> Double {
        guard activity.optLen > 0,
              let start = activity.actualStart else {
            return 0
        }
        let elapsed = appState.clock.timeIntervalSince(start)
        return elapsed / Double(activity.optLen * 60)
    }

    private func remainingLabel(seconds: Int) -> String {
        let absolute = abs(seconds)
        let minutes = absolute / 60
        let remainder = absolute % 60
        let prefix = seconds < 0 ? "+" : ""
        return "\(prefix)\(String(format: "%02d:%02d", minutes, remainder))"
    }

    /// 顶部统计：活动数 · planned / available · overrun。
    private var summaryText: String {
        let plan = appState.viewModel.plan
        let base = "\(plan.activities.count) activities · \(TimeUtils.formatDuration(plan.totalOptimalMinutes)) / \(TimeUtils.formatDuration(plan.availableMinutes))"
        if plan.totalOverrun > 0 {
            return "\(base) · ⚠ \(plan.totalOverrun)m overrun"
        }
        return base
    }
}

/// 向下指的小三角，用于"现在时刻"指针顶端。
private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

// StatusBar.swift — 底部统计栏：彩色 chip 呈现 Delay/Extras/Lost/Remaining + 超时警告
import SwiftUI

/// 状态栏：彩色 chip 显示统计，+ 底部快捷键提示。
struct StatusBar: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            statsRow
            hintsRow
            if let message = appState.viewModel.statusMessage, !message.isEmpty {
                Label(message, systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.secondary.opacity(0.06))
    }

    /// chip 行：Delay / Extras / Lost / Remaining，根据数值决定是否强调。
    private var statsRow: some View {
        let summary = appState.viewModel.plan.summary
        let overrun = appState.viewModel.plan.totalOverrun
        let remaining = remainingMinutes()

        return HStack(spacing: 8) {
            chip(icon: "hourglass", label: "Delay", value: "\(summary.delayed)m",
                 tint: summary.delayed > 0 ? .orange : .secondary)
            chip(icon: "plus.circle", label: "Extras", value: "\(summary.extras)m",
                 tint: summary.extras > 0 ? .blue : .secondary)
            chip(icon: "xmark.circle", label: "Lost", value: "\(summary.lost)m",
                 tint: summary.lost > 0 ? .red : .secondary)
            chip(icon: "clock", label: "Remaining", value: TimeUtils.formatDuration(remaining),
                 tint: remaining <= 0 ? .red : (remaining < 60 ? .orange : .green))

            if overrun > 0 {
                chip(icon: "exclamationmark.triangle.fill", label: "Overrun", value: "\(overrun)m", tint: .red, emphasized: true)
            }

            Spacer()
            completionBadge
        }
    }

    /// 小 chip 组件：图标 + 标签 + 值；强调态加底色。
    @ViewBuilder
    private func chip(icon: String, label: String, value: String, tint: Color, emphasized: Bool = false) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption2)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.monospacedDigit().weight(.medium))
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(emphasized ? tint.opacity(0.18) : tint.opacity(0.08))
        )
        .foregroundStyle(tint)
    }

    /// 右侧完成度徽标："3/8 · 37%"，所有完成/跳过后显示 ✓ Done。
    private var completionBadge: some View {
        let activities = appState.viewModel.plan.activities
        let done = activities.filter { $0.status == .done || $0.status == .skipped }.count
        let total = activities.count

        return Group {
            if total == 0 {
                EmptyView()
            } else if done == total {
                Label("Day complete", systemImage: "checkmark.seal.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.green)
            } else {
                let percent = Int((Double(done) / Double(total)) * 100.0)
                Text("\(done)/\(total) · \(percent)%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// 快捷键提示行。
    private var hintsRow: some View {
        Text("[A]dd  [↵]Edit  [D]el  [B]egin  [T]erm  [X]Skip  [F]ix  [R]igid  [S]plit  [M]erge  [⌘D]Dup  [⌥↑↓]Move  [E]xport")
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .lineLimit(1)
            .truncationMode(.tail)
    }

    /// 计算剩余分钟数：今天则 dayEnd - 当前分钟数；非今天则 availableMinutes。
    private func remainingMinutes() -> Int {
        guard appState.viewModel.plan.date == TimeUtils.todayString(),
              let currentMinutes = TimeUtils.minutes(from: appState.clock, onDay: appState.viewModel.plan.date) else {
            return max(0, appState.viewModel.plan.dayEnd - appState.viewModel.plan.dayStart)
        }

        return max(0, appState.viewModel.plan.dayEnd - currentMinutes)
    }
}

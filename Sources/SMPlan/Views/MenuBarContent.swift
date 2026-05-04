// MenuBarContent.swift — 菜单栏下拉内容（SPEC §8.2）
import SwiftUI
import AppKit

/// MenuBarExtra 点开后展示的窗口：当前/下一活动 + 快捷操作 + 全局菜单项。
struct MenuBarContent: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            currentRow
            nextRow
            Divider()
            Button("▶ Begin Next Activity      ⌘⌥B", action: onBeginNext)
            Button("✓ Complete Current         ⌘⌥T", action: onTerminate)
            Button("⊘ Skip Current", action: onSkip)
                .disabled(appState.viewModel.activeActivityIndex == nil)
            Divider()
            Button("⌘ Open Main Window         ⌘⌥Sp.", action: onOpenMainWindow)
            Button("📝 Edit Today's Plan", action: {
                onOpenMainWindow()
                appState.viewModel.editTodayPlan()
            })
            Button("📤 Export to Obsidian      e", action: onExport)
            Divider()
            Text("Delay: \(appState.viewModel.plan.summary.delayed)m │ Lost: \(appState.viewModel.plan.summary.lost)m")
                .font(.caption)
                .foregroundStyle(.secondary)
            Divider()
            Button("Preferences...             ⌘,", action: onOpenPreferences)
            Button("Quit SM Plan               ⌘Q", action: onQuit)
        }
        .padding(12)
        .frame(width: 260)
    }

    /// 当前活动行："Current: 名称 (剩余 mm:ss)"；无 active 时展示 "No active task"。
    private var currentRow: some View {
        Group {
            if let index = appState.viewModel.plan.activeIndex,
               appState.viewModel.plan.activities.indices.contains(index) {
                let activity = appState.viewModel.plan.activities[index]
                let remaining = remainingSeconds(for: activity)
                Text("Current: \(activity.name) (\(format(seconds: remaining)) \(remaining >= 0 ? "left" : "overtime"))")
                    .lineLimit(1)
            } else {
                Text("Current: No active task")
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// 下一活动行："Next: 名称 (X min)"；无下一个时展示 "—"。
    private var nextRow: some View {
        let next = appState.viewModel.plan.activities.first {
            $0.status == .pending
        }

        return Group {
            if let next {
                Text("Next: \(next.name) (\(next.optLen) min)")
                    .lineLimit(1)
            } else {
                Text("Next: —")
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// "Begin Next Activity ⌘⌥B"：调用 viewModel.beginNext()。
    private func onBeginNext() {
        appState.viewModel.beginNext()
    }

    /// "Complete Current ⌘⌥T"：调用 viewModel.terminateCurrent()。
    private func onTerminate() {
        appState.viewModel.terminateCurrent()
    }

    /// "Skip Current"：调用 viewModel.skipActivity(activeIndex)。
    private func onSkip() {
        if let index = appState.viewModel.activeActivityIndex {
            appState.viewModel.skipActivity(at: index)
        }
    }

    /// "Open Main Window ⌘⌥Space"：唤起主窗口并聚焦。
    private func onOpenMainWindow() {
        NSApplication.shared.activate(ignoringOtherApps: true)
        if let window = NSApplication.shared.windows.first(where: { $0.isVisible || !$0.isMiniaturized }) {
            window.makeKeyAndOrderFront(nil)
        }
    }

    /// "Export to Obsidian e"。
    private func onExport() {
        appState.viewModel.exportToObsidian()
    }

    /// "Preferences..."：打开独立的 Preferences 窗口。
    private func onOpenPreferences() {
        NSApplication.shared.activate(ignoringOtherApps: true)
        openWindow(id: "preferences")
    }

    /// "Quit SM Plan ⌘Q"：NSApplication.shared.terminate。
    private func onQuit() {
        NSApplication.shared.terminate(nil)
    }

    /// 计算当前 active 的剩余秒数（基于 appState.clock 每秒刷新）。
    private func remainingSeconds(for activity: Activity) -> Int {
        guard let start = activity.actualStart ?? TimeUtils.date(onDay: appState.viewModel.plan.date, minutes: activity.optStart) else {
            return 0
        }

        let end = start.addingTimeInterval(TimeInterval(activity.optLen * 60))
        return Int(end.timeIntervalSince(appState.clock))
    }

    private func format(seconds: Int) -> String {
        let absolute = abs(seconds)
        let minutes = absolute / 60
        let remainder = absolute % 60
        let prefix = seconds < 0 ? "-" : ""
        return "\(prefix)\(String(format: "%02d:%02d", minutes, remainder))"
    }
}

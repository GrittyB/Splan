// SMPlanApp.swift — @main 入口，装配 WindowGroup + MenuBarExtra 和所有依赖（SPEC §3.3）
import SwiftUI
import AppKit

@main
struct SMPlanApp: App {

    /// 应用全局状态（ViewModel + clock）；构造时完成依赖注入。
    @State private var appState: AppState = Self.makeInitialState()
    @State private var hotKeys = HotKeyService()
    @State private var didConfigureGlobalServices = false

    /// 工厂方法：加载今日 DayPlan → 构造 PlanViewModel → 包进 AppState。
    private static func makeInitialState() -> AppState {
        let storage = JSONStorage()
        let notifications = NotificationService()
        let date = TimeUtils.todayString()
        let plan = (try? storage.load(date: date)) ?? DayPlan(date: date, dayStart: 630, dayEnd: 1440)
        let viewModel = PlanViewModel(plan: plan, storage: storage, notifications: notifications)
        Task {
            await notifications.requestAuthorization()
        }
        return AppState(viewModel: viewModel)
    }

    var body: some Scene {
        /// 主窗口场景：初始 900x600，最小 700x400，⌘W 隐藏但不退出。
        WindowGroup("SM Plan") {
            MainWindow()
                .environment(appState)
                .task {
                    configureGlobalServicesIfNeeded()
                }
        }
        .defaultSize(width: 900, height: 600)
        .windowResizability(.contentMinSize)

        /// Preferences 独立窗口（可调大小，默认 720x560，最小 600x460）。
        Window("Preferences", id: "preferences") {
            PreferencesView()
                .environment(appState)
        }
        .defaultSize(width: 720, height: 560)
        .defaultPosition(.center)
        .windowResizability(.contentMinSize)
        .commandsRemoved()

        /// 菜单栏常驻：图标 calendar.badge.clock + 当前活动倒计时。
        MenuBarExtra {
            MenuBarContent()
                .environment(appState)
        } label: {
            MenuBarLabel()
                .environment(appState)
        }
        .menuBarExtraStyle(.window)
    }

    @MainActor
    private func configureGlobalServicesIfNeeded() {
        guard !didConfigureGlobalServices else {
            return
        }

        didConfigureGlobalServices = true
        hotKeys.register(
            viewModel: appState.viewModel,
            openWindow: {
                activateMainWindow()
            }
        )
    }
}

/// 菜单栏上实际渲染的文本+图标（"▶ 活动名 | 45:23" 或 "📋 SM Plan — idle"）。
struct MenuBarLabel: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        let plan = appState.viewModel.plan

        Group {
            if let index = plan.activeIndex,
               plan.activities.indices.contains(index) {
                let activity = plan.activities[index]
                let remaining = remainingSeconds(for: activity)
                Label {
                    Text("\(activity.name) | \(formatSeconds(remaining))")
                        .lineLimit(1)
                } icon: {
                    Image(systemName: "play.fill")
                }
                .foregroundStyle(remaining < -300 ? Color.red : Color.primary)
            } else if !plan.activities.isEmpty,
                      plan.activities.allSatisfy({ $0.status == .done || $0.status == .skipped }) {
                Label("Day complete", systemImage: "checkmark.circle.fill")
            } else {
                Label("SM Plan — idle", systemImage: "calendar.badge.clock")
            }
        }
    }

    private func remainingSeconds(for activity: Activity) -> Int {
        guard let start = activity.actualStart ?? TimeUtils.date(onDay: appState.viewModel.plan.date, minutes: activity.optStart) else {
            return 0
        }

        let end = start.addingTimeInterval(TimeInterval(activity.optLen * 60))
        return Int(end.timeIntervalSince(appState.clock))
    }

    private func formatSeconds(_ seconds: Int) -> String {
        let absolute = abs(seconds)
        let minutes = absolute / 60
        let remainder = absolute % 60
        let prefix = seconds < 0 ? "-" : ""
        return "\(prefix)\(String(format: "%02d:%02d", minutes, remainder))"
    }
}

@MainActor
private func activateMainWindow() {
    NSApplication.shared.activate(ignoringOtherApps: true)
    if let window = NSApplication.shared.windows.first(where: { $0.isVisible || !$0.isMiniaturized }) {
        window.makeKeyAndOrderFront(nil)
    }
}

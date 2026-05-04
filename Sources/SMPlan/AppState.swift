// AppState.swift — 应用级 @Observable 状态中心（SPEC §8.3）
import Foundation
import Observation

/// 全局状态：挂载 PlanViewModel + 秒级时钟，菜单栏倒计时和通知调度都依赖它。
@MainActor
@Observable
final class AppState {

    /// 主 ViewModel；持有当前 DayPlan 与所有业务操作。
    let viewModel: PlanViewModel

    /// 每秒刷新的时钟，驱动菜单栏文字与倒计时 UI。
    var clock: Date = Date()

    /// 主窗口是否可见（用于 ⌘⌥Space 切换行为）。
    var isMainWindowVisible: Bool = false

    /// 批量添加（Bulk Add）弹窗是否展示。
    var showingBulkAdd: Bool = false

    @ObservationIgnored
    private var clockTimer: Timer?

    /// 初始化时注入 ViewModel；clockTimer 需显式 start/stop。
    init(viewModel: PlanViewModel) {
        self.viewModel = viewModel
        startClock()
    }

    /// 启动 Timer.publish(every: 1)，每秒把 now 写入 clock 触发 UI 刷新。
    func startClock() {
        guard clockTimer == nil else {
            return
        }

        clockTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.clock = Date()
            }
        }
        if let clockTimer {
            RunLoop.main.add(clockTimer, forMode: .common)
        }
    }

    /// 停止时钟（App 进入后台或退出时调用）。
    func stopClock() {
        clockTimer?.invalidate()
        clockTimer = nil
    }
}

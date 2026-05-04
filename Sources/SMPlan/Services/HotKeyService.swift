// HotKeyService.swift — 全局热键注册（SPEC §10，基于 soffes/HotKey 库）
import Foundation
import AppKit
import HotKey

/// 封装 ⌘⌥B / ⌘⌥T / ⌘⌥Space / ⌘⌥S 四个系统级热键的注册与回调。
@MainActor
final class HotKeyService {

    /// 已注册的 HotKey 实例，持有以防被 ARC 释放；App 退出时数组销毁自动注销。
    private var hotKeys: [Binding: HotKey] = [:]

    /// 注册全部默认热键；viewModel 提供业务回调，openWindow 打开主窗口。
    func register(
        viewModel: PlanViewModel,
        openWindow: @escaping () -> Void
    ) {
        unregisterAll()

        hotKeys[.beginNext] = HotKey(key: .b, modifiers: [.command, .option]) {
            viewModel.beginNext()
        }
        hotKeys[.terminateCurrent] = HotKey(key: .t, modifiers: [.command, .option]) {
            viewModel.terminateCurrent()
        }
        hotKeys[.showMainWindow] = HotKey(key: .space, modifiers: [.command, .option]) {
            openWindow()
        }
        hotKeys[.editToday] = HotKey(key: .s, modifiers: [.command, .option]) {
            openWindow()
            viewModel.editTodayPlan()
        }
    }

    /// 解除所有热键绑定（偏好关闭或 App 退出时调用）。
    func unregisterAll() {
        hotKeys.removeAll()
    }

    /// 根据 AppStorage 偏好按键位启用/禁用单个热键（预留给偏好面板）。
    func setEnabled(_ enabled: Bool, for binding: Binding) {
        hotKeys[binding]?.isPaused = !enabled
    }

    /// 支持的热键标识，对应四个默认绑定。
    enum Binding: String {
        case beginNext
        case terminateCurrent
        case showMainWindow
        case editToday
    }
}

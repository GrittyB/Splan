// ActionToolbar.swift — 主窗口顶部的操作按钮栏（对应 SPEC §7.5 键位的可视入口）
import SwiftUI

/// 把所有常用操作暴露成带图标的按钮，避免用户只能依赖键盘快捷键。
struct ActionToolbar: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow
    @Bindable private var templateStore: TemplateStore = .shared
    @Bindable private var dayTemplateStore: DayTemplateStore = .shared

    var body: some View {
        HStack(spacing: 8) {
            // 添加 / 删除 / 编辑：与所选行强相关
            toolbarButton(label: "Add", systemImage: "plus", shortcut: "A") {
                appState.viewModel.startAddingActivity()
            }

            toolbarButton(label: "Edit", systemImage: "pencil", shortcut: "↵", enabled: hasSelection) {
                if let index = appState.viewModel.selectedIndex {
                    appState.viewModel.startEditing(at: index)
                }
            }

            toolbarButton(label: "Bulk", systemImage: "list.bullet.rectangle", shortcut: "⌘⇧A") {
                appState.showingBulkAdd = true
            }

            templatesMenu

            toolbarButton(label: "Dup", systemImage: "doc.on.doc", shortcut: "⌘D", enabled: hasSelection) {
                if let index = appState.viewModel.selectedIndex {
                    appState.viewModel.duplicateActivity(at: index)
                }
            }

            toolbarButton(label: "Delete", systemImage: "trash", shortcut: "D", enabled: hasSelection) {
                if let index = appState.viewModel.selectedIndex {
                    appState.viewModel.deleteActivity(at: index)
                }
            }

            Divider().frame(height: 22)

            // 执行：Begin / Terminate / Skip
            toolbarButton(label: "Begin", systemImage: "play.fill", shortcut: "B", tint: .green, enabled: canBegin) {
                if let index = appState.viewModel.selectedIndex {
                    appState.viewModel.beginActivity(at: index)
                } else {
                    appState.viewModel.beginNext()
                }
            }

            toolbarButton(label: "Terminate", systemImage: "stop.fill", shortcut: "T", tint: .orange, enabled: canTerminate) {
                appState.viewModel.terminateCurrent()
            }

            toolbarButton(label: "Skip", systemImage: "forward.end.fill", shortcut: "X", enabled: canSkip) {
                if let index = appState.viewModel.selectedIndex {
                    appState.viewModel.skipActivity(at: index)
                }
            }

            Divider().frame(height: 22)

            // 类型切换：Fix / Rigid
            toolbarButton(label: "Fix", systemImage: "lock", shortcut: "F", enabled: hasSelection) {
                if let index = appState.viewModel.selectedIndex {
                    let fixedStart = appState.viewModel.plan.activities[index].fixedStart
                        ?? appState.viewModel.plan.activities[index].optStart
                    appState.viewModel.toggleFixed(at: index, fixedStart: fixedStart)
                }
            }

            toolbarButton(label: "Rigid", systemImage: "ruler", shortcut: "R", enabled: hasSelection) {
                if let index = appState.viewModel.selectedIndex {
                    appState.viewModel.toggleRigid(at: index)
                }
            }

            // 拆分 / 合并
            toolbarButton(label: "Split", systemImage: "scissors", shortcut: "S", enabled: hasSelection) {
                if let index = appState.viewModel.selectedIndex {
                    let activity = appState.viewModel.plan.activities[index]
                    appState.viewModel.splitActivity(at: index, splitMinutes: max(1, activity.length / 2))
                }
            }

            toolbarButton(label: "Merge", systemImage: "arrow.triangle.merge", shortcut: "M", enabled: canMerge) {
                if let index = appState.viewModel.selectedIndex {
                    appState.viewModel.mergeWithNext(at: index)
                }
            }

            Spacer(minLength: 12)

            // 导出
            toolbarButton(label: "Export", systemImage: "square.and.arrow.up", shortcut: "E", tint: .accentColor) {
                appState.viewModel.exportToObsidian()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    /// Templates 菜单：活动模板一键添加 + 日模板追加/替换 + 管理入口。
    private var templatesMenu: some View {
        Menu {
            if templateStore.templates.isEmpty {
                Text("没有活动模板")
            } else {
                Section("活动模板") {
                    ForEach(templateStore.templates) { template in
                        Button {
                            appState.viewModel.addActivity(template.makeActivity())
                        } label: {
                            Label("\(template.name)  ·  \(template.length)m", systemImage: template.icon)
                        }
                    }
                }
            }

            if !dayTemplateStore.templates.isEmpty {
                Section("日模板") {
                    ForEach(dayTemplateStore.templates) { dayTemplate in
                        Menu {
                            Button("追加到当前一天") {
                                appState.viewModel.applyDayTemplate(dayTemplate, replacing: false)
                            }
                            Button("替换当前一天") {
                                appState.viewModel.applyDayTemplate(dayTemplate, replacing: true)
                            }
                        } label: {
                            Label(
                                "\(dayTemplate.name)  ·  \(dayTemplate.items.count) 项 · \(dayTemplate.totalMinutes)m",
                                systemImage: "calendar"
                            )
                        }
                    }
                }
            }

            Divider()

            Button {
                openWindow(id: "preferences")
            } label: {
                Label("管理模板…", systemImage: "gearshape")
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "square.on.square")
                Text("Templates")
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .fixedSize()
        .help("从模板快速添加活动或套用整日计划")
    }

    /// 统一的工具栏按钮样式：图标 + 文字 + 快捷键提示 + 可禁用 + 可着色。
    @ViewBuilder
    private func toolbarButton(
        label: String,
        systemImage: String,
        shortcut: String? = nil,
        tint: Color? = nil,
        enabled: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: systemImage)
                Text(label)
                if let shortcut {
                    Text("[\(shortcut)]")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .buttonStyle(.bordered)
        .tint(tint ?? .primary)
        .disabled(!enabled)
    }

    // MARK: - 按钮启用条件

    private var hasSelection: Bool {
        appState.viewModel.selectedIndex != nil
    }

    private var canBegin: Bool {
        if let index = appState.viewModel.selectedIndex,
           appState.viewModel.plan.activities.indices.contains(index) {
            return appState.viewModel.plan.activities[index].status == .pending
                && appState.viewModel.activeActivityIndex == nil
        }
        return appState.viewModel.activeActivityIndex == nil
            && appState.viewModel.plan.activities.contains(where: { $0.status == .pending })
    }

    private var canTerminate: Bool {
        appState.viewModel.activeActivityIndex != nil
    }

    private var canSkip: Bool {
        guard let index = appState.viewModel.selectedIndex,
              appState.viewModel.plan.activities.indices.contains(index) else {
            return false
        }
        let status = appState.viewModel.plan.activities[index].status
        return status == .pending || status == .active
    }

    private var canMerge: Bool {
        guard let index = appState.viewModel.selectedIndex else {
            return false
        }
        return appState.viewModel.plan.activities.indices.contains(index + 1)
    }
}

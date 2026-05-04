// MainWindow.swift — 主窗口容器：Header + Toolbar + Preview + Table/Empty + StatusBar
import SwiftUI

/// 顶层视图：垂直装配 5 块组件 + 键盘快捷键代理 + 编辑/拆分 Sheet。
struct MainWindow: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow

    /// 是否展示 Split 分钟数输入框（`s` 键触发）。
    @State private var splitting: Int?
    @State private var splitMinutesText: String = ""

    var body: some View {
        VStack(spacing: 0) {
            DayHeader()
            Divider()
            ActionToolbar()
            Divider()
            if !appState.viewModel.plan.activities.isEmpty {
                TimelinePreview()
                Divider()
                QuickAddBar()
                Divider()
                TimelineTable()
            } else {
                emptyStateView
            }
            Divider()
            StatusBar()
            keyboardShortcutProxy
        }
        .frame(minWidth: 860, minHeight: 520)
        .sheet(
            isPresented: Binding(
                get: { appState.viewModel.editingDraft != nil },
                set: { isPresented in
                    if !isPresented { appState.viewModel.cancelEditing() }
                }
            )
        ) {
            if let draft = appState.viewModel.editingDraft {
                EditActivitySheet(
                    draft: draft,
                    originalIndex: appState.viewModel.editingIndex,
                    onSave: { activity, index in
                        if let index {
                            appState.viewModel.editActivity(at: index, newValue: activity)
                        } else {
                            appState.viewModel.addActivity(activity)
                        }
                        appState.viewModel.cancelEditing()
                    },
                    onCancel: { appState.viewModel.cancelEditing() }
                )
            }
        }
        .sheet(
            isPresented: Binding(
                get: { splitting != nil },
                set: { isPresented in
                    if !isPresented {
                        splitting = nil
                        splitMinutesText = ""
                    }
                }
            )
        ) {
            splitSheet
        }
        .sheet(
            isPresented: Binding(
                get: { appState.showingBulkAdd },
                set: { appState.showingBulkAdd = $0 }
            )
        ) {
            BulkAddSheet()
        }
        .onAppear { appState.isMainWindowVisible = true }
        .onDisappear { appState.isMainWindowVisible = false }
    }

    /// 没有活动时的提示 + 快捷添加 + 批量添加 + 用户自定义模板。
    private var emptyStateView: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "calendar.badge.plus")
                .font(.system(size: 52))
                .foregroundStyle(Color.accentColor.opacity(0.6))
            VStack(spacing: 4) {
                Text("今天还没有活动")
                    .font(.title3.weight(.semibold))
                Text("从下方选择添加方式，或直接点一下模板")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Button {
                    appState.viewModel.startAddingActivity()
                } label: {
                    Label("Add Activity", systemImage: "plus")
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)

                Button {
                    appState.showingBulkAdd = true
                } label: {
                    Label("Bulk Add", systemImage: "list.bullet.rectangle")
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.bordered)
                .help("批量添加（⌘⇧A）")
            }

            VStack(spacing: 8) {
                HStack {
                    Text("或从模板快速添加")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    Button {
                        openWindow(id: "preferences")
                    } label: {
                        Text("编辑模板 →")
                            .font(.caption2)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                }

                // 自动换行：超过一行时多行排列
                FlowLayout(spacing: 10) {
                    ForEach(TemplateStore.shared.templates) { template in
                        templateChip(template)
                    }
                }
                .frame(maxWidth: 680)
            }
            Spacer()
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 用户自定义模板的 chip：一键添加到列表末尾。
    @ViewBuilder
    private func templateChip(_ template: ActivityTemplate) -> some View {
        Button {
            appState.viewModel.addActivity(template.makeActivity())
        } label: {
            HStack(spacing: 6) {
                Image(systemName: template.icon)
                    .foregroundStyle(template.tint.color)
                VStack(alignment: .leading, spacing: 0) {
                    Text(template.name)
                        .font(.caption.weight(.medium))
                    Text("\(template.length) min")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(template.tint.color.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(template.tint.color.opacity(0.3), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .help("添加「\(template.name)」 \(template.length) 分钟活动")
    }


    /// Split 输入弹窗内容。
    private var splitSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Split Activity")
                .font(.headline)
            HStack {
                Text("Split at")
                    .foregroundStyle(.secondary)
                TextField("Minutes", text: $splitMinutesText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 80)
                Text("min")
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Cancel") {
                    splitting = nil
                    splitMinutesText = ""
                }
                .keyboardShortcut(.cancelAction)
                Button("Split") {
                    if let index = splitting, let minutes = Int(splitMinutesText) {
                        appState.viewModel.splitActivity(at: index, splitMinutes: minutes)
                    }
                    splitting = nil
                    splitMinutesText = ""
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 320)
    }

    /// 0 尺寸隐藏按钮组，承载所有键盘快捷键（SwiftUI 在非菜单场景只能通过 button+shortcut 绑定）。
    private var keyboardShortcutProxy: some View {
        Group {
            Button("Add") { appState.viewModel.startAddingActivity() }
                .keyboardShortcut("a", modifiers: [])
            Button("Delete") {
                if let index = appState.viewModel.selectedIndex {
                    appState.viewModel.deleteActivity(at: index)
                }
            }
            .keyboardShortcut("d", modifiers: [])
            Button("Edit") {
                if let index = appState.viewModel.selectedIndex {
                    appState.viewModel.startEditing(at: index)
                }
            }
            .keyboardShortcut(.return, modifiers: [])
            Button("Begin") {
                if let index = appState.viewModel.selectedIndex {
                    appState.viewModel.beginActivity(at: index)
                }
            }
            .keyboardShortcut("b", modifiers: [])
            Button("Terminate") { appState.viewModel.terminateCurrent() }
                .keyboardShortcut("t", modifiers: [])
            Button("Toggle Fixed") {
                if let index = appState.viewModel.selectedIndex {
                    let fixedStart = appState.viewModel.plan.activities[index].fixedStart
                        ?? appState.viewModel.plan.activities[index].optStart
                    appState.viewModel.toggleFixed(at: index, fixedStart: fixedStart)
                }
            }
            .keyboardShortcut("f", modifiers: [])
            Button("Toggle Rigid") {
                if let index = appState.viewModel.selectedIndex {
                    appState.viewModel.toggleRigid(at: index)
                }
            }
            .keyboardShortcut("r", modifiers: [])
            Button("Split") {
                if let index = appState.viewModel.selectedIndex {
                    splitMinutesText = "\(max(1, appState.viewModel.plan.activities[index].length / 2))"
                    splitting = index
                }
            }
            .keyboardShortcut("s", modifiers: [])
            Button("Merge") {
                if let index = appState.viewModel.selectedIndex {
                    appState.viewModel.mergeWithNext(at: index)
                }
            }
            .keyboardShortcut("m", modifiers: [])
            Button("Skip") {
                if let index = appState.viewModel.selectedIndex {
                    appState.viewModel.skipActivity(at: index)
                }
            }
            .keyboardShortcut("x", modifiers: [])
            Button("Export") { appState.viewModel.exportToObsidian() }
                .keyboardShortcut("e", modifiers: [])
            Button("Undo") { appState.viewModel.undo() }
                .keyboardShortcut("z", modifiers: [.command])
            Button("Redo") { appState.viewModel.redo() }
                .keyboardShortcut("Z", modifiers: [.command, .shift])
            Button("Previous Day") { appState.viewModel.previousDay() }
                .keyboardShortcut("[", modifiers: [])
            Button("Next Day") { appState.viewModel.nextDay() }
                .keyboardShortcut("]", modifiers: [])
            Button("Today") { appState.viewModel.jumpToToday() }
                .keyboardShortcut("0", modifiers: [])
            Button("Preferences") { openWindow(id: "preferences") }
                .keyboardShortcut(",", modifiers: [.command])
            Button("Duplicate") {
                if let index = appState.viewModel.selectedIndex {
                    appState.viewModel.duplicateActivity(at: index)
                }
            }
            .keyboardShortcut("d", modifiers: [.command])
            Button("Move Up") {
                if let index = appState.viewModel.selectedIndex {
                    appState.viewModel.moveActivity(at: index, by: -1)
                }
            }
            .keyboardShortcut(.upArrow, modifiers: [.option])
            Button("Move Down") {
                if let index = appState.viewModel.selectedIndex {
                    appState.viewModel.moveActivity(at: index, by: 1)
                }
            }
            .keyboardShortcut(.downArrow, modifiers: [.option])
            Button("Bulk Add") { appState.showingBulkAdd = true }
                .keyboardShortcut("A", modifiers: [.command, .shift])
        }
        .labelsHidden()
        .frame(width: 0, height: 0)
        .opacity(0)
    }
}

/// 简易的流式布局：按可用宽度从左到右排列子视图，满行换行。用在空状态的模板 chips 上。
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let rows = computeRows(subviews: subviews, maxWidth: maxWidth)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + CGFloat(max(0, rows.count - 1)) * spacing
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width
        let rows = computeRows(subviews: subviews, maxWidth: maxWidth)
        var y = bounds.minY
        for row in rows {
            var x = bounds.minX
            for item in row.items {
                let size = subviews[item.index].sizeThatFits(.unspecified)
                subviews[item.index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var items: [(index: Int, size: CGSize)] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func computeRows(subviews: Subviews, maxWidth: CGFloat) -> [Row] {
        var rows: [Row] = [Row()]
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            let prospective = rows[rows.count - 1].width + (rows[rows.count - 1].items.isEmpty ? 0 : spacing) + size.width
            if prospective > maxWidth, !rows[rows.count - 1].items.isEmpty {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            if !row.items.isEmpty { row.width += spacing }
            row.items.append((index, size))
            row.width += size.width
            row.height = max(row.height, size.height)
            rows[rows.count - 1] = row
        }
        return rows
    }
}

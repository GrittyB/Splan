// TimelineTable.swift — 活动列表表格（SPEC §7.2）
import SwiftUI

/// SwiftUI Table：7 列（# / Flags / Activity / Len / OptLen / Start / Status）+ 多选单选交互。
struct TimelineTable: View {
    @Environment(AppState.self) private var appState

    /// Table 的选中 id（单选，绑定到 ViewModel.selectedIndex 的转换值）。
    @State private var selection: Activity.ID?

    var body: some View {
        Table(appState.viewModel.plan.activities, selection: $selection) {
            TableColumn("#") { activity in
                Text("\(indexFor(activity) + 1)")
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(32)

            TableColumn("Flags") { activity in
                let style = ActivityRowRenderer.rowTextStyle(for: activity.status)
                ActivityRowRenderer.flagsText(activity)
                    .italic(style.italic)
                    .strikethrough(style.strikethrough)
                    .foregroundStyle(style.color)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .background(ActivityRowRenderer.rowBackground(for: activity.status))
            }
            .width(72)

            TableColumn("Activity") { activity in
                let style = ActivityRowRenderer.rowTextStyle(for: activity.status)
                ActivityRowRenderer.nameText(activity)
                    .italic(style.italic)
                    .strikethrough(style.strikethrough)
                    .foregroundStyle(style.color)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        onDoubleClick(activity)
                    }
                    .contextMenu {
                        contextMenu(for: activity)
                    }
                    .background(ActivityRowRenderer.rowBackground(for: activity.status))
            }
            .width(min: 200)

            TableColumn("Len") { activity in
                let style = ActivityRowRenderer.rowTextStyle(for: activity.status)
                ActivityRowRenderer.lengthText(activity)
                    .italic(style.italic)
                    .strikethrough(style.strikethrough)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .background(ActivityRowRenderer.rowBackground(for: activity.status))
            }
            .width(60)

            TableColumn("OptLen") { activity in
                let style = ActivityRowRenderer.rowTextStyle(for: activity.status)
                ActivityRowRenderer.optLenText(activity)
                    .italic(style.italic)
                    .strikethrough(style.strikethrough)
                    .foregroundStyle(activity.optLen == activity.length ? style.color : .yellow)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .background(ActivityRowRenderer.rowBackground(for: activity.status))
            }
            .width(60)

            TableColumn("Start") { activity in
                let style = ActivityRowRenderer.rowTextStyle(for: activity.status)
                ActivityRowRenderer.startText(activity)
                    .italic(style.italic)
                    .strikethrough(style.strikethrough)
                    .foregroundStyle(style.color)
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .center)
                    .background(ActivityRowRenderer.rowBackground(for: activity.status))
            }
            .width(72)

            TableColumn("Status") { activity in
                HStack(spacing: 4) {
                    Image(systemName: ActivityRowRenderer.statusSymbol(activity.status))
                        .foregroundStyle(ActivityRowRenderer.statusColor(activity.status))
                    Text(statusLabel(activity.status))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .background(ActivityRowRenderer.rowBackground(for: activity.status))
            }
            .width(90)
        }
        .onAppear {
            if let index = appState.viewModel.selectedIndex,
               appState.viewModel.plan.activities.indices.contains(index) {
                selection = appState.viewModel.plan.activities[index].id
            }
        }
        .onChange(of: selection) { _, newValue in
            guard let newValue,
                  let index = appState.viewModel.plan.activities.firstIndex(where: { $0.id == newValue }) else {
                appState.viewModel.selectedIndex = nil
                return
            }
            appState.viewModel.selectedIndex = index
        }
        .onChange(of: appState.viewModel.selectedIndex) { _, newValue in
            guard let newValue,
                  appState.viewModel.plan.activities.indices.contains(newValue) else {
                selection = nil
                return
            }
            selection = appState.viewModel.plan.activities[newValue].id
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tableStyle(.inset)
        .overlay(alignment: .bottom) {
            if appState.viewModel.plan.totalOverrun > 0 {
                Rectangle()
                    .fill(Color.red)
                    .frame(height: 1)
            }
        }
    }

    private func indexFor(_ activity: Activity) -> Int {
        appState.viewModel.plan.activities.firstIndex(where: { $0.id == activity.id }) ?? 0
    }

    /// Status 对应的文字标签，配合 symbol 一起显示。
    private func statusLabel(_ status: ActivityStatus) -> String {
        switch status {
        case .pending: return "Pending"
        case .active: return "Active"
        case .done: return "Done"
        case .skipped: return "Skipped"
        }
    }

    /// 双击行回调：打开编辑 Sheet。
    private func onDoubleClick(_ activity: Activity) {
        guard let index = appState.viewModel.plan.activities.firstIndex(where: { $0.id == activity.id }) else {
            return
        }
        appState.viewModel.startEditing(at: index)
    }

    /// 右键上下文菜单：Add/Delete/Split/Merge/Fix/Rigid/Begin/Terminate/Skip 等全部入口。
    private func contextMenu(for activity: Activity) -> some View {
        let index = indexFor(activity)

        return Group {
            Button("Add Activity") {
                appState.viewModel.startAddingActivity()
            }
            Button("Edit") {
                appState.viewModel.startEditing(at: index)
            }
            Button("Duplicate") {
                appState.viewModel.duplicateActivity(at: index)
            }
            Button("Delete") {
                appState.viewModel.deleteActivity(at: index)
            }
            Divider()
            Button("Move Up") {
                appState.viewModel.moveActivity(at: index, by: -1)
            }
            .disabled(index == 0)
            Button("Move Down") {
                appState.viewModel.moveActivity(at: index, by: 1)
            }
            .disabled(index + 1 >= appState.viewModel.plan.activities.count)
            Divider()
            Button("Begin") {
                appState.viewModel.beginActivity(at: index)
            }
            .disabled(activity.status != .pending)
            Button("Terminate") {
                appState.viewModel.terminateCurrent()
            }
            .disabled(activity.status != .active)
            Button("Skip") {
                appState.viewModel.skipActivity(at: index)
            }
            .disabled(activity.status != .pending)
            Divider()
            Button("Toggle Fixed") {
                let fixedStart = activity.fixedStart ?? activity.optStart
                appState.viewModel.toggleFixed(at: index, fixedStart: fixedStart)
            }
            Button("Toggle Rigid") {
                appState.viewModel.toggleRigid(at: index)
            }
            Button("Split") {
                appState.viewModel.splitActivity(at: index, splitMinutes: max(1, activity.length / 2))
            }
            .disabled(activity.length <= 1)
            Button("Merge With Next") {
                appState.viewModel.mergeWithNext(at: index)
            }
            .disabled(index + 1 >= appState.viewModel.plan.activities.count)
        }
    }
}

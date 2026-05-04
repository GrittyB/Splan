// PreferencesView.swift — 偏好设置：Sounds + Templates + Day Templates 三个 Tab
import SwiftUI

/// 偏好设置面板：独立 Window 渲染，通过 dismissWindow 关闭。
struct PreferencesView: View {
    @Environment(\.dismissWindow) private var dismissWindow

    @State private var selectedTab: Tab = .sounds

    enum Tab: String, Hashable, CaseIterable {
        case sounds = "Sounds"
        case templates = "Templates"
        case dayTemplates = "Day Templates"
    }

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $selectedTab) {
                SoundPreferencesTab()
                    .tabItem { Label("Sounds", systemImage: "speaker.wave.2.fill") }
                    .tag(Tab.sounds)

                TemplateManagerTab()
                    .tabItem { Label("Templates", systemImage: "square.on.square") }
                    .tag(Tab.templates)

                DayTemplateManagerTab()
                    .tabItem { Label("Day Templates", systemImage: "calendar.badge.clock") }
                    .tag(Tab.dayTemplates)
            }
            .padding(20)

            Divider()

            HStack {
                Spacer()
                Button("Done") { dismissWindow(id: "preferences") }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(minWidth: 600, idealWidth: 720, minHeight: 460, idealHeight: 560)
    }
}

// MARK: - Sounds Tab

/// 通知声音设置：总开关 + 5 类事件逐一选择。
private struct SoundPreferencesTab: View {
    @Bindable var preferences: SoundPreferences = .shared

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Toggle(isOn: $preferences.soundsEnabled) {
                    Text("启用通知声音")
                        .font(.body)
                }
                Spacer()
                Text(preferences.soundsEnabled ? "按下方设置播放" : "全部静音")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            VStack(spacing: 10) {
                soundRow(for: .endingSoon, label: "活动即将结束", hint: "剩 5 分钟时提醒")
                soundRow(for: .fixedStartingSoon, label: "Fixed 活动前", hint: "开始前 2 分钟")
                soundRow(for: .overtime, label: "活动超时", hint: "超出计划 10 分钟")
                soundRow(for: .lateStart, label: "迟到警告", hint: "Begin 时延迟 > 15 分钟")
                soundRow(for: .dayComplete, label: "日程完成", hint: "全部活动结束")
            }
            .opacity(preferences.soundsEnabled ? 1.0 : 0.4)
            .disabled(!preferences.soundsEnabled)

            Spacer()

            Text("声音来自 /System/Library/Sounds/")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func soundRow(for event: NotificationService.Event, label: String, hint: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 160, alignment: .leading)

            Picker("", selection: binding(for: event)) {
                ForEach(SoundLibrary.allOptions) { option in
                    Text(option.displayName).tag(option)
                }
            }
            .labelsHidden()
            .frame(maxWidth: .infinity)

            Button {
                preferences.option(for: event).playPreview()
            } label: {
                Image(systemName: "play.circle")
            }
            .buttonStyle(.borderless)
            .help("试听")
            .disabled({
                if case .silent = preferences.option(for: event) { return true }
                return false
            }())
        }
    }

    private func binding(for event: NotificationService.Event) -> Binding<SoundOption> {
        Binding(
            get: { preferences.option(for: event) },
            set: { preferences.setOption($0, for: event) }
        )
    }
}

// MARK: - Templates Tab

/// 模板管理：左侧列表（可选中/删除/重排），右侧编辑器。
private struct TemplateManagerTab: View {
    @Bindable var store: TemplateStore = .shared
    @State private var selectedID: UUID?

    var body: some View {
        HStack(spacing: 12) {
            leftList
            Divider()
            rightEditor
        }
    }

    /// 左侧:模板列表 + 工具按钮.
    private var leftList: some View {
        VStack(spacing: 0) {
            List(selection: $selectedID) {
                ForEach(store.templates) { template in
                    HStack(spacing: 8) {
                        Image(systemName: template.icon)
                            .foregroundStyle(template.tint.color)
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(template.name)
                                .font(.body.weight(.medium))
                            Text("\(template.length)m · \(typeLabel(template.type))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tag(template.id)
                }
                .onMove { store.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.bordered)
            .frame(width: 240)

            HStack(spacing: 4) {
                Button {
                    let new = ActivityTemplate(name: "New Template", length: 30)
                    store.add(new)
                    selectedID = new.id
                } label: {
                    Image(systemName: "plus")
                }
                .help("添加模板")

                Button {
                    guard let id = selectedID,
                          let template = store.templates.first(where: { $0.id == id }) else { return }
                    store.delete(template)
                    selectedID = store.templates.first?.id
                } label: {
                    Image(systemName: "minus")
                }
                .disabled(selectedID == nil)
                .help("删除选中的模板")

                Spacer()

                Button {
                    store.resetToDefaults()
                    selectedID = store.templates.first?.id
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .help("重置为默认模板")
            }
            .buttonStyle(.borderless)
            .padding(6)
            .background(Color.secondary.opacity(0.06))
        }
        .frame(width: 240)
    }

    /// 右侧编辑器:把选中模板的字段双向绑定到 store.
    @ViewBuilder
    private var rightEditor: some View {
        if let id = selectedID,
           let index = store.templates.firstIndex(where: { $0.id == id }) {
            editor(for: index)
        } else {
            VStack {
                Spacer()
                Image(systemName: "square.on.square")
                    .font(.system(size: 40))
                    .foregroundStyle(.secondary)
                Text("选中左侧模板进行编辑")
                    .font(.body)
                    .foregroundStyle(.secondary)
                Text("或点击 + 添加新模板")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Spacer()
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func editor(for index: Int) -> some View {
        let template = store.templates[index]

        VStack(alignment: .leading, spacing: 14) {
            // Name
            HStack(spacing: 12) {
                Text("Name")
                    .frame(width: 80, alignment: .trailing)
                    .foregroundStyle(.secondary)
                TextField("", text: Binding(
                    get: { template.name },
                    set: { newValue in
                        var updated = template
                        updated.name = newValue
                        store.update(updated)
                    }
                ))
                .textFieldStyle(.roundedBorder)
            }

            // Length
            HStack(spacing: 12) {
                Text("Length")
                    .frame(width: 80, alignment: .trailing)
                    .foregroundStyle(.secondary)
                Stepper(value: Binding(
                    get: { template.length },
                    set: { newValue in
                        var updated = template
                        updated.length = max(1, newValue)
                        store.update(updated)
                    }
                ), in: 1...600, step: 5) {
                    Text("\(template.length) min")
                        .monospacedDigit()
                }
                .frame(width: 160)
                Spacer()
            }

            // Type
            HStack(spacing: 12) {
                Text("Type")
                    .frame(width: 80, alignment: .trailing)
                    .foregroundStyle(.secondary)
                Picker("", selection: Binding(
                    get: { template.type },
                    set: { newValue in
                        var updated = template
                        updated.type = newValue
                        if !newValue.hasFixedStart { updated.fixedStart = nil }
                        store.update(updated)
                    }
                )) {
                    Text("Flex").tag(ActivityType.flexible)
                    Text("Fix").tag(ActivityType.fixed)
                    Text("Rigid").tag(ActivityType.rigid)
                    Text("F+R").tag(ActivityType.fixedRigid)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 260)
                Spacer()
            }

            // Fixed start
            if template.type.hasFixedStart {
                HStack(spacing: 12) {
                    Text("Fixed Start")
                        .frame(width: 80, alignment: .trailing)
                        .foregroundStyle(.secondary)
                    TextField("HH:MM", text: Binding(
                        get: { template.fixedStart.map(TimeUtils.formatTime) ?? "" },
                        set: { newValue in
                            var updated = template
                            updated.fixedStart = TimeUtils.parseHHMM(newValue)
                            store.update(updated)
                        }
                    ))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 90)
                    .monospacedDigit()
                    Spacer()
                }
            }

            // Weight
            HStack(spacing: 12) {
                Text("Weight")
                    .frame(width: 80, alignment: .trailing)
                    .foregroundStyle(.secondary)
                Stepper(value: Binding(
                    get: { template.weight },
                    set: { newValue in
                        var updated = template
                        updated.weight = max(0.1, newValue)
                        store.update(updated)
                    }
                ), in: 0.1...10.0, step: 0.1) {
                    Text(String(format: "%.1f", template.weight))
                        .monospacedDigit()
                }
                .frame(width: 160)
                Spacer()
            }

            // Icon picker
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 12) {
                    Text("Icon")
                        .frame(width: 80, alignment: .trailing)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                iconGrid(selected: template.icon) { newIcon in
                    var updated = template
                    updated.icon = newIcon
                    store.update(updated)
                }
            }

            // Tint picker
            HStack(spacing: 12) {
                Text("Tint")
                    .frame(width: 80, alignment: .trailing)
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    ForEach(TemplateTint.allCases) { tint in
                        Button {
                            var updated = template
                            updated.tint = tint
                            store.update(updated)
                        } label: {
                            Circle()
                                .fill(tint.color)
                                .frame(width: 22, height: 22)
                                .overlay(
                                    Circle()
                                        .stroke(Color.primary, lineWidth: template.tint == tint ? 2 : 0)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(tint.displayName)
                    }
                }
                Spacer()
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func iconGrid(selected: String, onPick: @escaping (String) -> Void) -> some View {
        let columns = Array(repeating: GridItem(.fixed(36), spacing: 6), count: 5)
        LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
            ForEach(TemplateIconLibrary.options, id: \.self) { icon in
                Button {
                    onPick(icon)
                } label: {
                    Image(systemName: icon)
                        .font(.system(size: 16))
                        .frame(width: 32, height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(selected == icon ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.08))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(selected == icon ? Color.accentColor : .clear, lineWidth: 1.5)
                        )
                        .foregroundStyle(selected == icon ? Color.accentColor : Color.primary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func typeLabel(_ type: ActivityType) -> String {
        switch type {
        case .flexible: return "Flex"
        case .fixed: return "Fix"
        case .rigid: return "Rigid"
        case .fixedRigid: return "F+R"
        }
    }
}

// MARK: - Day Templates Tab

/// 日模板管理：左列列表 + 右列查看该日模板的活动条目；顶栏可"快照当前一天"。
private struct DayTemplateManagerTab: View {
    @Environment(AppState.self) private var appState
    @Bindable var store: DayTemplateStore = .shared

    @State private var selectedID: UUID?
    @State private var showingSaveSheet: Bool = false
    @State private var newTemplateName: String = ""

    var body: some View {
        VStack(spacing: 10) {
            headerBar

            HStack(spacing: 12) {
                leftList
                Divider()
                rightDetail
            }
        }
        .sheet(isPresented: $showingSaveSheet) {
            saveSheet
        }
    }

    /// 顶部：快照当前一天为新模板。
    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("日模板")
                    .font(.body.weight(.semibold))
                Text("把整天的活动打包为模板，之后一键套用到空白的一天")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                newTemplateName = "Day Template \(store.templates.count + 1)"
                showingSaveSheet = true
            } label: {
                Label("把今天存为模板", systemImage: "square.and.arrow.down")
            }
            .disabled(appState.viewModel.plan.activities.isEmpty)
            .help(appState.viewModel.plan.activities.isEmpty ? "当前一天没有活动" : "快照当前 \(appState.viewModel.plan.activities.count) 个活动")
        }
    }

    /// 左列：日模板列表。
    private var leftList: some View {
        VStack(spacing: 0) {
            if store.templates.isEmpty {
                VStack(spacing: 6) {
                    Spacer()
                    Image(systemName: "tray")
                        .font(.system(size: 28))
                        .foregroundStyle(.secondary)
                    Text("尚无日模板")
                        .font(.body)
                        .foregroundStyle(.secondary)
                    Text("点击右上角按钮保存当前一天")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                    Spacer()
                }
                .frame(width: 240)
            } else {
                List(selection: $selectedID) {
                    ForEach(store.templates) { template in
                        HStack(spacing: 8) {
                            Image(systemName: "calendar")
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(template.name)
                                    .font(.body.weight(.medium))
                                Text("\(template.items.count) 项 · \(template.totalMinutes)m")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .tag(template.id)
                    }
                    .onMove { store.move(fromOffsets: $0, toOffset: $1) }
                }
                .listStyle(.bordered)
                .frame(width: 240)
            }

            HStack(spacing: 4) {
                Button {
                    guard let id = selectedID,
                          let template = store.templates.first(where: { $0.id == id }) else { return }
                    store.delete(template)
                    selectedID = store.templates.first?.id
                } label: {
                    Image(systemName: "minus")
                }
                .disabled(selectedID == nil)
                .help("删除选中的日模板")

                Spacer()
            }
            .buttonStyle(.borderless)
            .padding(6)
            .background(Color.secondary.opacity(0.06))
        }
        .frame(width: 240)
    }

    /// 右列：选中模板的详细信息 + 名称编辑 + 套用按钮。
    @ViewBuilder
    private var rightDetail: some View {
        if let id = selectedID,
           let index = store.templates.firstIndex(where: { $0.id == id }) {
            detail(for: index)
        } else {
            VStack {
                Spacer()
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 40))
                    .foregroundStyle(.secondary)
                Text("选中左侧模板查看详情")
                    .font(.body)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func detail(for index: Int) -> some View {
        let template = store.templates[index]

        VStack(alignment: .leading, spacing: 12) {
            // Name
            HStack(spacing: 12) {
                Text("名称")
                    .frame(width: 70, alignment: .trailing)
                    .foregroundStyle(.secondary)
                TextField("", text: Binding(
                    get: { template.name },
                    set: { newValue in
                        var updated = template
                        updated.name = newValue
                        store.update(updated)
                    }
                ))
                .textFieldStyle(.roundedBorder)
            }

            // Day range
            HStack(spacing: 12) {
                Text("起止")
                    .frame(width: 70, alignment: .trailing)
                    .foregroundStyle(.secondary)
                if let start = template.dayStart, let end = template.dayEnd {
                    Text("\(TimeUtils.formatTime(start)) → \(TimeUtils.formatTime(end))")
                        .monospacedDigit()
                } else {
                    Text("未指定（使用当前计划的起止）")
                        .foregroundStyle(.tertiary)
                }
                Spacer()
            }

            // Item count summary
            HStack(spacing: 12) {
                Text("合计")
                    .frame(width: 70, alignment: .trailing)
                    .foregroundStyle(.secondary)
                Text("\(template.items.count) 个活动 · \(template.totalMinutes) 分钟")
                Spacer()
            }

            Divider()

            // Items
            Text("活动列表")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(template.items.enumerated()), id: \.offset) { offset, item in
                        HStack(spacing: 8) {
                            Text("\(offset + 1).")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.tertiary)
                                .frame(width: 24, alignment: .trailing)
                            Image(systemName: item.icon)
                                .foregroundStyle(item.tint.color)
                                .frame(width: 18)
                            Text(item.name)
                                .font(.caption.weight(.medium))
                            Text("\(item.length)m")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                            if item.type != .flexible {
                                Text(typeLabel(item.type))
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 4)
                                    .background(
                                        RoundedRectangle(cornerRadius: 3)
                                            .fill(Color.accentColor.opacity(0.15))
                                    )
                            }
                            if let start = item.fixedStart {
                                Text(TimeUtils.formatTime(start))
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 2)
                        .padding(.horizontal, 4)
                    }
                }
            }
            .frame(maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.secondary.opacity(0.05))
            )

            Divider()

            // Apply buttons
            HStack {
                Button {
                    appState.viewModel.applyDayTemplate(template, replacing: false)
                } label: {
                    Label("追加到当前一天", systemImage: "plus.circle")
                }
                Button {
                    appState.viewModel.applyDayTemplate(template, replacing: true)
                } label: {
                    Label("替换当前一天", systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(.borderedProminent)
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    /// "把今天存为模板" 的命名弹窗。
    private var saveSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("保存今天为日模板")
                .font(.headline)
            Text("当前一天包含 \(appState.viewModel.plan.activities.count) 个活动，合计 \(appState.viewModel.plan.totalPlannedMinutes) 分钟。")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Text("名称")
                    .foregroundStyle(.secondary)
                TextField("", text: $newTemplateName)
                    .textFieldStyle(.roundedBorder)
            }
            HStack {
                Spacer()
                Button("Cancel") {
                    showingSaveSheet = false
                }
                .keyboardShortcut(.cancelAction)
                Button("Save") {
                    let trimmed = newTemplateName.trimmingCharacters(in: .whitespaces)
                    guard !trimmed.isEmpty else { return }
                    let snapshot = appState.viewModel.snapshotDayAsTemplate(name: trimmed)
                    store.add(snapshot)
                    selectedID = snapshot.id
                    showingSaveSheet = false
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(newTemplateName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 360)
    }

    private func typeLabel(_ type: ActivityType) -> String {
        switch type {
        case .flexible: return "Flex"
        case .fixed: return "Fix"
        case .rigid: return "Rigid"
        case .fixedRigid: return "F+R"
        }
    }
}

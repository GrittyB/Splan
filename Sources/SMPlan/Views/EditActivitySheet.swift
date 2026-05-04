// EditActivitySheet.swift — 添加/编辑活动弹窗（SPEC §7.4）
import SwiftUI

/// 固定宽度的编辑面板：标题 + 字段网格（标签-控件对齐）+ 按钮；避免 Form 在窄宽度下压缩 label。
struct EditActivitySheet: View {
    @State var draft: Activity
    let originalIndex: Int?
    var onSave: (Activity, Int?) -> Void
    var onCancel: () -> Void

    /// Length 用独立字符串 binding，避免 format:.number 下用户清空时报错或跳回 0。
    @State private var lengthText: String = ""
    @State private var fixedStartText: String = ""
    @State private var weightText: String = ""

    private let labelColumnWidth: CGFloat = 90

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(originalIndex == nil ? "Add Activity" : "Edit Activity")
                .font(.title3.bold())

            // MARK: Name
            labeledField("Name") {
                TextField("e.g. 写代码", text: $draft.name)
                    .textFieldStyle(.roundedBorder)
            }

            // MARK: Length
            labeledField("Length (min)") {
                TextField("30", text: $lengthText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 90)
                    .onChange(of: lengthText) { _, newValue in
                        draft.length = Int(newValue) ?? 0
                    }
                Text("min")
                    .foregroundStyle(.secondary)
                Spacer()
            }

            // MARK: Type
            labeledField("Type") {
                HStack(spacing: 8) {
                    typeChip(.flexible, icon: "wind", label: "Flex", hint: "可伸缩")
                    typeChip(.fixed, icon: "lock.fill", label: "Fix", hint: "锁开始")
                    typeChip(.rigid, icon: "ruler.fill", label: "Rigid", hint: "锁时长")
                    typeChip(.fixedRigid, icon: "lock.rectangle.on.rectangle.fill", label: "F+R", hint: "全锁定")
                }
            }

            // MARK: Fixed Start
            labeledField("Fixed Start") {
                TextField("HH:MM", text: $fixedStartText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 90)
                    .disabled(!draft.type.hasFixedStart)
                    .onChange(of: fixedStartText) { _, newValue in
                        draft.fixedStart = TimeUtils.parseHHMM(newValue)
                    }
                if !draft.type.hasFixedStart {
                    Text("（仅 F / F+R 启用）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            // MARK: Weight
            labeledField("Weight") {
                TextField("1.0", text: $weightText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 70)
                    .onChange(of: weightText) { _, newValue in
                        if let v = Double(newValue) {
                            draft.weight = max(0.1, v)
                        }
                    }
                Stepper("", value: $draft.weight, in: 0.1...10, step: 0.1)
                    .labelsHidden()
                    .onChange(of: draft.weight) { _, newValue in
                        weightText = String(format: "%.1f", newValue)
                    }
                Text("数值越大越不容易被压缩")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }

            Divider()

            // MARK: Buttons
            HStack {
                if !validate() {
                    Text(validationHint())
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                Spacer()
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Save", action: onCommit)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(!validate())
            }
        }
        .padding(24)
        .frame(minWidth: 460, idealWidth: 480, minHeight: 380)
        .onAppear {
            lengthText = String(draft.length)
            fixedStartText = draft.fixedStart.map(TimeUtils.formatTime) ?? ""
            weightText = String(format: "%.1f", draft.weight)
        }
        .onChange(of: draft.type) { _, newValue in
            onTypeChanged(newValue)
        }
    }

    /// "标签: [控件...]" 统一一行布局；标签列固定宽度，右侧自由伸展。
    @ViewBuilder
    private func labeledField<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text(label)
                .frame(width: labelColumnWidth, alignment: .trailing)
                .foregroundStyle(.secondary)
            content()
        }
    }

    /// Type 选择器里的一个图标按钮：选中态描边 + 加色。
    @ViewBuilder
    private func typeChip(_ type: ActivityType, icon: String, label: String, hint: String) -> some View {
        let selected = draft.type == type
        Button {
            draft.type = type
        } label: {
            VStack(spacing: 2) {
                Image(systemName: icon)
                    .font(.system(size: 14))
                Text(label)
                    .font(.caption2.weight(.medium))
                Text(hint)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 62, height: 50)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(selected ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(selected ? Color.accentColor : Color.clear, lineWidth: 1.5)
            )
            .foregroundStyle(selected ? Color.accentColor : Color.primary)
        }
        .buttonStyle(.plain)
        .help(typeTooltip(for: type))
    }

    /// Type 悬停提示：一句话说明该类型的调度特性。
    private func typeTooltip(for type: ActivityType) -> String {
        switch type {
        case .flexible: return "Flexible：算法可以自由压缩或延后，平衡整日。"
        case .fixed: return "Fixed：开始时间固定，时长可被压缩。"
        case .rigid: return "Rigid：时长固定不可压缩，但开始时间可变。"
        case .fixedRigid: return "Fixed + Rigid：开始时间和时长都锁定。"
        }
    }

    /// 验证草稿合法性：name 非空、length > 0、weight >= 0.1、F/FR 下 fixedStart != nil。
    private func validate() -> Bool {
        let trimmed = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, draft.length > 0, draft.weight >= 0.1 else {
            return false
        }
        if draft.type.hasFixedStart {
            return draft.fixedStart != nil
        }
        return true
    }

    /// 校验失败时给用户一句清晰的提示，帮助修正输入。
    private func validationHint() -> String {
        let trimmed = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "请填写名称" }
        if draft.length <= 0 { return "Length 需大于 0" }
        if draft.weight < 0.1 { return "Weight 需 ≥ 0.1" }
        if draft.type.hasFixedStart && draft.fixedStart == nil { return "请填写固定开始时间（HH:MM）" }
        return ""
    }

    /// Save 按钮：校验通过后调用 onSave(draft, originalIndex)。
    private func onCommit() {
        guard validate() else { return }
        draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        onSave(draft, originalIndex)
    }

    /// 类型切换时：选到 F/FR 自动给一个默认 fixedStart；切回 Flex/R 则清空。
    private func onTypeChanged(_ newValue: ActivityType) {
        if newValue.hasFixedStart {
            if draft.fixedStart == nil {
                draft.fixedStart = TimeUtils.minutes(from: Date(), onDay: TimeUtils.todayString()) ?? 540
                fixedStartText = TimeUtils.formatTime(draft.fixedStart ?? 540)
            }
        } else {
            draft.fixedStart = nil
            fixedStartText = ""
        }
    }
}

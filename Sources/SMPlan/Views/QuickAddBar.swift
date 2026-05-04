// QuickAddBar.swift — 表格上方的快捷添加输入条（单行解析）
import SwiftUI

/// 单行快捷添加：输入 "Name 30 [F|R|FR] [HH:MM] [w:N]"，Enter 添加到列表末尾。
struct QuickAddBar: View {
    @Environment(AppState.self) private var appState

    @State private var text: String = ""
    @State private var parseError: String?
    @State private var history: [String] = []
    @State private var historyCursor: Int = -1
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "bolt.fill")
                .foregroundStyle(Color.accentColor)
                .font(.caption)

            TextField(placeholder, text: $text)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit(submit)
                .onChange(of: text) { _, newValue in
                    parseError = nil
                    historyCursor = -1
                    // 只看第一行的合法性做实时提示
                    if !newValue.isEmpty,
                       let firstLine = newValue.split(separator: "\n").first {
                        let line = QuickAddParser.parse(String(firstLine))
                        if !line.isValid && !String(firstLine).hasPrefix("#") {
                            parseError = line.error
                        }
                    }
                }

            Button {
                appState.showingBulkAdd = true
            } label: {
                Label("Bulk", systemImage: "list.bullet.rectangle")
                    .labelStyle(.iconOnly)
                    .padding(.horizontal, 4)
            }
            .buttonStyle(.bordered)
            .help("批量添加（⌘⇧A）")

            if let error = parseError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .lineLimit(1)
            } else if text.isEmpty {
                Text("例：Focus 50 · Meeting 30 F 10:00 · Lunch 45m FR 12:30")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            } else {
                Text("↵ 添加 · ↑ 回显上一条")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.secondary.opacity(0.04))
        .onKeyPress(.upArrow) {
            recallPrevious()
            return .handled
        }
        .onKeyPress(.downArrow) {
            recallNext()
            return .handled
        }
    }

    /// 动态占位符：有输入时隐藏，无输入时给一句提示。
    private var placeholder: String {
        "快捷添加：名称 + 时长（例如 \"Coding 45\"）"
    }

    /// 提交：解析 → 添加 → 清空 → 入栈。
    private func submit() {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }

        let line = QuickAddParser.parse(raw)
        guard let activity = line.activity else {
            parseError = line.error ?? "无法解析"
            return
        }

        appState.viewModel.addActivity(activity)
        history.insert(raw, at: 0)
        if history.count > 20 {
            history.removeLast()
        }
        text = ""
        parseError = nil
        historyCursor = -1
    }

    /// ↑ 键：回显上一条输入。
    private func recallPrevious() {
        guard !history.isEmpty else { return }
        historyCursor = min(historyCursor + 1, history.count - 1)
        text = history[historyCursor]
    }

    /// ↓ 键：往下一条（回到空）。
    private func recallNext() {
        guard historyCursor >= 0 else { return }
        historyCursor -= 1
        text = historyCursor < 0 ? "" : history[historyCursor]
    }
}

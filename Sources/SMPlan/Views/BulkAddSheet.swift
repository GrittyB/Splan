// BulkAddSheet.swift — 批量添加：多行文本 → 解析预览 → 一次性入列表
import SwiftUI

/// 左侧 TextEditor（每行一个活动），右侧逐行预览解析结果（合法/非法分别着色）。
struct BulkAddSheet: View {
    @Environment(AppState.self) private var appState

    @State private var text: String = Self.placeholderExample
    @FocusState private var editorFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            Divider()

            HStack(alignment: .top, spacing: 12) {
                editorColumn
                previewColumn
            }

            Divider()

            footer
        }
        .padding(20)
        .frame(minWidth: 720, idealWidth: 780, minHeight: 460, idealHeight: 520)
        .onAppear {
            editorFocused = true
        }
    }

    /// 顶部：标题 + 语法说明。
    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("批量添加活动")
                .font(.title3.bold())
            Text("每行一个活动，格式：名称 时长 [F|R|FR] [HH:MM] [w:2] — # 开头的行会被忽略")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    /// 左列：多行编辑器 + 插入示例按钮。
    private var editorColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("输入")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            TextEditor(text: $text)
                .font(.body.monospaced())
                .focused($editorFocused)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(6)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color(nsColor: .textBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                )

            HStack {
                Button("插入示例") {
                    text += (text.isEmpty ? "" : "\n") + Self.placeholderExample
                }
                .buttonStyle(.borderless)
                .font(.caption)
                Spacer()
                Text("\(validCount) / \(nonCommentCount) 合法")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// 右列：解析结果预览。
    private var previewColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("预览")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    if parsedLines.isEmpty {
                        Text("暂无内容")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .padding(.top, 8)
                    } else {
                        ForEach(Array(parsedLines.enumerated()), id: \.offset) { index, line in
                            previewRow(line: line, index: index + 1)
                        }
                    }
                }
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(nsColor: .textBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
            )
        }
        .frame(maxWidth: .infinity)
    }

    /// 单行预览：合法 → ✓ 名称/时长；非法 → ⚠ 原文 + 错误。
    @ViewBuilder
    private func previewRow(line: QuickAddParser.Line, index: Int) -> some View {
        let trimmed = line.raw.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("#") || trimmed.isEmpty {
            HStack(spacing: 6) {
                Text("\(index).")
                    .foregroundStyle(.tertiary)
                    .font(.caption.monospacedDigit())
                Text(trimmed)
                    .foregroundStyle(.tertiary)
                    .font(.caption.italic())
            }
        } else if let activity = line.activity {
            HStack(spacing: 6) {
                Text("\(index).")
                    .foregroundStyle(.secondary)
                    .font(.caption.monospacedDigit())
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text(activity.name)
                    .font(.caption.weight(.medium))
                Text("\(activity.length)m")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                if activity.type != .flexible {
                    Text(activity.type.displayLabel)
                        .font(.caption2.bold())
                        .padding(.horizontal, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.accentColor.opacity(0.15))
                        )
                }
                if let start = activity.fixedStart {
                    Text(TimeUtils.formatTime(start))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                if activity.weight != 1.0 {
                    Text("w:\(String(format: "%.1f", activity.weight))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            HStack(alignment: .top, spacing: 6) {
                Text("\(index).")
                    .foregroundStyle(.secondary)
                    .font(.caption.monospacedDigit())
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 0) {
                    Text(line.raw)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .strikethrough()
                    Text(line.error ?? "解析失败")
                        .font(.caption2)
                        .foregroundStyle(.red)
                }
            }
        }
    }

    /// 底部按钮条。
    private var footer: some View {
        HStack {
            Spacer()
            Button("Cancel") { appState.showingBulkAdd = false }
                .keyboardShortcut(.cancelAction)
            Button("Add \(validCount) Activities") {
                let toAdd = parsedLines.compactMap { $0.activity }
                for activity in toAdd {
                    appState.viewModel.addActivity(activity)
                }
                appState.showingBulkAdd = false
            }
            .disabled(validCount == 0)
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
        }
    }

    /// 解析当前文本的所有行。
    private var parsedLines: [QuickAddParser.Line] {
        QuickAddParser.parseBulk(text)
    }

    /// 合法行数（用于按钮文本）。
    private var validCount: Int {
        parsedLines.filter { $0.isValid }.count
    }

    /// 非注释行的总数（用作 "X / Y 合法" 的分母）。
    private var nonCommentCount: Int {
        parsedLines.filter { line in
            let trimmed = line.raw.trimmingCharacters(in: .whitespaces)
            return !trimmed.isEmpty && !trimmed.hasPrefix("#")
        }.count
    }

    /// 打开弹窗时预填的示例。
    private static let placeholderExample = """
    # 每行一个活动，语法：名称 时长 [F|R|FR] [HH:MM] [w:N]
    Morning Routine 30 F 07:30
    Deep Work 90 R
    Break 15
    Team Meeting 45 F 10:30
    Lunch 60 FR 12:00
    """
}

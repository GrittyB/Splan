// ActivityRow.swift — 表格单行（跨列）的视觉渲染辅助（SPEC §7.2）
import SwiftUI

/// 用于某些列内的 cell 视图 / 行整体样式计算；不直接是 Row，而是提供每列内容。
enum ActivityRowRenderer {

    /// Flags 列：组合 "F" / "R" / "F+R" + 权重标签 "w:N"。
    static func flagsText(_ activity: Activity) -> Text {
        var parts: [String] = []
        if activity.type != .flexible {
            switch activity.type {
            case .fixed:
                parts.append("F")
            case .rigid:
                parts.append("R")
            case .fixedRigid:
                parts.append("F+R")
            case .flexible:
                break
            }
        }

        if activity.weight != 1.0 {
            let weightText = activity.weight.rounded() == activity.weight
                ? String(Int(activity.weight))
                : String(format: "%.1f", activity.weight)
            parts.append("w:\(weightText)")
        }

        return Text(parts.joined(separator: " "))
    }

    /// Activity 列：名称，长文本使用 .truncationMode(.tail)。
    static func nameText(_ activity: Activity) -> Text {
        Text(activity.name)
    }

    /// Len 列：灰色 length 数字。
    static func lengthText(_ activity: Activity) -> Text {
        Text("\(activity.length)")
    }

    /// OptLen 列：optLen != length 时黄色 + ▼/▲ 箭头。
    static func optLenText(_ activity: Activity) -> Text {
        guard activity.optLen != activity.length else {
            return Text("\(activity.optLen)")
        }

        let arrow = activity.optLen < activity.length ? "▼" : "▲"
        return Text("\(arrow)\(activity.optLen)")
    }

    /// Start 列：optStart 格式化为 "HH:MM"，等宽数字。
    static func startText(_ activity: Activity) -> Text {
        Text(TimeUtils.formatTime(activity.optStart))
    }

    /// Status 列：○ / ▶ / ✓ / ⊘ 图标映射。
    static func statusGlyph(_ status: ActivityStatus) -> String {
        switch status {
        case .pending:
            return "○"
        case .active:
            return "▶"
        case .done:
            return "✓"
        case .skipped:
            return "⊘"
        }
    }

    /// Status 列的 SF Symbol 名；UI 里优先用 symbol + 颜色，比 glyph 更清晰。
    static func statusSymbol(_ status: ActivityStatus) -> String {
        switch status {
        case .pending: return "circle"
        case .active:  return "play.circle.fill"
        case .done:    return "checkmark.circle.fill"
        case .skipped: return "xmark.circle"
        }
    }

    /// Status 列颜色：pending=灰，active=accent，done=绿，skipped=红。
    static func statusColor(_ status: ActivityStatus) -> Color {
        switch status {
        case .pending: return .secondary
        case .active:  return .accentColor
        case .done:    return .green
        case .skipped: return .red.opacity(0.7)
        }
    }

    /// 整行背景色：active 时 accentColor 0.15 opacity；done/skipped 文字褪灰并加删除线。
    static func rowBackground(for status: ActivityStatus) -> Color {
        status == .active ? Color.accentColor.opacity(0.15) : .clear
    }

    /// 行文本样式（字重、是否斜体、是否删除线）集中计算。
    static func rowTextStyle(for status: ActivityStatus) -> (italic: Bool, strikethrough: Bool, color: Color) {
        switch status {
        case .pending:
            return (false, false, .primary)
        case .active:
            return (false, false, .primary)
        case .done:
            return (false, true, .secondary)
        case .skipped:
            return (true, true, .secondary.opacity(0.7))
        }
    }
}

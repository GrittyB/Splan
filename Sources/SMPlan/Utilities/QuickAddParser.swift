// QuickAddParser.swift — 把一行/多行文本解析成 Activity（快捷添加 & 批量添加共用）
import Foundation

/// 快捷添加语法：`name length [F|R|FR] [HH:MM] [w:N]`（tokens 顺序不敏感）。
///
/// 规则：
/// - `length`：纯数字或 `Nm` 后缀，必须出现一次。
/// - `F` / `R` / `FR` / `F+R`：类型标记（大小写不敏感），可组合。
/// - `HH:MM`：固定开始时间，自动将类型升级为含 F。
/// - `w:N` 或 `w=N`：权重（浮点）。
/// - 其他未被消费的 token 拼成 name；name 可以包含空格。
enum QuickAddParser {

    /// 解析结果：成功 → Activity；失败 → 原始文本 + 报错提示，供 UI 回显红色下划线。
    struct Line: Equatable {
        let raw: String
        let activity: Activity?
        let error: String?

        var isValid: Bool { activity != nil }
    }

    /// 解析单行，返回 `Activity?`；解析失败返回 nil，`error` 字段说明原因。
    static func parse(_ line: String) -> Line {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return Line(raw: line, activity: nil, error: "空行")
        }
        // 跳过以 # 开头的注释行（但保留 raw 供 UI 显示）。
        if trimmed.hasPrefix("#") {
            return Line(raw: line, activity: nil, error: "注释行")
        }

        let tokens = trimmed.split(whereSeparator: { $0.isWhitespace }).map(String.init)

        var length: Int?
        var type: ActivityType = .flexible
        var fixedStart: Int?
        var weight: Double = 1.0
        var consumed = Set<Int>()

        for (index, token) in tokens.enumerated() {
            let lower = token.lowercased()

            // 1) `Nm` 或纯数字 → length
            if length == nil {
                if let value = parseLength(token) {
                    length = value
                    consumed.insert(index)
                    continue
                }
            }

            // 2) type 标记
            switch lower {
            case "f":
                type = (type == .rigid || type == .fixedRigid) ? .fixedRigid : .fixed
                consumed.insert(index)
                continue
            case "r":
                type = (type == .fixed || type == .fixedRigid) ? .fixedRigid : .rigid
                consumed.insert(index)
                continue
            case "fr", "f+r", "rf":
                type = .fixedRigid
                consumed.insert(index)
                continue
            default:
                break
            }

            // 3) HH:MM 固定开始时间 → 自动把类型升级为含 F
            if let minutes = TimeUtils.parseHHMM(token) {
                fixedStart = minutes
                switch type {
                case .flexible: type = .fixed
                case .rigid:    type = .fixedRigid
                default:        break
                }
                consumed.insert(index)
                continue
            }

            // 4) w:N / w=N 权重
            if lower.hasPrefix("w:") || lower.hasPrefix("w=") {
                let valueText = String(lower.dropFirst(2))
                if let value = Double(valueText), value > 0 {
                    weight = value
                    consumed.insert(index)
                    continue
                }
            }
        }

        // length 是必需的
        guard let length else {
            return Line(raw: line, activity: nil, error: "缺少时长（例如 30 或 30m）")
        }

        // 剩余 token 拼成 name
        let nameTokens = tokens.enumerated()
            .filter { !consumed.contains($0.offset) }
            .map { $0.element }
        let name = nameTokens.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)

        guard !name.isEmpty else {
            return Line(raw: line, activity: nil, error: "缺少活动名称")
        }

        // F / F+R 要求 fixedStart；没给就视为错误
        if type.hasFixedStart && fixedStart == nil {
            return Line(raw: line, activity: nil, error: "F / F+R 需要 HH:MM 时间")
        }

        let activity = Activity(
            name: name,
            length: length,
            type: type,
            weight: weight,
            fixedStart: fixedStart
        )
        return Line(raw: line, activity: activity, error: nil)
    }

    /// 多行解析：每行一个活动，忽略空行与注释。
    static func parseBulk(_ text: String) -> [Line] {
        text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { parse(String($0)) }
            .filter { !$0.raw.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    // MARK: - 私有

    /// 解析 length：纯数字 ("30") 或 `Nm` 后缀 ("30m")，返回正整数。
    private static func parseLength(_ token: String) -> Int? {
        if let value = Int(token), value > 0 {
            return value
        }
        let lower = token.lowercased()
        if lower.hasSuffix("m"), let value = Int(lower.dropLast()), value > 0 {
            return value
        }
        if lower.hasSuffix("min"), let value = Int(lower.dropLast(3)), value > 0 {
            return value
        }
        return nil
    }
}

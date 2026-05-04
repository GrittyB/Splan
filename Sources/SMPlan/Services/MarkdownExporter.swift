// MarkdownExporter.swift — 导出到 Obsidian Daily 笔记（SPEC §11）
import Foundation

/// 按模板渲染 Plan / Actual / Summary 区块，保留用户反思内容。
struct MarkdownExporter {

    /// 每个区块的起止标记，用于增量替换时精确定位。
    enum Marker {
        static let planStart = "<!-- sm-plan-start -->"
        static let planEnd = "<!-- sm-plan-end -->"
        static let actualStart = "<!-- sm-actual-start -->"
        static let actualEnd = "<!-- sm-actual-end -->"
        static let summaryStart = "<!-- sm-summary-start -->"
        static let summaryEnd = "<!-- sm-summary-end -->"
    }

    /// 导出入口：文件不存在→按模板创建；存在有 markers→替换区块；存在无 markers→追加三节。
    func export(plan: DayPlan, to file: URL) throws {
        try AppPaths.ensureDirectory(file.deletingLastPathComponent())

        let content: String
        if FileManager.default.fileExists(atPath: file.path) {
            content = try String(contentsOf: file, encoding: .utf8)
        } else {
            content = renderFullTemplate(plan: plan)
            try content.write(to: file, atomically: true, encoding: .utf8)
            return
        }

        let planBlock = renderPlanBlock(plan: plan)
        let actualBlock = renderActualBlock(plan: plan)
        let summaryBlock = renderSummaryBlock(plan: plan)

        let updatedPlan = replaceOrAppendBlock(
            in: content,
            startMarker: Marker.planStart,
            endMarker: Marker.planEnd,
            sectionTitle: "Plan",
            block: planBlock
        )
        let updatedActual = replaceOrAppendBlock(
            in: updatedPlan,
            startMarker: Marker.actualStart,
            endMarker: Marker.actualEnd,
            sectionTitle: "Actual",
            block: actualBlock
        )
        let updatedSummary = replaceOrAppendBlock(
            in: updatedActual,
            startMarker: Marker.summaryStart,
            endMarker: Marker.summaryEnd,
            sectionTitle: "End of Day",
            block: summaryBlock
        )

        try updatedSummary.write(to: file, atomically: true, encoding: .utf8)
    }

    // MARK: - 模板渲染

    /// 渲染全新文件内容（标题 + 起止时间 + 三个 section，带 markers）。
    func renderFullTemplate(plan: DayPlan) -> String {
        """
        # \(plan.date)

        Start: \(TimeUtils.formatTime(plan.dayStart)) | End: \(TimeUtils.formatTime(plan.dayEnd))

        ## Plan

        \(Marker.planStart)
        \(renderPlanBlock(plan: plan))
        \(Marker.planEnd)

        ## Actual

        \(Marker.actualStart)
        \(renderActualBlock(plan: plan))
        \(Marker.actualEnd)

        ## End of Day

        \(Marker.summaryStart)
        \(renderSummaryBlock(plan: plan))
        \(Marker.summaryEnd)

        <!-- user reflection below, SM Plan won't touch this -->
        """
    }

    /// 渲染 Plan 区块每行：HH:MM  [flags] 名称 (OptLen min)，skipped 前加 # 并加 "(skipped)"。
    func renderPlanBlock(plan: DayPlan) -> String {
        plan.activities.map { activity in
            let time = TimeUtils.formatTime(activity.optStart)
            if activity.status == .skipped {
                return "\(time)  # \(activity.name) (skipped)"
            }

            let flags = formatFlags(activity)
            if flags.isEmpty {
                return "\(time)  \(activity.name) (\(activity.optLen)min)"
            }

            return "\(time)  \(flags) \(activity.name) (\(activity.optLen)min)"
        }
        .joined(separator: "\n")
    }

    /// 渲染 Actual 区块每行：HH:MM → HH:MM  名称 (ActLen min, ±diff)；未结束用 "(进行中)"。
    func renderActualBlock(plan: DayPlan) -> String {
        let lines = plan.activities.compactMap { activity -> String? in
            guard let actualStart = activity.actualStart,
                  let startMinutes = TimeUtils.minutes(from: actualStart, onDay: plan.date) else {
                return nil
            }

            let start = TimeUtils.formatTime(startMinutes)
            if let actualEnd = activity.actualEnd,
               let endMinutes = TimeUtils.minutes(from: actualEnd, onDay: plan.date),
               let actualDuration = activity.actualDuration {
                let end = TimeUtils.formatTime(endMinutes)
                let diff = actualDuration - activity.optLen
                let diffText = diff > 0 ? "+\(diff)" : "\(diff)"
                return "- \(start) → \(end)  \(activity.name) (\(actualDuration)min, \(diffText))"
            }

            return "- \(start) → ...  \(activity.name) (进行中)"
        }

        return lines.joined(separator: "\n")
    }

    /// 渲染 Summary 区块：Delay / Extras / Lost 三项。
    func renderSummaryBlock(plan: DayPlan) -> String {
        let summary = plan.summary
        return """
        - Delay: \(summary.delayed)min
        - Extras: \(summary.extras)min
        - Lost: \(summary.lost)min
        """
    }

    // MARK: - Flags 格式化

    /// 生成 Plan 行的 flags 段："F" / "R" / "FR" 与 "w:N" 组合，如 "[R/w:3]"。
    func formatFlags(_ activity: Activity) -> String {
        var parts: [String] = []
        switch activity.type {
        case .flexible:
            break
        case .fixed:
            parts.append("F")
        case .rigid:
            parts.append("R")
        case .fixedRigid:
            parts.append("FR")
        }

        if activity.weight > 1.0 {
            let weightText = activity.weight.rounded() == activity.weight
                ? String(Int(activity.weight))
                : String(format: "%.1f", activity.weight)
            parts.append("w:\(weightText)")
        }

        guard !parts.isEmpty else {
            return ""
        }

        return "[\(parts.joined(separator: "/"))]"
    }

    // MARK: - 合并替换

    /// 已有文件：查找两个 marker 之间的内容并替换；若缺 marker 则追加整节到文末。
    func replaceOrAppendBlock(
        in content: String,
        startMarker: String,
        endMarker: String,
        sectionTitle: String,
        block: String
    ) -> String {
        if let startRange = content.range(of: startMarker),
           let endRange = content.range(of: endMarker),
           startRange.upperBound <= endRange.lowerBound {
            let replacementRange = startRange.upperBound..<endRange.lowerBound
            return content.replacingCharacters(in: replacementRange, with: "\n\(block)\n")
        }

        let suffix = content.hasSuffix("\n") ? "" : "\n"
        return """
        \(content)\(suffix)

        ## \(sectionTitle)

        \(startMarker)
        \(block)
        \(endMarker)
        """
    }
}

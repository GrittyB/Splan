// MarkdownExporterTests.swift — Obsidian 导出单元测试（SPEC §13.3）
import Foundation
import Testing
@testable import SMPlan

struct MarkdownExporterTests {

    /// 文件不存在时按模板创建，结构完整（标题 + 三节 + markers）。
    @Test
    func testExportNewFile() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let exporter = MarkdownExporter()
        let file = tempDir.appendingPathComponent("2026-04-16.md")
        try exporter.export(plan: makePlan(), to: file)

        let content = try String(contentsOf: file, encoding: .utf8)
        #expect(content.contains("# 2026-04-16"))
        #expect(content.contains(MarkdownExporter.Marker.planStart))
        #expect(content.contains(MarkdownExporter.Marker.actualStart))
        #expect(content.contains(MarkdownExporter.Marker.summaryStart))
    }

    /// 已有文件含用户反思：只替换 markers 之间内容，其他段落保留。
    @Test
    func testExportPreservesUserSections() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let exporter = MarkdownExporter()
        let file = tempDir.appendingPathComponent("2026-04-16.md")
        let original = """
        # 2026-04-16

        ## Plan

        <!-- sm-plan-start -->
        old
        <!-- sm-plan-end -->

        ## Actual

        <!-- sm-actual-start -->
        old
        <!-- sm-actual-end -->

        ## End of Day

        <!-- sm-summary-start -->
        old
        <!-- sm-summary-end -->

        My private reflection.
        """
        try original.write(to: file, atomically: true, encoding: .utf8)

        try exporter.export(plan: makePlan(), to: file)
        let content = try String(contentsOf: file, encoding: .utf8)

        #expect(content.contains("My private reflection."))
        #expect(!content.contains("\nold\n"))
        #expect(content.contains("学习 (120min)"))
    }

    /// 已有文件但缺 markers：在末尾追加 ## Plan / Actual / Summary 三节（带 markers）。
    @Test
    func testExportMissingMarkers() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let exporter = MarkdownExporter()
        let file = tempDir.appendingPathComponent("2026-04-16.md")
        try "Existing note body.".write(to: file, atomically: true, encoding: .utf8)

        try exporter.export(plan: makePlan(), to: file)
        let content = try String(contentsOf: file, encoding: .utf8)

        #expect(content.contains("Existing note body."))
        #expect(content.contains("## Plan"))
        #expect(content.contains(MarkdownExporter.Marker.planStart))
        #expect(content.contains("## Actual"))
        #expect(content.contains("## End of Day"))
    }

    /// Plan 行格式："HH:MM [flags] 名称 (OptLen min)"，skipped 行前加 #。
    @Test
    func testPlanBlockFormat() throws {
        let exporter = MarkdownExporter()
        let plan = DayPlan(
            date: "2026-04-16",
            dayStart: 600,
            dayEnd: 900,
            activities: [
                Activity(name: "TOEFL 精听", length: 90, type: .rigid, weight: 3, optLen: 90, optStart: 600),
                Activity(name: "午饭", length: 60, type: .fixed, fixedStart: 720, optLen: 60, optStart: 720),
                Activity(name: "跳过任务", length: 30, optLen: 0, optStart: 780, status: .skipped)
            ]
        )

        let block = exporter.renderPlanBlock(plan: plan)
        #expect(block.contains("10:00  [R/w:3] TOEFL 精听 (90min)"))
        #expect(block.contains("12:00  [F] 午饭 (60min)"))
        #expect(block.contains("13:00  # 跳过任务 (skipped)"))
    }

    /// Actual 行 diff 符号：+5 / -15 显示正确。
    @Test
    func testActualBlockDiff() throws {
        let exporter = MarkdownExporter()
        let firstStart = try #require(TimeUtils.date(onDay: "2026-04-16", minutes: 635))
        let firstEnd = try #require(TimeUtils.date(onDay: "2026-04-16", minutes: 730))
        let secondStart = try #require(TimeUtils.date(onDay: "2026-04-16", minutes: 735))
        let secondEnd = try #require(TimeUtils.date(onDay: "2026-04-16", minutes: 765))
        let plan = DayPlan(
            date: "2026-04-16",
            dayStart: 600,
            dayEnd: 900,
            activities: [
                Activity(name: "A", length: 90, optLen: 90, optStart: 630, actualStart: firstStart, actualEnd: firstEnd, status: .done),
                Activity(name: "B", length: 45, optLen: 45, optStart: 735, actualStart: secondStart, actualEnd: secondEnd, status: .done)
            ]
        )

        let block = exporter.renderActualBlock(plan: plan)
        #expect(block.contains("+5"))
        #expect(block.contains("-15"))
    }

    /// 中文名不被编码乱码（直接写 UTF-8）。
    @Test
    func testChineseNamesNotCorrupted() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let exporter = MarkdownExporter()
        let file = tempDir.appendingPathComponent("2026-04-16.md")
        try exporter.export(plan: makePlan(), to: file)

        let content = try String(contentsOf: file, encoding: .utf8)
        #expect(content.contains("学习"))
        #expect(content.contains("整理笔记"))
    }

    private func makeTempDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makePlan() -> DayPlan {
        DayPlan(
            date: "2026-04-16",
            dayStart: 600,
            dayEnd: 900,
            activities: [
                Activity(name: "学习", length: 120, optLen: 120, optStart: 600),
                Activity(name: "整理笔记", length: 60, optLen: 180, optStart: 720)
            ]
        )
    }
}

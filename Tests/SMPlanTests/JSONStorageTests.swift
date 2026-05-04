// JSONStorageTests.swift — JSON 持久化单元测试（SPEC §13.2）
import Foundation
import Testing
@testable import SMPlan

struct JSONStorageTests {

    /// save → load 往返，所有字段（含 UUID、Date、weight）完整保留。
    @Test
    func testSaveLoadRoundTrip() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = JSONStorage(directory: tempDir)
        let start = try #require(TimeUtils.date(onDay: "2026-04-16", minutes: 635))
        let end = try #require(TimeUtils.date(onDay: "2026-04-16", minutes: 730))
        let activity = Activity(
            id: UUID(uuidString: "E7B9A1C3-4D5F-6789-ABCD-EF0123456789") ?? UUID(),
            name: "TOEFL 精听",
            length: 90,
            type: .rigid,
            weight: 3.0,
            optLen: 90,
            optStart: 630,
            actualStart: start,
            actualEnd: end,
            status: .done
        )
        let createdAt = try #require(TimeUtils.date(onDay: "2026-04-16", minutes: 60))
        let modifiedAt = try #require(TimeUtils.date(onDay: "2026-04-16", minutes: 120))
        let plan = DayPlan(
            date: "2026-04-16",
            dayStart: 630,
            dayEnd: 1440,
            activities: [activity],
            createdAt: createdAt,
            modifiedAt: modifiedAt
        )

        try storage.save(plan)
        let loaded = try #require(try storage.load(date: "2026-04-16"))

        #expect(loaded == plan)
    }

    /// 模拟写入过程中失败，.tmp 存在但目标文件不被破坏（仍是上一次的内容）。
    @Test
    func testAtomicWriteNoCorruption() throws {
        let tempDir = try makeTempDirectory()
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: tempDir.path)
            try? FileManager.default.removeItem(at: tempDir)
        }

        let storage = JSONStorage(directory: tempDir)
        let original = DayPlan(
            date: "2026-04-16",
            dayStart: 600,
            dayEnd: 720,
            activities: [Activity(name: "原计划", length: 60)]
        )
        try storage.save(original)

        let tmpURL = tempDir.appendingPathComponent("2026-04-16.json.tmp", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpURL, withIntermediateDirectories: true)

        let updated = DayPlan(
            date: "2026-04-16",
            dayStart: 600,
            dayEnd: 720,
            activities: [Activity(name: "新计划", length: 90)]
        )

        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: tempDir.path)
        #expect(throws: Error.self) {
            try storage.save(updated)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: tempDir.path)

        let loaded = try #require(try storage.load(date: "2026-04-16"))
        #expect(loaded.date == original.date)
        #expect(loaded.dayStart == original.dayStart)
        #expect(loaded.dayEnd == original.dayEnd)
        #expect(loaded.activities == original.activities)
    }

    /// listDates 返回多个日期文件的升序列表。
    @Test
    func testListDatesSorted() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = JSONStorage(directory: tempDir)
        try storage.save(DayPlan(date: "2026-04-18", dayStart: 600, dayEnd: 720))
        try storage.save(DayPlan(date: "2026-04-16", dayStart: 600, dayEnd: 720))
        try storage.save(DayPlan(date: "2026-04-17", dayStart: 600, dayEnd: 720))

        #expect(try storage.listDates() == ["2026-04-16", "2026-04-17", "2026-04-18"])
    }

    /// load 不存在的文件返回 nil，不抛错。
    @Test
    func testMissingFileReturnsNil() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = JSONStorage(directory: tempDir)
        #expect(try storage.load(date: "2099-01-01") == nil)
    }

    private func makeTempDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

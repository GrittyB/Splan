// SchedulerTests.swift — 调度算法单元测试（SPEC §13.1，必须全部通过）
import Foundation
import Testing
@testable import SMPlan

struct SchedulerTests {

    /// 空活动列表不崩溃，返回仍是空列表。
    @Test
    func testEmptyPlan() throws {
        let result = Scheduler.recalculate(makePlan(activities: []))
        #expect(result.activities.isEmpty)
    }

    /// 单个 flex 活动扩展到填满全天（availableMinutes）。
    @Test
    func testSingleFlexFillsDay() throws {
        let result = Scheduler.recalculate(makePlan(dayStart: 600, dayEnd: 960, activities: [
            Activity(name: "A", length: 120)
        ]))

        #expect(result.activities[0].optStart == 600)
        #expect(result.activities[0].optLen == 360)
    }

    /// 两个等权 flex 各占一半（舍入差仅 1 min 以内）。
    @Test
    func testTwoFlexEqualSplit() throws {
        let result = Scheduler.recalculate(makePlan(dayStart: 600, dayEnd: 720, activities: [
            Activity(name: "A", length: 30),
            Activity(name: "B", length: 30)
        ]))

        #expect(result.activities[0].optLen == 60)
        #expect(result.activities[1].optLen == 60)
        #expect(result.activities[0].optStart == 600)
        #expect(result.activities[1].optStart == 660)
    }

    /// 等权时 flex 按 length 比例压缩。
    @Test
    func testFlexCompressesProportionallyEqualWeight() throws {
        let result = Scheduler.recalculate(makePlan(dayStart: 600, dayEnd: 720, activities: [
            Activity(name: "A", length: 90),
            Activity(name: "B", length: 60)
        ]))

        #expect(result.activities[0].optLen == 72)
        #expect(result.activities[1].optLen == 48)
    }

    /// weight=3 的块被压得比 weight=1 的少（验证权重反比）。
    @Test
    func testWeightedCompressionHighWeightCutLess() throws {
        let result = Scheduler.recalculate(makePlan(dayStart: 600, dayEnd: 680, activities: [
            Activity(name: "LowWeight", length: 60, weight: 1),
            Activity(name: "HighWeight", length: 60, weight: 3)
        ]))

        #expect(result.activities[0].optLen == 30)
        #expect(result.activities[1].optLen == 50)
        #expect(result.activities[1].optLen > result.activities[0].optLen)
    }

    /// 压缩到 < 15min 的活动 status 转为 .skipped，optLen 置 0。
    @Test
    func testActivityCompressedBelow15IsSkipped() throws {
        let result = Scheduler.recalculate(makePlan(dayStart: 600, dayEnd: 620, activities: [
            Activity(name: "A", length: 20),
            Activity(name: "B", length: 20)
        ]))

        #expect(result.activities[0].status == .skipped)
        #expect(result.activities[0].optLen == 0)
        #expect(result.activities[1].optLen == 20)
    }

    /// §6.7 示例：A/B skip、C=40 的级联跳过三活动场景。
    @Test
    func testCascadingSkipThreeActivities() throws {
        let result = Scheduler.recalculate(makePlan(dayStart: 600, dayEnd: 640, activities: [
            Activity(name: "A", length: 20),
            Activity(name: "B", length: 20),
            Activity(name: "C", length: 40)
        ]))

        #expect(result.activities[0].status == .skipped)
        #expect(result.activities[0].optLen == 0)
        #expect(result.activities[1].status == .skipped)
        #expect(result.activities[1].optLen == 0)
        #expect(result.activities[2].optLen == 40)
        #expect(result.activities[2].optStart == 600)
    }

    /// 多个 Fixed 锚点把时间线切成正确的段，段内分配独立。
    @Test
    func testFixedAnchorsPartitionIntoSegments() throws {
        let result = Scheduler.recalculate(makePlan(dayStart: 600, dayEnd: 900, activities: [
            Activity(name: "A", length: 60),
            Activity(name: "Lunch", length: 30, type: .fixed, fixedStart: 660),
            Activity(name: "B", length: 60),
            Activity(name: "Meeting", length: 30, type: .fixed, fixedStart: 780),
            Activity(name: "C", length: 60)
        ]))

        #expect(result.activities[0].optStart == 600)
        #expect(result.activities[0].optLen == 60)
        #expect(result.activities[1].optStart == 660)
        #expect(result.activities[1].optLen == 30)
        #expect(result.activities[2].optStart == 690)
        #expect(result.activities[2].optLen == 90)
        #expect(result.activities[3].optStart == 780)
        #expect(result.activities[3].optLen == 30)
        #expect(result.activities[4].optStart == 810)
        #expect(result.activities[4].optLen == 90)
    }

    /// Rigid 在压缩场景下保持 length 不变（不压也不扩）。
    @Test
    func testRigidKeepsLengthUnderPressure() throws {
        let result = Scheduler.recalculate(makePlan(dayStart: 600, dayEnd: 700, activities: [
            Activity(name: "Rigid", length: 60, type: .rigid),
            Activity(name: "Flex", length: 80)
        ]))

        #expect(result.activities[0].optLen == 60)
        #expect(result.activities[1].optLen == 40)
    }

    /// 全 Rigid 总长超限时保留原长，flex 全部置 0，UI 会显示警告。
    @Test
    func testRigidOverAvailable() throws {
        let result = Scheduler.recalculate(makePlan(dayStart: 600, dayEnd: 650, activities: [
            Activity(name: "Rigid", length: 80, type: .rigid),
            Activity(name: "Flex", length: 30)
        ]))

        #expect(result.activities[0].optLen == 80)
        #expect(result.activities[1].optLen == 0)
        #expect(result.activities[1].status == .skipped)
    }

    /// 全 Fixed 按各自 fixedStart 放置，段间空隙不被填满。
    @Test
    func testAllFixed() throws {
        let result = Scheduler.recalculate(makePlan(dayStart: 600, dayEnd: 900, activities: [
            Activity(name: "A", length: 60, type: .fixed, fixedStart: 630),
            Activity(name: "B", length: 30, type: .fixed, fixedStart: 780)
        ]))

        #expect(result.activities[0].optStart == 630)
        #expect(result.activities[0].optLen == 60)
        #expect(result.activities[1].optStart == 780)
        #expect(result.activities[1].optLen == 30)
    }

    /// Fixed.fixedStart < cursor 时该段活动 skipped，但 Fixed 自身仍保留。
    @Test
    func testFixedBeforeCursor() throws {
        let doneStart = try #require(TimeUtils.date(onDay: "2026-04-16", minutes: 600))
        let doneEnd = try #require(TimeUtils.date(onDay: "2026-04-16", minutes: 660))
        let result = Scheduler.recalculate(makePlan(dayStart: 600, dayEnd: 900, activities: [
            Activity(
                name: "Done",
                length: 60,
                optLen: 60,
                optStart: 600,
                actualStart: doneStart,
                actualEnd: doneEnd,
                status: .done
            ),
            Activity(name: "Middle", length: 30),
            Activity(name: "Fixed", length: 60, type: .fixed, fixedStart: 650)
        ]))

        #expect(result.activities[1].status == .skipped)
        #expect(result.activities[1].optLen == 0)
        #expect(result.activities[1].optStart == 660)
        #expect(result.activities[2].optStart == 650)
        #expect(result.activities[2].optLen == 60)
    }

    /// Begin 后 cursor 移到 actualStart，剩余活动按新 cursor 重排。
    @Test
    func testBeginRecalculatesRemaining() throws {
        let actualStart = try #require(TimeUtils.date(onDay: "2026-04-16", minutes: 630))
        let result = Scheduler.recalculate(makePlan(dayStart: 600, dayEnd: 900, activities: [
            Activity(
                name: "Active",
                length: 60,
                optLen: 60,
                actualStart: actualStart,
                status: .active
            ),
            Activity(name: "Next", length: 60)
        ]))

        #expect(result.activities[0].optStart == 630)
        #expect(result.activities[0].optLen == 60)
        #expect(result.activities[1].optStart == 690)
        #expect(result.activities[1].optLen == 210)
    }

    /// 提前 Terminate（actualDuration < optLen）后续活动扩展。
    @Test
    func testTerminateEarlyExpandsFuture() throws {
        let start = try #require(TimeUtils.date(onDay: "2026-04-16", minutes: 600))
        let end = try #require(TimeUtils.date(onDay: "2026-04-16", minutes: 630))
        let result = Scheduler.recalculate(makePlan(dayStart: 600, dayEnd: 720, activities: [
            Activity(name: "Done", length: 60, optLen: 60, actualStart: start, actualEnd: end, status: .done),
            Activity(name: "Next", length: 60)
        ]))

        #expect(result.activities[0].optLen == 30)
        #expect(result.activities[1].optStart == 630)
        #expect(result.activities[1].optLen == 90)
    }

    /// 超时 Terminate 后续活动压缩。
    @Test
    func testTerminateLateCompressesFuture() throws {
        let start = try #require(TimeUtils.date(onDay: "2026-04-16", minutes: 600))
        let end = try #require(TimeUtils.date(onDay: "2026-04-16", minutes: 690))
        let result = Scheduler.recalculate(makePlan(dayStart: 600, dayEnd: 720, activities: [
            Activity(name: "Done", length: 60, optLen: 60, actualStart: start, actualEnd: end, status: .done),
            Activity(name: "Next", length: 60)
        ]))

        #expect(result.activities[0].optLen == 90)
        #expect(result.activities[1].optStart == 690)
        #expect(result.activities[1].optLen == 30)
    }

    /// 手动 Skip 后时间回收到后续块。
    @Test
    func testSkipManuallyRecalc() throws {
        let result = Scheduler.recalculate(makePlan(dayStart: 600, dayEnd: 660, activities: [
            Activity(name: "Skipped", length: 60, status: .skipped),
            Activity(name: "Next", length: 60)
        ]))

        #expect(result.activities[0].status == .skipped)
        #expect(result.activities[0].optLen == 0)
        #expect(result.activities[1].optLen == 60)
        #expect(result.activities[1].optStart == 600)
    }

    /// 每段 Σ optLen 严格等于 available（非过度规划场景）。
    @Test
    func testSegmentExactlyFilled() throws {
        let result = Scheduler.recalculate(makePlan(dayStart: 600, dayEnd: 761, activities: [
            Activity(name: "A", length: 20),
            Activity(name: "B", length: 20),
            Activity(name: "C", length: 20)
        ]))

        #expect(result.activities.reduce(0) { $0 + $1.optLen } == 161)
    }

    /// 舍入误差被加到最大 flex 块而不是丢失。
    @Test
    func testRoundingErrorAbsorbed() throws {
        let result = Scheduler.recalculate(makePlan(dayStart: 600, dayEnd: 661, activities: [
            Activity(name: "A", length: 20),
            Activity(name: "B", length: 20),
            Activity(name: "C", length: 20)
        ]))

        #expect(result.activities.map(\.optLen) == [21, 20, 20])
    }

    private func makePlan(
        date: String = "2026-04-16",
        dayStart: Int = 600,
        dayEnd: Int = 720,
        activities: [Activity]
    ) -> DayPlan {
        DayPlan(date: date, dayStart: dayStart, dayEnd: dayEnd, activities: activities)
    }
}

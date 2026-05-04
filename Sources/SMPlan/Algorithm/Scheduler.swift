// Scheduler.swift — 三阶段调度算法主入口（SPEC §6）
import Foundation

/// 纯函数式调度器：输入 DayPlan，返回 opt 字段重填后的新 DayPlan，无副作用。
enum Scheduler {

    /// 完整调度入口：依次执行 Phase A 锁定、Phase B 分段、Phase C 分配。
    static func recalculate(_ plan: DayPlan, now: Date = Date()) -> DayPlan {
        var nextPlan = plan

        guard !nextPlan.activities.isEmpty else {
            return nextPlan
        }

        if nextPlan.dayEnd <= nextPlan.dayStart {
            for index in nextPlan.activities.indices {
                if nextPlan.activities[index].status == .pending {
                    nextPlan.activities[index].status = .skipped
                }
                if nextPlan.activities[index].status == .skipped {
                    nextPlan.activities[index].optLen = 0
                    nextPlan.activities[index].optStart = nextPlan.dayStart
                }
            }
            return nextPlan
        }

        let phaseA = lockCompletedAndActive(
            activities: &nextPlan.activities,
            dayStart: nextPlan.dayStart,
            date: nextPlan.date,
            now: now
        )
        let segments = partitionIntoSegments(
            activities: &nextPlan.activities,
            startIndex: phaseA.remainingStart,
            cursor: phaseA.cursor,
            dayEnd: nextPlan.dayEnd
        )
        distributeAllSegments(activities: &nextPlan.activities, segments: segments)
        return nextPlan
    }

    // MARK: - Phase A 锁定阶段（SPEC §6.2）

    /// 遍历活动，对 done/active 锁定 optStart/optLen，返回 (cursor, remainingStart)。
    static func lockCompletedAndActive(
        activities: inout [Activity],
        dayStart: Int,
        date: String,
        now: Date
    ) -> (cursor: Int, remainingStart: Int) {
        var cursor = dayStart
        var remainingStart = 0

        for index in activities.indices {
            switch activities[index].status {
            case .done:
                if let actualStart = activities[index].actualStart,
                   let actualMinutes = TimeUtils.minutes(from: actualStart, onDay: date),
                   let actualDuration = activities[index].actualDuration {
                    activities[index].optStart = actualMinutes
                    activities[index].optLen = actualDuration
                } else {
                    activities[index].optStart = cursor
                    if activities[index].optLen <= 0 {
                        activities[index].optLen = activities[index].length
                    }
                }

                cursor = activities[index].optStart + activities[index].optLen
                remainingStart = index + 1

            case .active:
                guard let actualStart = activities[index].actualStart,
                      let actualMinutes = TimeUtils.minutes(from: actualStart, onDay: date) else {
                    return (cursor, index)
                }

                activities[index].optStart = actualMinutes
                activities[index].optLen = resolveActiveOptLen(activities[index])
                cursor = activities[index].optStart + activities[index].optLen
                remainingStart = index + 1
                return (cursor, remainingStart)

            case .pending, .skipped:
                return (cursor, index)
            }
        }

        return (cursor, remainingStart)
    }

    /// Active 活动的 optLen 处理：保留原 optLen（若 > 0），否则用 length（SPEC §6.2.1）。
    static func resolveActiveOptLen(_ activity: Activity) -> Int {
        activity.optLen > 0 ? activity.optLen : activity.length
    }

    // MARK: - Phase B 分段阶段（SPEC §6.3）

    /// 用 Fixed/FR 活动作为锚点，把剩余时间线切成多个 segment，并就地固定 Fixed 自身的 opt 字段。
    static func partitionIntoSegments(
        activities: inout [Activity],
        startIndex: Int,
        cursor: Int,
        dayEnd: Int
    ) -> [Segment] {
        var segments: [Segment] = []
        var currentIndices: [Int] = []
        var segmentStart = cursor

        guard startIndex < activities.count else {
            return segments
        }

        for index in startIndex..<activities.count {
            let activity = activities[index]
            if activity.status == .skipped {
                activities[index].optLen = 0
                activities[index].optStart = segmentStart
                continue
            }

            if activity.type.hasFixedStart, let fixedStart = activity.fixedStart {
                if !currentIndices.isEmpty {
                    segments.append(Segment(start: segmentStart, end: fixedStart, indices: currentIndices))
                    currentIndices = []
                }

                activities[index].optStart = fixedStart
                activities[index].optLen = activities[index].length
                segmentStart = fixedStart + activities[index].length
            } else {
                currentIndices.append(index)
            }
        }

        if !currentIndices.isEmpty {
            segments.append(Segment(start: segmentStart, end: dayEnd, indices: currentIndices))
        }

        return segments
    }

    // MARK: - Phase C 分配阶段

    /// 对每个 segment 独立调用 Segment.distribute，填写 flex/rigid 的 optLen 与 optStart。
    static func distributeAllSegments(
        activities: inout [Activity],
        segments: [Segment]
    ) {
        for segment in segments {
            SegmentDistributor.distribute(segment: segment, activities: &activities)
        }
    }
}

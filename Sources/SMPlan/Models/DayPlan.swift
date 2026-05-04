// DayPlan.swift — 一整天计划的数据模型（SPEC §4.4 / §4.5）
import Foundation

/// 一天的计划：起止时间 + 活动列表 + 时间戳；JSON 每日一份，date 作为 id。
struct DayPlan: Identifiable, Codable, Hashable, Sendable {
    var date: String                 // "YYYY-MM-DD"
    var dayStart: Int                // 起始分钟数
    var dayEnd: Int                  // 结束分钟数，可 > 1440（跨午夜）
    var activities: [Activity]       // 按出现顺序（非按时间排序）
    var createdAt: Date
    var modifiedAt: Date

    var id: String { date }

    /// 全新的一天：默认 createdAt = modifiedAt = now、activities 为空。
    init(
        date: String,
        dayStart: Int,
        dayEnd: Int,
        activities: [Activity] = [],
        createdAt: Date = Date(),
        modifiedAt: Date = Date()
    ) {
        self.date = date
        self.dayStart = dayStart
        self.dayEnd = dayEnd
        self.activities = activities
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
    }

    // MARK: - 派生属性

    /// 当天可用分钟数：dayEnd - dayStart。
    var availableMinutes: Int {
        dayEnd - dayStart
    }

    /// 用户期望时长总和：Σ activity.length。
    var totalPlannedMinutes: Int {
        activities.reduce(0) { $0 + $1.length }
    }

    /// 优化后时长总和：Σ activity.optLen。
    var totalOptimalMinutes: Int {
        activities.reduce(0) { $0 + $1.optLen }
    }

    /// 计划溢出量：max(0, totalPlanned - available)，UI 用以显示警告。
    var totalOverrun: Int {
        max(0, totalPlannedMinutes - availableMinutes)
    }

    /// 当前正在执行的活动索引（第一个 status == .active 的）。
    var activeIndex: Int? {
        activities.firstIndex { $0.status == .active }
    }

    /// 延迟分析结果（见 Summary 嵌套类型）。
    var summary: Summary {
        let delayed = activities.reduce(0) { partial, activity in
            guard activity.status == .done, let delay = activity.delay(on: date) else {
                return partial
            }

            return partial + max(0, delay)
        }

        let extras = activities.reduce(0) { partial, activity in
            guard activity.status == .done, let overtime = activity.overtime else {
                return partial
            }

            return partial + max(0, overtime)
        }

        let lost = activities.reduce(0) { partial, activity in
            guard activity.status == .skipped else {
                return partial
            }

            return partial + activity.length
        }

        return Summary(delayed: delayed, extras: extras, lost: lost)
    }

    /// 日终汇总指标（SPEC §2.5 / §4.5）。
    struct Summary: Equatable, Sendable {
        var delayed: Int             // 迟到总分钟数
        var extras: Int              // 超时总分钟数
        var lost: Int                // 跳过损失总分钟数
    }
}

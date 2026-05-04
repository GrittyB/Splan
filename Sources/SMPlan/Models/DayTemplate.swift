// DayTemplate.swift — 一整天的活动模板（多个 ActivityTemplate 的有序集合 + 可选时段）
import Foundation

/// 日级别模板：保存一天的 dayStart/dayEnd 与一组活动模板；可整体套用到空白一天。
struct DayTemplate: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var name: String
    var dayStart: Int?           // 分钟数，nil 表示沿用当前计划的起止
    var dayEnd: Int?
    var items: [ActivityTemplate]

    init(
        id: UUID = UUID(),
        name: String,
        dayStart: Int? = nil,
        dayEnd: Int? = nil,
        items: [ActivityTemplate] = []
    ) {
        self.id = id
        self.name = name
        self.dayStart = dayStart
        self.dayEnd = dayEnd
        self.items = items
    }

    /// 合计总时长（分钟），用于 UI 显示。
    var totalMinutes: Int {
        items.reduce(0) { $0 + $1.length }
    }
}

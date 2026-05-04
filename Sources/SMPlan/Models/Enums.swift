// Enums.swift — 活动类型、活动状态的枚举定义（SPEC §4.1 / §4.2）
import Foundation

/// 活动的调度类型，决定其 start/duration 是否可被算法改动。
enum ActivityType: String, Codable, CaseIterable, Hashable, Sendable {
    case flexible = "flex"
    case fixed = "F"
    case rigid = "R"
    case fixedRigid = "FR"

    /// UI 标签："" / "F" / "R" / "F+R"，用于表格 Flags 列展示。
    var displayLabel: String {
        switch self {
        case .flexible:
            return ""
        case .fixed:
            return "F"
        case .rigid:
            return "R"
        case .fixedRigid:
            return "F+R"
        }
    }

    /// 是否锁定开始时间（.fixed 或 .fixedRigid 为 true）。
    var hasFixedStart: Bool {
        switch self {
        case .fixed, .fixedRigid:
            return true
        case .flexible, .rigid:
            return false
        }
    }

    /// 是否锁定时长（.rigid 或 .fixedRigid 为 true）。
    var hasFixedDuration: Bool {
        switch self {
        case .rigid, .fixedRigid:
            return true
        case .flexible, .fixed:
            return false
        }
    }
}

/// 活动的执行状态，随用户操作（Begin/Terminate/Skip）及调度器改变。
enum ActivityStatus: String, Codable, Hashable, Sendable {
    case pending = "pending"
    case active = "active"
    case done = "done"
    case skipped = "skipped"
}

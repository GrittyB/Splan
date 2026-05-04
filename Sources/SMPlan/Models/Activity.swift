// Activity.swift — 单个活动的数据模型（SPEC §4.3）
import Foundation

/// 表示一个时间规划条目，承载用户输入字段和算法优化后的 opt 字段。
struct Activity: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var name: String
    var length: Int                  // 用户期望时长（分钟）
    var type: ActivityType
    var weight: Double               // 权重，>= 0.1，越大压缩时越少砍
    var fixedStart: Int?             // Fixed/FR 的固定开始（分钟数）
    var optLen: Int                  // 调度器计算的优化时长
    var optStart: Int                // 调度器计算的优化开始（分钟数）
    var actualStart: Date?           // Begin 时记录
    var actualEnd: Date?             // Terminate 时记录
    var status: ActivityStatus

    /// 新建一个默认的 pending flex 活动；id 自动生成、weight 默认 1.0。
    init(
        id: UUID = UUID(),
        name: String,
        length: Int,
        type: ActivityType = .flexible,
        weight: Double = 1.0,
        fixedStart: Int? = nil,
        optLen: Int? = nil,
        optStart: Int = 0,
        actualStart: Date? = nil,
        actualEnd: Date? = nil,
        status: ActivityStatus = .pending
    ) {
        self.id = id
        self.name = name
        self.length = max(0, length)
        self.type = type
        self.weight = max(0.1, weight)
        self.fixedStart = type.hasFixedStart ? fixedStart : nil
        self.optLen = max(0, optLen ?? (type.hasFixedDuration ? max(0, length) : max(0, length)))
        self.optStart = optStart
        self.actualStart = actualStart
        self.actualEnd = actualEnd
        self.status = status

        if type == .rigid || type == .fixedRigid {
            self.optLen = self.length
        }
    }

    // MARK: - 派生属性（只读）

    /// 压缩/扩展量：optLen - length，负值表示压缩，正值表示扩展。
    var optShift: Int {
        optLen - length
    }

    /// 优化结束分钟数：optStart + optLen。
    var optEnd: Int {
        optStart + optLen
    }

    /// 实际时长（分钟），需 actualStart 与 actualEnd 都存在才返回。
    var actualDuration: Int? {
        guard let actualStart, let actualEnd else {
            return nil
        }

        return max(0, Int((actualEnd.timeIntervalSince(actualStart) / 60.0).rounded()))
    }

    /// 实际完成度：actualDuration / optLen × 100，两者都存在才返回。
    var percent: Double? {
        guard let actualDuration, optLen > 0 else {
            return nil
        }

        return (Double(actualDuration) / Double(optLen)) * 100.0
    }

    /// 超时分钟数：actualDuration - optLen，nil 表示未完成。
    var overtime: Int? {
        guard let actualDuration else {
            return nil
        }

        return actualDuration - optLen
    }

    /// 迟到分钟数：actualStart 对应当日分钟 - optStart，正值表示迟到。
    func delay(on date: String) -> Int? {
        guard let actualStart, let actualMinutes = TimeUtils.minutes(from: actualStart, onDay: date) else {
            return nil
        }

        return actualMinutes - optStart
    }
}

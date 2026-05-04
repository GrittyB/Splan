// Segment.swift — 段结构与段内分配逻辑（SPEC §6.4 / §6.5 / §6.6）
import Foundation

/// 被 Fixed 锚点切分后的一段连续时间窗口，内部只含 flex/rigid 活动。
struct Segment: Hashable, Sendable {
    var start: Int                   // 段起始分钟数
    var end: Int                     // 段结束分钟数
    var indices: [Int]               // 参与分配的 activity 下标（activities 数组内）

    /// 段可用分钟数：end - start；若 <= 0 表示该段不可满足。
    var available: Int {
        end - start
    }
}

enum SegmentDistributor {

    /// 段内分配主函数：设置 rigid → 计算 excess → 压缩/扩展 flex → 修正舍入 → 按序分配 optStart。
    static func distribute(
        segment: Segment,
        activities: inout [Activity]
    ) {
        guard !segment.indices.isEmpty else {
            return
        }

        if segment.available <= 0 {
            markSegmentUnsatisfiable(segment: segment, activities: &activities)
            return
        }

        let rigidIndices = segment.indices.filter { activities[$0].type == .rigid }
        let flexIndices = segment.indices.filter { activities[$0].type != .rigid }
        let rigidTotal = rigidIndices.reduce(0) { $0 + activities[$1].length }
        let flexDesired = flexIndices.reduce(0) { $0 + activities[$1].length }
        let availableForFlex = segment.available - rigidTotal

        for index in rigidIndices {
            activities[index].optLen = activities[index].length
        }

        if flexIndices.isEmpty {
            absorbRoundingError(segment: segment, flexIndices: [], activities: &activities)
            assignStartTimes(segment: segment, activities: &activities)
            return
        }

        if availableForFlex <= 0 {
            for index in flexIndices {
                activities[index].optLen = 0
                if activities[index].status == .pending {
                    activities[index].status = .skipped
                }
            }
            assignStartTimes(segment: segment, activities: &activities)
            return
        }

        let excess = flexDesired - availableForFlex
        if excess > 0 {
            compressFlex(indices: flexIndices, excess: excess, activities: &activities)
        } else if excess < 0 {
            expandFlex(indices: flexIndices, availableForFlex: availableForFlex, flexDesired: flexDesired, activities: &activities)
        } else {
            for index in flexIndices {
                activities[index].optLen = activities[index].length
            }
        }

        absorbRoundingError(segment: segment, flexIndices: flexIndices, activities: &activities)
        assignStartTimes(segment: segment, activities: &activities)
    }

    /// 段不可满足（available <= 0）时：所有活动 optLen=0、status 由 pending 转 skipped。
    static func markSegmentUnsatisfiable(
        segment: Segment,
        activities: inout [Activity]
    ) {
        for index in segment.indices {
            activities[index].optLen = 0
            activities[index].optStart = segment.start
            if activities[index].status == .pending {
                activities[index].status = .skipped
            }
        }
    }

    /// 压缩 flex：权重反比公式 + 级联跳过（< 15min 整体砍掉并回收长度，重启分配）。
    static func compressFlex(
        indices: [Int],
        excess: Int,
        activities: inout [Activity]
    ) {
        var remainingExcess = excess
        var skipSet = Set<Int>()

        for _ in 0..<indices.count {
            let active = indices.filter { !skipSet.contains($0) }
            guard !active.isEmpty else {
                break
            }

            let totalCompressibility = active.reduce(0.0) { partial, index in
                partial + (Double(activities[index].length) / activities[index].weight)
            }

            if totalCompressibility == 0 {
                for index in active {
                    activities[index].optLen = activities[index].length
                    if activities[index].status == .skipped {
                        activities[index].status = .pending
                    }
                }
                break
            }

            var cascaded = false
            for index in active {
                let compressibility = Double(activities[index].length) / activities[index].weight
                let share = compressibility / totalCompressibility
                let cut = Int((share * Double(remainingExcess)).rounded())
                let newLength = activities[index].length - cut

                if newLength < 15 {
                    activities[index].optLen = 0
                    if activities[index].status == .pending || activities[index].status == .skipped {
                        activities[index].status = .skipped
                    }
                    skipSet.insert(index)
                    remainingExcess -= activities[index].length
                    cascaded = true
                    break
                }

                activities[index].optLen = newLength
            }

            if !cascaded {
                break
            }
        }

        let survivors = indices.filter { !skipSet.contains($0) }
        if remainingExcess < 0 {
            redistributeSurplus(survivors: survivors, surplus: -remainingExcess, activities: &activities)
        }
    }

    /// 级联跳过后若 remainingExcess < 0，把多余时间按比例分回幸存 flex。
    static func redistributeSurplus(
        survivors: [Int],
        surplus: Int,
        activities: inout [Activity]
    ) {
        guard !survivors.isEmpty else {
            return
        }

        let totalDesired = survivors.reduce(0) { $0 + activities[$1].length }
        guard totalDesired > 0 else {
            return
        }

        let ratio = Double(totalDesired + surplus) / Double(totalDesired)
        for index in survivors {
            activities[index].optLen = Int((Double(activities[index].length) * ratio).rounded())
        }
    }

    /// 扩展 flex：availableForFlex > flexDesired 时按比例放大。
    static func expandFlex(
        indices: [Int],
        availableForFlex: Int,
        flexDesired: Int,
        activities: inout [Activity]
    ) {
        guard flexDesired > 0 else {
            for index in indices {
                activities[index].optLen = 0
            }
            return
        }

        let ratio = Double(availableForFlex) / Double(flexDesired)
        for index in indices {
            activities[index].optLen = Int((Double(activities[index].length) * ratio).rounded())
        }
    }

    /// 舍入修正：把段内 Σ optLen 与 available 的差值加到最大的 flex 块（optLen > 0）。
    static func absorbRoundingError(
        segment: Segment,
        flexIndices: [Int],
        activities: inout [Activity]
    ) {
        let total = segment.indices.reduce(0) { $0 + activities[$1].optLen }
        let diff = segment.available - total
        guard diff != 0 else {
            return
        }

        let largestFlex = flexIndices
            .filter { activities[$0].optLen > 0 }
            .max { lhs, rhs in
                activities[lhs].optLen < activities[rhs].optLen
            }

        guard let largestFlex else {
            return
        }

        activities[largestFlex].optLen = max(0, activities[largestFlex].optLen + diff)
    }

    /// 按 indices 顺序把 optStart 从 segment.start 连续排布到段末。
    static func assignStartTimes(
        segment: Segment,
        activities: inout [Activity]
    ) {
        var cursor = segment.start
        for index in segment.indices {
            activities[index].optStart = cursor
            cursor += activities[index].optLen
        }
    }
}

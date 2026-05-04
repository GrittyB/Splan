// PlanViewModel.swift — 连接 UI、算法、存储的中介（SPEC §3.3）
import Foundation
import Observation

/// 应用主 ViewModel：持有当前 DayPlan，暴露所有用户操作，内部调用 Scheduler + JSONStorage。
@MainActor
@Observable
final class PlanViewModel {

    /// 当前展示/编辑的 DayPlan；所有操作后立即 recalc + 自动保存。
    var plan: DayPlan

    /// 当前选中行索引（UI 导航光标），nil 表示无选中。
    var selectedIndex: Int?

    /// 当前正在编辑的草稿；nil 表示没有打开编辑弹窗。
    var editingDraft: Activity?
    var editingIndex: Int?

    /// 状态栏上的提示或错误信息。
    var statusMessage: String?

    /// 撤销/重做栈，单层 snapshot（见 §7.5 与 §15）。
    @ObservationIgnored
    private var undoStack: [DayPlan] = []
    @ObservationIgnored
    private var redoStack: [DayPlan] = []

    @ObservationIgnored
    private let storage: JSONStorage
    @ObservationIgnored
    private let notifications: NotificationService?

    /// 注入依赖：存储层 + 可选通知服务；初始 plan 由外部（SMPlanApp）加载或创建。
    init(plan: DayPlan, storage: JSONStorage, notifications: NotificationService? = nil) {
        self.storage = storage
        self.notifications = notifications
        self.plan = Scheduler.recalculate(plan)
        self.selectedIndex = self.plan.activities.isEmpty ? nil : 0
        notifications?.viewModel = self
    }

    // MARK: - 生命周期

    /// 加载某日计划；不存在则创建空白模板（dayStart=10:30, dayEnd=24:00 的默认）。
    func loadDay(_ date: String) {
        do {
            if let loaded = try storage.load(date: date) {
                plan = Scheduler.recalculate(loaded)
            } else {
                plan = blankPlan(for: date)
            }
            selectedIndex = plan.activities.isEmpty ? nil : 0
            editingDraft = nil
            editingIndex = nil
            statusMessage = nil
            notifications?.reschedule(for: plan)
        } catch {
            statusMessage = "加载失败：\(error.localizedDescription)"
            plan = blankPlan(for: date)
        }
    }

    /// 把当前 plan 原子写入磁盘；modifiedAt 自动更新为 now。
    func save() {
        do {
            plan.modifiedAt = Date()
            try storage.save(plan)
        } catch {
            statusMessage = "保存失败：\(error.localizedDescription)"
        }
    }

    /// 执行 Scheduler.recalculate 并触发通知重排；每次用户操作后调用。
    func recalc() {
        plan = Scheduler.recalculate(plan)
        save()
        notifications?.reschedule(for: plan)
    }

    // MARK: - 日期导航

    /// 切换到前一天（date - 1）：保存当前 → 加载目标日期。
    func previousDay() {
        save()
        guard let date = shiftedDateString(from: plan.date, by: -1) else {
            return
        }
        loadDay(date)
    }

    /// 切换到后一天（date + 1）。
    func nextDay() {
        save()
        guard let date = shiftedDateString(from: plan.date, by: 1) else {
            return
        }
        loadDay(date)
    }

    /// 回到今天（TimeUtils.todayString()）。
    func jumpToToday() {
        save()
        loadDay(TimeUtils.todayString())
    }

    // MARK: - 活动 CRUD（SPEC §2.3）

    /// 新建活动并追加到末尾；弹出 EditActivitySheet 编辑。
    func addActivity(_ activity: Activity) {
        pushUndoSnapshot()
        plan.activities.append(activity)
        selectedIndex = plan.activities.count - 1
        recalc()
    }

    /// 删除给定索引的活动；越界静默返回。
    func deleteActivity(at index: Int) {
        guard plan.activities.indices.contains(index) else {
            return
        }

        pushUndoSnapshot()
        plan.activities.remove(at: index)
        selectedIndex = plan.activities.isEmpty ? nil : min(index, plan.activities.count - 1)
        recalc()
    }

    /// 在给定索引之前插入活动（其他活动顺延）。
    func insertActivity(_ activity: Activity, at index: Int) {
        pushUndoSnapshot()
        let insertionIndex = max(0, min(index, plan.activities.count))
        plan.activities.insert(activity, at: insertionIndex)
        selectedIndex = insertionIndex
        recalc()
    }

    /// 用新值替换给定索引的活动（保留 id 与执行字段）。
    func editActivity(at index: Int, newValue: Activity) {
        guard plan.activities.indices.contains(index) else {
            return
        }

        pushUndoSnapshot()
        let existing = plan.activities[index]
        plan.activities[index] = Activity(
            id: existing.id,
            name: newValue.name,
            length: newValue.length,
            type: newValue.type,
            weight: newValue.weight,
            fixedStart: newValue.fixedStart,
            optLen: existing.optLen,
            optStart: existing.optStart,
            actualStart: existing.actualStart,
            actualEnd: existing.actualEnd,
            status: existing.status
        )
        selectedIndex = index
        editingDraft = nil
        editingIndex = nil
        recalc()
    }

    /// 将指定活动在 splitMinutes 处拆成两段（前段时长=splitMinutes，后段=原 length-split）。
    func splitActivity(at index: Int, splitMinutes: Int) {
        guard plan.activities.indices.contains(index) else {
            return
        }

        let activity = plan.activities[index]
        guard splitMinutes > 0, splitMinutes < activity.length else {
            return
        }

        pushUndoSnapshot()
        var first = activity
        first.length = splitMinutes
        first.optLen = min(first.optLen, splitMinutes)
        first.actualStart = nil
        first.actualEnd = nil
        first.status = .pending

        var second = activity
        second.id = UUID()
        second.length = activity.length - splitMinutes
        second.optLen = min(second.optLen, second.length)
        second.actualStart = nil
        second.actualEnd = nil
        second.status = .pending

        plan.activities[index] = first
        plan.activities.insert(second, at: index + 1)
        selectedIndex = index
        recalc()
    }

    /// 合并指定活动与其下一个（name 拼接，length 相加）。
    func mergeWithNext(at index: Int) {
        guard plan.activities.indices.contains(index),
              plan.activities.indices.contains(index + 1) else {
            return
        }

        pushUndoSnapshot()
        let first = plan.activities[index]
        let second = plan.activities[index + 1]
        var merged = first
        merged.name = "\(first.name) + \(second.name)"
        merged.length = first.length + second.length
        merged.optLen = first.optLen + second.optLen
        merged.status = .pending
        merged.actualStart = nil
        merged.actualEnd = nil

        plan.activities[index] = merged
        plan.activities.remove(at: index + 1)
        selectedIndex = index
        recalc()
    }

    /// 复制给定索引的活动，作为一份全新的 pending 项插到其后（新 id，执行字段清零）。
    func duplicateActivity(at index: Int) {
        guard plan.activities.indices.contains(index) else {
            return
        }

        pushUndoSnapshot()
        var copy = plan.activities[index]
        copy.id = UUID()
        copy.status = .pending
        copy.actualStart = nil
        copy.actualEnd = nil
        // fixedStart 原样保留会导致两个活动抢同一时刻，复制后去掉 F 锁（保留 R 锁）。
        if copy.type == .fixed {
            copy.type = .flexible
            copy.fixedStart = nil
        } else if copy.type == .fixedRigid {
            copy.type = .rigid
            copy.fixedStart = nil
        }
        plan.activities.insert(copy, at: index + 1)
        selectedIndex = index + 1
        recalc()
    }

    /// 上下移动活动顺序（offset = ±1 典型值）。
    func moveActivity(at index: Int, by offset: Int) {
        guard plan.activities.indices.contains(index) else {
            return
        }

        let destination = index + offset
        guard plan.activities.indices.contains(destination) else {
            return
        }

        pushUndoSnapshot()
        let activity = plan.activities.remove(at: index)
        plan.activities.insert(activity, at: destination)
        selectedIndex = destination
        recalc()
    }

    /// 重命名活动（仅改 name 字段）。
    func renameActivity(at index: Int, to newName: String) {
        guard plan.activities.indices.contains(index) else {
            return
        }

        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return
        }

        pushUndoSnapshot()
        plan.activities[index].name = trimmed
        recalc()
    }

    // MARK: - 类型与权重切换

    /// 循环切换 Fixed 标记：flex→fixed→fixedRigid→flex；fixed 时询问用户固定开始时间。
    func toggleFixed(at index: Int, fixedStart: Int?) {
        guard plan.activities.indices.contains(index) else {
            return
        }

        pushUndoSnapshot()
        switch plan.activities[index].type {
        case .flexible:
            plan.activities[index].type = .fixed
            plan.activities[index].fixedStart = fixedStart ?? plan.activities[index].optStart
        case .rigid:
            plan.activities[index].type = .fixedRigid
            plan.activities[index].fixedStart = fixedStart ?? plan.activities[index].optStart
        case .fixed:
            plan.activities[index].type = .flexible
            plan.activities[index].fixedStart = nil
        case .fixedRigid:
            plan.activities[index].type = .rigid
            plan.activities[index].fixedStart = nil
        }
        recalc()
    }

    /// 循环切换 Rigid 标记：flex→rigid→fixedRigid→flex。
    func toggleRigid(at index: Int) {
        guard plan.activities.indices.contains(index) else {
            return
        }

        pushUndoSnapshot()
        switch plan.activities[index].type {
        case .flexible:
            plan.activities[index].type = .rigid
        case .fixed:
            plan.activities[index].type = .fixedRigid
        case .rigid:
            plan.activities[index].type = .flexible
        case .fixedRigid:
            plan.activities[index].type = .fixed
        }
        recalc()
    }

    /// 设置权重（clamp 到 >= 0.1）。
    func setWeight(at index: Int, weight: Double) {
        guard plan.activities.indices.contains(index) else {
            return
        }

        pushUndoSnapshot()
        plan.activities[index].weight = max(0.1, weight)
        recalc()
    }

    /// 修改期望时长（length 字段），触发重算。
    func adjustLength(at index: Int, newLength: Int) {
        guard plan.activities.indices.contains(index) else {
            return
        }

        pushUndoSnapshot()
        plan.activities[index].length = max(0, newLength)
        recalc()
    }

    /// 修改今日起止时间（分钟数），dayEnd 可 > 1440 以跨午夜；触发重算。
    func setDayRange(start: Int, end: Int) {
        pushUndoSnapshot()
        plan.dayStart = max(0, start)
        plan.dayEnd = max(plan.dayStart + 1, end)
        recalc()
    }

    // MARK: - 日模板套用

    /// 把 DayTemplate 套到当前日程。
    /// - Parameters:
    ///   - template: 要套用的日模板。
    ///   - replacing: true 清空现有活动并替换；false 追加到末尾。
    func applyDayTemplate(_ template: DayTemplate, replacing: Bool) {
        pushUndoSnapshot()
        if replacing {
            plan.activities.removeAll()
            if let start = template.dayStart {
                plan.dayStart = max(0, start)
            }
            if let end = template.dayEnd {
                plan.dayEnd = max(plan.dayStart + 1, end)
            }
        }
        for item in template.items {
            plan.activities.append(item.makeActivity())
        }
        if !plan.activities.isEmpty {
            selectedIndex = replacing ? 0 : plan.activities.count - template.items.count
        }
        recalc()
    }

    /// 把当前一天快照为 DayTemplate（不落盘，调用方负责交给 DayTemplateStore）。
    func snapshotDayAsTemplate(name: String) -> DayTemplate {
        let items = plan.activities.map { activity in
            ActivityTemplate(
                name: activity.name,
                length: activity.length,
                type: activity.type,
                weight: activity.weight,
                fixedStart: activity.fixedStart
            )
        }
        return DayTemplate(
            name: name,
            dayStart: plan.dayStart,
            dayEnd: plan.dayEnd,
            items: items
        )
    }

    // MARK: - 执行追踪（SPEC §2.4）

    /// 开始执行：status → .active、actualStart = now；若 delay > 15 发迟到通知。
    func beginActivity(at index: Int, now: Date = Date()) {
        guard plan.activities.indices.contains(index),
              plan.activities[index].status == .pending,
              activeActivityIndex == nil else {
            return
        }

        pushUndoSnapshot()
        let expectedStart = plan.activities[index].optStart
        let actualStart = TimeUtils.minutes(from: now, onDay: plan.date) ?? expectedStart

        plan.activities[index].status = .active
        plan.activities[index].actualStart = now
        plan.activities[index].actualEnd = nil
        selectedIndex = index
        recalc()

        let delay = actualStart - expectedStart
        if delay > 15 {
            notifications?.postLateStart(activity: plan.activities[index], delay: delay)
        }
    }

    /// 开始下一个 pending 活动（⌘⌥B 路径）：找到第一个 pending 并调用 beginActivity。
    func beginNext(now: Date = Date()) {
        guard let index = plan.activities.firstIndex(where: { $0.status == .pending }) else {
            return
        }
        beginActivity(at: index, now: now)
    }

    /// 结束当前 active：status → .done、actualEnd = now；重算使差值被后续吸收。
    func terminateCurrent(now: Date = Date()) {
        guard let index = activeActivityIndex else {
            return
        }

        pushUndoSnapshot()
        plan.activities[index].status = .done
        plan.activities[index].actualEnd = now
        selectedIndex = index
        recalc()

        if plan.activities.allSatisfy({ $0.status == .done || $0.status == .skipped }) {
            notifications?.postDayComplete(summary: plan.summary)
        }
    }

    /// 手动跳过某活动：status → .skipped，时长回收给后续块。
    func skipActivity(at index: Int) {
        guard plan.activities.indices.contains(index),
              plan.activities[index].status == .pending || plan.activities[index].status == .active else {
            return
        }

        pushUndoSnapshot()
        plan.activities[index].status = .skipped
        plan.activities[index].actualStart = nil
        plan.activities[index].actualEnd = nil
        plan.activities[index].optLen = 0
        selectedIndex = index
        recalc()
    }

    /// ⌘⌥S 路径：打开主窗口并进入第一个 pending 活动的编辑态。
    func editTodayPlan() {
        if let index = plan.activities.firstIndex(where: { $0.status == .pending }) {
            selectedIndex = index
            startEditing(at: index)
        } else {
            startAddingActivity()
        }
    }

    // MARK: - Undo / Redo

    /// 在"破坏性"操作前调用：当前 plan 推入 undo 栈，清空 redo 栈。
    private func pushUndoSnapshot() {
        undoStack.append(plan)
        redoStack.removeAll()
    }

    /// 撤销上一步操作（⌘Z）。
    func undo() {
        guard let previous = undoStack.popLast() else {
            return
        }

        redoStack.append(plan)
        plan = previous
        selectedIndex = plan.activities.isEmpty ? nil : min(selectedIndex ?? 0, plan.activities.count - 1)
        notifications?.reschedule(for: plan)
        save()
    }

    /// 重做（⌘⇧Z）。
    func redo() {
        guard let next = redoStack.popLast() else {
            return
        }

        undoStack.append(plan)
        plan = next
        selectedIndex = plan.activities.isEmpty ? nil : min(selectedIndex ?? 0, plan.activities.count - 1)
        notifications?.reschedule(for: plan)
        save()
    }

    // MARK: - 导出

    /// 导出到 Obsidian Daily 笔记；失败时把错误显示在状态栏而不是崩溃。
    func exportToObsidian() {
        do {
            let exporter = MarkdownExporter()
            let file = AppPaths.dailyNote(for: plan.date)
            try AppPaths.ensureDirectory(file.deletingLastPathComponent())
            try exporter.export(plan: plan, to: file)
            statusMessage = "已导出到 \(file.lastPathComponent)"
        } catch {
            statusMessage = "导出失败：\(error.localizedDescription)"
        }
    }

    var activeActivityIndex: Int? {
        plan.activeIndex
    }

    func startAddingActivity() {
        editingIndex = nil
        editingDraft = Activity(name: "", length: 30)
    }

    func startEditing(at index: Int) {
        guard plan.activities.indices.contains(index) else {
            return
        }

        editingIndex = index
        editingDraft = plan.activities[index]
    }

    func cancelEditing() {
        editingDraft = nil
        editingIndex = nil
    }

    private func blankPlan(for date: String) -> DayPlan {
        DayPlan(date: date, dayStart: 630, dayEnd: 1440)
    }

    private func shiftedDateString(from date: String, by days: Int) -> String? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"

        guard let base = formatter.date(from: date),
              let shifted = Calendar(identifier: .gregorian).date(byAdding: .day, value: days, to: base) else {
            return nil
        }

        return formatter.string(from: shifted)
    }
}

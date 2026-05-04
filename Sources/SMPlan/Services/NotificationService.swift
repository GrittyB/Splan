// NotificationService.swift — UserNotifications 封装（SPEC §9）
import Foundation
import UserNotifications

/// 系统通知服务：权限申请 + 5 类事件调度 + 可交互 action。
@MainActor
final class NotificationService: NSObject {
    weak var viewModel: PlanViewModel?

    private let center = UNUserNotificationCenter.current()

    /// 通知 identifier 前缀与事件标签，用于去重与路由。
    enum Event: String, CaseIterable {
        case endingSoon = "endingSoon"           // 活动即将结束（剩 5 min）
        case fixedStartingSoon = "fixedStart"    // Fixed 活动前 2 min
        case overtime = "overtime"               // 实际超出 optLen 10 min
        case lateStart = "lateStart"             // Begin 时 delay > 15 min
        case dayComplete = "dayComplete"         // 日程全部结束
    }

    /// 初始化时注册 action categories 与 delegate。
    override init() {
        super.init()

        let begin = UNNotificationAction(identifier: "begin", title: "Begin")
        let skip = UNNotificationAction(identifier: "skip", title: "Skip")
        let category = UNNotificationCategory(
            identifier: "smplan.actionable",
            actions: [begin, skip],
            intentIdentifiers: []
        )
        center.setNotificationCategories([category])
        center.delegate = self
    }

    // MARK: - 权限

    /// 请求 .alert + .sound 权限；无论是否通过都不阻塞其他功能。
    func requestAuthorization() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    /// 查询当前授权状态，供 UI 显示"通知已禁用"提示。
    func currentAuthorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    // MARK: - 调度

    /// 重排所有通知：先清空 pending，再根据当前 DayPlan 重新注册。
    func reschedule(for plan: DayPlan) {
        center.removeAllPendingNotificationRequests()

        for (index, activity) in plan.activities.enumerated() {
            switch activity.status {
            case .active:
                let next = plan.activities.dropFirst(index + 1).first(where: { $0.status == .pending })
                scheduleEndingSoon(activity: activity, next: next, on: plan.date)
                scheduleOvertime(activity: activity)
            case .pending:
                if activity.type.hasFixedStart {
                    scheduleFixedStartingSoon(activity: activity, on: plan.date)
                }
            case .done, .skipped:
                break
            }
        }
    }

    /// 清除某活动相关的所有 pending 通知（按 identifier 前缀匹配）。
    func clearNotifications(for activityId: UUID) {
        let identifiers = Event.allCases.map { makeIdentifier(activityId: activityId, event: $0) }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    // MARK: - 单事件调度（被 reschedule 内部调用）

    /// 活动即将结束（剩 5 min）：标题 "⏰ {name} 即将结束"，声音来自偏好。
    private func scheduleEndingSoon(activity: Activity, next: Activity?, on date: String) {
        guard activity.optLen > 0,
              let start = activity.actualStart ?? TimeUtils.date(onDay: date, minutes: activity.optStart) else {
            return
        }

        let fireDate = start.addingTimeInterval(TimeInterval(max(0, activity.optLen - 5) * 60))
        let interval = fireDate.timeIntervalSinceNow
        guard interval > 0 else {
            return
        }

        let content = UNMutableNotificationContent()
        content.title = "⏰ \(activity.name) 即将结束"
        content.body = next.map { "还剩 5 分钟，准备切换到 \($0.name)" } ?? "还剩 5 分钟，今天的节奏保持得不错"
        content.sound = resolvedSound(for: .endingSoon)
        content.categoryIdentifier = "smplan.actionable"

        let request = UNNotificationRequest(
            identifier: makeIdentifier(activityId: activity.id, event: .endingSoon),
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        )
        center.add(request)
    }

    /// Fixed 活动开始前 2 min：标题 "🎯 {name} 即将开始"，Ping.aiff 声音。
    private func scheduleFixedStartingSoon(activity: Activity, on date: String) {
        guard let fixedStart = activity.fixedStart,
              let fireDate = TimeUtils.date(onDay: date, minutes: fixedStart - 2) else {
            return
        }

        let interval = fireDate.timeIntervalSinceNow
        guard interval > 0 else {
            return
        }

        let content = UNMutableNotificationContent()
        content.title = "🎯 \(activity.name) 即将开始"
        content.body = "\(TimeUtils.formatTime(fixedStart)) 开始"
        content.sound = resolvedSound(for: .fixedStartingSoon)
        content.categoryIdentifier = "smplan.actionable"

        let request = UNNotificationRequest(
            identifier: makeIdentifier(activityId: activity.id, event: .fixedStartingSoon),
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        )
        center.add(request)
    }

    /// 活动超时 10 min：标题 "⚠ {name} 已超时"，默认声音。
    private func scheduleOvertime(activity: Activity) {
        guard let actualStart = activity.actualStart,
              activity.optLen > 0 else {
            return
        }

        let fireDate = actualStart.addingTimeInterval(TimeInterval((activity.optLen + 10) * 60))
        let interval = fireDate.timeIntervalSinceNow
        guard interval > 0 else {
            return
        }

        let content = UNMutableNotificationContent()
        content.title = "⚠ \(activity.name) 已超时"
        content.body = "计划 \(activity.optLen)min，已用时即将超过计划 10 分钟"
        content.sound = resolvedSound(for: .overtime)
        content.categoryIdentifier = "smplan.actionable"

        let request = UNNotificationRequest(
            identifier: makeIdentifier(activityId: activity.id, event: .overtime),
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        )
        center.add(request)
    }

    /// 迟到 > 15 min：Begin 时立即发出，告知已自动压缩后续。
    func postLateStart(activity: Activity, delay: Int) {
        let content = UNMutableNotificationContent()
        content.title = "⚠ 迟到 \(delay) 分钟"
        content.body = "算法已自动压缩后续活动"
        content.sound = resolvedSound(for: .lateStart)

        let request = UNNotificationRequest(
            identifier: makeIdentifier(activityId: activity.id, event: .lateStart),
            content: content,
            trigger: nil
        )
        center.add(request)
    }

    /// 日程完成：所有活动 done/skipped 时发一次，展示延迟/损失汇总。
    func postDayComplete(summary: DayPlan.Summary) {
        let content = UNMutableNotificationContent()
        content.title = "✓ 今日完成"
        content.body = "延迟 \(summary.delayed)m · 损失 \(summary.lost)m"
        content.sound = resolvedSound(for: .dayComplete)

        let request = UNNotificationRequest(
            identifier: "smplan.dayComplete",
            content: content,
            trigger: nil
        )
        center.add(request)
    }

    // MARK: - 辅助

    /// 构造通知 identifier：smplan.{activityId}.{event}，便于去重。
    private func makeIdentifier(activityId: UUID, event: Event) -> String {
        "smplan.\(activityId.uuidString).\(event.rawValue)"
    }

    /// 根据 SoundPreferences 解析事件对应的 UNNotificationSound；silent 返回 nil。
    private func resolvedSound(for event: Event) -> UNNotificationSound? {
        switch SoundPreferences.shared.notificationSound(for: event) {
        case .silent:
            return nil
        case .named(let fileName):
            return UNNotificationSound(named: UNNotificationSoundName(fileName))
        }
    }
}

extension NotificationService: UNUserNotificationCenterDelegate {

    /// 用户点击 Begin / Skip 按钮时，路由到 PlanViewModel 对应方法。
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let identifier = response.notification.request.identifier
        let action = response.actionIdentifier

        Task { @MainActor [weak self] in
            guard let self else {
                return
            }

            let components = identifier.split(separator: ".")
            let activityId = components.count >= 3 ? UUID(uuidString: String(components[1])) : nil

            if action == "begin" {
                if let activityId,
                   let index = self.viewModel?.plan.activities.firstIndex(where: { $0.id == activityId }) {
                    self.viewModel?.beginActivity(at: index)
                } else {
                    self.viewModel?.beginNext()
                }
            } else if action == "skip" {
                if let activityId,
                   let index = self.viewModel?.plan.activities.firstIndex(where: { $0.id == activityId }) {
                    self.viewModel?.skipActivity(at: index)
                }
            }

        }
        completionHandler()
    }

    /// App 在前台时也允许弹横幅 + 声音。
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }
}

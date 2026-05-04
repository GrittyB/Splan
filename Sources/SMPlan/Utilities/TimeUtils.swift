// TimeUtils.swift — HH:MM ↔ 分钟数 ↔ Date 的转换工具（SPEC §16 允许 h > 23）
import Foundation

enum TimeUtils {
    /// "HH:MM" 解析为从午夜起的分钟数；支持 h > 23 表达跨午夜（如 "25:30"）。
    static func parseHHMM(_ text: String) -> Int? {
        let parts = text.split(separator: ":")
        guard parts.count == 2,
              let hours = Int(parts[0]),
              let minutes = Int(parts[1]),
              hours >= 0,
              (0..<60).contains(minutes) else {
            return nil
        }

        return (hours * 60) + minutes
    }

    /// 分钟数格式化为 "HH:MM"；允许 minutes >= 1440 时显示 25:30 这种跨午夜形式。
    static func formatTime(_ minutes: Int) -> String {
        let sign = minutes < 0 ? "-" : ""
        let absoluteMinutes = abs(minutes)
        let hours = absoluteMinutes / 60
        let mins = absoluteMinutes % 60
        return "\(sign)\(String(format: "%02d:%02d", hours, mins))"
    }

    /// 某分钟数对应到给定日期（"YYYY-MM-DD"）的 Date；用于与 actualStart 对齐比较。
    static func date(onDay dateString: String, minutes: Int) -> Date? {
        let formatter = makeDateFormatter()
        guard let dayDate = formatter.date(from: dateString) else {
            return nil
        }

        return calendar.date(byAdding: .minute, value: minutes, to: dayDate)
    }

    /// Date 转为该日期的分钟数（从午夜 0 点起计），跨日自动加 1440。
    static func minutes(from date: Date, onDay dateString: String) -> Int? {
        guard let dayDate = makeDateFormatter().date(from: dateString) else {
            return nil
        }

        let interval = date.timeIntervalSince(dayDate)
        return Int(floor(interval / 60.0))
    }

    /// 今天的日期字符串（本地时区），格式 "YYYY-MM-DD"。
    static func todayString() -> String {
        makeDateFormatter().string(from: Date())
    }

    /// 将一段分钟数格式化为 "Xh Ym"，用于状态栏倒计时/剩余时长展示。
    static func formatDuration(_ minutes: Int) -> String {
        let sign = minutes < 0 ? "-" : ""
        let absoluteMinutes = abs(minutes)
        let hours = absoluteMinutes / 60
        let mins = absoluteMinutes % 60

        if hours > 0 {
            return "\(sign)\(hours)h \(mins)m"
        }

        return "\(sign)\(mins)m"
    }

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }()

    private static func makeDateFormatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = .current
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }
}

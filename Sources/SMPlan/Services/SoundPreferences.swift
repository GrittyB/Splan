// SoundPreferences.swift — 通知提示音选择与持久化（配合 SPEC §9）
import Foundation
import AppKit

/// 单个可选的提示音：静音 / 指向 /System/Library/Sounds/*.aiff 下的某个系统音。
enum SoundOption: Hashable, Identifiable, Sendable {
    case silent
    case system(String)                    // 关联值是不带后缀的名字，如 "Ping"

    var id: String {
        switch self {
        case .silent: return "__silent__"
        case .system(let name): return name
        }
    }

    /// UI 显示名："Silent" / "Ping" / "Glass" 等。
    var displayName: String {
        switch self {
        case .silent: return "Silent"
        case .system(let name): return name
        }
    }

    /// UNNotificationSound 构造所需的文件名（带 .aiff）；silent 返回 nil。
    var notificationFileName: String? {
        switch self {
        case .silent: return nil
        case .system(let name): return "\(name).aiff"
        }
    }

    /// 序列化成存入 UserDefaults 的字符串；空串代表 silent。
    var persistedValue: String {
        switch self {
        case .silent: return ""
        case .system(let name): return name
        }
    }

    /// 反序列化：空串 → silent；否则视为系统声音名。
    static func from(persisted value: String) -> SoundOption {
        value.isEmpty ? .silent : .system(value)
    }

    /// 在 UI 上按下"试听"按钮时播放；silent 无动作。
    @MainActor
    func playPreview() {
        if case .system(let name) = self {
            NSSound(named: name)?.play()
        }
    }
}

/// 精选的 macOS 内建提示音列表，按用途顺序排列（短促的靠前）。
enum SoundLibrary {
    static let allOptions: [SoundOption] = [
        .silent,
        .system("Ping"),
        .system("Glass"),
        .system("Tink"),
        .system("Pop"),
        .system("Bottle"),
        .system("Morse"),
        .system("Submarine"),
        .system("Hero"),
        .system("Funk"),
        .system("Blow"),
        .system("Basso"),
        .system("Sosumi"),
        .system("Purr"),
        .system("Frog"),
    ]
}

/// 按 5 类事件保存的提示音偏好；单例共享给 NotificationService 与 PreferencesView。
@MainActor
@Observable
final class SoundPreferences {
    static let shared = SoundPreferences()

    /// 全局"启用通知声音"总开关；关闭后所有事件都视为 silent。
    var soundsEnabled: Bool {
        didSet { defaults.set(soundsEnabled, forKey: "smplan.sound.enabled") }
    }

    /// 每个事件当前选中的选项（UI 观测读，setOption 写）。
    private(set) var current: [NotificationService.Event: SoundOption] = [:]

    @ObservationIgnored
    private let defaults: UserDefaults

    /// 首次启动的默认映射：每类事件选一个语义贴合的声音。
    private static let fallback: [NotificationService.Event: SoundOption] = [
        .endingSoon: .system("Glass"),          // 清脆提醒
        .fixedStartingSoon: .system("Ping"),    // 短促警示
        .overtime: .system("Basso"),            // 低沉警告
        .lateStart: .system("Submarine"),       // 比较沉的警示
        .dayComplete: .system("Hero"),          // 胜利感
    ]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.soundsEnabled = (defaults.object(forKey: "smplan.sound.enabled") as? Bool) ?? true
        for event in NotificationService.Event.allCases {
            current[event] = loadStored(event: event)
        }
    }

    /// 读某事件当前选项；若 soundsEnabled=false，调用方应视为 silent。
    func option(for event: NotificationService.Event) -> SoundOption {
        current[event] ?? Self.fallback[event] ?? .silent
    }

    /// 修改某事件的选项并持久化。
    func setOption(_ option: SoundOption, for event: NotificationService.Event) {
        current[event] = option
        defaults.set(option.persistedValue, forKey: key(for: event))
    }

    /// 给 NotificationService 用：直接返回构造好的 UNNotificationSound（已合并总开关）。
    func notificationSound(for event: NotificationService.Event) -> UNNotificationSoundResolved {
        guard soundsEnabled else { return .silent }
        let option = option(for: event)
        guard let fileName = option.notificationFileName else { return .silent }
        return .named(fileName)
    }

    // MARK: - 私有

    private func loadStored(event: NotificationService.Event) -> SoundOption {
        if let raw = defaults.string(forKey: key(for: event)) {
            return SoundOption.from(persisted: raw)
        }
        return Self.fallback[event] ?? .silent
    }

    private func key(for event: NotificationService.Event) -> String {
        "smplan.sound.\(event.rawValue)"
    }
}

/// `SoundPreferences.notificationSound(for:)` 的返回类型，避免把 UserNotifications 的具体类型泄露到 UI 层。
enum UNNotificationSoundResolved: Sendable {
    case silent
    case named(String)
}

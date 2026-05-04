// AppPaths.swift — 解析 data 目录、Obsidian vault 路径（SPEC §5.1 / §11.1）
import Foundation

enum AppPaths {
    /// JSON 数据目录：优先 $SMPLAN_DATA_DIR，否则 ~/Library/Application Support/SMPlan/data。
    static func dataDirectory() -> URL {
        if let override = ProcessInfo.processInfo.environment["SMPLAN_DATA_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }

        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return base
            .appendingPathComponent("SMPlan", isDirectory: true)
            .appendingPathComponent("data", isDirectory: true)
    }

    /// 某日 JSON 文件路径：{dataDir}/YYYY-MM-DD.json。
    static func dayPlanFile(for date: String) -> URL {
        dataDirectory().appendingPathComponent("\(date).json")
    }

    /// Obsidian vault 根路径：$SMPLAN_VAULT_PATH → 偏好设置 → 默认 ~/NoSyncDoc/All in one。
    static func vaultPath() -> URL {
        if let override = ProcessInfo.processInfo.environment["SMPLAN_VAULT_PATH"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }

        return URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
            .appendingPathComponent("NoSyncDoc", isDirectory: true)
            .appendingPathComponent("All in one", isDirectory: true)
    }

    /// Obsidian Daily 笔记路径：{vault}/Daily/YYYY-MM-DD.md。
    static func dailyNote(for date: String) -> URL {
        vaultPath()
            .appendingPathComponent("Daily", isDirectory: true)
            .appendingPathComponent("\(date).md")
    }

    /// 若目录不存在则递归创建，失败时抛错。
    static func ensureDirectory(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
}

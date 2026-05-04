// JSONStorage.swift — DayPlan 的 JSON 持久化（SPEC §5）
import Foundation

/// 按天一个文件的 JSON 读写服务；写入使用临时文件 + rename 原子切换，防止崩溃损坏。
struct JSONStorage {

    /// 数据目录（默认 AppPaths.dataDirectory()），构造时注入方便测试。
    let directory: URL

    init(directory: URL = AppPaths.dataDirectory()) {
        self.directory = directory
    }

    // MARK: - 编解码器

    /// 返回配置好的 JSONEncoder：.prettyPrinted + .sortedKeys + .iso8601。
    private func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    /// 返回配置好的 JSONDecoder：.iso8601 日期策略。
    private func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    // MARK: - CRUD

    /// 加载某日的 DayPlan；文件不存在返回 nil，解析失败抛错。
    func load(date: String) throws -> DayPlan? {
        let fileURL = directory.appendingPathComponent("\(date).json")
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return nil
        }

        let data = try Data(contentsOf: fileURL)
        return try makeDecoder().decode(DayPlan.self, from: data)
    }

    /// 原子写入：编码 → 写 .tmp → replaceItemAt / moveItem 重命名，失败上抛。
    func save(_ plan: DayPlan) throws {
        try AppPaths.ensureDirectory(directory)

        let data = try makeEncoder().encode(plan)
        let fileURL = directory.appendingPathComponent("\(plan.date).json")
        let tempURL = directory.appendingPathComponent("\(plan.date).json.tmp")

        if FileManager.default.fileExists(atPath: tempURL.path) {
            try FileManager.default.removeItem(at: tempURL)
        }

        try data.write(to: tempURL)

        if FileManager.default.fileExists(atPath: fileURL.path) {
            _ = try FileManager.default.replaceItemAt(fileURL, withItemAt: tempURL)
        } else {
            try FileManager.default.moveItem(at: tempURL, to: fileURL)
        }
    }

    /// 删除某日文件，若文件不存在则静默返回。
    func delete(date: String) throws {
        let fileURL = directory.appendingPathComponent("\(date).json")
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return
        }

        try FileManager.default.removeItem(at: fileURL)
    }

    /// 列出所有已存在的日期（YYYY-MM-DD），按升序排列。
    func listDates() throws -> [String] {
        guard FileManager.default.fileExists(atPath: directory.path) else {
            return []
        }

        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .map { $0.deletingPathExtension().lastPathComponent }
            .sorted()
    }
}

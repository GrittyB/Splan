// DayTemplateStore.swift — 日级别模板的持久化与 CRUD（UserDefaults JSON 单字段）
import Foundation
import Observation

/// 单例日模板存储：用户自行创建，不预置种子。
@MainActor
@Observable
final class DayTemplateStore {
    static let shared = DayTemplateStore()

    /// 当前模板列表；任何突变都会走 save()。
    private(set) var templates: [DayTemplate]

    @ObservationIgnored
    private let defaults: UserDefaults
    @ObservationIgnored
    private let storageKey = "smplan.dayTemplates.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([DayTemplate].self, from: data) {
            self.templates = decoded
        } else {
            self.templates = []
        }
    }

    // MARK: - CRUD

    func add(_ template: DayTemplate) {
        templates.append(template)
        save()
    }

    func update(_ template: DayTemplate) {
        guard let index = templates.firstIndex(where: { $0.id == template.id }) else {
            return
        }
        templates[index] = template
        save()
    }

    func delete(_ template: DayTemplate) {
        templates.removeAll { $0.id == template.id }
        save()
    }

    func move(fromOffsets: IndexSet, toOffset: Int) {
        templates.move(fromOffsets: fromOffsets, toOffset: toOffset)
        save()
    }

    // MARK: - 私有

    private func save() {
        if let encoded = try? JSONEncoder().encode(templates) {
            defaults.set(encoded, forKey: storageKey)
        }
    }
}

// TemplateStore.swift — 活动模板的持久化与 CRUD（UserDefaults JSON 单字段）
import Foundation
import Observation

/// 单例模板存储：首次启动自动种子 5 个默认模板；UI 读写 `templates` 触发持久化。
@MainActor
@Observable
final class TemplateStore {
    static let shared = TemplateStore()

    /// 当前模板列表；任何突变都会走 save()。
    private(set) var templates: [ActivityTemplate]

    @ObservationIgnored
    private let defaults: UserDefaults
    @ObservationIgnored
    private let storageKey = "smplan.templates.v1"

    /// 初始化：从 defaults 反序列化；失败或空则用默认种子。
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([ActivityTemplate].self, from: data),
           !decoded.isEmpty {
            self.templates = decoded
        } else {
            self.templates = Self.defaultSeed
        }
    }

    // MARK: - CRUD

    /// 末尾追加一个模板。
    func add(_ template: ActivityTemplate) {
        templates.append(template)
        save()
    }

    /// 按 id 就地替换一个模板；找不到则无操作。
    func update(_ template: ActivityTemplate) {
        guard let index = templates.firstIndex(where: { $0.id == template.id }) else {
            return
        }
        templates[index] = template
        save()
    }

    /// 删除一个模板。
    func delete(_ template: ActivityTemplate) {
        templates.removeAll { $0.id == template.id }
        save()
    }

    /// 拖拽重排用：把 from 索引的模板挪到 to 之前。
    func move(fromOffsets: IndexSet, toOffset: Int) {
        templates.move(fromOffsets: fromOffsets, toOffset: toOffset)
        save()
    }

    /// 重置为默认种子模板。
    func resetToDefaults() {
        templates = Self.defaultSeed
        save()
    }

    // MARK: - 默认种子

    /// 首次启动时注入的 5 个常见模板；用户编辑后不会被覆盖（存储已有数据就跳过）。
    static let defaultSeed: [ActivityTemplate] = [
        ActivityTemplate(name: "Focus",   length: 50, icon: "target",               tint: .blue),
        ActivityTemplate(name: "Meeting", length: 30, icon: "person.2.fill",        tint: .purple),
        ActivityTemplate(name: "Break",   length: 15, icon: "cup.and.saucer.fill",  tint: .orange),
        ActivityTemplate(name: "Meal",    length: 45, icon: "fork.knife",           tint: .pink),
        ActivityTemplate(name: "Review",  length: 20, icon: "checklist",            tint: .green),
    ]

    // MARK: - 私有

    private func save() {
        if let encoded = try? JSONEncoder().encode(templates) {
            defaults.set(encoded, forKey: storageKey)
        }
    }
}

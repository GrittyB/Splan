// ActivityTemplate.swift — 可复用的活动模板（为快速添加与空状态模板提供数据源）
import Foundation
import SwiftUI

/// 模板颜色主题：UI 用固定调色板，避免让用户调 hex 色。
enum TemplateTint: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case accent, blue, purple, pink, orange, yellow, green, mint, red, gray

    var id: String { rawValue }

    /// SwiftUI Color 映射。
    var color: Color {
        switch self {
        case .accent: return .accentColor
        case .blue:   return .blue
        case .purple: return .purple
        case .pink:   return .pink
        case .orange: return .orange
        case .yellow: return .yellow
        case .green:  return .green
        case .mint:   return .mint
        case .red:    return .red
        case .gray:   return .gray
        }
    }

    /// UI 显示名（首字母大写）。
    var displayName: String {
        rawValue.prefix(1).uppercased() + rawValue.dropFirst()
    }
}

/// SF Symbol 图标的精选列表，配合模板使用。
enum TemplateIconLibrary {
    static let options: [String] = [
        "target",
        "person.2.fill",
        "cup.and.saucer.fill",
        "fork.knife",
        "checklist",
        "book.fill",
        "figure.run",
        "dumbbell.fill",
        "laptopcomputer",
        "bed.double.fill",
        "pencil.and.scribble",
        "phone.fill",
        "envelope.fill",
        "brain.head.profile",
        "music.note",
        "cart.fill",
        "bubble.left.and.bubble.right.fill",
        "bolt.fill",
        "star.fill",
        "tray.fill",
    ]
}

/// 活动模板：比 Activity 轻量，只保留创建一个新活动所需的字段 + UI 外观。
struct ActivityTemplate: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var name: String
    var length: Int              // 分钟
    var type: ActivityType
    var weight: Double
    var fixedStart: Int?         // 仅 Fixed / F+R 有意义
    var icon: String             // SF symbol name
    var tint: TemplateTint

    init(
        id: UUID = UUID(),
        name: String,
        length: Int,
        type: ActivityType = .flexible,
        weight: Double = 1.0,
        fixedStart: Int? = nil,
        icon: String = "star.fill",
        tint: TemplateTint = .accent
    ) {
        self.id = id
        self.name = name
        self.length = max(1, length)
        self.type = type
        self.weight = max(0.1, weight)
        self.fixedStart = type.hasFixedStart ? fixedStart : nil
        self.icon = icon
        self.tint = tint
    }

    /// 将模板实例化为 Activity（新 UUID、状态 pending）。
    func makeActivity() -> Activity {
        Activity(
            name: name,
            length: length,
            type: type,
            weight: weight,
            fixedStart: fixedStart
        )
    }
}

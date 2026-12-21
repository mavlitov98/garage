import Foundation
import SwiftUI

/// Общие данные приложения и виджетов: приложение пишет снимок в контейнер App Group, виджеты читают
enum SharedStore {
    static let fallbackGroup = "group.app.platezhi.widgets"

    /// ID группы из профиля подписи: при переподписи его могут заменить
    static let groupID: String = {
        if let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
           let data = try? Data(contentsOf: url),
           let start = data.range(of: Data("<?xml".utf8)),
           let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
           let plist = try? PropertyListSerialization.propertyList(
               from: data.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any],
           let ent = plist["Entitlements"] as? [String: Any],
           let groups = ent["com.apple.security.application-groups"] as? [String],
           let first = groups.first {
            return first
        }
        return fallbackGroup
    }()

    static var container: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
    }

    private static var snapshotURL: URL? { container?.appendingPathComponent("garazh-widget.json") }

    static func file(_ name: String) -> URL? { container?.appendingPathComponent(name) }

    static func loadSnapshot() -> CarSnapshot? {
        guard let url = snapshotURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(CarSnapshot.self, from: data)
    }

    static func save(_ s: CarSnapshot) {
        guard let url = snapshotURL, let data = try? JSONEncoder().encode(s) else { return }
        try? data.write(to: url, options: .atomic)
    }
}

struct WItem: Codable, Hashable {
    var key: String
    var title: String
    var short: String
    var glyph: String
    var color: UInt32
    /// 0…1+, nil — неизвестно
    var fraction: Double?
    /// «через 1 200 км», «до 12 марта»
    var status: String
    /// «≈ 14 января» или пояснение
    var hint: String
    var soon: Bool
    var overdue: Bool
}

struct WDoc: Codable, Hashable {
    var id: UUID
    var title: String
    var isPDF: Bool
    /// Имя файла уменьшенной копии в общем контейнере
    var thumb: String?
}

struct WDeadline: Codable, Hashable {
    var title: String
    var date: Date
}

struct WCost: Codable, Hashable {
    var title: String
    var color: UInt32
    var sum: Double
}

struct CarSnapshot: Codable {
    var updated: Date = .now
    var theme: String = "graphite"
    var carName: String?
    var odometer: Int = 0
    var perDay: Double?
    var consumption: Double?
    var lastFuel: Date?
    var fuelMonth: Double = 0
    var literPrice: Double?
    var costPerKm: Double?
    /// Расход по последним отрезкам между полными баками
    var history: [Double] = []
    var items: [WItem] = []
    var docs: [WDoc] = []
    var deadlines: [WDeadline] = []
    var year: Int = 0
    var yearTotal: Double = 0
    var yearPerKm: Double?
    var months: [Double] = Array(repeating: 0, count: 12)
    var costs: [WCost] = []
}

/// Цвета тем приложения (копия AppTheme для виджетов)
struct WTheme {
    let bg: UInt32
    let glow: UInt32?
    let accent: UInt32
    var oled: Bool = false

    static func of(_ raw: String) -> WTheme {
        switch raw {
        case "night": WTheme(bg: 0x080C18, glow: 0x2D5BD6, accent: 0x5B95FF)
        case "oled": WTheme(bg: 0x000000, glow: nil, accent: 0x0A84FF, oled: true)
        case "emerald": WTheme(bg: 0x04110D, glow: 0x0E8F6E, accent: 0x22C38E)
        case "sunset": WTheme(bg: 0x120906, glow: 0xC2551E, accent: 0xFF9F45)
        case "amethyst": WTheme(bg: 0x0D0817, glow: 0x6A35D0, accent: 0xBF8CFF)
        default: WTheme(bg: 0x0C0D0F, glow: 0x3A4152, accent: 0x6FD3FF)
        }
    }

    /// Светлый акцент: текст на нём тёмный
    var accentIsLight: Bool { !oled && accent != 0x5B95FF }
}

extension Color {
    init(rgb: UInt32) {
        self.init(red: Double((rgb >> 16) & 0xFF) / 255,
                  green: Double((rgb >> 8) & 0xFF) / 255,
                  blue: Double(rgb & 0xFF) / 255)
    }
}

/// Ссылки из виджетов в приложение
enum DeepLink {
    static let scheme = "garazh"
    static let overview = URL(string: "garazh://overview")!
    static let fuel = URL(string: "garazh://fuel")!
    static let newFuel = URL(string: "garazh://fuel/new")!
    static let newLog = URL(string: "garazh://log/new")!
    static let odometer = URL(string: "garazh://odometer")!
    static let docs = URL(string: "garazh://docs")!
    static let costs = URL(string: "garazh://costs")!

    static func item(_ key: String) -> URL { URL(string: "garazh://item/\(key)")! }
    static func doc(_ id: UUID) -> URL { URL(string: "garazh://doc/\(id.uuidString)")! }
}

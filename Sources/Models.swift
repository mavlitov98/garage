import Foundation
import SwiftData

/// Заправка
@Model
final class FuelEntry {
    var id: UUID = UUID()
    var date: Date = Date()
    var liters: Double = 0
    /// Пробег на момент заправки, км
    var odometer: Int = 0
    /// Сумма, ₽ (0 — не указана)
    var cost: Double = 0
    /// "92", "95", "98"
    var fuel: String = "92"
    /// Залит полный бак — нужен для расчёта расхода
    var full: Bool = true
    var note: String = ""

    init(date: Date, liters: Double, odometer: Int, cost: Double, fuel: String, full: Bool) {
        self.date = date
        self.liters = liters
        self.odometer = odometer
        self.cost = cost
        self.fuel = fuel
        self.full = full
    }

    /// Цена за литр
    var pricePerLiter: Double? { cost > 0 && liters > 0 ? cost / liters : nil }
}

/// Вид записи в журнале
enum LogKind: String, CaseIterable, Identifiable {
    case service, repair, tires, docs, other
    var id: String { rawValue }

    var title: String {
        switch self {
        case .service: "Обслуживание"
        case .repair: "Ремонт"
        case .tires: "Шины"
        case .docs: "Документы"
        case .other: "Другое"
        }
    }

    var symbol: String {
        switch self {
        case .service: "ico-service"
        case .repair: "ico-repair"
        case .tires: "ico-tires"
        case .docs: "ico-docs"
        case .other: "ellipsis.circle.fill"
        }
    }

    var color: UInt32 {
        switch self {
        case .service: 0xFF9F45
        case .repair: 0xBF8CFF
        case .tires: 0x6FD3FF
        case .docs: 0x4CD964
        case .other: 0x9AA0AA
        }
    }
}

/// Запись в журнале: ремонт, обслуживание, страховка и т. п.
@Model
final class LogEntry {
    var id: UUID = UUID()
    var date: Date = Date()
    /// Пробег, км (0 — не указан)
    var odometer: Int = 0
    var title: String = ""
    var kindRaw: String = LogKind.service.rawValue
    var cost: Double = 0
    var note: String = ""
    /// Пункт обслуживания, к которому относится запись ("" — ни к какому)
    var itemKey: String = ""
    @Attribute(.externalStorage) var attachment: Data?
    var attachmentIsPDF: Bool = false

    init(date: Date, odometer: Int, title: String, kind: LogKind, cost: Double, itemKey: String = "") {
        self.date = date
        self.odometer = odometer
        self.title = title
        self.kindRaw = kind.rawValue
        self.cost = cost
        self.itemKey = itemKey
    }

    var kind: LogKind {
        get { LogKind(rawValue: kindRaw) ?? .other }
        set { kindRaw = newValue.rawValue }
    }
}

/// Как считается срок пункта
enum ItemMode: String {
    /// по пробегу и/или времени с последней замены
    case interval
    /// действует до даты (ОСАГО, техосмотр)
    case expiry
    /// сезонная смена резины
    case season
}

/// Пункт обслуживания: масло, фильтры, резина, ОСАГО…
@Model
final class ServiceItem {
    var key: String = ""
    var title: String = ""
    var symbol: String = "wrench.fill"
    var modeRaw: String = ItemMode.interval.rawValue
    /// Интервал по пробегу, км (0 — не учитывается)
    var intervalKm: Int = 0
    /// Интервал по времени, мес. (0 — не учитывается)
    var intervalMonths: Int = 0
    /// Предупредить заранее, км
    var remindKm: Int = 1000
    /// Последняя замена: пробег (0 — не указан) и дата
    var lastKm: Int = 0
    var lastDate: Date?
    /// Для ОСАГО и техосмотра: действует до
    var expiry: Date?
    var enabled: Bool = true
    /// Что заливаю / артикул и т. п.
    var spec: String = ""
    var order: Int = 0
    var color: Int = 0xFF9F45

    init(key: String, title: String, symbol: String, mode: ItemMode, km: Int = 0, months: Int = 0,
         remindKm: Int = 1000, color: Int, order: Int, enabled: Bool = true) {
        self.key = key
        self.title = title
        self.symbol = symbol
        self.modeRaw = mode.rawValue
        self.intervalKm = km
        self.intervalMonths = months
        self.remindKm = remindKm
        self.color = color
        self.order = order
        self.enabled = enabled
    }

    var mode: ItemMode { ItemMode(rawValue: modeRaw) ?? .interval }
}

/// Пункты по умолчанию для Nissan Almera Classic 1.6 АКПП. Интервалы можно поменять.
enum DefaultItems {
    static func make() -> [ServiceItem] {
        [
            ServiceItem(key: "oil", title: "Масло в двигателе", symbol: "ico-oil", mode: .interval,
                        km: 10_000, months: 12, remindKm: 1000, color: 0xFF9F45, order: 0),
            ServiceItem(key: "tires", title: "Смена резины", symbol: "ico-tires", mode: .season,
                        color: 0x6FD3FF, order: 1),
            ServiceItem(key: "osago", title: "ОСАГО", symbol: "ico-osago", mode: .expiry,
                        color: 0x4CD964, order: 2),
            ServiceItem(key: "atf", title: "Масло в АКПП", symbol: "ico-atf", mode: .interval,
                        km: 40_000, months: 0, remindKm: 2000, color: 0xFFD60A, order: 3),
            ServiceItem(key: "air", title: "Воздушный фильтр", symbol: "ico-air", mode: .interval,
                        km: 20_000, months: 24, remindKm: 1000, color: 0x30D5C8, order: 4),
            ServiceItem(key: "cabin", title: "Салонный фильтр", symbol: "ico-cabin", mode: .interval,
                        km: 15_000, months: 12, remindKm: 1000, color: 0x5B95FF, order: 5),
            ServiceItem(key: "plugs", title: "Свечи зажигания", symbol: "ico-plugs", mode: .interval,
                        km: 30_000, months: 0, remindKm: 2000, color: 0xFFB340, order: 6),
            ServiceItem(key: "brake", title: "Тормозная жидкость", symbol: "ico-brake",
                        mode: .interval, km: 0, months: 24, color: 0xFF5A5A, order: 7),
            ServiceItem(key: "coolant", title: "Антифриз", symbol: "ico-coolant", mode: .interval,
                        km: 60_000, months: 36, remindKm: 2000, color: 0x6FD3FF, order: 8),
            ServiceItem(key: "pads", title: "Тормозные колодки", symbol: "ico-pads", mode: .interval,
                        km: 30_000, months: 0, remindKm: 2000, color: 0xFF5A5A, order: 10),
            ServiceItem(key: "discs", title: "Тормозные диски", symbol: "ico-discs", mode: .interval,
                        km: 60_000, months: 0, remindKm: 3000, color: 0xFF5A5A, order: 11),
            ServiceItem(key: "inspection", title: "Техосмотр", symbol: "ico-inspection", mode: .expiry,
                        color: 0x9AA0AA, order: 9, enabled: false)
        ]
    }

    /// Создаёт пункты при первом запуске, а потом добавляет новые и обновляет значки
    static func seedIfNeeded(_ ctx: ModelContext) {
        let existing = (try? ctx.fetch(FetchDescriptor<ServiceItem>())) ?? []
        guard !existing.isEmpty else {
            make().forEach(ctx.insert)
            try? ctx.save()
            return
        }
        let byKey = Dictionary(existing.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        for d in make() {
            if let item = byKey[d.key] {
                if !item.symbol.hasPrefix("ico-") { item.symbol = d.symbol }
            } else {
                ctx.insert(d)
            }
        }
        try? ctx.save()
    }
}

/// Данные о машине и настройки
enum Car {
    static let name = "Nissan Almera Classic"
    static let details = "2011, 1.6, АКПП, чёрный"

    static let manualOdometerKey = "manualOdometer"
    static let fuelKey = "defaultFuel"
    static let tankKey = "tankVolume"
    static let springKey = "tiresSpringMonth"
    static let autumnKey = "tiresAutumnMonth"
    static let vinKey = "carVIN"
    static let plateKey = "carPlate"

    static var defaultFuel: String { UserDefaults.standard.string(forKey: fuelKey) ?? "92" }
    static var tankVolume: Double {
        let v = UserDefaults.standard.double(forKey: tankKey)
        return v > 0 ? v : 50
    }
    static var springMonth: Int {
        let v = UserDefaults.standard.integer(forKey: springKey)
        return (1...12).contains(v) ? v : 4
    }
    static var autumnMonth: Int {
        let v = UserDefaults.standard.integer(forKey: autumnKey)
        return (1...12).contains(v) ? v : 10
    }

    static let fuels = ["92", "95", "98"]
}

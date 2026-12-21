import Foundation
import SwiftData

/// Документ на машину: СТС, права, полис… Фото или PDF
@Model
final class CarDocument {
    /// Машина, к которой относится запись
    var carID: UUID? = nil
    var id: UUID = UUID()
    var title: String = ""
    @Attribute(.externalStorage) var data: Data?
    var isPDF: Bool = false
    var order: Int = 0
    var created: Date = Date()

    init(title: String, data: Data?, isPDF: Bool, order: Int) {
        self.carID = Car.currentID
        self.title = title
        self.data = data
        self.isPDF = isPDF
        self.order = order
    }
}

/// Строка шпаргалки: «Масло — 5W-30»
@Model
final class SpecEntry {
    /// Машина, к которой относится запись
    var carID: UUID? = nil
    var id: UUID = UUID()
    var group: String = SpecGroup.engine.rawValue
    var title: String = ""
    var value: String = ""
    var order: Int = 0

    init(group: SpecGroup, title: String, value: String = "", order: Int) {
        self.carID = Car.currentID
        self.group = group.rawValue
        self.title = title
        self.value = value
        self.order = order
    }
}

enum SpecGroup: String, CaseIterable, Identifiable {
    case engine = "Двигатель"
    case fluids = "Коробка и жидкости"
    case wheels = "Колёса и мелочи"
    case other = "Другое"
    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .engine: "ico-oil"
        case .fluids: "ico-atf"
        case .wheels: "ico-tires"
        case .other: "ico-service"
        }
    }

    var color: UInt32 {
        switch self {
        case .engine: 0xFF9F45
        case .fluids: 0xBF8CFF
        case .wheels: 0x6FD3FF
        case .other: 0x4CD964
        }
    }
}

/// Комплект резины
@Model
final class TireSet {
    /// Машина, к которой относится запись
    var carID: UUID? = nil
    var id: UUID = UUID()
    var title: String = ""
    var summer: Bool = true
    /// 185/65 R15
    var size: String = ""
    /// Год покупки (0 — не указан)
    var year: Int = 0
    /// Остаток протектора, мм (0 — не измерял)
    var treadMm: Double = 0
    /// Протектор у новых, мм
    var newTreadMm: Double = 8
    /// Сколько проехали до того, как начал вести учёт
    var kmBefore: Int = 0
    var note: String = ""
    var order: Int = 0

    init(title: String, summer: Bool, order: Int) {
        self.carID = Car.currentID
        self.title = title
        self.summer = summer
        self.order = order
        self.newTreadMm = summer ? 8 : 9
    }

    /// Минимум по закону: лето 1,6 мм, зима 4 мм
    var minTreadMm: Double { summer ? 1.6 : 4 }

    /// Износ 0…1, если протектор измерен
    var wear: Double? {
        guard treadMm > 0, newTreadMm > minTreadMm else { return nil }
        return min(max((newTreadMm - treadMm) / (newTreadMm - minTreadMm), 0), 1)
    }
}

enum CarDefaults {
    private static var specsKey: String { Car.key("specsSeeded") }
    private static var tiresKey: String { Car.key("tiresSeeded") }

    /// Шпаргалка и два комплекта резины при первом запуске
    static func seedIfNeeded(_ ctx: ModelContext) {
        let d = UserDefaults.standard
        if !d.bool(forKey: specsKey) {
            let rows: [(SpecGroup, String)] = [
                (.engine, "Масло"), (.engine, "Объём масла"), (.engine, "Масляный фильтр"),
                (.engine, "Воздушный фильтр"), (.engine, "Салонный фильтр"), (.engine, "Свечи"),
                (.fluids, "Масло АКПП"), (.fluids, "Антифриз"), (.fluids, "Тормозная жидкость"),
                (.wheels, "Шины"), (.wheels, "Давление"), (.wheels, "Лампы"),
                (.wheels, "Щётки"), (.wheels, "Аккумулятор")
            ]
            for (i, r) in rows.enumerated() { ctx.insert(SpecEntry(group: r.0, title: r.1, order: i)) }
            d.set(true, forKey: specsKey)
        }
        if !d.bool(forKey: tiresKey) {
            ctx.insert(TireSet(title: "Зимние", summer: false, order: 0))
            ctx.insert(TireSet(title: "Летние", summer: true, order: 1))
            d.set(true, forKey: tiresKey)
        }
        try? ctx.save()
    }
}

import Foundation
import SwiftUI

/// Расход между двумя полными баками
struct FuelSegment: Identifiable {
    /// id заправки, которой закончился отрезок
    let id: UUID
    let date: Date
    let km: Int
    let liters: Double
    let cost: Double
    var per100: Double { km > 0 ? liters / Double(km) * 100 : 0 }
}

/// Все расчёты по заправкам
struct FuelStats {
    let entries: [FuelEntry]   // по пробегу, от старых к новым
    let segments: [FuelSegment]

    init(_ all: [FuelEntry]) {
        entries = all.sorted { ($0.odometer, $0.date) < ($1.odometer, $1.date) }
        var segs: [FuelSegment] = []
        var lastFull: FuelEntry?
        var liters = 0.0, cost = 0.0
        for e in entries {
            if let start = lastFull {
                liters += e.liters
                cost += e.cost
                if e.full {
                    let km = e.odometer - start.odometer
                    if km > 0 {
                        segs.append(FuelSegment(id: e.id, date: e.date, km: km, liters: liters, cost: cost))
                    }
                    lastFull = e
                    liters = 0
                    cost = 0
                }
            } else if e.full {
                lastFull = e
            }
        }
        segments = segs
    }

    /// Расход по отрезку, который закончился этой заправкой
    func per100(for e: FuelEntry) -> Double? {
        segments.first { $0.id == e.id }.map(\.per100)
    }

    /// Средний расход по последним n отрезкам
    func average(last n: Int = 10, dropLast drop: Int = 0) -> Double? {
        let s = Array(segments.dropLast(drop).suffix(n))
        let km = s.reduce(0) { $0 + $1.km }
        guard km > 0 else { return nil }
        return s.reduce(0) { $0 + $1.liters } / Double(km) * 100
    }

    /// Стоимость километра по последним отрезкам
    var costPerKm: Double? {
        let s = segments.suffix(10).filter { $0.cost > 0 }
        let km = s.reduce(0) { $0 + $1.km }
        guard km > 0 else { return nil }
        return s.reduce(0) { $0 + $1.cost } / Double(km)
    }

    /// Предыдущая заправка (по пробегу) до указанной даты/пробега
    func previous(before odometer: Int, excluding id: UUID?) -> FuelEntry? {
        entries.last { $0.odometer < odometer && $0.id != id }
    }

    /// Расход, если сейчас добавить заправку (для предпросмотра в редакторе)
    func preview(liters: Double, odometer: Int, full: Bool, excluding id: UUID?) -> (per100: Double, km: Int, liters: Double)? {
        guard full else { return nil }
        let before = entries.filter { $0.odometer < odometer && $0.id != id }
        guard let start = before.last(where: \.full) else { return nil }
        let between = before.filter { $0.odometer > start.odometer }
        let total = liters + between.reduce(0) { $0 + $1.liters }
        let km = odometer - start.odometer
        guard km > 0 else { return nil }
        return (total / Double(km) * 100, km, total)
    }
}

/// Текущий пробег: наибольший из заправок, журнала и введённого вручную
func currentOdometer(fuel: [FuelEntry], log: [LogEntry]) -> Int {
    let manual = UserDefaults.standard.integer(forKey: Car.manualOdometerKey)
    return max(manual, fuel.map(\.odometer).max() ?? 0, log.map(\.odometer).max() ?? 0)
}

/// Состояние пункта обслуживания
struct ItemStatus {
    /// Насколько израсходован интервал: 0…1+, nil — неизвестно
    let fraction: Double?
    /// Короткий текст: "через 1 200 км", "до 12 марта", "пора менять"
    let text: String
    /// Пояснение под полосой
    let detail: String
    /// Дата, когда напомнить (для уведомлений)
    let dueDate: Date?
    /// Осталось км (для интервала по пробегу)
    let kmLeft: Int?
    /// Срок наступит по пробегу, а не по времени
    var byKm: Bool = false

    var isOverdue: Bool { (fraction ?? 0) >= 1 }
    var isSoon: Bool { (fraction ?? 0) >= 0.85 }

    /// Для сортировки: чем больше, тем срочнее
    var urgency: Double { fraction ?? -1 }

    static func of(_ item: ServiceItem, odometer: Int, now: Date = .now) -> ItemStatus {
        let cal = Calendar.current
        switch item.mode {
        case .expiry:
            guard let exp = item.expiry else {
                return ItemStatus(fraction: nil, text: "укажи дату", detail: "срок действия не указан", dueDate: nil, kmLeft: nil)
            }
            let days = exp.daysFromToday
            let frac = 1 - Double(days) / 365
            if days < 0 {
                return ItemStatus(fraction: max(1, frac), text: "закончился", detail: "истёк \(exp.dayMonth)", dueDate: exp, kmLeft: nil)
            }
            return ItemStatus(fraction: frac, text: "до \(exp.dayMonth)",
                              detail: days == 0 ? "последний день" : "осталось \(days) \(ruDays(days))",
                              dueDate: exp, kmLeft: nil)

        case .season:
            let next = Seasons.next(after: item.lastDate ?? now.addingTimeInterval(-86_400 * 30), now: now)
            let days = next.date.daysFromToday
            let frac = 1 - Double(max(days, 0)) / 182
            let text = days <= 0 ? "пора" : days < 31 ? "через \(days) \(ruDays(days))" : "через \(days / 30) мес."
            return ItemStatus(fraction: days <= 0 ? 1 : frac, text: text,
                              detail: "на \(next.summer ? "летнюю" : "зимнюю"), с \(next.date.dayMonth)",
                              dueDate: next.date, kmLeft: nil)

        case .interval:
            let known = item.lastDate != nil || item.lastKm > 0
            guard known else {
                return ItemStatus(fraction: nil, text: "не отмечено", detail: "отметь последнюю замену", dueDate: nil, kmLeft: nil)
            }
            var kmFrac: Double?
            var kmLeft: Int?
            if item.intervalKm > 0, item.lastKm > 0 {
                let used = max(0, odometer - item.lastKm)
                kmFrac = Double(used) / Double(item.intervalKm)
                kmLeft = item.intervalKm - used
            }
            var timeFrac: Double?
            var due: Date?
            if item.intervalMonths > 0, let last = item.lastDate,
               let d = cal.date(byAdding: .month, value: item.intervalMonths, to: last) {
                due = d
                let total = d.timeIntervalSince(last)
                timeFrac = total > 0 ? now.timeIntervalSince(last) / total : 1
            }
            let since = sinceText(item, odometer: odometer)
            // Что наступит раньше
            if let kf = kmFrac, let left = kmLeft, kf >= (timeFrac ?? -1) {
                let text = left <= 0 ? "пора менять" : "через \(left.km)"
                return ItemStatus(fraction: kf, text: text, detail: since, dueDate: due, kmLeft: left, byKm: true)
            }
            if let tf = timeFrac, let d = due {
                let days = d.daysFromToday
                let text = days <= 0 ? "пора менять" : days < 45 ? "через \(days) \(ruDays(days))" : "до \(d.dayMonth)"
                return ItemStatus(fraction: tf, text: text, detail: since, dueDate: d, kmLeft: kmLeft)
            }
            return ItemStatus(fraction: nil, text: "нет интервала", detail: since, dueDate: nil, kmLeft: nil)
        }
    }

    private static func sinceText(_ item: ServiceItem, odometer: Int) -> String {
        var parts: [String] = []
        if item.lastKm > 0 { parts.append("менял на \(item.lastKm.km)") }
        if let d = item.lastDate { parts.append(agoText(d)) }
        return parts.joined(separator: ", ")
    }
}

/// Прогноз по среднему пробегу
enum Mileage {
    /// Сколько км в день в среднем, по показаниям за последние `days` дней
    static func perDay(fuel: [FuelEntry], log: [LogEntry], days: Int = 90, now: Date = .now) -> Double? {
        let points = (fuel.map { ($0.date, $0.odometer) } + log.map { ($0.date, $0.odometer) })
            .filter { $0.1 > 0 && $0.0 <= now }
            .sorted { $0.0 < $1.0 }
        guard let last = points.last else { return nil }
        let since = now.addingTimeInterval(-86_400 * Double(days))
        // Начало отсчёта: последнее показание до окна, иначе первое в окне
        guard let start = points.last(where: { $0.0 < since }) ?? points.first(where: { $0.0 >= since }) else { return nil }
        let span = last.0.timeIntervalSince(start.0) / 86_400
        let km = last.1 - start.1
        guard span >= 7, km > 0 else { return nil }
        return Double(km) / span
    }

    /// Примерная дата, когда пройдём `km`
    static func date(afterKm km: Int, perDay: Double, now: Date = .now) -> Date {
        now.addingTimeInterval(Double(km) / perDay * 86_400)
    }

    /// «≈ 8 января», «≈ март 2028»
    static func text(_ d: Date) -> String {
        if d.daysFromToday <= 300 { return "≈ " + d.dayMonth }
        let f = DateFormatter()
        f.locale = ru
        f.dateFormat = "LLLL yyyy"
        return "≈ " + f.string(from: d)
    }
}

/// "сегодня", "3 мес. назад", "1 год назад"
func agoText(_ d: Date) -> String {
    let days = -d.daysFromToday
    if days <= 0 { return "сегодня" }
    if days < 31 { return "\(days) \(ruDays(days)) назад" }
    let months = days / 30
    if months < 12 { return "\(months) мес. назад" }
    let y = months / 12
    return "\(y) \(ruYears(y)) назад"
}

/// Сезонная смена резины
enum Seasons {
    /// На какую резину переобуваются сейчас: ближайшая прошедшая смена (с запасом в месяц вперёд)
    static func switchingToSummer(now: Date = .now) -> Bool {
        let cal = Calendar.current
        let y = cal.component(.year, from: now)
        let limit = now.addingTimeInterval(86_400 * 30)
        var best: (Date, Bool)?
        for year in [y - 1, y, y + 1] {
            for (m, summer) in [(Car.springMonth, true), (Car.autumnMonth, false)] {
                guard let d = cal.date(from: DateComponents(year: year, month: m, day: 1, hour: 12)), d <= limit else { continue }
                if best == nil || d > best!.0 { best = (d, summer) }
            }
        }
        return best?.1 ?? true
    }

    /// Следующая смена после даты последней: (дата, на летнюю ли)
    static func next(after last: Date, now: Date = .now) -> (date: Date, summer: Bool) {
        let cal = Calendar.current
        let year = cal.component(.year, from: last)
        var options: [(Date, Bool)] = []
        for y in [year, year + 1, year + 2] {
            if let s = cal.date(from: DateComponents(year: y, month: Car.springMonth, day: 1, hour: 12)) {
                options.append((s, true))
            }
            if let a = cal.date(from: DateComponents(year: y, month: Car.autumnMonth, day: 1, hour: 12)) {
                options.append((a, false))
            }
        }
        options.sort { $0.0 < $1.0 }
        return options.first { $0.0 > last } ?? (now, true)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }

    init(hexInt: Int) { self.init(hex: UInt32(truncatingIfNeeded: hexInt)) }
}

extension ServiceItem {
    var tint: Color { Color(hexInt: color) }
}

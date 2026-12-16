import Foundation

let ru = Locale(identifier: "ru_RU")

extension Double {
    /// 2 140 ₽ / 2 140,50 ₽
    var rub: String {
        formatted(.currency(code: "RUB").locale(ru).precision(.fractionLength(0...2)))
    }

    /// 48 650 ₽ — без копеек
    var rubWhole: String {
        formatted(.currency(code: "RUB").locale(ru).precision(.fractionLength(0)))
    }

    /// 9,4 / 38,25
    func dec(_ digits: Int = 1) -> String {
        formatted(.number.locale(ru).precision(.fractionLength(0...digits)))
    }

    /// 9,4 — ровно один знак
    var oneDecimal: String {
        formatted(.number.locale(ru).precision(.fractionLength(1)))
    }
}

extension Int {
    /// 187 420 км
    var km: String { "\(grouped) км" }

    /// 187 420
    var grouped: String { formatted(.number.locale(ru)) }
}

func ruDays(_ n: Int) -> String {
    let n10 = n % 10, n100 = n % 100
    if n10 == 1 && n100 != 11 { return "день" }
    if (2...4).contains(n10) && !(12...14).contains(n100) { return "дня" }
    return "дней"
}

func ruYears(_ n: Int) -> String {
    let n10 = n % 10, n100 = n % 100
    if n10 == 1 && n100 != 11 { return "год" }
    if (2...4).contains(n10) && !(12...14).contains(n100) { return "года" }
    return "лет"
}

func ruEntries(_ n: Int) -> String {
    let n10 = n % 10, n100 = n % 100
    if n10 == 1 && n100 != 11 { return "запись" }
    if (2...4).contains(n10) && !(12...14).contains(n100) { return "записи" }
    return "записей"
}

/// "8 900,50" → 8900.5; nil, если не число или ≤ 0
func parseAmount(_ s: String) -> Double? {
    let cleaned = s.replacingOccurrences(of: " ", with: "")
        .replacingOccurrences(of: "\u{00A0}", with: "")
        .replacingOccurrences(of: "\u{202F}", with: "")
        .replacingOccurrences(of: ",", with: ".")
    guard let v = Double(cleaned), v > 0 else { return nil }
    return v
}

/// "187 420" → 187420
func parseInt(_ s: String) -> Int? {
    let digits = s.filter(\.isNumber)
    guard !digits.isEmpty, let v = Int(digits) else { return nil }
    return v
}

func amountText(_ v: Double) -> String {
    v == v.rounded() ? String(Int(v)) : String(format: "%.2f", v).replacingOccurrences(of: ".", with: ",")
}

extension Date {
    var startOfMonth: Date {
        Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: self)) ?? self
    }

    /// "Декабрь 2026"
    var monthTitle: String {
        let f = DateFormatter()
        f.locale = ru
        f.dateFormat = "LLLL yyyy"
        let s = f.string(from: self)
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    /// "Декабрь"
    var monthName: String {
        let f = DateFormatter()
        f.locale = ru
        f.dateFormat = "LLLL"
        let s = f.string(from: self)
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    /// "25 декабря"
    var dayMonth: String {
        formatted(.dateTime.day().month(.wide).locale(ru))
    }

    /// "25 дек"
    var dayMonthShort: String {
        let f = DateFormatter()
        f.locale = ru
        f.dateFormat = "d MMM"
        return f.string(from: self).replacingOccurrences(of: ".", with: "")
    }

    /// "10 мар 2026"
    var dayMonthYear: String {
        let f = DateFormatter()
        f.locale = ru
        f.dateFormat = "d MMM yyyy"
        return f.string(from: self).replacingOccurrences(of: ".", with: "")
    }

    var daysFromToday: Int {
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: self)).day ?? 0
    }

    var year: Int { Calendar.current.component(.year, from: self) }
}

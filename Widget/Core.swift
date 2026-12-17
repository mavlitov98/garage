import WidgetKit
import SwiftUI

// MARK: - Данные

struct CarEntry: TimelineEntry {
    let date: Date
    let snap: CarSnapshot?
}

struct CarProvider: TimelineProvider {
    func placeholder(in context: Context) -> CarEntry { CarEntry(date: .now, snap: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (CarEntry) -> Void) {
        let s = SharedStore.loadSnapshot()
        completion(CarEntry(date: .now, snap: context.isPreview ? (s ?? .sample) : s))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CarEntry>) -> Void) {
        let snap = SharedStore.loadSnapshot()
        let next = Calendar.current.date(byAdding: .hour, value: 6, to: .now) ?? .now
        completion(Timeline(entries: [CarEntry(date: .now, snap: snap)], policy: .after(next)))
    }
}

// MARK: - Оформление

struct Pal {
    let theme: WTheme
    let full: Bool

    init(_ snap: CarSnapshot?, _ mode: WidgetRenderingMode) {
        theme = WTheme.of(snap?.theme ?? "graphite")
        full = mode == .fullColor
    }

    var fg: Color { full ? .white : .primary }
    var sub: Color { full ? .white.opacity(0.6) : .secondary }
    var accent: Color { full ? Color(rgb: theme.accent) : .primary }
    var onAccent: Color { full && !theme.accentIsLight ? .white : .black }
    var warn: Color { full ? Color(rgb: 0xFF9F0A) : .primary }
    var red: Color { full ? Color(rgb: 0xFF5A5F) : .primary }
    var glass: Color { full ? (theme.oled ? Color(rgb: 0x1C1C20) : .white.opacity(0.1)) : .white.opacity(0.16) }
    var track: Color { full ? .white.opacity(0.14) : .white.opacity(0.2) }

    func tint(_ hex: UInt32) -> Color { full ? Color(rgb: hex) : .primary }

    func statusColor(_ i: WItem) -> Color { i.overdue ? red : i.soon ? warn : sub }
    func barColor(_ i: WItem) -> Color { i.overdue ? red : i.soon ? warn : accent }
}

struct ThemeBackground: View {
    let theme: WTheme

    var body: some View {
        ZStack(alignment: .top) {
            Color(rgb: theme.bg)
            if let g = theme.glow {
                Ellipse().fill(Color(rgb: g))
                    .frame(width: 280, height: 200)
                    .blur(radius: 60)
                    .opacity(0.75)
                    .offset(y: -110)
            }
        }
    }
}

extension View {
    func themed(_ snap: CarSnapshot?) -> some View {
        containerBackground(for: .widget) { ThemeBackground(theme: WTheme.of(snap?.theme ?? "graphite")) }
    }
}

// MARK: - Форматы

private let ru = Locale(identifier: "ru_RU")

extension Double {
    var rubW: String { formatted(.currency(code: "RUB").locale(ru).precision(.fractionLength(0))) }
    var dec1: String { formatted(.number.locale(ru).precision(.fractionLength(1))) }
}

extension Int {
    var kmW: String { "\(formatted(.number.locale(ru))) км" }
}

extension Date {
    var shortDay: String { formatted(.dateTime.day().month(.abbreviated).locale(ru)).replacingOccurrences(of: ".", with: "") }
    var longDay: String { formatted(.dateTime.day().month(.wide).locale(ru)) }
    var monthLetter: String {
        let f = DateFormatter()
        f.locale = ru
        f.dateFormat = "LLLLL"
        return f.string(from: self).lowercased()
    }
}

func daysLeft(_ d: Date, from now: Date) -> Int {
    let cal = Calendar.current
    return cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: d)).day ?? 0
}

func ruDaysW(_ n: Int) -> String {
    let n10 = n % 10, n100 = n % 100
    if n10 == 1 && n100 != 11 { return "день" }
    if (2...4).contains(n10) && !(12...14).contains(n100) { return "дня" }
    return "дней"
}

/// «через 85 дней», «сегодня», «закончился»
func leftText(_ d: Date, now: Date) -> String {
    let n = daysLeft(d, from: now)
    if n < 0 { return "закончился" }
    if n == 0 { return "последний день" }
    return "через \(n) \(ruDaysW(n))"
}

// MARK: - Элементы

/// Линейный значок пункта из ассетов или SF Symbol
struct Glyph: View {
    let name: String
    var size: CGFloat = 20

    var body: some View {
        Group {
            if name.hasPrefix("ico-") {
                Image(name).renderingMode(.template).resizable().scaledToFit()
            } else {
                Image(systemName: name).resizable().scaledToFit()
            }
        }
        .frame(width: size, height: size)
    }
}

struct ItemTile: View {
    let item: WItem
    let pal: Pal
    var size: CGFloat = 32

    var body: some View {
        Glyph(name: item.glyph, size: size * 0.62)
            .foregroundStyle(pal.tint(item.color))
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.31, style: .continuous)
                .fill(pal.full ? Color(rgb: item.color).opacity(0.15) : .white.opacity(0.16)))
    }
}

struct Bar: View {
    let ratio: Double
    let color: Color
    let pal: Pal
    var height: CGFloat = 4

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(pal.track)
                Capsule().fill(color)
                    .frame(width: max(ratio > 0 ? height : 0, g.size.width * min(1, max(0, ratio))))
                    .widgetAccentable()
            }
        }
        .frame(height: height)
    }
}

/// Строка пункта: значок, название, срок, полоска
struct ItemRow: View {
    let item: WItem
    let pal: Pal
    var useShort = true

    var body: some View {
        HStack(spacing: 12) {
            ItemTile(item: item, pal: pal)
            VStack(spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(useShort ? item.short : item.title)
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(pal.fg).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(item.status)
                        .font(.system(size: 11, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(pal.statusColor(item)).lineLimit(1)
                }
                Bar(ratio: item.fraction ?? 0, color: pal.barColor(item), pal: pal)
            }
        }
    }
}

struct Pill: View {
    let title: String
    var symbol: String? = "plus"
    let pal: Pal
    var prominent = false

    var body: some View {
        HStack(spacing: 5) {
            if let symbol { Image(systemName: symbol).font(.system(size: 11, weight: .bold)) }
            Text(title).font(.system(size: 12, weight: .semibold))
        }
        .foregroundStyle(prominent ? pal.onAccent : pal.fg)
        .frame(maxWidth: .infinity)
        .frame(height: 34)
        .background(Capsule().fill(prominent ? pal.accent : pal.glass))
        .widgetAccentable(prominent)
    }
}

struct EmptyHint: View {
    let text: String
    let pal: Pal

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(pal.sub)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct CarImage: View {
    var body: some View {
        Image("Car")
            .resizable()
            .widgetAccentedRenderingMode(.desaturated)
            .scaledToFit()
            .shadow(color: .black.opacity(0.6), radius: 6, y: 5)
            .accessibilityLabel("Альмера")
    }
}

// MARK: - Пример для галереи

extension CarSnapshot {
    static var sample: CarSnapshot {
        var s = CarSnapshot()
        s.odometer = 157_220
        s.perDay = 42
        s.consumption = 8.4
        s.lastFuel = Calendar.current.date(byAdding: .day, value: -5, to: .now)
        s.fuelMonth = 6450
        s.literPrice = 58.9
        s.costPerKm = 4.9
        s.history = [8.9, 8.6, 9.1, 8.2, 8.0, 8.5, 8.3, 8.4]
        s.items = [
            WItem(key: "oil", title: "Масло в двигателе", short: "Масло", glyph: "ico-oil", color: 0xFF9F45,
                  fraction: 0.88, status: "через 1 200 км", hint: "≈ 14 января", soon: true, overdue: false),
            WItem(key: "osago", title: "ОСАГО", short: "ОСАГО", glyph: "ico-osago", color: 0x4CD964,
                  fraction: 0.77, status: "до 12 марта", hint: "осталось 85 дней", soon: false, overdue: false),
            WItem(key: "cabin", title: "Салонный фильтр", short: "Салонный фильтр", glyph: "ico-cabin", color: 0x5B95FF,
                  fraction: 0.62, status: "через 3 400 км", hint: "≈ 4 марта", soon: false, overdue: false),
            WItem(key: "air", title: "Воздушный фильтр", short: "Воздушный фильтр", glyph: "ico-air", color: 0x30D5C8,
                  fraction: 0.55, status: "через 6 800 км", hint: "≈ 5 мая", soon: false, overdue: false)
        ]
        s.year = Calendar.current.component(.year, from: .now)
        s.yearTotal = 84_300
        s.yearPerKm = 4.9
        s.months = [5200, 3100, 4800, 9800, 6200, 4400, 18600, 5100, 4300, 7900, 5300, 9600]
        s.costs = [WCost(title: "Бензин", color: 0x6FD3FF, sum: 61_200), WCost(title: "Обслуживание", color: 0xFF9F45, sum: 14_800)]
        return s
    }
}

import SwiftUI
import SwiftData
import UIKit
import WidgetKit

/// Готовит данные для виджетов
enum WidgetSync {
    static func update(_ ctx: ModelContext) {
        let cal = Calendar.current
        let items = ((try? ctx.fetch(FetchDescriptor<ServiceItem>(sortBy: [SortDescriptor(\.order)]))) ?? []).mine
        let fuel = ((try? ctx.fetch(FetchDescriptor<FuelEntry>())) ?? []).mine
        let log = ((try? ctx.fetch(FetchDescriptor<LogEntry>())) ?? []).mine
        let docs = ((try? ctx.fetch(FetchDescriptor<CarDocument>(sortBy: [SortDescriptor(\.order)]))) ?? []).mine
        let odo = currentOdometer(fuel: fuel, log: log)
        let stats = FuelStats(fuel)
        let perDay = Mileage.perDay(fuel: fuel, log: log)

        var s = CarSnapshot()
        s.theme = AppTheme.current.rawValue
        s.carName = Car.name
        s.odometer = odo
        s.perDay = perDay
        s.consumption = stats.average()
        s.costPerKm = stats.costPerKm
        s.history = stats.segments.suffix(8).map(\.per100)
        s.lastFuel = fuel.map(\.date).max()
        let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: .now)) ?? .now
        s.fuelMonth = fuel.filter { $0.date >= monthStart }.reduce(0) { $0 + $1.cost }
        let priced = fuel.filter { $0.cost > 0 && $0.liters > 0 }.sorted { $0.date < $1.date }.suffix(5)
        let liters = priced.reduce(0) { $0 + $1.liters }
        if liters > 0 { s.literPrice = priced.reduce(0) { $0 + $1.cost } / liters }

        // Пункты обслуживания по срочности
        s.items = items.filter(\.enabled)
            .map { ($0, ItemStatus.of($0, odometer: odo)) }
            .sorted { $0.1.urgency > $1.1.urgency }
            .map { (pair: (ServiceItem, ItemStatus)) -> WItem in
                let (item, st) = pair
                var hint = st.detail
                if st.byKm, let left = st.kmLeft, left > 0, let perDay {
                    hint = Mileage.text(Mileage.date(afterKm: left, perDay: perDay))
                }
                return WItem(key: item.key, title: item.title, short: short(item), glyph: item.symbol,
                             color: UInt32(truncatingIfNeeded: item.color), fraction: st.fraction,
                             status: st.text, hint: hint, soon: st.isSoon, overdue: st.isOverdue)
            }
        s.deadlines = items.filter { $0.enabled && $0.mode == .expiry }
            .compactMap { i in i.expiry.map { WDeadline(title: i.title, date: $0) } }
            .sorted { $0.date < $1.date }

        // Документы и их уменьшенные копии
        s.docs = docs.map { (d: CarDocument) -> WDoc in
            var w = WDoc(id: d.id, title: d.title, isPDF: d.isPDF)
            if !d.isPDF, let data = d.data {
                let name = "garage-doc-\(d.id.uuidString)-\(data.count).jpg"
                if let url = SharedStore.file(name) {
                    if !FileManager.default.fileExists(atPath: url.path), let img = UIImage(data: data) {
                        try? thumb(img)?.write(to: url, options: .atomic)
                    }
                    w.thumb = name
                }
            }
            return w
        }

        // Траты за год
        let y = Date.now.year
        var cats: [String: WCost] = [:]
        func add(_ d: Date, _ v: Double, _ title: String, _ color: UInt32) {
            guard v > 0, d.year == y else { return }
            s.months[cal.component(.month, from: d) - 1] += v
            s.yearTotal += v
            cats[title, default: WCost(title: title, color: color, sum: 0)].sum += v
        }
        for f in fuel { add(f.date, f.cost, CostCategory.fuel.title, CostCategory.fuel.color) }
        for l in log {
            let c = CostCategory.of(LogKind(rawValue: l.kindRaw) ?? .other)
            add(l.date, l.cost, c.title, c.color)
        }
        s.year = y
        s.costs = cats.values.sorted { $0.sum > $1.sum }
        let pts = (fuel.map { ($0.date, $0.odometer) } + log.map { ($0.date, $0.odometer) }).filter { $0.1 > 0 }
        let inYear = pts.filter { $0.0.year == y }.map(\.1)
        if let maxV = inYear.max() {
            let start = pts.filter { $0.0.year < y }.map(\.1).max() ?? inYear.min() ?? maxV
            let km = maxV - start
            if km > 0 { s.yearPerKm = s.yearTotal / Double(km) }
        }

        SharedStore.save(s)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static func short(_ i: ServiceItem) -> String {
        switch i.key {
        case "oil": "Масло"
        case "atf": "Масло АКПП"
        case "pads": "Колодки"
        case "discs": "Тормозные диски"
        case "tires": "Резина"
        case "plugs": "Свечи"
        default: i.title
        }
    }

    private static func thumb(_ img: UIImage) -> Data? {
        let side: CGFloat = 360
        let scale = min(1, side / max(img.size.width, img.size.height))
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            img.draw(in: CGRect(origin: .zero, size: size))
        }.jpegData(compressionQuality: 0.7)
    }
}

/// Быстрый ввод пробега из виджета
struct OdometerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @Query private var fuelAll: [FuelEntry]
    private var fuel: [FuelEntry] { fuelAll.mine }
    @Query private var logAll: [LogEntry]
    private var log: [LogEntry] { logAll.mine }
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        let current = currentOdometer(fuel: fuel, log: log)
        NavigationStack {
            Form {
                Section {
                    TextField(current > 0 ? current.grouped : "Пробег, км", text: $text)
                        .keyboardType(.numberPad)
                        .font(.system(size: 28, weight: .bold))
                        .monospacedDigit()
                        .focused($focused)
                } footer: {
                    if current > 0 { Text("Сейчас \(current.km)") }
                }
            }
            .navigationTitle("Пробег")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: { Image(systemName: "checkmark") }
                        .buttonStyle(.glassProminent)
                        .disabled(value == nil)
                        .accessibilityLabel("Сохранить")
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium])
    }

    private var value: Int? {
        Int(text.filter(\.isNumber)).flatMap { $0 > 0 ? $0 : nil }
    }

    private func save() {
        guard let v = value else { return }
        UserDefaults.standard.set(v, forKey: Car.manualOdometerKey)
        Reminders.refresh(ctx)
        dismiss()
    }
}

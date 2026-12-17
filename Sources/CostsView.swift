import SwiftUI
import SwiftData
import Charts

/// Категория трат: бензин или раздел журнала
struct CostCategory: Identifiable, Hashable {
    let id: String
    let title: String
    let color: UInt32

    static let fuel = CostCategory(id: "fuel", title: "Бензин", color: 0x6FD3FF)
    static func of(_ k: LogKind) -> CostCategory {
        let title = k == .docs ? "Страховка и документы" : k.title
        return CostCategory(id: k.rawValue, title: title, color: k.color)
    }
    static var all: [CostCategory] { [.fuel] + LogKind.allCases.map { CostCategory.of($0) } }
}

struct CatSum {
    let category: CostCategory
    let amount: Double
}

struct CostItem {
    let date: Date
    let amount: Double
    let category: CostCategory
}

struct CostsView: View {
    @Query private var fuel: [FuelEntry]
    @Query private var log: [LogEntry]
    @State private var year = Date.now.year

    var body: some View {
        let all = items
        let inYear = all.filter { $0.date.year == year }
        let total = inYear.reduce(0) { $0 + $1.amount }
        let prevTotal = all.filter { $0.date.year == year - 1 }.reduce(0) { $0 + $1.amount }
        let months = year == Date.now.year ? Calendar.current.component(.month, from: .now) : 12
        let km = kmIn(year)
        let byCat = CostCategory.all
            .map { c in CatSum(category: c, amount: inYear.filter { $0.category == c }.reduce(0) { $0 + $1.amount }) }
            .filter { $0.amount > 0 }
            .sorted { $0.amount > $1.amount }

        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Всего за \(String(year))").font(.footnote).foregroundStyle(.secondary)
                    Text(total.rubWhole)
                        .font(.system(size: 34, weight: .heavy))
                        .monospacedDigit()
                    Text(summary(total: total, months: months, km: km))
                        .font(.footnote).foregroundStyle(.secondary)

                    Chart(monthly(inYear), id: \.key) { m in
                        BarMark(x: .value("Месяц", m.month, unit: .month),
                                y: .value("Сумма", m.amount))
                            .foregroundStyle(by: .value("Категория", m.category.title))
                            .cornerRadius(3)
                    }
                    .chartForegroundStyleScale(domain: CostCategory.all.map(\.title),
                                               range: CostCategory.all.map { Color(hex: $0.color) })
                    .chartLegend(.hidden)
                    .chartXScale(domain: monthRange)
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .month)) { v in
                            AxisValueLabel {
                                if let d = v.as(Date.self) { Text(letter(d)) }
                            }
                        }
                    }
                    .chartYAxis(.hidden)
                    .frame(height: 150)
                    .padding(.top, 12)
                }
                .padding(18)
                .card(24)

                if byCat.isEmpty {
                    EmptyCard(symbol: "chart.bar", title: "Пока пусто",
                              text: "Траты собираются сами из заправок и журнала, если указана сумма.")
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(byCat.enumerated()), id: \.element.category.id) { i, pair in
                            if i > 0 { RowDivider(inset: 16) }
                            HStack(spacing: 12) {
                                Circle().fill(Color(hex: pair.category.color)).frame(width: 10, height: 10)
                                Text(pair.category.title).font(.body.weight(.semibold))
                                Spacer()
                                Text("\(Int((pair.amount / total * 100).rounded()))%")
                                    .font(.footnote).foregroundStyle(.secondary)
                                Text(pair.amount.rubWhole).font(.body.weight(.bold)).monospacedDigit()
                                    .frame(minWidth: 90, alignment: .trailing)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                        }
                    }
                    .padding(.vertical, 2)
                    .card(22)
                }

                if prevTotal > 0 {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(String(year - 1)).font(.caption).foregroundStyle(.secondary)
                            Text(prevTotal.rubWhole).font(.headline)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("Разница").font(.caption).foregroundStyle(.secondary)
                            let diff = total - prevTotal
                            Text((diff > 0 ? "+" : diff < 0 ? "−" : "") + abs(diff).rubWhole)
                                .font(.headline)
                                .foregroundStyle(diff > 0 ? Color(hex: 0xFF9F45) : Color(hex: 0x4CD964))
                        }
                    }
                    .padding(16)
                    .card(22)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .background(AppBackground())
        .navigationTitle("Траты")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Picker("Год", selection: $year) {
                        ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                    }
                } label: {
                    Text(String(year)).font(.body.weight(.semibold))
                }
            }
        }
    }

    // MARK: Данные

    private var items: [CostItem] {
        fuel.filter { $0.cost > 0 }.map { CostItem(date: $0.date, amount: $0.cost, category: .fuel) }
        + log.filter { $0.cost > 0 }.map {
            CostItem(date: $0.date, amount: $0.cost, category: .of(LogKind(rawValue: $0.kindRaw) ?? .other))
        }
    }

    private var years: [Int] {
        let ys = Set(items.map { $0.date.year } + [Date.now.year])
        return ys.sorted(by: >)
    }

    private var monthRange: ClosedRange<Date> {
        let cal = Calendar.current
        let start = cal.date(from: DateComponents(year: year, month: 1, day: 1)) ?? .now
        let end = cal.date(from: DateComponents(year: year, month: 12, day: 31)) ?? .now
        return start...end
    }

    struct MonthBar {
        let key: String
        let month: Date
        let category: CostCategory
        let amount: Double
    }

    private func monthly(_ list: [CostItem]) -> [MonthBar] {
        var sums: [String: MonthBar] = [:]
        for i in list {
            let m = i.date.startOfMonth
            let key = "\(m.timeIntervalSince1970)-\(i.category.id)"
            let prev = sums[key]?.amount ?? 0
            sums[key] = MonthBar(key: key, month: m, category: i.category, amount: prev + i.amount)
        }
        return Array(sums.values).sorted { $0.key < $1.key }
    }

    /// Сколько проехал за год: по показаниям пробега
    private func kmIn(_ y: Int) -> Int {
        let pts = (fuel.map { ($0.date, $0.odometer) } + log.map { ($0.date, $0.odometer) }).filter { $0.1 > 0 }
        let inYear = pts.filter { $0.0.year == y }.map(\.1)
        guard let maxV = inYear.max() else { return 0 }
        let before = pts.filter { $0.0.year < y }.map(\.1).max()
        let start = before ?? inYear.min() ?? maxV
        return max(0, maxV - start)
    }

    private func summary(total: Double, months: Int, km: Int) -> String {
        guard total > 0 else { return "нет трат с суммой" }
        var s = "\((total / Double(max(months, 1))).rubWhole) в месяц"
        if km > 0 { s += ", \((total / Double(km)).dec(1)) ₽ за км" }
        return s
    }

    private func letter(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = ru
        f.dateFormat = "LLLLL"
        return f.string(from: d).uppercased()
    }
}

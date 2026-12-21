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
    @Query private var fuelAll: [FuelEntry]
    private var fuel: [FuelEntry] { fuelAll.mine }
    @Query private var logAll: [LogEntry]
    private var log: [LogEntry] { logAll.mine }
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
            VStack(alignment: .leading, spacing: Metrics.block) {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Всего за \(String(year))").font(.caption).foregroundStyle(Palette.muted)
                        Text(total.rubWhole)
                            .font(.mono(32, .medium))
                            .tracking(-0.6)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(summary(total: total, months: months, km: km))
                            .font(.footnote)
                            .foregroundStyle(Palette.muted)
                    }

                    Chart(monthTotals(inYear), id: \.month) { m in
                        BarMark(x: .value("Месяц", m.month, unit: .month),
                                y: .value("Сумма", m.amount))
                            .foregroundStyle(m.month == Date.now.startOfMonth ? Palette.text : Color.white.opacity(0.18))
                            .cornerRadius(3)
                    }
                    .chartXScale(domain: monthRange)
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .month)) { v in
                            AxisValueLabel {
                                if let d = v.as(Date.self) {
                                    Text(letter(d)).font(.caption2).foregroundStyle(Palette.muted)
                                }
                            }
                        }
                    }
                    .chartYAxis(.hidden)
                    .frame(height: 120)
                }
                .padding(18)
                .card(20)

                if byCat.isEmpty {
                    EmptyCard(symbol: "ico-wallet", title: "Пока пусто",
                              text: "Траты собираются сами из заправок и журнала, если указана сумма.")
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionTitle("По статьям").padding(.bottom, 4)
                        ForEach(byCat, id: \.category.id) { pair in
                            let share = total > 0 ? pair.amount / total : 0
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text(pair.category.title).font(.system(size: 15, weight: .medium))
                                    Spacer(minLength: 8)
                                    Text("\(Int((share * 100).rounded()))%")
                                        .font(.mono(13))
                                        .foregroundStyle(Palette.muted)
                                    Text(pair.amount.rubWhole)
                                        .font(.mono(15))
                                        .frame(minWidth: 96, alignment: .trailing)
                                }
                                ProgressLine(value: share, color: Palette.soft, height: 3)
                            }
                            .padding(.vertical, 12)
                            RowDivider()
                        }
                    }
                }

                if prevTotal > 0 {
                    let diff = total - prevTotal
                    SettingsCard {
                        HStack {
                            Text("\(String(year - 1))").font(.system(size: 15))
                            Spacer()
                            Text(prevTotal.rubWhole).font(.mono(15)).foregroundStyle(Palette.soft)
                        }
                        .frame(minHeight: 50)
                        RowDivider()
                        HStack {
                            Text("Разница").font(.system(size: 15))
                            Spacer()
                            Text((diff > 0 ? "+" : diff < 0 ? "−" : "") + abs(diff).rubWhole)
                                .font(.mono(15))
                                .foregroundStyle(diff > 0 ? Palette.soon : Palette.good)
                        }
                        .frame(minHeight: 50)
                    }
                }
            }
            .padding(.top, 8)
            .screenPadding()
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

    struct MonthTotal {
        let month: Date
        let amount: Double
    }

    private func monthTotals(_ list: [CostItem]) -> [MonthTotal] {
        Dictionary(grouping: list) { $0.date.startOfMonth }
            .map { MonthTotal(month: $0.key, amount: $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { $0.month < $1.month }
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

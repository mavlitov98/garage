import SwiftUI
import SwiftData

private struct FuelMonth: Identifiable {
    let month: Date
    let items: [FuelEntry]
    var id: Date { month }
    var cost: Double { items.reduce(0) { $0 + $1.cost } }
}

struct FuelView: View {
    @Environment(\.modelContext) private var ctx
    @Query(sort: \FuelEntry.odometer, order: .reverse) private var entriesAll: [FuelEntry]
    private var entries: [FuelEntry] { entriesAll.mine }
    @State private var editing: FuelEntry?
    @State private var adding = false

    var body: some View {
        let stats = FuelStats(entries)
        let months = Dictionary(grouping: entries) { $0.date.startOfMonth }
            .map { FuelMonth(month: $0.key, items: $0.value) }
            .sorted { $0.month > $1.month }

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ScreenHeader(title: "Заправки") {
                        PillButton(title: "Заправка") { adding = true }
                    }

                    if entries.isEmpty {
                        EmptyCard(symbol: "ico-fuel",
                                  title: "Заправок пока нет",
                                  text: "Нажми «Заправка» и введи литры и пробег. Расход появится после двух полных баков.")
                    } else {
                        summary(stats)
                        history(months, stats: stats)
                    }
                }
                .screenPadding()
                .animation(.snappy, value: entries.count)
            }
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $editing) { e in FuelEditor(entry: e) }
            .sheet(isPresented: $adding) { FuelEditor(entry: nil) }
        }
    }

    // MARK: Сводка

    private func summary(_ stats: FuelStats) -> some View {
        let avg = stats.average()
        let month = Date.now.startOfMonth
        let thisMonth = entries.filter { $0.date >= month }
        let bars = Array(stats.segments.suffix(12))

        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Средний расход").font(.caption).foregroundStyle(Palette.muted)
                    if let avg {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(avg.oneDecimal)
                                .font(.mono(32, .medium))
                                .tracking(-0.6)
                                .contentTransition(.numericText(value: avg))
                            Text("л/100 км").font(.footnote).foregroundStyle(Palette.muted)
                        }
                    } else {
                        Text("нужны 2 полных бака")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(Palette.soft)
                            .padding(.top, 6)
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 4) {
                    Text(Date.now.monthName).font(.caption).foregroundStyle(Palette.muted)
                    Text(thisMonth.reduce(0) { $0 + $1.cost }.rubWhole).font(.mono(17))
                    Text("\(thisMonth.reduce(0) { $0 + $1.liters }.dec(0)) л")
                        .font(.caption)
                        .foregroundStyle(Palette.muted)
                }
            }

            if bars.count >= 2 {
                let lo = (bars.map(\.per100).min() ?? 0) - 0.5
                let hi = bars.map(\.per100).max() ?? 1
                VStack(spacing: 8) {
                    HStack(alignment: .bottom, spacing: 6) {
                        ForEach(Array(bars.enumerated()), id: \.element.id) { i, s in
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(i == bars.count - 1 ? Palette.text : Color.white.opacity(0.16))
                                .frame(height: max(10, CGFloat((s.per100 - lo) / max(hi - lo, 0.1)) * 72))
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: 72, alignment: .bottom)
                    HStack {
                        Text("\(bars.count) \(ruRefuels(bars.count)) назад")
                        Spacer()
                        Text("последняя \(bars.last?.per100.oneDecimal ?? "")")
                    }
                    .font(.caption2)
                    .foregroundStyle(Palette.muted)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Расход по последним заправкам, последняя \(bars.last?.per100.oneDecimal ?? "") литра на 100 км")
            }
        }
        .padding(18)
        .card(20)
    }

    // MARK: История

    private func history(_ months: [FuelMonth], stats: FuelStats) -> some View {
        let avg = stats.average()
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(months) { m in
                HStack {
                    Text(m.month.year == Date.now.year ? m.month.monthName : m.month.monthTitle)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Palette.soft)
                    Spacer()
                    if m.cost > 0 {
                        Text(m.cost.rubWhole).font(.footnote).foregroundStyle(Palette.muted)
                    }
                }
                .padding(.top, 14)
                .padding(.bottom, 8)

                ForEach(m.items) { e in
                    RowDivider()
                    FuelRow(entry: e, per100: stats.per100(for: e), average: avg)
                        .contentShape(Rectangle())
                        .onTapGesture { editing = e }
                        .contextMenu {
                            Button { editing = e } label: { Label("Изменить", systemImage: "pencil") }
                            Button(role: .destructive) {
                                withAnimation {
                                    ctx.delete(e)
                                    try? ctx.save()
                                    Reminders.refresh(ctx)
                                }
                            } label: { Label("Удалить", systemImage: "trash") }
                        }
                }
            }
        }
    }
}

func ruRefuels(_ n: Int) -> String {
    let n10 = n % 10, n100 = n % 100
    if n10 == 1 && n100 != 11 { return "заправка" }
    if (2...4).contains(n10) && !(12...14).contains(n100) { return "заправки" }
    return "заправок"
}

/// Строка заправки: число и день недели, литры и бак, сумма и расход
struct FuelRow: View {
    let entry: FuelEntry
    let per100: Double?
    var average: Double? = nil

    var body: some View {
        HStack(spacing: 12) {
            DayStamp(date: entry.date)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(entry.liters.dec(1)) л АИ-\(entry.fuel)")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                Text(entry.full ? "полный бак, \(entry.odometer.km)" : "не до полного, \(entry.odometer.km)")
                    .font(.caption)
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                Text(entry.cost > 0 ? entry.cost.rubWhole : "без суммы")
                    .font(entry.cost > 0 ? Font.mono(15) : Font.footnote)
                    .foregroundStyle(entry.cost > 0 ? Palette.text : Palette.muted)
                Text(per100.map { "\($0.oneDecimal) л/100" } ?? "без расчёта")
                    .font(.caption)
                    .foregroundStyle(tone)
            }
            .fixedSize()
        }
        .frame(minHeight: 60)
        .accessibilityElement(children: .combine)
    }

    private var tone: Color {
        guard let per100, let average else { return Palette.muted }
        if per100 < average - 0.1 { return Palette.good }
        if per100 > average + 0.3 { return Palette.soon }
        return Palette.muted
    }
}

/// Колонка даты: число крупно, день недели мелко
struct DayStamp: View {
    let date: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(date.formatted(.dateTime.day(.twoDigits).locale(ru)))
                .font(.mono(17))
                .foregroundStyle(Palette.text)
            Text(date.formatted(.dateTime.weekday(.abbreviated).locale(ru)))
                .font(.caption2)
                .foregroundStyle(Palette.muted)
        }
        .frame(width: 40, alignment: .leading)
    }
}

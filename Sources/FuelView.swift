import SwiftUI
import SwiftData

struct FuelView: View {
    @Environment(\.modelContext) private var ctx
    @Query(sort: \FuelEntry.odometer, order: .reverse) private var entries: [FuelEntry]
    @State private var editing: FuelEntry?

    var body: some View {
        let stats = FuelStats(entries)
        let month = Date.now.startOfMonth
        let thisMonth = entries.filter { $0.date >= month }
        let monthCost = thisMonth.reduce(0) { $0 + $1.cost }
        let monthKm = kmThisMonth(month)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ScreenHeader(subtitle: Date.now.monthTitle, title: "Заправки")

                    if entries.isEmpty {
                        EmptyCard(symbol: "fuelpump",
                                  title: "Заправок пока нет",
                                  text: "Нажми + внизу и введи литры и пробег. Расход появится после двух полных баков.")
                    } else {
                        summary(stats, monthCost: monthCost, monthKm: monthKm)

                        CardSection(title: "История") {
                            ForEach(Array(entries.enumerated()), id: \.element.id) { i, e in
                                if i > 0 { RowDivider() }
                                FuelRow(entry: e, per100: stats.per100(for: e))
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
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
                .animation(.snappy, value: entries.count)
            }
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .sheet(item: $editing) { e in FuelEditor(entry: e) }
        }
    }

    @ViewBuilder
    private func summary(_ stats: FuelStats, monthCost: Double, monthKm: Int) -> some View {
        let avg = stats.average()
        let prev = stats.average(dropLast: 1)
        let bars = Array(stats.segments.suffix(8))
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Средний расход").font(.subheadline).foregroundStyle(.secondary)
                    if let avg {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(avg.oneDecimal)
                                .font(.system(size: 40, weight: .heavy))
                                .foregroundStyle(accent)
                                .contentTransition(.numericText())
                            Text("л/100 км").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        }
                    } else {
                        Text("нужны 2 полных бака")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                    }
                }
                Spacer()
                if let avg, let prev, stats.segments.count > 1, abs(avg - prev) >= 0.05 {
                    let better = avg < prev
                    Text("\(better ? "−" : "+")\(abs(avg - prev).oneDecimal) к прошлому")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(better ? Color(hex: 0x7EE2A0) : Color(hex: 0xFF9F45))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill((better ? Color.green : Color.orange).opacity(0.15)))
                        .padding(.top, 4)
                }
            }

            if bars.count >= 2 {
                let lo = (bars.map(\.per100).min() ?? 0) - 1
                let hi = bars.map(\.per100).max() ?? 1
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(Array(bars.enumerated()), id: \.element.id) { i, s in
                        VStack(spacing: 4) {
                            Text(s.per100.oneDecimal)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(i == bars.count - 1 ? accent : accent.opacity(0.35))
                                .frame(height: max(8, CGFloat((s.per100 - lo) / max(hi - lo, 0.1)) * 60))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 82, alignment: .bottom)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Расход по последним заправкам")
            }

            Rectangle().fill(.white.opacity(0.08)).frame(height: 0.5)
            HStack {
                stat("За месяц", monthCost > 0 ? monthCost.rubWhole : "—")
                stat("Проехал", monthKm > 0 ? monthKm.km : "—")
                stat("1 км стоит", stats.costPerKm.map { $0.dec(1) + " ₽" } ?? "—")
            }
        }
        .padding(18)
        .card(26)
    }

    /// Сколько проехал в этом месяце: последний пробег месяца минус последний до него
    private func kmThisMonth(_ month: Date) -> Int {
        let inMonth = entries.filter { $0.date >= month }.map(\.odometer)
        guard let last = inMonth.max() else { return 0 }
        let start = entries.filter { $0.date < month }.map(\.odometer).max() ?? inMonth.min() ?? last
        return max(0, last - start)
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FuelRow: View {
    let entry: FuelEntry
    let per100: Double?

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: "fuelpump.fill", color: accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(entry.liters.dec(2)) л").font(.body.weight(.semibold))
                Text(details).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 2) {
                if let per100 {
                    Text("\(per100.oneDecimal) л").font(.body.weight(.bold)).foregroundStyle(accent)
                } else {
                    Text(entry.full ? "первый полный" : "учтётся дальше")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Text(entry.date.dayMonthShort).font(.caption).foregroundStyle(.secondary)
            }
            .fixedSize()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }

    private var details: String {
        var parts: [String] = []
        if !entry.full { parts.append("не полный бак") } else { parts.append("АИ-\(entry.fuel)") }
        if entry.cost > 0 { parts.append(entry.cost.rubWhole) }
        parts.append(entry.odometer.km)
        return parts.joined(separator: ", ")
    }
}

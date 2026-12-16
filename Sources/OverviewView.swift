import SwiftUI
import SwiftData

struct OverviewView: View {
    @Query(sort: \ServiceItem.order) private var items: [ServiceItem]
    @Query private var fuel: [FuelEntry]
    @Query private var log: [LogEntry]

    var body: some View {
        let odo = currentOdometer(fuel: fuel, log: log)
        let stats = FuelStats(fuel)
        let active = items.filter(\.enabled)
            .map { ItemWithStatus(item: $0, status: ItemStatus.of($0, odometer: odo)) }
            .sorted { $0.status.urgency > $1.status.urgency }

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ScreenHeader(subtitle: Car.name, title: "Обзор")
                    CarCard(odometer: odo, consumption: stats.average())

                    CardSection(title: "Скоро", trailing: "по пробегу или дате") {
                        ForEach(Array(active.enumerated()), id: \.element.id) { index, pair in
                            if index > 0 { RowDivider() }
                            NavigationLink(value: pair.item.key) {
                                ItemRow(item: pair.item, status: pair.status)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .navigationDestination(for: String.self) { key in
                if let item = items.first(where: { $0.key == key }) {
                    ItemDetailView(item: item)
                }
            }
        }
    }
}

struct ItemWithStatus: Identifiable {
    let item: ServiceItem
    let status: ItemStatus
    var id: String { item.key }
}

struct CarCard: View {
    let odometer: Int
    let consumption: Double?

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                Ellipse()
                    .fill(.black.opacity(0.75))
                    .frame(height: 16)
                    .padding(.horizontal, 50)
                    .blur(radius: 8)
                    .offset(y: 2)
                Image("Car")
                    .resizable()
                    .scaledToFit()
                    .padding(.horizontal, 36)
                    .accessibilityLabel("\(Car.name), чёрная")
            }
            .padding(.top, 24)
            .padding(.bottom, 10)

            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Пробег").font(.footnote).foregroundStyle(.secondary)
                    Text(odometer > 0 ? odometer.km : "—")
                        .font(.system(size: 30, weight: .heavy))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Расход").font(.footnote).foregroundStyle(.secondary)
                    if let c = consumption {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(c.oneDecimal + " л").font(.title3.weight(.bold)).foregroundStyle(accent)
                            Text("/100 км").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                        }
                    } else {
                        Text("нужны 2 полных бака").font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 18)
            Text(Car.details)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.top, 4)
                .padding(.bottom, 18)
        }
        .background {
            RadialGradient(colors: [Color(hex: 0x2A2D36), Color(hex: 0x16171C)],
                           center: UnitPoint(x: 0.5, y: 0.3), startRadius: 10, endRadius: 260)
        }
        .card(28)
    }
}

struct ItemRow: View {
    let item: ServiceItem
    let status: ItemStatus

    var body: some View {
        let warn = status.isSoon
        HStack(spacing: 12) {
            IconTile(symbol: item.symbol, color: item.tint)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(title).font(.body.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(status.text)
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(status.isOverdue ? Color(hex: 0xFF6B6B) : warn ? Color(hex: 0xFF9F45) : .secondary)
                        .lineLimit(1)
                        .fixedSize()
                }
                ProgressLine(value: status.fraction ?? 0,
                             color: status.isOverdue ? Color(hex: 0xFF6B6B) : warn ? Color(hex: 0xFF9F45) : item.tint)
                Text(status.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    /// Для резины — «Смена резины на летнюю»
    private var title: String {
        guard item.mode == .season else { return item.title }
        return item.title + (status.detail.contains("летнюю") ? " на летнюю" : " на зимнюю")
    }
}

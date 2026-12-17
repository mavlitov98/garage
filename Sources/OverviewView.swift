import SwiftUI
import SwiftData

struct OverviewView: View {
    @Query(sort: \ServiceItem.order) private var items: [ServiceItem]
    @Query private var fuel: [FuelEntry]
    @Query private var log: [LogEntry]
    @Query private var docs: [CarDocument]
    @Binding var path: NavigationPath
    @State private var showAll = false

    var body: some View {
        let odo = currentOdometer(fuel: fuel, log: log)
        let stats = FuelStats(fuel)
        let perDay = Mileage.perDay(fuel: fuel, log: log)
        let active = items.filter(\.enabled)
            .map { ItemWithStatus(item: $0, status: ItemStatus.of($0, odometer: odo)) }
            .sorted { $0.status.urgency > $1.status.urgency }

        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ScreenHeader(subtitle: Car.name, title: "Обзор")
                    CarCard(odometer: odo, consumption: stats.average(), perDay: perDay)

                    CardSection(title: "Скоро", trailing: "по пробегу или дате") {
                        let shown = showAll ? active : Array(active.prefix(4))
                        ForEach(Array(shown.enumerated()), id: \.element.id) { index, pair in
                            if index > 0 { RowDivider() }
                            NavigationLink(value: pair.item.key) {
                                ItemRow(item: pair.item, status: pair.status, perDay: perDay)
                            }
                            .buttonStyle(.plain)
                        }
                        if active.count > 4 {
                            RowDivider(inset: 16)
                            Button {
                                withAnimation(.snappy) { showAll.toggle() }
                            } label: {
                                HStack(spacing: 6) {
                                    Text(showAll ? "Свернуть" : "Все пункты, ещё \(active.count - 4)")
                                    Image(systemName: "chevron.down")
                                        .font(.footnote.weight(.semibold))
                                        .rotationEffect(.degrees(showAll ? 180 : 0))
                                }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(accent)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Машина").font(.title3.weight(.semibold)).padding(.horizontal, 4)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            ForEach(CarSection.allCases) { sec in
                                NavigationLink(value: sec) {
                                    SectionTile(section: sec, subtitle: subtitle(sec))
                                }
                                .buttonStyle(.plain)
                            }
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
            .navigationDestination(for: CarSection.self) { sec in
                switch sec {
                case .docs: DocsView()
                case .specs: SpecsView()
                case .tires: TiresView()
                case .costs: CostsView()
                }
            }
        }
    }

    private func subtitle(_ sec: CarSection) -> String {
        switch sec {
        case .docs:
            return docs.isEmpty ? "СТС, права, полис" : "\(docs.count) \(ruFiles(docs.count))"
        case .specs:
            return "VIN, масло, фильтры"
        case .tires:
            let summer = TireMath.mountedSummer(log: log)
            return summer ? "летняя на машине" : "зимняя на машине"
        case .costs:
            let y = Date.now.year
            let total = fuel.filter { $0.date.year == y }.reduce(0) { $0 + $1.cost }
                + log.filter { $0.date.year == y }.reduce(0) { $0 + $1.cost }
            return total > 0 ? "\(total.rubWhole) за год" : "бензин и ремонт"
        }
    }
}

enum CarSection: String, CaseIterable, Identifiable, Hashable {
    case docs, specs, tires, costs
    var id: String { rawValue }

    var title: String {
        switch self {
        case .docs: "Документы"
        case .specs: "Шпаргалка"
        case .tires: "Резина"
        case .costs: "Траты"
        }
    }

    var symbol: String {
        switch self {
        case .docs: "ico-docs"
        case .specs: "ico-service"
        case .tires: "ico-tires"
        case .costs: "ico-fuel"
        }
    }

    var color: UInt32 {
        switch self {
        case .docs: 0x6FD3FF
        case .specs: 0x4CD964
        case .tires: 0xFF9F45
        case .costs: 0xBF8CFF
        }
    }
}

struct SectionTile: View {
    let section: CarSection
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            IconTile(symbol: section.symbol, color: Color(hex: section.color), size: 38)
            VStack(alignment: .leading, spacing: 1) {
                Text(section.title).font(.body.weight(.bold))
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .card(22)
        .contentShape(Rectangle())
    }
}

func ruFiles(_ n: Int) -> String {
    let n10 = n % 10, n100 = n % 100
    if n10 == 1 && n100 != 11 { return "файл" }
    if (2...4).contains(n10) && !(12...14).contains(n100) { return "файла" }
    return "файлов"
}

struct ItemWithStatus: Identifiable {
    let item: ServiceItem
    let status: ItemStatus
    var id: String { item.key }
}

struct CarCard: View {
    let odometer: Int
    let consumption: Double?
    var perDay: Double? = nil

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
            HStack(spacing: 0) {
                Text(Car.details).foregroundStyle(.secondary)
                if let perDay {
                    Text(", ≈ \(Int(perDay.rounded())) км в день").foregroundStyle(accent)
                }
            }
                .font(.caption)
                .lineLimit(1)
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
    var perDay: Double? = nil

    /// По пробегу и известен средний пробег: показываем примерную дату
    private var forecast: Date? {
        guard status.byKm, let left = status.kmLeft, left > 0, let perDay else { return nil }
        return Mileage.date(afterKm: left, perDay: perDay)
    }

    var body: some View {
        let warn = status.isSoon
        HStack(spacing: 12) {
            IconTile(symbol: item.symbol, color: item.tint)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(title).font(.body.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(forecast.map(Mileage.text) ?? status.text)
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(status.isOverdue ? Color(hex: 0xFF6B6B) : warn ? Color(hex: 0xFF9F45) : .secondary)
                        .lineLimit(1)
                        .fixedSize()
                }
                ProgressLine(value: status.fraction ?? 0,
                             color: status.isOverdue ? Color(hex: 0xFF6B6B) : warn ? Color(hex: 0xFF9F45) : item.tint)
                Text(forecast != nil ? status.text : status.detail)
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

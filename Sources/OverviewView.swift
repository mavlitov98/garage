import SwiftUI
import SwiftData

struct OverviewView: View {
    @Query(sort: \ServiceItem.order) private var itemsAll: [ServiceItem]
    private var items: [ServiceItem] { itemsAll.mine }
    @Query private var fuelAll: [FuelEntry]
    private var fuel: [FuelEntry] { fuelAll.mine }
    @Query private var logAll: [LogEntry]
    private var log: [LogEntry] { logAll.mine }
    @Query private var docsAll: [CarDocument]
    private var docs: [CarDocument] { docsAll.mine }
    @AppStorage(Car.manualOdometerKey) private var manualOdometer = 0
    @Binding var path: NavigationPath
    @State private var showAll = false
    @State private var editOdometer = false
    @State private var showCars = false
    @AppStorage(Car.listKey) private var carsRaw = ""

    var body: some View {
        let odo = currentOdometer(fuel: fuel, log: log)
        let stats = FuelStats(fuel)
        let perDay = Mileage.perDay(fuel: fuel, log: log)
        let active = items.filter(\.enabled)
            .map { ItemWithStatus(item: $0, status: ItemStatus.of($0, odometer: odo)) }
            .sorted { $0.status.urgency > $1.status.urgency }

        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.block) {
                    header
                    odometer(odo, consumption: stats.average(), perDay: perDay)
                    soon(active)
                    sections
                }
                .screenPadding()
            }
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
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
            .sheet(isPresented: $editOdometer) { OdometerSheet() }
        }
    }

    // MARK: Шапка

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Button { showCars = true } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(Car.name)
                            .font(.system(size: 24, weight: .semibold))
                            .tracking(-0.4)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                    }
                    if !Car.details.isEmpty {
                        Text(Car.details)
                            .font(.footnote)
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                    }
                }
                .foregroundStyle(Palette.text)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("\(Car.name), сменить машину")
            Spacer(minLength: 0)
            SettingsGear()
        }
        .padding(.top, 8)
        .sheet(isPresented: $showCars) { CarsSheet() }
    }

    // MARK: Пробег

    private func odometer(_ odo: Int, consumption: Double?, perDay: Double?) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Button { editOdometer = true } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if odo > 0 {
                        Text(odo.grouped)
                            .font(.mono(48, .medium))
                            .tracking(-2)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .contentTransition(.numericText(value: Double(odo)))
                        Text("км")
                            .font(.system(size: 17))
                            .foregroundStyle(Palette.muted)
                    } else {
                        Text("Укажи пробег")
                            .font(.system(size: 34, weight: .semibold))
                            .tracking(-0.6)
                            .foregroundStyle(Palette.soft)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                    }
                }
                .foregroundStyle(Palette.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Пробег \(odo.km), изменить")
            .animation(.snappy, value: odo)

            VStack(spacing: 0) {
                RowDivider()
                HStack(alignment: .top, spacing: 0) {
                    stat(consumption.map { "\($0.oneDecimal) л" }, "на 100 км", empty: "после 2 баков", first: true)
                    stat(perDay.map { "\(Int($0.rounded())) км" }, "в день", empty: "мало данных")
                    Button { editOdometer = true } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Пробег").font(.system(size: 16, weight: .semibold))
                            Text("обновить").font(.caption).foregroundStyle(Palette.muted)
                        }
                        .foregroundStyle(Palette.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 14)
                        .padding(.top, 12)
                        .overlay(alignment: .leading) { columnLine }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                }
            }
        }
    }

    private func stat(_ value: String?, _ caption: String, empty: String, first: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if let value {
                Text(value).font(.mono(17)).lineLimit(1).minimumScaleFactor(0.7)
            } else {
                Text(empty)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Text(caption).font(.caption).foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, first ? 0 : 14)
        .padding(.top, 12)
        .overlay(alignment: .leading) { if !first { columnLine } }
        .accessibilityElement(children: .combine)
    }

    /// Вертикальная линия между колонками
    private var columnLine: some View {
        Rectangle().fill(Palette.line).frame(width: 1)
    }

    // MARK: Скоро

    @ViewBuilder
    private func soon(_ active: [ItemWithStatus]) -> some View {
        let shown = showAll ? active : Array(active.prefix(4))
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Скоро").padding(.bottom, 6)
            if active.isEmpty {
                Text("Пунктов нет. Включи нужные в настройках.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.muted)
                    .padding(.vertical, 12)
            }
            ForEach(shown) { pair in
                NavigationLink(value: pair.item.key) {
                    ItemRow(item: pair.item, status: pair.status)
                }
                .buttonStyle(PressStyle())
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            if active.count > 4 {
                RowDivider()
                Button {
                    withAnimation(.snappy) { showAll.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Text(showAll ? "Свернуть" : "Все пункты, ещё \(active.count - 4)")
                        Image(systemName: "chevron.down")
                            .font(.footnote.weight(.semibold))
                            .rotationEffect(.degrees(showAll ? 180 : 0))
                    }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Palette.soft)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Машина

    private var sections: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("Машина")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(CarSection.allCases) { sec in
                    NavigationLink(value: sec) {
                        SectionTile(section: sec, subtitle: subtitle(sec))
                    }
                    .buttonStyle(PressStyle())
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
        case .costs: "ico-wallet"
        }
    }
}

struct SectionTile: View {
    let section: CarSection
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Glyph(name: section.symbol, size: 22)
                .foregroundStyle(Palette.text)
            VStack(alignment: .leading, spacing: 2) {
                Text(section.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .card()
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

/// Цифра справа в строке пункта: сколько осталось и в чём
struct ItemFigure {
    let value: String
    let unit: String
    let tone: Color

    init(item: ServiceItem, status: ItemStatus) {
        tone = status.isOverdue ? Palette.overdue : status.isSoon ? Palette.soon : Palette.text
        guard status.fraction != nil else {
            value = ""
            unit = status.text
            return
        }
        if status.byKm, let left = status.kmLeft {
            value = left < 0 ? "−\(abs(left).grouped)" : left.grouped
            unit = left < 0 ? "км, просрочено" : "км"
            return
        }
        guard let due = status.dueDate else {
            value = ""
            unit = status.text
            return
        }
        let days = due.daysFromToday
        if item.mode == .season {
            value = days <= 0 ? "пора" : due.monthName.lowercased()
            unit = "по сезону"
        } else if days < 0 {
            value = "−\(abs(days))"
            unit = "\(ruDays(abs(days))), просрочено"
        } else if days <= 60 {
            value = "\(days)"
            unit = ruDays(days)
        } else {
            value = "\(days / 30)"
            unit = "мес."
        }
    }
}

extension ServiceItem {
    /// Как часто: «каждые 10 000 км», «до 2 января», «на летнюю»
    func cadence(_ status: ItemStatus) -> String {
        switch mode {
        case .interval:
            if intervalKm > 0 { return "каждые \(intervalKm.km)" }
            if intervalMonths > 0 { return "раз в \(intervalMonths) мес." }
            return "интервал не задан"
        case .expiry:
            return expiry.map { "до \($0.dayMonth)" } ?? "срок не указан"
        case .season:
            return status.detail.components(separatedBy: ",").first ?? status.detail
        }
    }

    /// Для резины: «Смена резины на летнюю»
    func displayTitle(_ status: ItemStatus) -> String {
        guard mode == .season else { return title }
        return title + (status.detail.contains("летнюю") ? " на летнюю" : " на зимнюю")
    }
}

struct ItemRow: View {
    let item: ServiceItem
    let status: ItemStatus

    var body: some View {
        let f = ItemFigure(item: item, status: status)
        HStack(spacing: 14) {
            IconTile(symbol: item.symbol, tone: f.tone)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                Text(item.cadence(status))
                    .font(.footnote)
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                if !f.value.isEmpty {
                    Text(f.value)
                        .font(.mono(15))
                        .foregroundStyle(f.tone)
                        .contentTransition(.numericText())
                }
                Text(f.unit)
                    .font(.caption)
                    .foregroundStyle(Palette.muted)
            }
            .fixedSize()
        }
        .frame(minHeight: 64)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

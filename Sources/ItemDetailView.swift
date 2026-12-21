import SwiftUI
import SwiftData

struct ItemDetailView: View {
    @Bindable var item: ServiceItem
    @Environment(\.modelContext) private var ctx
    @Query private var fuelAll: [FuelEntry]
    private var fuel: [FuelEntry] { fuelAll.mine }
    @Query(sort: \LogEntry.date, order: .reverse) private var logAll: [LogEntry]
    private var log: [LogEntry] { logAll.mine }
    @State private var editing: LogEntry?
    @State private var justDone = false

    var body: some View {
        let odo = currentOdometer(fuel: fuel, log: log)
        let st = ItemStatus.of(item, odometer: odo)
        let history = log.filter { $0.itemKey == item.key }
        let f = ItemFigure(item: item, status: st)

        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                HStack(spacing: 14) {
                    IconTile(symbol: item.symbol, tone: f.tone, size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.displayTitle(st))
                            .font(.system(size: 26, weight: .bold))
                            .tracking(-0.5)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                        Text(subtitle)
                            .font(.footnote)
                            .foregroundStyle(Palette.muted)
                    }
                }

                VStack(alignment: .leading, spacing: 18) {
                    figure(st, tone: f.tone)
                    if let range = scaleEnds(st) {
                        TickScale(fraction: st.fraction ?? 0, tone: f.tone, start: range.0, end: range.1)
                    }
                    Button { done(odo) } label: {
                        HStack(spacing: 8) {
                            if justDone { Image(systemName: "checkmark") }
                            Text(justDone ? "Записано в журнал" : actionTitle)
                        }
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(justDone ? Palette.good : Palette.background)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(Capsule().fill(justDone ? Palette.surface : Palette.text))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(PressStyle())
                    .disabled(justDone)
                    .sensoryFeedback(.success, trigger: justDone)
                }

                if !history.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionTitle("История").padding(.bottom, 4)
                        ForEach(history) { e in
                            Button { editing = e } label: {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(e.date.formatted(.dateTime.day().month(.wide).year().locale(ru)))
                                            .font(.system(size: 15, weight: .medium))
                                            .foregroundStyle(Palette.text)
                                        Text(e.note.ifEmpty(e.title))
                                            .font(.footnote)
                                            .foregroundStyle(Palette.muted)
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 8)
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text(e.odometer > 0 ? e.odometer.km : "")
                                            .font(.mono(14))
                                            .foregroundStyle(Palette.text)
                                        Text(e.cost > 0 ? e.cost.rubWhole : "без суммы")
                                            .font(.mono(12))
                                            .foregroundStyle(Palette.muted)
                                    }
                                    .fixedSize()
                                }
                                .frame(minHeight: 58)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(PressStyle())
                            RowDivider()
                        }
                    }
                }

                settings

                VStack(alignment: .leading, spacing: 8) {
                    GroupLabel("Что заливаю, артикул")
                    TextField("Например, 5W-40, фильтр", text: $item.spec, axis: .vertical)
                        .font(.system(size: 15))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 15)
                        .card()
                }

                SettingsCard {
                    Toggle("Показывать на главной", isOn: $item.enabled)
                        .font(.system(size: 15))
                        .frame(minHeight: 50)
                }
            }
            .screenPadding()
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(AppBackground())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { e in LogEditor(entry: e) }
        .onChange(of: item.intervalKm) { save() }
        .onChange(of: item.intervalMonths) { save() }
        .onChange(of: item.remindKm) { save() }
        .onChange(of: item.lastKm) { save() }
        .onChange(of: item.lastDate) { save() }
        .onChange(of: item.expiry) { save() }
        .onChange(of: item.enabled) { save() }
        .onDisappear { save() }
    }

    /// Под названием: как часто
    private var subtitle: String {
        switch item.mode {
        case .interval:
            var parts: [String] = []
            if item.intervalKm > 0 { parts.append(item.intervalKm.km) }
            if item.intervalMonths > 0 { parts.append("\(item.intervalMonths) мес.") }
            return parts.isEmpty ? "интервал не задан" : parts.joined(separator: " или ")
        case .expiry: return "продлевается раз в год"
        case .season: return "два раза в год"
        }
    }

    /// Крупная цифра: сколько осталось или на сколько просрочено
    @ViewBuilder
    private func figure(_ st: ItemStatus, tone: Color) -> some View {
        let parts = bigFigure(st)
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(parts.0)
                .font(.mono(44, .medium))
                .tracking(-1.5)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(parts.1)
                .font(.system(size: 15))
        }
        .foregroundStyle(st.fraction == nil ? Palette.soft : tone)
        .contentTransition(.numericText())
        .animation(.snappy, value: parts.0)
    }

    private func bigFigure(_ st: ItemStatus) -> (String, String) {
        guard st.fraction != nil else { return (st.text, st.detail) }
        if st.byKm, let left = st.kmLeft {
            return (abs(left).km, left < 0 ? "сверх нормы" : "до замены")
        }
        guard let due = st.dueDate else { return (st.text, st.detail) }
        let days = due.daysFromToday
        switch item.mode {
        case .season:
            return days <= 0 ? ("пора", st.detail) : (due.dayMonth, st.detail.components(separatedBy: ",").first ?? "")
        case .expiry:
            return days < 0 ? ("\(abs(days)) \(ruDays(abs(days)))", "просрочено")
                : ("\(days) \(ruDays(days))", "до \(due.dayMonth)")
        case .interval:
            return days < 0 ? ("\(abs(days)) \(ruDays(abs(days)))", "сверх срока")
                : ("\(days) \(ruDays(days))", "до замены")
        }
    }

    /// Подписи краёв шкалы: от прошлой замены до следующей
    private func scaleEnds(_ st: ItemStatus) -> (String, String)? {
        guard st.fraction != nil else { return nil }
        if st.byKm, item.lastKm > 0, item.intervalKm > 0 {
            return (item.lastKm.grouped, (item.lastKm + item.intervalKm).grouped)
        }
        if item.mode == .interval, let last = item.lastDate, let due = st.dueDate {
            return (last.dayMonthYear, due.dayMonthYear)
        }
        return nil
    }

    private var actionTitle: String {
        switch item.mode {
        case .interval: "Заменил сегодня"
        case .expiry: "Продлил на год"
        case .season: "Переобулся сегодня"
        }
    }

    // MARK: Настройки пункта

    @ViewBuilder
    private var settings: some View {
        switch item.mode {
        case .interval:
            VStack(alignment: .leading, spacing: 8) {
                GroupLabel("Интервал")
                SettingsCard {
                    numberRow("Каждые", value: $item.intervalKm, unit: "км")
                    RowDivider()
                    Stepper(value: $item.intervalMonths, in: 0...120) {
                        HStack {
                            Text("Или раз в")
                            Spacer()
                            Text(item.intervalMonths == 0 ? "не важно" : "\(item.intervalMonths) мес.")
                                .font(.mono(14))
                                .foregroundStyle(Palette.soft)
                        }
                    }
                    .font(.system(size: 15))
                    .frame(minHeight: 50)
                    RowDivider()
                    numberRow("Напомнить за", value: $item.remindKm, unit: "км")
                }
                Text("0 км значит, что пробег не учитывается.")
                    .font(.caption)
                    .foregroundStyle(Palette.muted)
            }

            VStack(alignment: .leading, spacing: 8) {
                GroupLabel("Последняя замена")
                SettingsCard {
                    numberRow("Пробег", value: $item.lastKm, unit: "км")
                    RowDivider()
                    DatePicker("Дата", selection: Binding(get: { item.lastDate ?? .now },
                                                          set: { item.lastDate = $0 }),
                               in: ...Date.now, displayedComponents: .date)
                        .font(.system(size: 15))
                        .frame(minHeight: 50)
                }
            }

        case .expiry:
            VStack(alignment: .leading, spacing: 8) {
                GroupLabel("Срок действия")
                SettingsCard {
                    DatePicker("Действует до", selection: Binding(get: { item.expiry ?? .now },
                                                                  set: { item.expiry = $0 }),
                               displayedComponents: .date)
                        .font(.system(size: 15))
                        .frame(minHeight: 50)
                }
                Text("Напомню за 30 дней, за неделю и в последний день, в \(Reminders.hour):00.")
                    .font(.caption)
                    .foregroundStyle(Palette.muted)
            }

        case .season:
            VStack(alignment: .leading, spacing: 8) {
                GroupLabel("Последняя смена")
                SettingsCard {
                    DatePicker("Дата", selection: Binding(get: { item.lastDate ?? .now },
                                                          set: { item.lastDate = $0 }),
                               in: ...Date.now, displayedComponents: .date)
                        .font(.system(size: 15))
                        .frame(minHeight: 50)
                }
                Text("Месяцы смены резины меняются в настройках.")
                    .font(.caption)
                    .foregroundStyle(Palette.muted)
            }
        }
    }

    private func numberRow(_ title: String, value: Binding<Int>, unit: String) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 15))
            Spacer(minLength: 8)
            TextField("0", value: value, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .font(.mono(14))
                .foregroundStyle(Palette.soft)
                .frame(maxWidth: 120)
            Text(unit).font(.mono(14)).foregroundStyle(Palette.muted)
        }
        .frame(minHeight: 50)
    }

    // MARK: Действия

    private func done(_ odo: Int) {
        let e: LogEntry
        switch item.mode {
        case .interval:
            item.lastKm = odo
            item.lastDate = .now
            e = LogEntry(date: .now, odometer: odo, title: item.title, kind: .service, cost: 0, itemKey: item.key)
        case .expiry:
            let base = max(item.expiry ?? .now, .now)
            item.expiry = Calendar.current.date(byAdding: .year, value: 1, to: base)
            e = LogEntry(date: .now, odometer: odo, title: item.title, kind: .docs, cost: 0, itemKey: item.key)
        case .season:
            item.lastDate = .now
            let summer = Seasons.switchingToSummer()
            e = LogEntry(date: .now, odometer: odo, title: summer ? "Резина на летнюю" : "Резина на зимнюю",
                         kind: .tires, cost: 0, itemKey: item.key)
        }
        ctx.insert(e)
        save()
        withAnimation(.snappy) { justDone = true }
        // Сразу предложить указать цену и прикрепить чек
        editing = e
    }

    private func save() {
        try? ctx.save()
        Reminders.refresh(ctx)
    }
}

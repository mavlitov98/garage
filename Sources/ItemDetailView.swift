import SwiftUI
import SwiftData

struct ItemDetailView: View {
    @Bindable var item: ServiceItem
    @Environment(\.modelContext) private var ctx
    @Query private var fuel: [FuelEntry]
    @Query(sort: \LogEntry.date, order: .reverse) private var log: [LogEntry]
    @State private var editing: LogEntry?
    @State private var justDone = false

    var body: some View {
        let odo = currentOdometer(fuel: fuel, log: log)
        let st = ItemStatus.of(item, odometer: odo)
        let history = log.filter { $0.itemKey == item.key }
        let color = st.isOverdue ? Color(hex: 0xFF6B6B) : st.isSoon ? Color(hex: 0xFF9F45) : item.tint

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 18) {
                    Ring(value: st.fraction ?? 0, color: color) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(color)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(headline).font(.subheadline).foregroundStyle(.secondary)
                        Text(st.text)
                            .font(.system(size: 28, weight: .heavy))
                            .foregroundStyle(color)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text(st.detail)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(18)
                .card(28)

                Button { done(odo) } label: {
                    Label(justDone ? "Записано в журнал" : actionTitle,
                          systemImage: justDone ? "checkmark.circle.fill" : "checkmark")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .foregroundStyle(justDone ? Color.green : color)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill((justDone ? Color.green : color).opacity(0.16)))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder((justDone ? Color.green : color).opacity(0.35), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(justDone)

                settings

                label("Что заливаю, артикул")
                TextField("Например, 5W-40, фильтр …", text: $item.spec, axis: .vertical)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .card(20)

                Toggle("Показывать на главной", isOn: $item.enabled)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .card(20)

                if !history.isEmpty {
                    label("История")
                    VStack(spacing: 0) {
                        ForEach(Array(history.enumerated()), id: \.element.id) { i, e in
                            if i > 0 { RowDivider(inset: 16) }
                            Button { editing = e } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(e.odometer > 0 ? e.odometer.km : e.title).font(.body.weight(.semibold))
                                        if !e.note.isEmpty {
                                            Text(e.note).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text(e.cost > 0 ? e.cost.rubWhole : "—").font(.body.weight(.semibold))
                                        Text(e.date.dayMonthYear).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 11)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                    .card(22)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(AppBackground())
        .navigationTitle(item.title)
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

    private var headline: String {
        switch item.mode {
        case .interval: "Замена"
        case .expiry: "Действует"
        case .season: "Смена резины"
        }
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
            label("Интервал")
            VStack(spacing: 0) {
                numberRow("Каждые", value: $item.intervalKm, unit: "км", hint: "0 — не учитывать")
                RowDivider(inset: 16)
                Stepper(value: $item.intervalMonths, in: 0...120) {
                    HStack {
                        Text("Или раз в")
                        Spacer()
                        Text(item.intervalMonths == 0 ? "не учитывать" : "\(item.intervalMonths) мес.")
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 8)
                RowDivider(inset: 16)
                numberRow("Напомнить за", value: $item.remindKm, unit: "км", hint: nil)
            }
            .card(22)

            label("Последняя замена")
            VStack(spacing: 0) {
                numberRow("Пробег", value: $item.lastKm, unit: "км", hint: nil)
                RowDivider(inset: 16)
                DatePicker("Дата", selection: Binding(get: { item.lastDate ?? .now },
                                                      set: { item.lastDate = $0 }),
                           in: ...Date.now, displayedComponents: .date)
                    .padding(.horizontal, 16).padding(.vertical, 8)
            }
            .card(22)

        case .expiry:
            label("Срок действия")
            DatePicker("Действует до", selection: Binding(get: { item.expiry ?? .now },
                                                          set: { item.expiry = $0 }),
                       displayedComponents: .date)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .card(22)
            Text("Напомню за 30 дней, за неделю и в последний день, в \(Reminders.hour):00.")
                .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 6)

        case .season:
            label("Последняя смена")
            DatePicker("Дата", selection: Binding(get: { item.lastDate ?? .now },
                                                  set: { item.lastDate = $0 }),
                       in: ...Date.now, displayedComponents: .date)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .card(22)
            Text("Месяцы смены резины меняются в настройках.")
                .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 6)
        }
    }

    private func numberRow(_ title: String, value: Binding<Int>, unit: String, hint: String?) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let hint { Text(hint).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            TextField("0", value: value, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 120)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.1)))
            Text(unit).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.leading, 6)
            .padding(.top, 4)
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

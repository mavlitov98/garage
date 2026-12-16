import SwiftUI
import SwiftData

struct FuelEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @Query private var all: [FuelEntry]
    @Query private var log: [LogEntry]

    let entry: FuelEntry?

    @State private var liters: String
    @State private var odometer: String
    @State private var cost: String
    @State private var fuel: String
    @State private var full: Bool
    @State private var date: Date
    @State private var confirmDelete = false
    @FocusState private var focus: Field?

    private enum Field { case liters, odometer, cost }

    init(entry: FuelEntry?) {
        self.entry = entry
        _liters = State(initialValue: entry.map { amountText($0.liters) } ?? "")
        _odometer = State(initialValue: entry.map { String($0.odometer) } ?? "")
        _cost = State(initialValue: entry.map { $0.cost > 0 ? amountText($0.cost) : "" } ?? "")
        _fuel = State(initialValue: entry?.fuel ?? Car.defaultFuel)
        _full = State(initialValue: entry?.full ?? true)
        _date = State(initialValue: entry?.date ?? .now)
    }

    private var litersValue: Double? { parseAmount(liters) }
    private var odoValue: Int? { parseInt(odometer) }
    private var canSave: Bool { litersValue != nil && (odoValue ?? 0) > 0 }

    var body: some View {
        let stats = FuelStats(all)
        let prevOdo = all.filter { $0.id != entry?.id }.map(\.odometer).max()
        let current = currentOdometer(fuel: all.filter { $0.id != entry?.id }, log: log)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        bigField("Литров", text: $liters, field: .liters, keyboard: .decimalPad)
                        bigField("Пробег, км", text: $odometer, field: .odometer, keyboard: .numberPad)
                    }
                    Group {
                        if let o = odoValue, let prev = prevOdo, entry == nil, o > 0, o <= prev {
                            Text("Пробег меньше прошлого: \(prev.km). Проверь цифры.")
                                .foregroundStyle(Color(hex: 0xFF9F45))
                        } else if let l = litersValue, l > Car.tankVolume * 1.05 {
                            Text("Больше, чем объём бака (\(Car.tankVolume.dec(0)) л). Проверь цифры.")
                                .foregroundStyle(Color(hex: 0xFF9F45))
                        } else if current > 0 {
                            Text("Прошлый раз было \(current.km)").foregroundStyle(.secondary)
                        }
                    }
                    .font(.caption)
                    .padding(.horizontal, 6)

                    result(stats)

                    VStack(spacing: 0) {
                        Toggle("Полный бак", isOn: $full.animation(.snappy))
                            .padding(.horizontal, 16).padding(.vertical, 10)
                        RowDivider(inset: 16)
                        HStack {
                            Text("Топливо")
                            Spacer()
                            Picker("Топливо", selection: $fuel) {
                                ForEach(Car.fuels, id: \.self) { Text("АИ-\($0)").tag($0) }
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 190)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        RowDivider(inset: 16)
                        HStack {
                            Text("Сумма")
                            Spacer()
                            TextField("0", text: $cost)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .focused($focus, equals: .cost)
                                .frame(maxWidth: 140)
                            Text("₽").foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 14)
                        if let c = parseAmount(cost), let l = litersValue {
                            RowDivider(inset: 16)
                            HStack {
                                Text("Цена за литр").foregroundStyle(.secondary)
                                Spacer()
                                Text((c / l).rub).foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 16).padding(.vertical, 14)
                        }
                        RowDivider(inset: 16)
                        DatePicker("Дата", selection: $date, in: ...Date.now, displayedComponents: .date)
                            .padding(.horizontal, 16).padding(.vertical, 8)
                    }
                    .card(22)

                    Text("Заливай до щелчка пистолета и включай «Полный бак»: так расход получается точным.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)

                    if entry != nil {
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Text("Удалить заправку")
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color(hex: 0xFF6B6B))
                        .card(18)
                        .padding(.top, 6)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .navigationTitle(entry == nil ? "Заправка" : "Изменить заправку")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: { Image(systemName: "checkmark") }
                        .buttonStyle(.glassProminent)
                        .disabled(!canSave)
                        .accessibilityLabel("Сохранить")
                }
            }
            .confirmationDialog("Удалить заправку?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    if let entry {
                        ctx.delete(entry)
                        try? ctx.save()
                        Reminders.refresh(ctx)
                    }
                    dismiss()
                }
            }
            .onAppear { if entry == nil { focus = .liters } }
        }
    }

    @ViewBuilder
    private func result(_ stats: FuelStats) -> some View {
        let preview = (litersValue != nil && odoValue != nil)
            ? stats.preview(liters: litersValue!, odometer: odoValue!, full: full, excluding: entry?.id)
            : nil
        Group {
            if !full {
                Text("Бак не полный: расход посчитаю при следующей заправке до полного, литры этой заправки войдут в расчёт.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if let p = preview {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Расход с прошлого полного бака").font(.footnote).foregroundStyle(.secondary)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(p.per100.oneDecimal)
                                .font(.system(size: 32, weight: .heavy))
                                .foregroundStyle(accent)
                                .contentTransition(.numericText())
                            Text("л/100 км").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(p.km.km)
                        Text("\(p.liters.dec(1)) л")
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            } else {
                Text(stats.entries.contains(where: \.full)
                     ? "Введи литры и пробег, и я посчитаю расход."
                     : "Это первая полная заправка: расход появится со следующей.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(full && preview != nil ? accent.opacity(0.1) : Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(full && preview != nil ? accent.opacity(0.25) : Color.white.opacity(0.08), lineWidth: 1))
        .animation(.snappy, value: full)
    }

    private func bigField(_ title: String, text: Binding<String>, field: Field, keyboard: UIKeyboardType) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.footnote).foregroundStyle(.secondary)
            TextField("0", text: text)
                .font(.system(size: 28, weight: .heavy))
                .keyboardType(keyboard)
                .focused($focus, equals: field)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(20)
        .onTapGesture { focus = field }
    }

    private func save() {
        guard let l = litersValue, let o = odoValue, o > 0 else { return }
        let c = parseAmount(cost) ?? 0
        let e = entry ?? FuelEntry(date: date, liters: l, odometer: o, cost: c, fuel: fuel, full: full)
        e.date = date
        e.liters = l
        e.odometer = o
        e.cost = c
        e.fuel = fuel
        e.full = full
        if entry == nil { ctx.insert(e) }
        UserDefaults.standard.set(fuel, forKey: Car.fuelKey)
        try? ctx.save()
        Reminders.refresh(ctx)
        dismiss()
    }
}

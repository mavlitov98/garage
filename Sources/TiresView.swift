import SwiftUI
import SwiftData

/// Переобувки из журнала и пробег на каждом комплекте
enum TireMath {
    struct Swap: Identifiable {
        let id: UUID
        let date: Date
        let odometer: Int
        let summer: Bool
    }

    /// Сезон переобувки по дате: весной и летом ставят летнюю
    static func isSummer(_ d: Date) -> Bool {
        let m = Calendar.current.component(.month, from: d)
        return m >= Car.springMonth - 1 && m < Car.autumnMonth - 1
    }

    /// Переобувки: записи журнала по пункту «резина», от старых к новым
    static func swaps(log: [LogEntry]) -> [Swap] {
        log.filter { $0.itemKey == "tires" }
            .sorted { $0.date < $1.date }
            .map { Swap(id: $0.id, date: $0.date, odometer: $0.odometer, summer: isSummer($0.date)) }
    }

    /// Какая резина сейчас на машине
    static func mountedSummer(log: [LogEntry]) -> Bool {
        swaps(log: log).last?.summer ?? Seasons.switchingToSummer()
    }

    /// Пробег и число сезонов на летней или зимней резине
    static func usage(summer: Bool, log: [LogEntry], odometer: Int) -> (km: Int, seasons: Int) {
        let s = swaps(log: log)
        var km = 0, seasons = 0
        for (i, sw) in s.enumerated() where sw.summer == summer {
            seasons += 1
            let end = i + 1 < s.count ? s[i + 1].odometer : odometer
            if sw.odometer > 0, end > sw.odometer { km += end - sw.odometer }
        }
        return (km, seasons)
    }
}

struct TiresView: View {
    @Environment(\.modelContext) private var ctx
    @Query(sort: \TireSet.order) private var sets: [TireSet]
    @Query private var log: [LogEntry]
    @Query private var fuel: [FuelEntry]
    @State private var editing: TireSet?
    @State private var adding = false

    var body: some View {
        let odo = currentOdometer(fuel: fuel, log: log)
        let mounted = TireMath.mountedSummer(log: log)
        let swaps = TireMath.swaps(log: log).reversed()

        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(sets) { set in
                    let u = TireMath.usage(summer: set.summer, log: log, odometer: odo)
                    Button { editing = set } label: {
                        TireSetCard(set: set, onCar: set.summer == mounted, km: u.km + set.kmBefore, seasons: u.seasons)
                    }
                    .buttonStyle(.plain)
                }

                if !swaps.isEmpty {
                    CardSection(title: "История") {
                        ForEach(Array(swaps.enumerated()), id: \.element.id) { i, s in
                            if i > 0 { RowDivider(inset: 16) }
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Переобулся на \(s.summer ? "летние" : "зимние")").font(.body.weight(.semibold))
                                    Text(s.date.dayMonthYear).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if s.odometer > 0 {
                                    Text(s.odometer.km).font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 11)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .background(AppBackground())
        .navigationTitle("Резина")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { adding = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Добавить комплект")
            }
        }
        .sheet(item: $editing) { TireSetEditor(set: $0, nextOrder: 0) }
        .sheet(isPresented: $adding) { TireSetEditor(set: nil, nextOrder: (sets.map(\.order).max() ?? -1) + 1) }
    }
}

struct TireSetCard: View {
    let set: TireSet
    let onCar: Bool
    let km: Int
    let seasons: Int

    var body: some View {
        let color = set.summer ? Color(hex: 0xFF9F45) : Color(hex: 0x6FD3FF)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                IconTile(symbol: "ico-tires", color: color)
                VStack(alignment: .leading, spacing: 1) {
                    Text(set.title).font(.headline)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(onCar ? "на машине" : "в гараже")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(color)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(color.opacity(0.18)))
            }
            HStack(alignment: .top) {
                stat("Проехали", km > 0 ? km.km : "—").frame(maxWidth: .infinity, alignment: .leading).layoutPriority(1)
                stat("Сезонов", seasons > 0 ? "\(seasons)" : "—").frame(maxWidth: .infinity, alignment: .leading)
                stat("Протектор", set.treadMm > 0 ? "\(set.treadMm.dec(1)) мм" : "—").frame(maxWidth: .infinity, alignment: .leading)
            }
            if let w = set.wear {
                VStack(alignment: .leading, spacing: 5) {
                    ProgressLine(value: w, color: w >= 0.85 ? Color(hex: 0xFF6B6B) : color)
                    Text("износ \(Int((w * 100).rounded()))%").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .card(24)
        .overlay {
            if onCar {
                RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(color.opacity(0.45), lineWidth: 1)
            }
        }
        .contentShape(Rectangle())
    }

    private var subtitle: String {
        var parts: [String] = []
        if !set.size.isEmpty { parts.append(set.size) }
        if set.year > 0 { parts.append("куплены в \(set.year)") }
        return parts.isEmpty ? "нажми, чтобы указать размер" : parts.joined(separator: ", ")
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3.weight(.heavy)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

struct TireSetEditor: View {
    let set: TireSet?
    let nextOrder: Int
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var summer = false
    @State private var size = ""
    @State private var year = ""
    @State private var tread = ""
    @State private var newTread = ""
    @State private var kmBefore = ""
    @State private var note = ""
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Название", text: $title, prompt: Text("Например, Зимние, шипы"))
                    Picker("Сезон", selection: $summer) {
                        Text("Зимние").tag(false)
                        Text("Летние").tag(true)
                    }
                    .pickerStyle(.segmented)
                    field("Размер", $size, "185/65 R15", .default)
                    field("Год покупки", $year, "2023", .numberPad)
                }
                .glassRows()

                Section {
                    field("Протектор сейчас", $tread, "мм", .decimalPad)
                    field("У новых", $newTread, "мм", .decimalPad)
                } header: {
                    Text("Протектор")
                } footer: {
                    Text("Износ считается до минимума: зимой 4 мм, летом 1,6 мм.")
                }
                .glassRows()

                Section {
                    field("Проехали до учёта", $kmBefore, "км", .numberPad)
                    TextField("Заметка", text: $note, axis: .vertical)
                } footer: {
                    Text("Дальше пробег считается сам по переобувкам в журнале.")
                }
                .glassRows()

                if set != nil {
                    Section {
                        Button("Удалить комплект", role: .destructive) { confirmDelete = true }
                    }
                    .glassRows()
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle(set == nil ? "Новый комплект" : "Комплект")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: { Image(systemName: "checkmark") }
                        .buttonStyle(.glassProminent)
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityLabel("Сохранить")
                }
            }
            .onAppear(perform: load)
            .confirmationDialog("Удалить комплект?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    if let set {
                        ctx.delete(set)
                        try? ctx.save()
                    }
                    dismiss()
                }
            }
        }
    }

    private func field(_ title: String, _ text: Binding<String>, _ hint: String, _ kb: UIKeyboardType) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(hint, text: text)
                .keyboardType(kb)
                .multilineTextAlignment(.trailing)
        }
    }

    private func load() {
        guard let set else {
            newTread = "8"
            return
        }
        title = set.title
        summer = set.summer
        size = set.size
        year = set.year > 0 ? String(set.year) : ""
        tread = set.treadMm > 0 ? amountText(set.treadMm) : ""
        newTread = amountText(set.newTreadMm)
        kmBefore = set.kmBefore > 0 ? String(set.kmBefore) : ""
        note = set.note
    }

    private func save() {
        let s = set ?? {
            let n = TireSet(title: "", summer: summer, order: nextOrder)
            ctx.insert(n)
            return n
        }()
        s.title = title.trimmingCharacters(in: .whitespaces)
        s.summer = summer
        s.size = size.trimmingCharacters(in: .whitespaces)
        s.year = parseInt(year) ?? 0
        s.treadMm = parseAmount(tread) ?? 0
        s.newTreadMm = parseAmount(newTread) ?? (summer ? 8 : 9)
        s.kmBefore = parseInt(kmBefore) ?? 0
        s.note = note
        try? ctx.save()
        dismiss()
    }
}

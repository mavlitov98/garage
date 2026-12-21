import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @Query(sort: \ServiceItem.order) private var itemsAll: [ServiceItem]
    private var items: [ServiceItem] { itemsAll.mine }
    @Query private var fuelAll: [FuelEntry]
    private var fuel: [FuelEntry] { fuelAll.mine }
    @Query private var logAll: [LogEntry]
    private var log: [LogEntry] { logAll.mine }

    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.graphite.rawValue
    @AppStorage(Car.fuelKey) private var defaultFuel = "92"
    @AppStorage(Car.tankKey) private var tank = 50.0
    @AppStorage(Car.springKey) private var spring = 4
    @AppStorage(Car.autumnKey) private var autumn = 10
    @AppStorage(Car.vinKey) private var vin = ""
    @AppStorage(Car.plateKey) private var plate = ""
    @AppStorage(Reminders.hourKey) private var hour = 10
    @AppStorage(Backup.lastBackupKey) private var lastBackup = 0.0

    @State private var odoText = ""
    @State private var exportDoc: BackupDocument?
    @State private var showExport = false
    @State private var showImport = false
    /// Один выбор файлов на экран: папка для автокопии или файл для восстановления
    @State private var pickingFolder = false
    @AppStorage(AutoBackup.folderKey) private var autoFolder: Data?
    @AppStorage(AutoBackup.folderNameKey) private var autoFolderName = ""
    @AppStorage(AutoBackup.lastKey) private var autoLast: Double = 0
    @AppStorage(AutoBackup.failedKey) private var autoFailed = false
    @State private var pendingRestore: Data?
    @State private var message: String?
    @State private var carName = Car.name
    @State private var carDetails = Car.details

    var body: some View {
        let theme = AppTheme(rawValue: themeRaw) ?? .graphite
        NavigationStack {
            Form {
                Section("Машина") {
                    TextField("Название", text: $carName)
                        .font(.body.weight(.semibold))
                        .onChange(of: carName) { _, v in renameCar(name: v, details: nil) }
                    TextField("Год, двигатель, коробка", text: $carDetails)
                        .onChange(of: carDetails) { _, v in renameCar(name: nil, details: v) }
                    HStack {
                        Text("Пробег сейчас")
                        Spacer()
                        TextField("0", text: $odoText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .onSubmit(saveOdometer)
                        Text("км").foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Госномер")
                        Spacer()
                        TextField("А000АА 000", text: $plate)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("VIN")
                        Spacer()
                        TextField("17 символов", text: $vin)
                            .font(.body.monospaced())
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .multilineTextAlignment(.trailing)
                            .onChange(of: vin) { _, v in
                                let clean = String(v.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(17))
                                if clean != v { vin = clean }
                            }
                    }
                    .contextMenu {
                        if !vin.isEmpty {
                            Button("Скопировать VIN", systemImage: "doc.on.doc") { UIPasteboard.general.string = vin }
                        }
                    }
                }
                .glassRows()

                Section("Оформление") {
                    NavigationLink {
                        AppearanceView()
                    } label: {
                        HStack {
                            Text("Тема и значок")
                            Spacer()
                            Text(theme.title).foregroundStyle(.secondary)
                        }
                    }
                }
                .glassRows()

                Section("Заправки") {
                    Picker("Топливо по умолчанию", selection: $defaultFuel) {
                        ForEach(Car.fuels, id: \.self) { Text("АИ-\($0)").tag($0) }
                    }
                    Stepper(value: $tank, in: 20...100, step: 1) {
                        HStack {
                            Text("Объём бака")
                            Spacer()
                            Text("\(tank.dec(0)) л").foregroundStyle(.secondary)
                        }
                    }
                }
                .glassRows()

                Section {
                    NavigationLink {
                        ItemsListView()
                    } label: {
                        HStack {
                            Text("Пункты обслуживания")
                            Spacer()
                            Text("\(items.filter(\.enabled).count) из \(items.count)").foregroundStyle(.secondary)
                        }
                    }
                    Picker("Летняя резина с", selection: $spring) {
                        ForEach(1...12, id: \.self) { Text(monthName($0)).tag($0) }
                    }
                    Picker("Зимняя резина с", selection: $autumn) {
                        ForEach(1...12, id: \.self) { Text(monthName($0)).tag($0) }
                    }
                    Picker("Время напоминаний", selection: $hour) {
                        ForEach(6...22, id: \.self) { Text("\($0):00").tag($0) }
                    }
                } header: {
                    Text("Обслуживание и напоминания")
                } footer: {
                    Text("Интервалы замен меняются на экране каждого пункта.")
                }
                .glassRows()

                Section {
                    Toggle(isOn: autoBackupOn) {
                        VStack(alignment: .leading, spacing: 2) {
                            Label("Автокопия", systemImage: "arrow.triangle.2.circlepath")
                            Text(autoSubtitle)
                                .font(.caption)
                                .foregroundStyle(autoFailed ? Palette.overdue : Palette.muted)
                                .padding(.leading, 36)
                        }
                    }
                    if autoFolder != nil {
                        Button { pickFolder() } label: {
                            HStack {
                                Label("Папка", systemImage: "folder")
                                Spacer()
                                Text(autoFolderName).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                    NavigationLink {
                        ServiceBookView()
                    } label: {
                        Label("Сервисная книжка PDF", systemImage: "doc.richtext")
                    }
                    Button {
                        do {
                            exportDoc = BackupDocument(data: try Backup.make(ctx))
                            showExport = true
                        } catch {
                            message = "Не получилось сделать копию"
                        }
                    } label: {
                        HStack {
                            Label("Резервная копия", systemImage: "square.and.arrow.up")
                            Spacer()
                            if lastBackup > 0 {
                                Text(Date(timeIntervalSince1970: lastBackup).dayMonthShort).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Button {
                        pickingFolder = false
                        showImport = true
                    } label: {
                        Label("Восстановить из копии", systemImage: "square.and.arrow.down")
                    }
                } header: {
                    Text("Данные")
                } footer: {
                    Text("Все данные хранятся только на телефоне. Автокопия сохраняет файл в выбранную папку, когда сворачиваешь приложение: один в день, последние 7. Выбери папку в iCloud Drive, чтобы не потерять данные при переустановке.")
                }
                .glassRows()

                Section {
                    Text("Гараж \(version)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { saveOdometer(); dismiss() } label: { Image(systemName: "checkmark") }
                        .buttonStyle(.glassProminent)
                        .accessibilityLabel("Готово")
                }
            }
            .onAppear {
                let o = currentOdometer(fuel: fuel, log: log)
                odoText = o > 0 ? String(o) : ""
            }
            .onChange(of: hour) { Reminders.refresh(ctx) }
            .onChange(of: spring) { Reminders.refresh(ctx) }
            .onChange(of: autumn) { Reminders.refresh(ctx) }
            .fileExporter(isPresented: $showExport, document: exportDoc, contentType: .json,
                          defaultFilename: Backup.fileName) { result in
                if case .success = result { lastBackup = Date().timeIntervalSince1970 }
            }
            .fileImporter(isPresented: $showImport, allowedContentTypes: pickingFolder ? [.folder] : [.json]) { result in
                if pickingFolder {
                    pickingFolder = false
                    handleFolder(result)
                    return
                }
                guard case .success(let url) = result else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                pendingRestore = try? Data(contentsOf: url)
            }
            .confirmationDialog("Заменить все данные копией?",
                                isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }),
                                titleVisibility: .visible) {
                Button("Восстановить", role: .destructive) {
                    guard let data = pendingRestore else { return }
                    do {
                        try Backup.restore(data, into: ctx)
                        Reminders.refresh(ctx)
                        message = "Данные восстановлены"
                    } catch {
                        message = "Это не похоже на копию Гаража"
                    }
                    pendingRestore = nil
                }
            } message: {
                Text("Текущие заправки, журнал и пункты обслуживания заменятся данными из файла.")
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Хорошо", role: .cancel) {}
            }
        }
    }

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    private func monthName(_ m: Int) -> String {
        let d = Calendar.current.date(from: DateComponents(year: 2026, month: m, day: 1)) ?? .now
        return d.monthName
    }

    /// Ручной пробег: если ввели больше известного
    /// Включение сразу просит папку; если её не выбрать, переключатель останется выключенным
    private var autoBackupOn: Binding<Bool> {
        Binding(get: { autoFolder != nil },
                set: { on in
                    if on { pickFolder() } else { withAnimation { AutoBackup.turnOff() } }
                })
    }

    private var autoSubtitle: String {
        if autoFolder == nil { return "в iCloud Drive или другую папку" }
        if autoFailed { return "не удалось, выбери папку заново" }
        if autoLast == 0 { return "копии ещё нет" }
        let date = Date(timeIntervalSince1970: autoLast)
        let time = date.formatted(.dateTime.hour().minute().locale(ru))
        return Calendar.current.isDateInToday(date) ? "сегодня в \(time)" : "\(date.dayMonth) в \(time)"
    }

    private func pickFolder() {
        pickingFolder = true
        showImport = true
    }

    private func handleFolder(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        do {
            try AutoBackup.setFolder(url)
            AutoBackup.run(ctx)
        } catch {
            message = "Не удалось открыть эту папку. Попробуй другую."
        }
    }

    private func renameCar(name: String?, details: String?) {
        guard var car = Car.current else { return }
        if let name, !name.trimmingCharacters(in: .whitespaces).isEmpty { car.name = name }
        if let details { car.details = details }
        Car.update(car)
    }

    private func saveOdometer() {
        guard let v = parseInt(odoText), v > 0 else { return }
        if v > currentOdometer(fuel: fuel, log: log) || UserDefaults.standard.integer(forKey: Car.manualOdometerKey) > 0 {
            UserDefaults.standard.set(v, forKey: Car.manualOdometerKey)
            Reminders.refresh(ctx)
        }
    }
}

/// Все пункты обслуживания: включить, выключить, открыть
struct ItemsListView: View {
    @Environment(\.modelContext) private var ctx
    @Query(sort: \ServiceItem.order) private var itemsAll: [ServiceItem]
    private var items: [ServiceItem] { itemsAll.mine }

    var body: some View {
        Form {
            Section {
                ForEach(items) { item in
                    NavigationLink {
                        ItemDetailView(item: item)
                    } label: {
                        HStack(spacing: 12) {
                            Glyph(name: item.symbol, size: 22).foregroundStyle(Palette.soft)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                Text(item.enabled ? intervalText(item) : "скрыт")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } footer: {
                Text("Открой пункт, чтобы поменять интервал, отметить последнюю замену или скрыть его с главной.")
            }
            .glassRows()
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle("Обслуживание")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func intervalText(_ i: ServiceItem) -> String {
        switch i.mode {
        case .expiry: return i.expiry.map { "до \($0.dayMonthYear)" } ?? "дата не указана"
        case .season: return "весной и осенью"
        case .interval:
            var p: [String] = []
            if i.intervalKm > 0 { p.append("каждые \(i.intervalKm.km)") }
            if i.intervalMonths > 0 { p.append("раз в \(i.intervalMonths) мес.") }
            return p.isEmpty ? "без интервала" : p.joined(separator: " или ")
        }
    }
}

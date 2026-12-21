import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers

struct LogEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @Query(sort: \ServiceItem.order) private var itemsAll: [ServiceItem]
    private var items: [ServiceItem] { itemsAll.mine }
    @Query private var fuelAll: [FuelEntry]
    private var fuel: [FuelEntry] { fuelAll.mine }
    @Query private var logAll: [LogEntry]
    private var log: [LogEntry] { logAll.mine }

    let entry: LogEntry?

    @State private var title: String
    @State private var kind: LogKind
    @State private var itemKey: String
    @State private var odometer: String
    @State private var cost: String
    @State private var date: Date
    @State private var note: String
    @State private var attachment: Data?
    @State private var isPDF: Bool
    @State private var photoItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showFiles = false
    @State private var confirmDelete = false

    init(entry: LogEntry?) {
        self.entry = entry
        _title = State(initialValue: entry?.title ?? "")
        _kind = State(initialValue: entry?.kind ?? .repair)
        _itemKey = State(initialValue: entry?.itemKey ?? "")
        _odometer = State(initialValue: entry.map { $0.odometer > 0 ? String($0.odometer) : "" } ?? "")
        _cost = State(initialValue: entry.map { $0.cost > 0 ? amountText($0.cost) : "" } ?? "")
        _date = State(initialValue: entry?.date ?? .now)
        _note = State(initialValue: entry?.note ?? "")
        _attachment = State(initialValue: entry?.attachment)
        _isPDF = State(initialValue: entry?.attachmentIsPDF ?? false)
    }

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Что делал", text: $title, prompt: Text("Что делал: колодки, масло…"))
                    Picker("Раздел", selection: $kind) {
                        ForEach(LogKind.allCases) { k in
                            Text(k.title).tag(k)
                        }
                    }
                    Picker("Пункт обслуживания", selection: $itemKey) {
                        Text("Нет").tag("")
                        ForEach(items) { i in Text(i.title).tag(i.key) }
                    }
                } footer: {
                    Text(itemKey.isEmpty
                         ? "Если это замена из списка, выбери пункт: срок следующей замены обновится сам."
                         : "Срок следующей замены обновится по этой записи.")
                }
                .glassRows()

                Section {
                    HStack {
                        Text("Пробег")
                        Spacer()
                        TextField(placeholderOdo, text: $odometer)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                        Text("км").foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Стоимость")
                        Spacer()
                        TextField("0", text: $cost)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                        Text("₽").foregroundStyle(.secondary)
                    }
                    DatePicker("Дата", selection: $date, in: ...Date.now, displayedComponents: .date)
                    TextField("Заметка: где, что поставил", text: $note, axis: .vertical)
                }
                .glassRows()

                Section("Фото или чек") {
                    if let attachment {
                        HStack(spacing: 12) {
                            AttachmentThumb(data: attachment, isPDF: isPDF, width: 48, height: 60)
                            Text(isPDF ? "PDF-файл" : "Фото").foregroundStyle(.secondary)
                            Spacer()
                            Button(role: .destructive) {
                                withAnimation { self.attachment = nil }
                            } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Убрать вложение")
                        }
                    }
                    HStack(spacing: 8) {
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button { showCamera = true } label: { attachLabel("Камера", "camera") }
                                .buttonStyle(.borderless)
                        }
                        PhotosPicker(selection: $photoItem, matching: .images) { attachLabel("Фото", "photo") }
                            .buttonStyle(.borderless)
                        Button { showFiles = true } label: { attachLabel("Файл", "doc") }
                            .buttonStyle(.borderless)
                    }
                    .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
                }
                .glassRows()

                if entry != nil {
                    Section {
                        Button("Удалить запись", role: .destructive) { confirmDelete = true }
                    }
                    .glassRows()
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle(entry == nil ? "Новая запись" : "Запись")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: { Image(systemName: "checkmark") }
                        .buttonStyle(.glassProminent)
                        .disabled(trimmedTitle.isEmpty)
                        .accessibilityLabel("Сохранить")
                }
            }
            .onChange(of: itemKey) { _, key in
                guard let i = items.first(where: { $0.key == key }) else { return }
                if trimmedTitle.isEmpty { title = i.title }
                switch i.mode {
                case .interval: kind = .service
                case .season: kind = .tires
                case .expiry: kind = .docs
                }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                        attachment = compressedPhoto(img)
                        isPDF = false
                    }
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { img in
                    attachment = compressedPhoto(img)
                    isPDF = false
                }
                .ignoresSafeArea()
            }
            .fileImporter(isPresented: $showFiles, allowedContentTypes: [.pdf, .image]) { result in
                guard case .success(let url) = result else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url) else { return }
                if UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) == true {
                    attachment = data
                    isPDF = true
                } else if let img = UIImage(data: data) {
                    attachment = compressedPhoto(img)
                    isPDF = false
                }
            }
            .confirmationDialog("Удалить запись?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    if let entry {
                        ctx.delete(entry)
                        try? ctx.save()
                    }
                    dismiss()
                }
            }
        }
    }

    private var placeholderOdo: String {
        let o = currentOdometer(fuel: fuel, log: log)
        return o > 0 ? o.grouped : "0"
    }

    private func attachLabel(_ title: String, _ symbol: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 18))
            Text(title).font(.caption.weight(.semibold))
        }
        .foregroundStyle(.white.opacity(0.85))
        .frame(maxWidth: .infinity)
        .frame(height: 60)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(.white.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
        .contentShape(Rectangle())
    }

    private func save() {
        // Пробег не введён — берём текущий
        let odo = parseInt(odometer) ?? (entry == nil ? currentOdometer(fuel: fuel, log: log) : 0)
        let e = entry ?? LogEntry(date: date, odometer: odo, title: trimmedTitle, kind: kind, cost: 0)
        e.title = trimmedTitle
        e.kind = kind
        e.itemKey = itemKey
        e.odometer = odo
        e.cost = parseAmount(cost) ?? 0
        e.date = date
        e.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        e.attachment = attachment
        e.attachmentIsPDF = attachment != nil && isPDF
        if entry == nil { ctx.insert(e) }

        // Обновить пункт обслуживания, если запись свежее последней замены
        if let item = items.first(where: { $0.key == itemKey }), item.mode != .expiry,
           date >= (item.lastDate ?? .distantPast) {
            item.lastDate = date
            if item.mode == .interval, odo > 0 { item.lastKm = odo }
        }
        try? ctx.save()
        Reminders.refresh(ctx)
        dismiss()
    }
}

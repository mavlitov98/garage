import SwiftUI
import SwiftData

/// Шпаргалка: что покупать для машины
struct SpecsView: View {
    @Environment(\.modelContext) private var ctx
    @Query(sort: \SpecEntry.order) private var specsAll: [SpecEntry]
    private var specs: [SpecEntry] { specsAll.mine }
    @AppStorage(Car.vinKey) private var vin = ""
    @AppStorage(Car.plateKey) private var plate = ""
    @State private var editing: SpecEntry?
    @State private var adding = false
    @State private var copied = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Нажми, чтобы скопировать")
                    .font(.subheadline)
                    .foregroundStyle(Palette.muted)

                group("Машина") {
                    row(symbol: "ico-docs", color: 0x9AA0AA, title: "VIN", value: vin, mono: true)
                    RowDivider(inset: 50)
                    row(symbol: "ico-docs", color: 0x9AA0AA, title: "Госномер", value: plate, mono: false)
                }

                ForEach(SpecGroup.allCases) { g in
                    let rows = specs.filter { $0.group == g.rawValue }
                    if !rows.isEmpty {
                        group(g.rawValue) {
                            ForEach(Array(rows.enumerated()), id: \.element.id) { i, s in
                                if i > 0 { RowDivider(inset: 50) }
                                row(symbol: g.symbol, color: g.color, title: s.title, value: s.value, mono: false)
                                    .contextMenu {
                                        Button("Изменить", systemImage: "pencil") { editing = s }
                                        Button("Удалить", systemImage: "trash", role: .destructive) {
                                            ctx.delete(s)
                                            try? ctx.save()
                                        }
                                    }
                            }
                        }
                    }
                }

                Text("Подержи строку, чтобы изменить. VIN и госномер меняются в настройках")
                    .font(.caption)
                    .foregroundStyle(Palette.muted)
            }
            .padding(.top, 8)
            .screenPadding()
        }
        .scrollIndicators(.hidden)
        .background(AppBackground())
        .navigationTitle("Шпаргалка")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { adding = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Добавить строку")
            }
        }
        .overlay(alignment: .bottom) {
            if copied {
                Text("Скопировано")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .glassEffect(.regular, in: Capsule())
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(item: $editing) { SpecEditor(spec: $0, nextOrder: 0) }
        .sheet(isPresented: $adding) { SpecEditor(spec: nil, nextOrder: (specs.map(\.order).max() ?? -1) + 1) }
    }

    private func group<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            GroupLabel(title)
            VStack(spacing: 0) { content() }
                .card()
        }
    }

    private func row(symbol: String, color: UInt32, title: String, value: String, mono: Bool) -> some View {
        Button { copy(value) } label: {
            HStack(spacing: 12) {
                Glyph(name: symbol, size: 22).foregroundStyle(Palette.muted)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.caption).foregroundStyle(Palette.muted)
                    Text(value.isEmpty ? "не указано" : value)
                        .font(mono ? .mono(15) : .system(size: 15, weight: .medium))
                        .foregroundStyle(value.isEmpty ? Palette.muted : Palette.text)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 58)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func copy(_ value: String) {
        guard !value.isEmpty else { return }
        UIPasteboard.general.string = value
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.snappy) { copied = true }
        Task {
            try? await Task.sleep(for: .seconds(1.4))
            withAnimation(.snappy) { copied = false }
        }
    }
}

struct SpecEditor: View {
    let spec: SpecEntry?
    let nextOrder: Int
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var value = ""
    @State private var group: SpecGroup = .engine

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Что", text: $title, prompt: Text("Например, масляный фильтр"))
                    TextField("Значение", text: $value, prompt: Text("Артикул, допуск, объём"), axis: .vertical)
                    Picker("Раздел", selection: $group) {
                        ForEach(SpecGroup.allCases) { Text($0.rawValue).tag($0) }
                    }
                }
                .glassRows()

                if let spec {
                    Section {
                        Button("Удалить строку", role: .destructive) {
                            ctx.delete(spec)
                            try? ctx.save()
                            dismiss()
                        }
                    }
                    .glassRows()
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle(spec == nil ? "Новая строка" : "Строка")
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
            .onAppear {
                guard let spec else { return }
                title = spec.title
                value = spec.value
                group = SpecGroup(rawValue: spec.group) ?? .other
            }
        }
    }

    private func save() {
        let t = title.trimmingCharacters(in: .whitespaces)
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if let spec {
            spec.title = t
            spec.value = v
            spec.group = group.rawValue
        } else {
            ctx.insert(SpecEntry(group: group, title: t, value: v, order: nextOrder))
        }
        try? ctx.save()
        dismiss()
    }
}

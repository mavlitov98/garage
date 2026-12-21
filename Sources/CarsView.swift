import SwiftUI
import SwiftData

/// Машины в гараже: выбрать, добавить, переименовать, удалить
struct CarsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Car.listKey) private var listRaw = ""
    @AppStorage(Car.currentKey) private var currentRaw = ""
    @State private var editing: Vehicle?
    @State private var adding = false

    var body: some View {
        let cars = listRaw.isEmpty ? [] : Car.all
        let current = Car.currentID

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(spacing: 0) {
                        ForEach(cars) { car in
                            HStack(spacing: 12) {
                                Button {
                                    currentRaw = car.id.uuidString
                                    dismiss()
                                } label: {
                                    HStack(spacing: 14) {
                                        IconTile(symbol: "ico-car", tone: car.id == current ? Palette.text : Palette.muted)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(car.name)
                                                .font(.system(size: 16, weight: .medium))
                                                .foregroundStyle(Palette.text)
                                                .lineLimit(1)
                                            if !car.details.isEmpty {
                                                Text(car.details)
                                                    .font(.footnote)
                                                    .foregroundStyle(Palette.muted)
                                                    .lineLimit(1)
                                            }
                                        }
                                        Spacer(minLength: 8)
                                        if car.id == current {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 15, weight: .semibold))
                                                .foregroundStyle(Palette.text)
                                        }
                                    }
                                    .frame(minHeight: 64)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(PressStyle())
                                .accessibilityAddTraits(car.id == current ? .isSelected : [])

                                Button { editing = car } label: {
                                    Image(systemName: "ellipsis")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(Palette.soft)
                                        .frame(width: 44, height: 44)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(PressStyle())
                                .accessibilityLabel("Изменить \(car.name)")
                            }
                            RowDivider()
                        }
                    }

                    Button { adding = true } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "plus").font(.system(size: 15, weight: .semibold))
                            Text("Добавить машину").font(.system(size: 17, weight: .semibold))
                        }
                        .foregroundStyle(Palette.background)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(Capsule().fill(Palette.text))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(PressStyle())
                }
                .padding(.horizontal, Metrics.side)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .navigationTitle("Машины")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
            }
            .sheet(item: $editing) { CarEditor(car: $0) }
            .sheet(isPresented: $adding) { CarEditor(car: nil) }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Новая машина или изменение
struct CarEditor: View {
    let car: Vehicle?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @AppStorage(Car.currentKey) private var currentRaw = ""
    @State private var name = ""
    @State private var details = ""
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Название", text: $name, prompt: Text("Например, Lada Vesta"))
                    TextField("Подробности", text: $details, prompt: Text("Год, двигатель, коробка"))
                } footer: {
                    if car == nil {
                        Text("У новой машины будут свои заправки, журнал, документы и пункты обслуживания.")
                    }
                }
                .glassRows()

                if let car, Car.all.count > 1 {
                    Section {
                        Button("Удалить машину", role: .destructive) { confirmDelete = true }
                    } footer: {
                        Text("Удалятся и все записи \(car.name): заправки, журнал, документы.")
                    }
                    .glassRows()
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle(car == nil ? "Новая машина" : "Машина")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: { Image(systemName: "checkmark") }
                        .buttonStyle(.glassProminent)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityLabel("Сохранить")
                }
            }
            .onAppear {
                name = car?.name ?? ""
                details = car?.details ?? ""
            }
            .confirmationDialog("Удалить машину и все её записи?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    if let car {
                        Car.remove(car.id, ctx: ctx)
                        currentRaw = Car.currentID?.uuidString ?? ""
                        Reminders.refresh(ctx)
                    }
                    dismiss()
                }
            }
        }
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespaces)
        let d = details.trimmingCharacters(in: .whitespaces)
        if var car {
            car.name = n
            car.details = d
            Car.update(car)
        } else {
            let new = Car.add(name: n, details: d, ctx: ctx)
            currentRaw = new.id.uuidString
        }
        dismiss()
    }
}

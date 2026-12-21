import SwiftUI
import QuickLook
import SwiftData

private enum LogFilter: String, CaseIterable, Identifiable {
    case all, service, repair, docs
    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "Всё"
        case .service: "Сервис"
        case .repair: "Ремонт"
        case .docs: "Документы"
        }
    }

    func pass(_ k: LogKind) -> Bool {
        switch self {
        case .all: true
        case .service: k == .service || k == .tires
        case .repair: k == .repair || k == .other
        case .docs: k == .docs
        }
    }
}

private struct LogMonth: Identifiable {
    let month: Date
    let items: [LogEntry]
    var id: Date { month }
}

struct LogView: View {
    @Environment(\.modelContext) private var ctx
    @Query(sort: \LogEntry.date, order: .reverse) private var entriesAll: [LogEntry]
    private var entries: [LogEntry] { entriesAll.mine }
    @State private var filter: LogFilter = .all
    @State private var editing: LogEntry?
    @State private var previewURL: URL?
    @State private var adding = false

    var body: some View {
        let year = Date.now.year
        let yearEntries = entries.filter { $0.date.year == year }
        let spent = yearEntries.reduce(0) { $0 + $1.cost }
        let shown = entries.filter { filter.pass($0.kind) }
        let months = Dictionary(grouping: shown) { $0.date.startOfMonth }
            .map { LogMonth(month: $0.key, items: $0.value) }
            .sorted { $0.month > $1.month }

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ScreenHeader(title: "Журнал") {
                        PillButton(title: "Запись") { adding = true }
                    }

                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Потрачено в \(String(year))").font(.caption).foregroundStyle(Palette.muted)
                            Text(spent.rubWhole)
                                .font(.mono(32, .medium))
                                .tracking(-0.6)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .contentTransition(.numericText(value: spent))
                        }
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 4) {
                            Text("без бензина").font(.caption).foregroundStyle(Palette.muted)
                            Text("\(yearEntries.count)").font(.mono(17))
                            Text(ruEntries(yearEntries.count)).font(.caption).foregroundStyle(Palette.muted)
                        }
                    }
                    .padding(18)
                    .card(20)

                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(LogFilter.allCases) { f in
                                Button { withAnimation(.snappy) { filter = f } } label: {
                                    Text(f.title)
                                        .font(.system(size: 14, weight: .medium))
                                        .padding(.horizontal, 14)
                                        .frame(height: 36)
                                        .foregroundStyle(filter == f ? Palette.background : Palette.soft)
                                        .background(Capsule().fill(filter == f ? Palette.text : Palette.surface))
                                        .contentShape(Capsule())
                                }
                                .buttonStyle(PressStyle())
                                .accessibilityAddTraits(filter == f ? .isSelected : [])
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .scrollClipDisabled()

                    if shown.isEmpty {
                        EmptyCard(symbol: "ico-book",
                                  title: entries.isEmpty ? "Журнал пуст" : "Здесь пусто",
                                  text: "Нажми «Запись», чтобы добавить ремонт, замену или страховку. Можно прикрепить чек.")
                    } else {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(months) { m in
                                HStack {
                                    Text(m.month.year == Date.now.year ? m.month.monthName : m.month.monthTitle)
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(Palette.soft)
                                    Spacer()
                                    let total = m.items.reduce(0) { $0 + $1.cost }
                                    if total > 0 {
                                        Text(total.rubWhole).font(.footnote).foregroundStyle(Palette.muted)
                                    }
                                }
                                .padding(.top, 14)
                                .padding(.bottom, 8)

                                ForEach(m.items) { e in
                                    RowDivider()
                                    LogRow(entry: e) {
                                        if let data = e.attachment {
                                            previewURL = attachmentURL(data, id: e.id, isPDF: e.attachmentIsPDF)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                    .onTapGesture { editing = e }
                                    .contextMenu {
                                        Button { editing = e } label: { Label("Изменить", systemImage: "pencil") }
                                        Button(role: .destructive) {
                                            withAnimation {
                                                ctx.delete(e)
                                                try? ctx.save()
                                            }
                                        } label: { Label("Удалить", systemImage: "trash") }
                                    }
                                }
                            }
                        }
                    }
                }
                .screenPadding()
                .animation(.snappy, value: filter)
            }
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $editing) { e in LogEditor(entry: e) }
            .sheet(isPresented: $adding) { LogEditor(entry: nil) }
            .quickLookPreview($previewURL)
        }
    }
}

struct LogRow: View {
    let entry: LogEntry
    var onAttachment: () -> Void = {}

    var body: some View {
        HStack(spacing: 12) {
            DayStamp(date: entry.date)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                Text(details)
                    .font(.caption)
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if let data = entry.attachment {
                Button(action: onAttachment) {
                    AttachmentThumb(data: data, isPDF: entry.attachmentIsPDF, width: 28, height: 36)
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Открыть чек")
            }
            VStack(alignment: .trailing, spacing: 3) {
                Text(entry.cost > 0 ? entry.cost.rubWhole : "без суммы")
                    .font(entry.cost > 0 ? Font.mono(15) : Font.footnote)
                    .foregroundStyle(entry.cost > 0 ? Palette.text : Palette.muted)
                Text(entry.kind.title)
                    .font(.caption)
                    .foregroundStyle(Palette.muted)
            }
            .fixedSize()
        }
        .frame(minHeight: 60)
    }

    private var details: String {
        [entry.odometer > 0 ? entry.odometer.km : "", entry.note]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
            .ifEmpty(entry.kind.title)
    }
}

extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}

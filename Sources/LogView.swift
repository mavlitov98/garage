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
    @Query(sort: \LogEntry.date, order: .reverse) private var entries: [LogEntry]
    @State private var filter: LogFilter = .all
    @State private var editing: LogEntry?
    @State private var previewURL: URL?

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
                VStack(alignment: .leading, spacing: 16) {
                    ScreenHeader(subtitle: "Ремонт и обслуживание", title: "Журнал")

                    HStack(alignment: .lastTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Потрачено в \(String(year))").font(.subheadline).foregroundStyle(.secondary)
                            Text(spent.rubWhole)
                                .font(.system(size: 30, weight: .heavy))
                                .contentTransition(.numericText())
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("без бензина")
                            Text("\(yearEntries.count) \(ruEntries(yearEntries.count))")
                        }
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    }
                    .padding(18)
                    .card(24)

                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(LogFilter.allCases) { f in
                                Button { withAnimation(.snappy) { filter = f } } label: {
                                    Text(f.title)
                                        .font(.subheadline.weight(.semibold))
                                        .padding(.horizontal, 14)
                                        .frame(height: 36)
                                        .foregroundStyle(filter == f ? Color.black : Color.white.opacity(0.8))
                                        .background(Capsule().fill(filter == f ? accent : Color.white.opacity(0.08)))
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(filter == f ? .isSelected : [])
                            }
                        }
                    }
                    .scrollIndicators(.hidden)

                    if shown.isEmpty {
                        EmptyCard(symbol: "book.closed",
                                  title: entries.isEmpty ? "Журнал пуст" : "Здесь пусто",
                                  text: "Нажми + внизу, чтобы записать ремонт, замену или страховку. Можно прикрепить чек.")
                    }

                    ForEach(months) { m in
                        CardSection(title: m.month.monthTitle) {
                            ForEach(Array(m.items.enumerated()), id: \.element.id) { i, e in
                                if i > 0 { RowDivider() }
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
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .sheet(item: $editing) { e in LogEditor(entry: e) }
            .quickLookPreview($previewURL)
        }
    }
}

struct LogRow: View {
    let entry: LogEntry
    var onAttachment: () -> Void = {}

    var body: some View {
        let k = entry.kind
        HStack(spacing: 12) {
            IconTile(symbol: k.symbol, color: Color(hex: k.color))
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title).font(.body.weight(.semibold)).lineLimit(1)
                Text(details).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 6)
            if let data = entry.attachment {
                Button(action: onAttachment) {
                    AttachmentThumb(data: data, isPDF: entry.attachmentIsPDF)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Открыть чек")
            }
            VStack(alignment: .trailing, spacing: 2) {
                Text(entry.cost > 0 ? entry.cost.rubWhole : "—").font(.body.weight(.semibold))
                Text(entry.date.dayMonthShort).font(.caption).foregroundStyle(.secondary)
            }
            .fixedSize()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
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

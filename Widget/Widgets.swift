import WidgetKit
import SwiftUI
import UIKit

@main
struct GarageWidgets: WidgetBundle {
    var body: some Widget {
        ServiceWidget()
        CarWidget()
        FuelWidget()
        DocsWidget()
        CostsWidget()
    }
}

/// Общая обёртка: тема, пустое состояние, ссылка
struct WidgetFrame<Content: View>: View {
    let entry: CarEntry
    let url: URL
    @ViewBuilder let content: (CarSnapshot, Pal) -> Content
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let pal = Pal(entry.snap, mode)
        Group {
            if let s = entry.snap {
                content(s, pal)
            } else {
                EmptyHint(text: "Открой Гараж", pal: pal)
            }
        }
        .widgetURL(url)
    }
}

// MARK: - Обслуживание

struct ServiceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "service", provider: CarProvider()) { e in
            ServiceView(entry: e).themed(e.snap)
        }
        .configurationDisplayName("Обслуживание")
        .description("Что скоро менять")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct ServiceView: View {
    let entry: CarEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        WidgetFrame(entry: entry, url: link) { s, pal in
            if s.items.isEmpty {
                EmptyHint(text: "Нет пунктов", pal: pal)
            } else {
                switch family {
                case .systemSmall: small(s.items[0], pal)
                case .systemMedium: medium(s, pal)
                case .accessoryCircular: circular(s.items[0])
                case .accessoryRectangular: rect(s.items[0])
                case .accessoryInline: inline(s.items[0])
                default: large(s, pal)
                }
            }
        }
    }

    private var link: URL {
        if let first = entry.snap?.items.first, family == .systemSmall || family.isAccessory {
            return DeepLink.item(first.key)
        }
        return DeepLink.overview
    }

    private func small(_ i: WItem, _ pal: Pal) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                ZStack {
                    Circle().stroke(pal.track, lineWidth: 3)
                    Circle().trim(from: 0, to: min(1, i.fraction ?? 0))
                        .stroke(pal.barColor(i), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .widgetAccentable()
                    Glyph(name: i.glyph, size: 24).foregroundStyle(pal.tone(i))
                }
                .frame(width: 52, height: 52)
                Spacer()
                if let f = i.fraction {
                    Text("\(Int((min(f, 1) * 100).rounded()))%")
                        .font(.system(size: 12, weight: .medium, design: .monospaced)).foregroundStyle(pal.sub)
                }
            }
            Spacer(minLength: 0)
            Text(i.short).font(.system(size: 13, weight: .semibold)).foregroundStyle(pal.sub).lineLimit(1)
            Text(i.status)
                .font(.system(size: 20, weight: .medium, design: .monospaced))
                .foregroundStyle(i.overdue ? pal.red : i.soon ? pal.warn : pal.fg)
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.top, 2)
            Text(i.hint).font(.system(size: 11, weight: .medium)).foregroundStyle(pal.sub).lineLimit(1)
                .padding(.top, 2)
        }
    }

    private func medium(_ s: CarSnapshot, _ pal: Pal) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(s.items.prefix(3).enumerated()), id: \.offset) { n, i in
                if n > 0 { Spacer(minLength: 0) }
                Link(destination: DeepLink.item(i.key)) { ItemRow(item: i, pal: pal) }
            }
            if s.items.count < 3 { Spacer(minLength: 0) }
        }
    }

    private func large(_ s: CarSnapshot, _ pal: Pal) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Обслуживание").font(.system(size: 15, weight: .semibold)).foregroundStyle(pal.fg)
                Spacer()
                if s.odometer > 0 {
                    Text(s.odometer.kmW).font(.system(size: 12, weight: .medium, design: .monospaced)).foregroundStyle(pal.sub)
                }
            }
            .padding(.bottom, 4)
            ForEach(Array(s.items.prefix(7).enumerated()), id: \.offset) { _, i in
                Link(destination: DeepLink.item(i.key)) { ItemRow(item: i, pal: pal, useShort: false) }
                    .frame(height: 44)
            }
            Spacer(minLength: 0)
        }
    }

    private func circular(_ i: WItem) -> some View {
        Gauge(value: min(1, i.fraction ?? 0)) {
            Text(i.short)
        } currentValueLabel: {
            Glyph(name: i.glyph, size: 22)
        }
        .gaugeStyle(.accessoryCircularCapacity)
    }

    private func rect(_ i: WItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(i.title).font(.system(size: 13, weight: .bold)).lineLimit(1)
            Text(i.status).font(.system(size: 17, weight: .medium, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.7)
            Text(i.hint).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func inline(_ i: WItem) -> some View {
        Label {
            Text("\(i.short) \(i.status)")
        } icon: {
            Glyph(name: i.glyph, size: 14)
        }
    }
}

extension WidgetFamily {
    var isAccessory: Bool { self == .accessoryCircular || self == .accessoryRectangular || self == .accessoryInline }
}

// MARK: - Машина

struct CarWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "car", provider: CarProvider()) { e in
            CarView(entry: e).themed(e.snap)
        }
        .configurationDisplayName("Машина")
        .description("Пробег и быстрые записи")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular])
    }
}

struct CarView: View {
    let entry: CarEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        WidgetFrame(entry: entry, url: DeepLink.overview) { s, pal in
            switch family {
            case .systemSmall: small(s, pal)
            case .systemMedium: medium(s, pal)
            case .accessoryCircular: circular(s)
            default: large(s, pal)
            }
        }
    }

    private func odo(_ s: CarSnapshot, _ pal: Pal, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Пробег").font(.system(size: 12, weight: .regular)).foregroundStyle(pal.sub)
            Text(s.odometer > 0 ? s.odometer.kmW : "нет данных")
                .font(.system(size: size, weight: .medium, design: .monospaced))
                .foregroundStyle(pal.fg).lineLimit(1).minimumScaleFactor(0.6)
            if let d = s.perDay {
                Text("\(Int(d.rounded())) км в день")
                    .font(.system(size: 11, weight: .regular)).foregroundStyle(pal.sub)
            }
        }
    }

    private func carTitle(_ s: CarSnapshot, _ pal: Pal) -> some View {
        Text(s.carName ?? "Гараж")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(pal.fg)
            .lineLimit(1)
    }

    private func small(_ s: CarSnapshot, _ pal: Pal) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            carTitle(s, pal)
            Spacer(minLength: 0)
            odo(s, pal, size: 22)
        }
    }

    private func medium(_ s: CarSnapshot, _ pal: Pal) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            carTitle(s, pal)
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 12) {
                odo(s, pal, size: 30)
                Spacer(minLength: 0)
                Link(destination: DeepLink.odometer) { Pill(title: "Пробег", pal: pal, prominent: true) }
                    .frame(width: 112)
            }
        }
    }

    private func large(_ s: CarSnapshot, _ pal: Pal) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            carTitle(s, pal)
            HStack(alignment: .bottom) {
                odo(s, pal, size: 30)
                Spacer()
                if let c = s.consumption {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("Расход").font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.sub)
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text("\(c.dec1) л").font(.system(size: 17, weight: .medium, design: .monospaced)).foregroundStyle(pal.fg)
                            Text("/100 км").font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.sub)
                        }
                    }
                }
            }
            .padding(.top, 16)
            Spacer(minLength: 0)
            ForEach(Array(s.items.prefix(4).enumerated()), id: \.offset) { _, i in
                Rectangle().fill(pal.track).frame(height: 0.5)
                Link(destination: DeepLink.item(i.key)) {
                    HStack(spacing: 10) {
                        Glyph(name: i.glyph, size: 18).foregroundStyle(pal.tone(i))
                        Text(i.short).font(.system(size: 13, weight: .semibold)).foregroundStyle(pal.fg).lineLimit(1)
                        Spacer()
                        Text(i.status).font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(pal.statusColor(i))
                    }
                    .frame(height: 36)
                }
            }
            HStack(spacing: 8) {
                Link(destination: DeepLink.odometer) { Pill(title: "Пробег", symbol: nil, pal: pal) }
                Link(destination: DeepLink.newFuel) { Pill(title: "Заправка", symbol: nil, pal: pal) }
                Link(destination: DeepLink.newLog) { Pill(title: "Запись", symbol: nil, pal: pal) }
            }
            .padding(.top, 8)
        }
    }

    private func circular(_ s: CarSnapshot) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Text("\(s.odometer / 1000)").font(.system(size: 16, weight: .medium, design: .monospaced))
                Text("тыс км").font(.system(size: 8, weight: .semibold))
            }
        }
    }
}

// MARK: - Бензин

struct FuelWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "fuel", provider: CarProvider()) { e in
            FuelView(entry: e).themed(e.snap)
        }
        .configurationDisplayName("Бензин")
        .description("Расход и новая заправка")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct FuelView: View {
    let entry: CarEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        WidgetFrame(entry: entry, url: family == .systemSmall ? DeepLink.newFuel : DeepLink.fuel) { s, pal in
            switch family {
            case .systemSmall: small(s, pal)
            case .systemMedium: medium(s, pal)
            default: large(s, pal)
            }
        }
    }

    private func consumption(_ s: CarSnapshot, _ pal: Pal, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Расход").font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.sub)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(s.consumption.map(\.dec1) ?? "нет").font(.system(size: size, weight: .medium, design: .monospaced))
                    .foregroundStyle(pal.fg)
                Text(size > 24 ? "л/100 км" : "л/100").font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.sub)
            }
            if let d = s.lastFuel {
                Text("заправка \(d.shortDay)").font(.system(size: 11, weight: .medium)).foregroundStyle(pal.sub)
                    .padding(.top, 2)
            }
        }
    }

    private func stats(_ s: CarSnapshot) -> [(String, String)] {
        var out: [(String, String)] = [("Бензин в этом месяце", s.fuelMonth.rubW)]
        if let p = s.literPrice { out.append(("Литр", "\(p.dec1) ₽")) }
        if let k = s.costPerKm { out.append(("Рубль за км", "\(k.dec1) ₽")) }
        return out
    }

    private func small(_ s: CarSnapshot, _ pal: Pal) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            consumption(s, pal, size: 22)
            Spacer(minLength: 0)
            Pill(title: "Заправка", pal: pal, prominent: true)
        }
    }

    private func medium(_ s: CarSnapshot, _ pal: Pal) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                consumption(s, pal, size: 24)
                Spacer(minLength: 0)
                Link(destination: DeepLink.newFuel) { Pill(title: "Заправка", pal: pal, prominent: true) }
            }
            .frame(width: 130)
            VStack(spacing: 0) {
                ForEach(Array(stats(s).enumerated()), id: \.offset) { n, x in
                    if n > 0 { Spacer(minLength: 0) }
                    HStack(alignment: .firstTextBaseline) {
                        Text(x.0).font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.sub).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(x.1).font(.system(size: 15, weight: .medium, design: .monospaced)).foregroundStyle(pal.fg)
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func large(_ s: CarSnapshot, _ pal: Pal) -> some View {
        let h = s.history
        let lo = (h.min() ?? 0) - 0.6, hi = (h.max() ?? 1) + 0.2
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                consumption(s, pal, size: 28)
                Spacer()
                Link(destination: DeepLink.newFuel) {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(pal.onAccent)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(pal.accent))
                        .widgetAccentable()
                }
                .accessibilityLabel("Заправка")
            }
            if h.count >= 2 {
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(Array(h.enumerated()), id: \.offset) { n, v in
                        VStack(spacing: 5) {
                            Text(v.dec1).font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(pal.sub)
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(n == h.count - 1 ? pal.accent : pal.track)
                                .frame(height: max(6, 80 * (v - lo) / max(0.1, hi - lo)))
                                .widgetAccentable(n == h.count - 1)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 110, alignment: .bottom)
                .padding(.top, 14)
                Text("последние заправки").font(.system(size: 11, weight: .medium)).foregroundStyle(pal.sub)
                    .padding(.top, 6)
            }
            Spacer(minLength: 0)
            ForEach(Array(stats(s).enumerated()), id: \.offset) { _, x in
                Rectangle().fill(pal.track).frame(height: 0.5)
                HStack(alignment: .firstTextBaseline) {
                    Text(x.0).font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.sub)
                    Spacer()
                    Text(x.1).font(.system(size: 14, weight: .medium, design: .monospaced)).foregroundStyle(pal.fg)
                }
                .frame(height: 30)
            }
        }
    }
}

// MARK: - Документы

struct DocsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "docs", provider: CarProvider()) { e in
            DocsView(entry: e).themed(e.snap)
        }
        .configurationDisplayName("Документы")
        .description("СТС, права и полис под рукой")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct DocsView: View {
    let entry: CarEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        WidgetFrame(entry: entry, url: DeepLink.docs) { s, pal in
            switch family {
            case .systemSmall: small(s, pal)
            case .systemMedium: medium(s, pal)
            default: large(s, pal)
            }
        }
    }

    private func small(_ s: CarSnapshot, _ pal: Pal) -> some View {
        Group {
            if let d = s.deadlines.first {
                let n = daysLeft(d.date, from: entry.date)
                VStack(alignment: .leading, spacing: 0) {
                    Glyph(name: "ico-osago", size: 22)
                        .foregroundStyle(n < 0 ? pal.red : n <= 14 ? pal.warn : pal.fg)
                        .frame(width: 40, height: 40)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(pal.glass))
                    Spacer(minLength: 0)
                    Text(d.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(pal.sub).lineLimit(1)
                    Text(n < 0 ? "закончился" : "до \(d.date.longDay)")
                        .font(.system(size: 20, weight: .bold)).foregroundStyle(n < 0 ? pal.red : pal.fg)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text(leftText(d.date, now: entry.date)).font(.system(size: 11, weight: .medium))
                        .foregroundStyle(n <= 14 ? pal.warn : pal.sub)
                        .padding(.top, 2)
                }
            } else if let d = s.docs.first {
                DocTile(doc: d, pal: pal)
            } else {
                EmptyHint(text: "Добавь СТС, права и полис", pal: pal)
            }
        }
    }

    private func medium(_ s: CarSnapshot, _ pal: Pal) -> some View {
        Group {
            if s.docs.isEmpty {
                EmptyHint(text: "Добавь СТС, права и полис", pal: pal)
            } else {
                HStack(spacing: 8) {
                    ForEach(Array(s.docs.prefix(3).enumerated()), id: \.offset) { _, d in
                        Link(destination: DeepLink.doc(d.id)) { DocTile(doc: d, pal: pal) }
                    }
                }
            }
        }
    }

    private func large(_ s: CarSnapshot, _ pal: Pal) -> some View {
        VStack(spacing: 8) {
            if !s.deadlines.isEmpty {
                HStack(spacing: 8) {
                    ForEach(Array(s.deadlines.prefix(2).enumerated()), id: \.offset) { _, d in
                        let n = daysLeft(d.date, from: entry.date)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(d.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.sub).lineLimit(1)
                            Text(n < 0 ? "закончился" : "до \(d.date.longDay)")
                                .font(.system(size: 15, weight: .bold)).foregroundStyle(n < 0 ? pal.red : pal.fg)
                            Text(leftText(d.date, now: entry.date)).font(.system(size: 11, weight: .medium))
                                .foregroundStyle(n <= 14 ? pal.warn : pal.sub)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(pal.glass))
                    }
                }
            }
            if s.docs.isEmpty {
                EmptyHint(text: "Добавь СТС, права и полис", pal: pal)
            } else {
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    GridRow {
                        ForEach(Array(s.docs.prefix(2).enumerated()), id: \.offset) { _, d in
                            Link(destination: DeepLink.doc(d.id)) { DocTile(doc: d, pal: pal) }
                        }
                    }
                    GridRow {
                        ForEach(Array(s.docs.dropFirst(2).prefix(2).enumerated()), id: \.offset) { _, d in
                            Link(destination: DeepLink.doc(d.id)) { DocTile(doc: d, pal: pal) }
                        }
                    }
                }
            }
        }
    }
}

/// Плитка документа: миниатюра и название
struct DocTile: View {
    let doc: WDoc
    let pal: Pal

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(pal.full ? .white.opacity(0.12) : .white.opacity(0.18))
                if let name = doc.thumb, let url = SharedStore.file(name), let img = UIImage(contentsOfFile: url.path) {
                    Image(uiImage: img)
                        .resizable()
                        .widgetAccentedRenderingMode(.desaturated)
                        .scaledToFill()
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                } else {
                    Image(systemName: doc.isPDF ? "doc.richtext" : "doc.text.image")
                        .font(.system(size: 20, weight: .medium)).foregroundStyle(pal.sub)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            Text(doc.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.fg).lineLimit(1)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(pal.glass))
    }
}

// MARK: - Траты

struct CostsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "costs", provider: CarProvider()) { e in
            CostsView(entry: e).themed(e.snap)
        }
        .configurationDisplayName("Траты")
        .description("Сколько стоит машина за год")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct CostsView: View {
    let entry: CarEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        WidgetFrame(entry: entry, url: DeepLink.costs) { s, pal in
            switch family {
            case .systemSmall: small(s, pal)
            case .systemMedium: medium(s, pal)
            default: large(s, pal)
            }
        }
    }

    private var currentMonth: Int { Calendar.current.component(.month, from: entry.date) }

    private func header(_ s: CarSnapshot, _ pal: Pal, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("\(String(s.year)) год").font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.sub)
            Text(s.yearTotal.rubW).font(.system(size: size, weight: .medium, design: .monospaced)).foregroundStyle(pal.fg)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
    }

    private func bars(_ s: CarSnapshot, _ pal: Pal, height: CGFloat, labels: Bool, spacing: CGFloat) -> some View {
        let mx = max(1, s.months.max() ?? 1)
        let cal = Calendar.current
        return HStack(alignment: .bottom, spacing: spacing) {
            ForEach(0..<12, id: \.self) { m in
                VStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(m + 1 == currentMonth ? pal.accent : pal.track)
                        .frame(height: max(3, height * s.months[m] / mx))
                        .widgetAccentable(m + 1 == currentMonth)
                    if labels {
                        let d = cal.date(from: DateComponents(year: s.year, month: m + 1, day: 1)) ?? .now
                        Text(d.monthLetter).font(.system(size: 9, weight: .semibold)).foregroundStyle(pal.sub)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func small(_ s: CarSnapshot, _ pal: Pal) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(s, pal, size: 22)
            if let k = s.yearPerKm {
                Text("\(k.dec1) ₽ за км").font(.system(size: 11, weight: .medium)).foregroundStyle(pal.sub).padding(.top, 3)
            }
            Spacer(minLength: 0)
            bars(s, pal, height: 36, labels: false, spacing: 3)
        }
    }

    private func medium(_ s: CarSnapshot, _ pal: Pal) -> some View {
        HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                header(s, pal, size: 22)
                Text("\((s.yearTotal / Double(max(1, currentMonth))).rubW) в месяц")
                    .font(.system(size: 11, weight: .medium, design: .monospaced)).foregroundStyle(pal.sub).padding(.top, 3)
                if let k = s.yearPerKm {
                    Text("\(k.dec1) ₽ за км").font(.system(size: 11, weight: .medium)).foregroundStyle(pal.sub).padding(.top, 2)
                }
                Spacer(minLength: 0)
            }
            .frame(width: 118, alignment: .leading)
            bars(s, pal, height: 96, labels: true, spacing: 4)
        }
    }

    private func large(_ s: CarSnapshot, _ pal: Pal) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                header(s, pal, size: 26)
                Spacer()
                if let k = s.yearPerKm {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("за км").font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.sub)
                        Text("\(k.dec1) ₽").font(.system(size: 15, weight: .medium, design: .monospaced)).foregroundStyle(pal.fg).padding(.top, 3)
                    }
                }
            }
            bars(s, pal, height: 84, labels: true, spacing: 5).padding(.top, 14)
            Spacer(minLength: 0)
            ForEach(Array(s.costs.prefix(4).enumerated()), id: \.offset) { n, c in
                HStack(spacing: 8) {
                    Circle().fill(Color.white.opacity([0.9, 0.6, 0.4, 0.25][n]))
                        .frame(width: 8, height: 8)
                    Text(c.title).font(.system(size: 12, weight: .medium)).foregroundStyle(pal.fg).lineLimit(1)
                    Spacer()
                    if s.yearTotal > 0 {
                        Text("\(Int((c.sum / s.yearTotal * 100).rounded()))%")
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(pal.sub)
                    }
                    Text(c.sum.rubW).font(.system(size: 12, weight: .medium, design: .monospaced)).foregroundStyle(pal.fg)
                        .frame(width: 80, alignment: .trailing)
                }
                .frame(height: 26)
            }
        }
    }
}

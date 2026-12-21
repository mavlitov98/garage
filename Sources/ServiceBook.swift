import SwiftUI
import SwiftData
import PDFKit

/// Что попадает в сервисную книжку
struct ServiceBookOptions: Equatable {
    enum Period: String, CaseIterable, Identifiable {
        case all = "Вся история"
        case year = "За этот год"
        case twelve = "За 12 месяцев"
        var id: String { rawValue }
    }
    var period: Period = .all
    var photos = true
    var fuel = false
    var sums = true

    func includes(_ d: Date) -> Bool {
        switch period {
        case .all: return true
        case .year: return d.year == Date.now.year
        case .twelve: return d >= Calendar.current.date(byAdding: .month, value: -12, to: .now) ?? .distantPast
        }
    }
}

/// Сервисная книжка в PDF: A4, таблица работ, итоги, чеки
enum ServiceBook {
    private static let page = CGRect(x: 0, y: 0, width: 595, height: 842)
    private static let margin: CGFloat = 40

    static func make(log: [LogEntry], fuel: [FuelEntry], odometer: Int, options o: ServiceBookOptions) -> Data {
        let entries = log.filter { o.includes($0.date) }.sorted { $0.date > $1.date }
        let fuelIn = fuel.filter { o.includes($0.date) }
        let renderer = UIGraphicsPDFRenderer(bounds: page)

        return renderer.pdfData { ctx in
            var y: CGFloat = 0
            let width = page.width - margin * 2

            func newPage() {
                ctx.beginPage()
                y = margin
            }
            func ensure(_ h: CGFloat) {
                if y + h > page.height - margin { newPage() }
            }
            @discardableResult
            func text(_ s: String, _ font: UIFont, _ color: UIColor = .black, x: CGFloat = margin, w: CGFloat? = nil,
                      align: NSTextAlignment = .left, draw: Bool = true) -> CGFloat {
                let p = NSMutableParagraphStyle()
                p.alignment = align
                p.lineBreakMode = .byWordWrapping
                let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: p]
                let box = CGSize(width: w ?? width, height: .greatestFiniteMagnitude)
                let h = ceil((s as NSString).boundingRect(with: box, options: [.usesLineFragmentOrigin], attributes: attrs, context: nil).height)
                if draw { (s as NSString).draw(in: CGRect(x: x, y: y, width: box.width, height: h), withAttributes: attrs) }
                return h
            }
            func line() {
                let c = ctx.cgContext
                c.setStrokeColor(UIColor(white: 0.82, alpha: 1).cgColor)
                c.setLineWidth(0.6)
                c.move(to: CGPoint(x: margin, y: y))
                c.addLine(to: CGPoint(x: page.width - margin, y: y))
                c.strokePath()
            }

            let gray = UIColor(white: 0.42, alpha: 1)
            let f = UIFont.systemFont(ofSize: 9.5)
            let fb = UIFont.systemFont(ofSize: 9.5, weight: .semibold)

            // Шапка
            newPage()
            y += text("Сервисная книжка", .systemFont(ofSize: 22, weight: .bold))
            y += 2
            y += text("\(Car.name), \(Car.details)", .systemFont(ofSize: 11), gray)
            y += 10
            let d = UserDefaults.standard
            var info: [String] = []
            if let p = d.string(forKey: Car.plateKey), !p.isEmpty { info.append("Госномер \(p)") }
            if let v = d.string(forKey: Car.vinKey), !v.isEmpty { info.append("VIN \(v)") }
            if odometer > 0 { info.append("Пробег \(odometer.km)") }
            info.append("Составлено \(Date.now.dayMonthYear)")
            y += text(info.joined(separator: "\n"), .systemFont(ofSize: 10), gray)
            y += 14
            line()
            y += 10

            // Таблица работ
            let cols: [CGFloat] = o.sums ? [70, 62, width - 70 - 62 - 64, 64] : [70, 62, width - 132]
            func row(_ cells: [String], font: UIFont, color: UIColor = .black) {
                var x = margin
                var hs: [CGFloat] = []
                for (i, c) in cells.enumerated() {
                    hs.append(text(c, font, color, x: x, w: cols[i] - 6, align: i == 3 ? .right : .left, draw: false))
                    x += cols[i]
                }
                let h = (hs.max() ?? 12) + 7
                ensure(h)
                x = margin
                for (i, c) in cells.enumerated() {
                    text(c, font, color, x: x, w: cols[i] - 6, align: i == 3 ? .right : .left)
                    x += cols[i]
                }
                y += h
            }
            var header = ["Дата", "Пробег", "Работы"]
            if o.sums { header.append("Сумма") }
            row(header, font: fb, color: gray)

            if entries.isEmpty {
                y += text("Записей нет", f, gray)
            }
            for e in entries {
                var work = e.title
                if !e.note.isEmpty { work += "\n" + e.note }
                var cells = [e.date.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year()),
                             e.odometer > 0 ? e.odometer.grouped : "",
                             work]
                if o.sums { cells.append(e.cost > 0 ? e.cost.rubWhole : "") }
                row(cells, font: f)
            }

            if o.sums {
                let total = entries.reduce(0) { $0 + $1.cost }
                if total > 0 {
                    y += 4
                    ensure(20)
                    line()
                    y += 6
                    y += text("Итого по работам: \(total.rubWhole)", fb, align: .right)
                }
            }

            // Заправки: только итог
            if o.fuel, !fuelIn.isEmpty {
                y += 18
                ensure(60)
                y += text("Заправки", .systemFont(ofSize: 13, weight: .semibold))
                y += 4
                let liters = fuelIn.reduce(0) { $0 + $1.liters }
                var s = "\(fuelIn.count) заправок, \(liters.dec(0)) л"
                if o.sums {
                    let cost = fuelIn.reduce(0) { $0 + $1.cost }
                    if cost > 0 { s += ", \(cost.rubWhole)" }
                }
                if let avg = FuelStats(fuelIn).average(last: 1000) { s += "\nСредний расход \(avg.oneDecimal) л на 100 км" }
                y += text(s, f, gray)
            }

            // Чеки
            guard o.photos else { return }
            let withFiles = entries.filter { $0.attachment != nil }
            for e in withFiles {
                guard let data = e.attachment else { continue }
                let caption = "\(e.date.dayMonthYear), \(e.title)"
                if e.attachmentIsPDF, let doc = PDFDocument(data: data) {
                    for i in 0..<doc.pageCount {
                        guard let p = doc.page(at: i) else { continue }
                        newPage()
                        y += text(caption, fb, gray)
                        y += 8
                        let b = p.bounds(for: .mediaBox)
                        let avail = CGSize(width: width, height: page.height - y - margin)
                        let k = min(avail.width / b.width, avail.height / b.height)
                        let c = ctx.cgContext
                        c.saveGState()
                        c.translateBy(x: margin + (width - b.width * k) / 2, y: y + b.height * k)
                        c.scaleBy(x: k, y: -k)
                        p.draw(with: .mediaBox, to: c)
                        c.restoreGState()
                    }
                } else if let img = UIImage(data: data) {
                    newPage()
                    y += text(caption, fb, gray)
                    y += 8
                    let avail = CGSize(width: width, height: page.height - y - margin)
                    let k = min(avail.width / img.size.width, avail.height / img.size.height, 1.5)
                    let size = CGSize(width: img.size.width * k, height: img.size.height * k)
                    img.draw(in: CGRect(x: margin + (width - size.width) / 2, y: y, width: size.width, height: size.height))
                }
            }
        }
    }
}

struct ServiceBookView: View {
    @Query private var logAll: [LogEntry]
    private var log: [LogEntry] { logAll.mine }
    @Query private var fuelAll: [FuelEntry]
    private var fuel: [FuelEntry] { fuelAll.mine }
    @State private var options = ServiceBookOptions()
    @State private var pdf: Data?
    @State private var fileURL: URL?

    var body: some View {
        Form {
            Section {
                PDFPreview(data: pdf)
                    .frame(height: 380)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.white.opacity(0.07))
            }

            Section {
                Picker("Период", selection: $options.period) {
                    ForEach(ServiceBookOptions.Period.allCases) { Text($0.rawValue).tag($0) }
                }
                Toggle("Фото чеков", isOn: $options.photos)
                Toggle("Заправки", isOn: $options.fuel)
                Toggle("Суммы", isOn: $options.sums)
            }
            .glassRows()

            Section {
                if let fileURL {
                    ShareLink(item: fileURL) {
                        Label("Сохранить PDF", systemImage: "square.and.arrow.up")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .glassRows()
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle("Сервисная книжка")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: options) { build() }
    }

    private func build() {
        let data = ServiceBook.make(log: log, fuel: fuel, odometer: currentOdometer(fuel: fuel, log: log), options: options)
        pdf = data
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Сервисная книжка \(Car.name).pdf")
        try? data.write(to: url)
        fileURL = url
    }
}

struct PDFPreview: UIViewRepresentable {
    let data: Data?

    func makeUIView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.backgroundColor = .clear
        return v
    }

    func updateUIView(_ v: PDFView, context: Context) {
        guard let data else { return }
        v.document = PDFDocument(data: data)
        v.autoScales = true
    }
}

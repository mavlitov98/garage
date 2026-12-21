import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Резервная копия всех данных в одном JSON-файле
struct BackupFile: Codable {
    var version = 1
    var createdAt = Date()
    var fuel: [FuelDTO]
    var log: [LogDTO]
    var items: [ItemDTO]
    var settings: [String: String]
    var docs: [DocDTO]?
    var specs: [SpecDTO]?
    var tires: [TireDTO]?

    struct DocDTO: Codable {
        var id: UUID, title: String, data: Data?, isPDF: Bool, order: Int, created: Date
        var carID: UUID?
    }
    struct SpecDTO: Codable {
        var id: UUID, group: String, title: String, value: String, order: Int
        var carID: UUID?
    }
    struct TireDTO: Codable {
        var id: UUID, title: String, summer: Bool, size: String, year: Int, treadMm: Double, newTreadMm: Double
        var kmBefore: Int, note: String, order: Int
        var carID: UUID?
    }

    struct FuelDTO: Codable {
        var id: UUID, date: Date, liters: Double, odometer: Int, cost: Double, fuel: String, full: Bool, note: String
        var carID: UUID?
    }
    struct LogDTO: Codable {
        var id: UUID, date: Date, odometer: Int, title: String, kind: String, cost: Double, note: String
        var itemKey: String, attachment: Data?, attachmentIsPDF: Bool
        var carID: UUID?
    }
    struct ItemDTO: Codable {
        var key: String, title: String, symbol: String, mode: String, intervalKm: Int, intervalMonths: Int
        var remindKm: Int, lastKm: Int, lastDate: Date?, expiry: Date?, enabled: Bool, spec: String
        var order: Int, color: Int
        var carID: UUID?
    }
}

enum Backup {
    static let lastBackupKey = "lastBackupDate"

    /// Общие настройки, список машин и настройки каждой машины
    private static var settingKeys: [String] {
        var keys = [AppTheme.storageKey, AppTheme.iconFollowsKey, Car.springKey, Car.autumnKey, Reminders.hourKey,
                    Car.listKey, Car.currentKey]
        for car in Car.all {
            keys += Car.perCarKeys.map { Car.key($0, for: car.id) }
        }
        return keys
    }

    /// Пустая база: после переустановки её нельзя копировать поверх хороших копий
    static func isEmpty(_ ctx: ModelContext) -> Bool {
        func none<T: PersistentModel>(_ type: T.Type) -> Bool {
            ((try? ctx.fetchCount(FetchDescriptor<T>())) ?? 0) == 0
        }
        return none(FuelEntry.self) && none(LogEntry.self) && none(CarDocument.self)
    }

    static func make(_ ctx: ModelContext) throws -> Data {
        let fuel = try ctx.fetch(FetchDescriptor<FuelEntry>())
        let log = try ctx.fetch(FetchDescriptor<LogEntry>())
        let items = try ctx.fetch(FetchDescriptor<ServiceItem>())
        let docs = try ctx.fetch(FetchDescriptor<CarDocument>())
        let specs = try ctx.fetch(FetchDescriptor<SpecEntry>())
        let tires = try ctx.fetch(FetchDescriptor<TireSet>())
        var settings: [String: String] = [:]
        for k in settingKeys {
            if let v = UserDefaults.standard.object(forKey: k) { settings[k] = "\(v)" }
        }
        let file = BackupFile(
            fuel: fuel.map { .init(id: $0.id, date: $0.date, liters: $0.liters, odometer: $0.odometer,
                                   cost: $0.cost, fuel: $0.fuel, full: $0.full, note: $0.note, carID: $0.carID) },
            log: log.map { .init(id: $0.id, date: $0.date, odometer: $0.odometer, title: $0.title, kind: $0.kindRaw,
                                 cost: $0.cost, note: $0.note, itemKey: $0.itemKey, attachment: $0.attachment,
                                 attachmentIsPDF: $0.attachmentIsPDF, carID: $0.carID) },
            items: items.map { .init(key: $0.key, title: $0.title, symbol: $0.symbol, mode: $0.modeRaw,
                                     intervalKm: $0.intervalKm, intervalMonths: $0.intervalMonths,
                                     remindKm: $0.remindKm, lastKm: $0.lastKm, lastDate: $0.lastDate,
                                     expiry: $0.expiry, enabled: $0.enabled, spec: $0.spec,
                                     order: $0.order, color: $0.color, carID: $0.carID) },
            settings: settings,
            docs: docs.map { .init(id: $0.id, title: $0.title, data: $0.data, isPDF: $0.isPDF, order: $0.order, created: $0.created, carID: $0.carID) },
            specs: specs.map { .init(id: $0.id, group: $0.group, title: $0.title, value: $0.value, order: $0.order, carID: $0.carID) },
            tires: tires.map { .init(id: $0.id, title: $0.title, summer: $0.summer, size: $0.size, year: $0.year,
                                     treadMm: $0.treadMm, newTreadMm: $0.newTreadMm, kmBefore: $0.kmBefore,
                                     note: $0.note, order: $0.order, carID: $0.carID) })
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try enc.encode(file)
    }

    /// Заменяет все данные содержимым копии
    static func restore(_ data: Data, into ctx: ModelContext) throws {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let f = try dec.decode(BackupFile.self, from: data)

        let d = UserDefaults.standard
        for (k, v) in f.settings {
            let base = k.components(separatedBy: ".").first ?? k
            switch base {
            case AppTheme.iconFollowsKey, "specsSeeded", "tiresSeeded": d.set(v == "1" || v == "true", forKey: k)
            case "manualOdometer", Car.springKey, Car.autumnKey, Reminders.hourKey: d.set(Int(v) ?? 0, forKey: k)
            case "tankVolume": d.set(Double(v) ?? 0, forKey: k)
            default: d.set(v, forKey: k)
            }
        }
        // Старая копия без списка машин: всё достаётся первой машине
        Car.migrateIfNeeded(ctx)
        let fallback = Car.currentID
        if f.settings[Car.listKey] == nil {
            for base in Car.perCarKeys {
                if let v = d.object(forKey: base), f.settings[base] != nil { d.set(v, forKey: Car.key(base)) }
            }
        }

        try ctx.delete(model: FuelEntry.self)
        try ctx.delete(model: LogEntry.self)
        try ctx.delete(model: ServiceItem.self)

        for x in f.fuel {
            let e = FuelEntry(date: x.date, liters: x.liters, odometer: x.odometer, cost: x.cost, fuel: x.fuel, full: x.full)
            e.id = x.id
            e.note = x.note
            e.carID = x.carID ?? fallback
            ctx.insert(e)
        }
        for x in f.log {
            let e = LogEntry(date: x.date, odometer: x.odometer, title: x.title,
                             kind: LogKind(rawValue: x.kind) ?? .other, cost: x.cost, itemKey: x.itemKey)
            e.id = x.id
            e.note = x.note
            e.attachment = x.attachment
            e.attachmentIsPDF = x.attachmentIsPDF
            e.carID = x.carID ?? fallback
            ctx.insert(e)
        }
        for x in f.items {
            let i = ServiceItem(key: x.key, title: x.title, symbol: x.symbol, mode: ItemMode(rawValue: x.mode) ?? .interval,
                                km: x.intervalKm, months: x.intervalMonths, remindKm: x.remindKm,
                                color: x.color, order: x.order, enabled: x.enabled)
            i.lastKm = x.lastKm
            i.lastDate = x.lastDate
            i.expiry = x.expiry
            i.spec = x.spec
            i.carID = x.carID ?? fallback
            ctx.insert(i)
        }
        if let docs = f.docs {
            try ctx.delete(model: CarDocument.self)
            for x in docs {
                let e = CarDocument(title: x.title, data: x.data, isPDF: x.isPDF, order: x.order)
                e.id = x.id
                e.created = x.created
                e.carID = x.carID ?? fallback
                ctx.insert(e)
            }
        }
        if let specs = f.specs {
            try ctx.delete(model: SpecEntry.self)
            for x in specs {
                let e = SpecEntry(group: SpecGroup(rawValue: x.group) ?? .other, title: x.title, value: x.value, order: x.order)
                e.id = x.id
                e.carID = x.carID ?? fallback
                ctx.insert(e)
            }
            UserDefaults.standard.set(true, forKey: Car.key("specsSeeded"))
        }
        if let tires = f.tires {
            try ctx.delete(model: TireSet.self)
            for x in tires {
                let e = TireSet(title: x.title, summer: x.summer, order: x.order)
                e.id = x.id
                e.size = x.size
                e.year = x.year
                e.treadMm = x.treadMm
                e.newTreadMm = x.newTreadMm
                e.kmBefore = x.kmBefore
                e.note = x.note
                e.carID = x.carID ?? fallback
                ctx.insert(e)
            }
            UserDefaults.standard.set(true, forKey: Car.key("tiresSeeded"))
        }
        try ctx.save()
        DefaultItems.seedIfNeeded(ctx)
    }

    static var fileName: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return "Гараж \(f.string(from: .now))"
    }
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

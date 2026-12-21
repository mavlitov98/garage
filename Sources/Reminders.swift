import Foundation
import SwiftData
import UserNotifications

enum Reminders {
    static let hourKey = "reminderHour"

    static var hour: Int {
        let h = UserDefaults.standard.object(forKey: hourKey) as? Int ?? 10
        return (0...23).contains(h) ? h : 10
    }

    static func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge])
    }

    /// Пересоздаёт все напоминания по пунктам обслуживания
    static func refresh(_ ctx: ModelContext) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        let allItems = (try? ctx.fetch(FetchDescriptor<ServiceItem>())) ?? []
        let allFuel = (try? ctx.fetch(FetchDescriptor<FuelEntry>())) ?? []
        let allLog = (try? ctx.fetch(FetchDescriptor<LogEntry>())) ?? []
        let cars = Car.all
        for (n, car) in cars.enumerated() {
            // У первой машины прежние идентификаторы, чтобы напоминания не повторились после обновления
            let prefix = n == 0 ? "" : "\(car.id.uuidString)-"
            let title: (ServiceItem) -> String = { cars.count > 1 ? "\($0.title), \(car.name)" : $0.title }
            schedule(items: allItems.of(car.id), fuel: allFuel.of(car.id), log: allLog.of(car.id),
                     odometerKey: Car.key("manualOdometer", for: car.id), prefix: prefix, title: title)
        }
        WidgetSync.update(ctx)
    }

    private static func schedule(items: [ServiceItem], fuel: [FuelEntry], log: [LogEntry], odometerKey: String,
                                 prefix: String, title: (ServiceItem) -> String) {
        let manual = UserDefaults.standard.integer(forKey: odometerKey)
        let odo = max(manual, fuel.map(\.odometer).max() ?? 0, log.map(\.odometer).max() ?? 0)
        let perDay = Mileage.perDay(fuel: fuel, log: log)
        let cal = Calendar.current

        for item in items where item.enabled {
            let st = ItemStatus.of(item, odometer: odo)

            // По пробегу: близко к замене — напомнить завтра утром (один раз на каждую замену)
            if let left = st.kmLeft, left <= item.remindKm {
                // Дата напоминания запоминается, чтобы оно не сдвигалось и не повторялось
                let mark = "kmNotified-\(prefix)\(item.key)-\(item.lastKm)"
                let saved = UserDefaults.standard.object(forKey: mark) as? Date
                let when = saved ?? (cal.date(byAdding: .day, value: 1, to: .now) ?? .now)
                if saved == nil { UserDefaults.standard.set(when, forKey: mark) }
                if cal.startOfDay(for: when) >= cal.startOfDay(for: .now) {
                    let body = left <= 0 ? "Пора менять: пробег вышел" : "Осталось \(left.km)"
                    schedule(id: "\(prefix)km-\(item.key)", title: title(item), body: body, at: when)
                }
            }

            // По прогнозу: за неделю до примерной даты, даже если пробег давно не вводили
            if st.byKm, let left = st.kmLeft, left > item.remindKm, let perDay {
                let est = Mileage.date(afterKm: left, perDay: perDay)
                if let d = cal.date(byAdding: .day, value: -7, to: est), d > .now {
                    schedule(id: "\(prefix)fc-\(item.key)", title: title(item),
                             body: "Примерно через неделю пора менять, \(Mileage.text(est))", at: d)
                }
            }

            guard let due = st.dueDate else { continue }
            let offsets: [Int]
            switch item.mode {
            case .expiry: offsets = [30, 7, 0]
            case .season: offsets = [7, 0]
            case .interval: offsets = [7, 0]
            }
            for days in offsets {
                guard let d = cal.date(byAdding: .day, value: -days, to: due), d > .now else { continue }
                let body: String
                switch item.mode {
                case .expiry: body = days == 0 ? "Сегодня последний день" : "Закончится через \(days) \(ruDays(days)), \(due.dayMonth)"
                case .season: body = days == 0 ? "Пора менять резину" : "Через неделю пора менять резину"
                case .interval: body = days == 0 ? "Пора менять по сроку" : "Через неделю пора менять по сроку"
                }
                schedule(id: "\(prefix)\(item.key)-\(days)", title: title(item), body: body, at: d)
            }
        }
    }

    private static func schedule(id: String, title: String, body: String, at date: Date) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: date)
        comps.hour = hour
        comps.minute = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}

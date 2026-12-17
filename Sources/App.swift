import SwiftUI
import SwiftData
import UserNotifications

@main
struct BortzhurnalApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .environment(\.locale, ru)
        }
        .modelContainer(for: [FuelEntry.self, LogEntry.self, ServiceItem.self,
                             CarDocument.self, SpecEntry.self, TireSet.self])
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }
}

enum AppTab: Hashable {
    case overview, fuel, log, add
}

struct RootView: View {
    @Environment(\.modelContext) private var ctx
    @State private var tab: AppTab = .overview
    @State private var addFuel = false
    @State private var addLog = false
    @State private var showSettings = false
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.graphite.rawValue

    var body: some View {
        TabView(selection: $tab) {
            Tab("Обзор", systemImage: "gauge.with.needle.fill", value: AppTab.overview) {
                OverviewView()
            }
            Tab("Заправки", systemImage: "fuelpump.fill", value: AppTab.fuel) {
                FuelView()
            }
            Tab("Журнал", systemImage: "book.closed.fill", value: AppTab.log) {
                LogView()
            }
            Tab("Добавить", systemImage: "plus", value: AppTab.add, role: .search) {
                Color.clear
            }
        }
        .id(themeRaw)
        .tint(AppTheme.current.accent)
        .environment(\.showAppSettings, { showSettings = true })
        .onChange(of: tab) { old, new in
            guard new == .add else { return }
            tab = old
            if old == .log { addLog = true } else { addFuel = true }
        }
        .sheet(isPresented: $addFuel) { FuelEditor(entry: nil) }
        .sheet(isPresented: $addLog) { LogEditor(entry: nil) }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .task {
            DefaultItems.seedIfNeeded(ctx)
            CarDefaults.seedIfNeeded(ctx)
            await Reminders.requestAuthorization()
            Reminders.refresh(ctx)
        }
    }
}

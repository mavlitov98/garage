import SwiftUI
import SwiftData
import UserNotifications

@main
struct GarageApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        Car.migrateIfNeeded(Self.store.mainContext)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .environment(\.locale, ru)
        }
        .modelContainer(Self.store)
    }

    // База в личной папке приложения, не в общей App Group виджетов
    static let store: ModelContainer = {
        let schema = Schema([FuelEntry.self, LogEntry.self, ServiceItem.self, CarDocument.self, SpecEntry.self, TireSet.self])
        let config = ModelConfiguration(schema: schema, groupContainer: .none)
        return try! ModelContainer(for: schema, configurations: config)
    }()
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
    @Environment(\.scenePhase) private var phase
    @State private var tab: AppTab = .overview
    @State private var overviewPath = NavigationPath()
    @State private var editOdometer = false
    @State private var viewDoc: CarDocument?
    @State private var addFuel = false
    @State private var addLog = false
    @State private var showSettings = false
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.graphite.rawValue
    @AppStorage(Car.currentKey) private var carRaw = ""

    var body: some View {
        TabView(selection: $tab) {
            Tab("Обзор", systemImage: "gauge.with.needle", value: AppTab.overview) {
                OverviewView(path: $overviewPath)
            }
            Tab("Заправки", systemImage: "fuelpump", value: AppTab.fuel) {
                FuelView()
            }
            Tab("Журнал", systemImage: "book.closed", value: AppTab.log) {
                LogView()
            }
            Tab("Добавить", systemImage: "plus", value: AppTab.add, role: .search) {
                Color.clear
            }
        }
        .id(themeRaw + carRaw)
        .tint(Palette.text)
        .toggleStyle(SwitchToggleStyle(tint: AppTheme.current.accent))
        .environment(\.showAppSettings, { showSettings = true })
        .onChange(of: tab) { old, new in
            guard new == .add else { return }
            tab = old
            if old == .log { addLog = true } else { addFuel = true }
        }
        .sheet(isPresented: $addFuel) { FuelEditor(entry: nil) }
        .sheet(isPresented: $addLog) { LogEditor(entry: nil) }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $editOdometer) { OdometerSheet() }
        .fullScreenCover(item: $viewDoc) { DocViewer(doc: $0) }
        .onChange(of: phase) { _, p in
            if p == .background {
                WidgetSync.update(ctx)
                AutoBackup.run(ctx)
            }
        }
        .onChange(of: themeRaw) { _, _ in WidgetSync.update(ctx) }
        .onChange(of: carRaw) { _, _ in
            overviewPath = NavigationPath()
            Reminders.refresh(ctx)
        }
        .onOpenURL { handleLink($0) }
        .task {
            DefaultItems.seedIfNeeded(ctx)
            CarDefaults.seedIfNeeded(ctx)
            await Reminders.requestAuthorization()
            Reminders.refresh(ctx)
        }
    }

    /// Ссылки из виджетов
    private func handleLink(_ url: URL) {
        guard url.scheme == DeepLink.scheme else { return }
        let parts = [url.host ?? ""] + url.pathComponents.filter { $0 != "/" }
        switch (parts.first ?? "", parts.count > 1 ? parts[1] : "") {
        case ("overview", _):
            tab = .overview
            overviewPath = NavigationPath()
        case ("fuel", "new"):
            tab = .fuel
            addFuel = true
        case ("fuel", _):
            tab = .fuel
        case ("log", "new"):
            tab = .log
            addLog = true
        case ("odometer", _):
            tab = .overview
            editOdometer = true
        case ("item", let key):
            tab = .overview
            var p = NavigationPath()
            p.append(key)
            overviewPath = p
        case ("docs", _):
            tab = .overview
            var p = NavigationPath()
            p.append(CarSection.docs)
            overviewPath = p
        case ("doc", let id):
            tab = .overview
            var p = NavigationPath()
            p.append(CarSection.docs)
            overviewPath = p
            if let uuid = UUID(uuidString: id),
               let doc = try? ctx.fetch(FetchDescriptor<CarDocument>(predicate: #Predicate { $0.id == uuid })).first,
               !doc.isPDF {
                viewDoc = doc
            }
        case ("costs", _):
            tab = .overview
            var p = NavigationPath()
            p.append(CarSection.costs)
            overviewPath = p
        default: break
        }
    }
}

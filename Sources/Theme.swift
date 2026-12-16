import SwiftUI
import UIKit

/// Тема оформления. Выбранная хранится в UserDefaults ("theme").
enum AppTheme: String, CaseIterable, Identifiable {
    case graphite, night, oled, emerald, sunset, amethyst
    var id: String { rawValue }

    static let storageKey = "theme"
    static let iconFollowsKey = "iconFollowsTheme"

    static var current: AppTheme {
        AppTheme(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .graphite
    }

    var title: String {
        switch self {
        case .graphite: "Графит"
        case .night: "Ночь"
        case .oled: "OLED"
        case .emerald: "Изумруд"
        case .sunset: "Закат"
        case .amethyst: "Аметист"
        }
    }

    var background: Color {
        switch self {
        case .graphite: Color(hex: 0x0B0C0F)
        case .night: Color(hex: 0x080C18)
        case .oled: .black
        case .emerald: Color(hex: 0x04110D)
        case .sunset: Color(hex: 0x120906)
        case .amethyst: Color(hex: 0x0D0817)
        }
    }

    /// Мягкое свечение сверху экрана
    var glow: Color {
        switch self {
        case .graphite: Color(hex: 0x3A4152)
        case .night: Color(hex: 0x2D5BD6)
        case .oled: .clear
        case .emerald: Color(hex: 0x0E8F6E)
        case .sunset: Color(hex: 0xC2551E)
        case .amethyst: Color(hex: 0x6A35D0)
        }
    }

    var accent: Color {
        switch self {
        case .graphite: Color(hex: 0x6FD3FF)
        case .night: Color(hex: 0x5B95FF)
        case .oled: Color(hex: 0x0A84FF)
        case .emerald: Color(hex: 0x22C38E)
        case .sunset: Color(hex: 0xFF9F45)
        case .amethyst: Color(hex: 0xBF8CFF)
        }
    }

    var isFlat: Bool { self == .oled }

    /// Имя альтернативного значка; nil — основной
    var iconName: String? {
        switch self {
        case .graphite: nil
        case .night: "AppIcon-Night"
        case .oled: "AppIcon-OLED"
        case .emerald: "AppIcon-Emerald"
        case .sunset: "AppIcon-Sunset"
        case .amethyst: "AppIcon-Amethyst"
        }
    }

    var iconPreview: UIImage? { UIImage(named: "icon_preview_\(rawValue)") }
}

/// Цвет акцента текущей темы
var accent: Color { AppTheme.current.accent }

enum AppIconManager {
    @MainActor
    static func apply(_ theme: AppTheme) {
        let app = UIApplication.shared
        guard app.supportsAlternateIcons, app.alternateIconName != theme.iconName else { return }
        app.setAlternateIconName(theme.iconName) { _ in }
    }
}

struct AppBackground: View {
    var theme: AppTheme = .current

    var body: some View {
        ZStack {
            theme.background
            if !theme.isFlat {
                Ellipse()
                    .fill(theme.glow)
                    .frame(width: 520, height: 360)
                    .blur(radius: 110)
                    .opacity(0.55)
                    .offset(y: -380)
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Оформление

struct AppearanceView: View {
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.graphite.rawValue
    @AppStorage(AppTheme.iconFollowsKey) private var iconFollows = true

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .graphite }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 14) {
                    ForEach(AppTheme.allCases) { t in
                        Button {
                            withAnimation(.easeInOut(duration: 0.3)) { themeRaw = t.rawValue }
                            if iconFollows { AppIconManager.apply(t) }
                        } label: {
                            ThemeTile(theme: t, selected: t == theme)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Тема \(t.title)")
                        .accessibilityAddTraits(t == theme ? .isSelected : [])
                    }
                }
                .padding(14)
                .card(22)

                Toggle("Значок приложения в цвет темы", isOn: $iconFollows)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .card(18)
                    .onChange(of: iconFollows) { _, on in
                        AppIconManager.apply(on ? theme : .graphite)
                    }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .background(AppBackground(theme: theme))
        .tint(theme.accent)
        .navigationTitle("Оформление")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ThemeTile: View {
    let theme: AppTheme
    let selected: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(spacing: 6) {
            ZStack(alignment: .topLeading) {
                theme.background
                if !theme.isFlat {
                    Circle().fill(theme.glow).frame(width: 80).blur(radius: 20).offset(x: 10, y: -30)
                }
                if let img = theme.iconPreview {
                    Image(uiImage: img).resizable().scaledToFit()
                        .frame(width: 30, height: 30)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .padding(8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Circle().fill(theme.accent).frame(width: 16, height: 16)
                    Capsule().fill(.white.opacity(0.35)).frame(width: 36, height: 5)
                    Capsule().fill(.white.opacity(0.2)).frame(width: 24, height: 5)
                }
                .padding(10)
            }
            .frame(height: 74)
            .clipShape(shape)
            .overlay(shape.strokeBorder(selected ? theme.accent : .white.opacity(0.15), lineWidth: selected ? 2 : 1))
            Text(theme.title)
                .font(.footnote.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.white : Color.secondary)
        }
        .contentShape(Rectangle())
    }
}

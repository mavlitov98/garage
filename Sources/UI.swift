import SwiftUI
import UIKit

extension EnvironmentValues {
    /// Открыть «Настройки»
    @Entry var showAppSettings: () -> Void = {}
}

// MARK: - Цвета и размеры

/// Спокойная палитра: один цвет для всего, янтарный и красный только для сроков
enum Palette {
    static var background: Color { AppTheme.current.background }
    static let surface = Color(hex: 0x16181B)
    static let text = Color(hex: 0xECEDEE)
    static let soft = Color(hex: 0xB9BDC3)
    static let muted = Color(hex: 0x858A91)
    static let line = Color.white.opacity(0.07)
    static let soon = Color(hex: 0xF2B544)
    static let overdue = Color(hex: 0xFF8A6B)
    static let good = Color(hex: 0x9FD8B4)
}

enum Metrics {
    /// Отступ экрана слева и справа
    static let side: CGFloat = 20
    /// Между блоками экрана
    static let block: CGFloat = 28
    /// Скругление карточек
    static let radius: CGFloat = 16
}

extension Font {
    /// Цифры: моноширинный системный шрифт
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

// MARK: - Шапки

/// Шапка вкладки: заголовок, под ним машина, справа действие
struct ScreenHeader<Trailing: View>: View {
    let title: String
    var subtitle: String = Car.name
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 30, weight: .bold))
                    .tracking(-0.5)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            trailing
        }
        .padding(.top, 8)
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String, subtitle: String = Car.name) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

/// Круглая кнопка 44 с тонкой обводкой
struct RoundIconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(Palette.text)
                .frame(width: 44, height: 44)
                .overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}

struct SettingsGear: View {
    @Environment(\.showAppSettings) private var showSettings

    var body: some View {
        RoundIconButton(symbol: "slider.horizontal.3", label: "Настройки") { showSettings() }
    }
}

/// Светлая кнопка-капсула: главное действие экрана
struct PillButton: View {
    let title: String
    var symbol: String? = "plus"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
                }
                Text(title).font(.system(size: 15, weight: .semibold))
            }
            .foregroundStyle(Palette.background)
            .padding(.horizontal, 18)
            .frame(height: 44)
            .background(Capsule().fill(Palette.text))
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
    }
}

/// Нажатие: лёгкое сжатие
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

/// Заголовок блока
struct SectionTitle: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 20, weight: .semibold))
            .tracking(-0.2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Мелкая подпись над группой настроек
struct GroupLabel: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Palette.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Строки и карточки

/// Тонкая линия между строками
struct RowDivider: View {
    var inset: CGFloat = 0

    var body: some View {
        Rectangle()
            .fill(Palette.line)
            .frame(height: 1)
            .padding(.leading, inset)
    }
}

/// Карточка настроек: строки по 50 pt, линии между ними
struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, 16)
            .card(Metrics.radius)
    }
}

struct EmptyCard: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Glyph(name: symbol, size: 24)
                .foregroundStyle(Palette.muted)
                .padding(.bottom, 8)
            Text(title).font(.system(size: 17, weight: .semibold))
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(Metrics.radius)
    }
}

/// Значок: свой рисунок «ico-…» из каталога или системный символ
struct Glyph: View {
    let name: String
    var size: CGFloat

    var body: some View {
        if name.hasPrefix("ico-") {
            Image(name)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            Image(systemName: name)
                .font(.system(size: size * 0.78, weight: .regular))
                .frame(width: size, height: size)
        }
    }
}

/// Квадратик со значком: тёмная подложка, значок в цвет состояния
struct IconTile: View {
    let symbol: String
    var tone: Color = Palette.text
    var size: CGFloat = 40

    var body: some View {
        Glyph(name: symbol, size: size * 0.55)
            .foregroundStyle(tone)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(Palette.surface))
    }
}

/// Тонкая полоса прогресса
struct ProgressLine: View {
    let value: Double
    var color: Color = Palette.text
    var height: CGFloat = 4

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.08))
                Capsule().fill(color).frame(width: geo.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: height)
    }
}

/// Шкала как на приборе: деления, метка «сейчас», подписи краёв
struct TickScale: View {
    let fraction: Double
    let tone: Color
    let start: String
    let end: String

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { geo in
                let x = geo.size.width * min(max(fraction, 0), 1)
                ZStack(alignment: .bottomLeading) {
                    HStack(alignment: .bottom, spacing: 0) {
                        ForEach(0..<11, id: \.self) { i in
                            Rectangle()
                                .fill(Double(i) / 10 <= fraction ? Palette.soft.opacity(0.7) : Color.white.opacity(0.2))
                                .frame(width: 1, height: i % 5 == 0 ? 14 : 8)
                            if i < 10 { Spacer(minLength: 0) }
                        }
                    }
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(tone)
                        .frame(width: 3, height: 22)
                        .offset(x: min(max(x - 1.5, 0), geo.size.width - 3))
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .frame(height: 22)
            HStack {
                Text(start)
                Spacer()
                Text(end)
            }
            .font(.mono(12))
            .foregroundStyle(Palette.muted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Шкала: от \(start) до \(end)")
    }
}

extension View {
    /// Карточка: ровная подложка без обводки
    func card(_ radius: CGFloat = Metrics.radius) -> some View {
        background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Palette.surface))
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    /// Фон строк Form в стиле приложения
    func glassRows() -> some View {
        listRowBackground(Palette.surface)
    }

    /// Отступы экрана: 20 по бокам, снизу место под панель вкладок
    func screenPadding() -> some View {
        padding(.horizontal, Metrics.side)
            .padding(.bottom, 32)
    }
}

// MARK: - Камера и вложения

struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.onImage(img) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

/// Сжимаем фото чека: до 1600 px по длинной стороне, JPEG
func compressedPhoto(_ image: UIImage) -> Data? {
    let maxSide: CGFloat = 1600
    let scale = min(1, maxSide / max(image.size.width, image.size.height))
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let out = UIGraphicsImageRenderer(size: size, format: format).image { _ in
        image.draw(in: CGRect(origin: .zero, size: size))
    }
    return out.jpegData(compressionQuality: 0.75)
}

/// Миниатюра чека: фото или значок PDF
struct AttachmentThumb: View {
    let data: Data
    let isPDF: Bool
    var width: CGFloat = 32
    var height: CGFloat = 40

    var body: some View {
        Group {
            if !isPDF, let img = UIImage(data: data) {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                ZStack {
                    Color.white.opacity(0.9)
                    Image(systemName: "doc.text.fill").foregroundStyle(.red)
                }
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

/// Открыть вложение во временном файле (для Quick Look)
func attachmentURL(_ data: Data, id: UUID, isPDF: Bool) -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("check-\(id.uuidString).\(isPDF ? "pdf" : "jpg")")
    try? data.write(to: url)
    return url
}

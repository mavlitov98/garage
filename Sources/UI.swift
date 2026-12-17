import SwiftUI
import UIKit

extension EnvironmentValues {
    /// Открыть «Настройки»
    @Entry var showAppSettings: () -> Void = {}
}

/// Шапка экрана: подзаголовок над большим заголовком, справа шестерёнка
struct ScreenHeader: View {
    let subtitle: String
    let title: String

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(subtitle)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.system(size: 34, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            SettingsGear()
        }
        .padding(.top, 8)
    }
}

struct SettingsGear: View {
    @Environment(\.showAppSettings) private var showSettings

    var body: some View {
        Button { showSettings() } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel("Настройки")
    }
}

/// Заголовок секции и карточка со строками
struct CardSection<Content: View>: View {
    let title: String
    var trailing: String = ""
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.title3.weight(.semibold))
                Spacer()
                if !trailing.isEmpty {
                    Text(trailing).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 4)
            VStack(spacing: 0) { content }
                .padding(.vertical, 4)
                .card(24)
        }
    }
}

struct RowDivider: View {
    var inset: CGFloat = 68

    var body: some View {
        Rectangle()
            .fill(.white.opacity(0.08))
            .frame(height: 0.5)
            .padding(.leading, inset)
    }
}

struct EmptyCard: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 30))
                .foregroundStyle(.secondary)
                .padding(.bottom, 4)
            Text(title).font(.headline)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 26)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .card(24)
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
                .font(.system(size: size * 0.8, weight: .semibold))
        }
    }
}

/// Квадратик со значком
struct IconTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 40

    var body: some View {
        Glyph(name: symbol, size: size * 0.6)
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(color.opacity(0.17)))
    }
}

/// Тонкая полоса прогресса
struct ProgressLine: View {
    let value: Double
    let color: Color
    var height: CGFloat = 5

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.1))
                Capsule().fill(color).frame(width: geo.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: height)
    }
}

/// Кольцо прогресса
struct Ring<Inner: View>: View {
    let value: Double
    let color: Color
    var size: CGFloat = 112
    @ViewBuilder let inner: Inner

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.1), lineWidth: 10)
            Circle()
                .trim(from: 0, to: min(max(value, 0), 1))
                .stroke(color, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
            inner
        }
        .frame(width: size, height: size)
        .padding(5)
    }
}

extension View {
    /// Карточка контента
    func card(_ radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let flat = AppTheme.current.isFlat
        return background {
            if flat {
                shape.fill(Color(hex: 0x111114))
            } else {
                shape.fill(Color(hex: 0x16171C).opacity(0.88))
            }
        }
        .overlay {
            shape.strokeBorder(.white.opacity(flat ? 0.1 : 0.08), lineWidth: 1)
        }
        .clipShape(shape)
    }

    /// Фон строк Form в стиле приложения
    func glassRows() -> some View {
        listRowBackground(Color.white.opacity(0.07))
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

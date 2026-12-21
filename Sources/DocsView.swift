import SwiftUI
import SwiftData
import PhotosUI
import QuickLook
import UniformTypeIdentifiers

/// Документы на машину: открываются без интернета
struct DocsView: View {
    @Environment(\.modelContext) private var ctx
    @Query(sort: \CarDocument.order) private var docsAll: [CarDocument]
    private var docs: [CarDocument] { docsAll.mine }
    @State private var editing: CarDocument?
    @State private var adding = false
    @State private var viewing: CarDocument?
    @State private var pdfURL: URL?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Работают без интернета")
                    .font(.subheadline)
                    .foregroundStyle(Palette.muted)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(docs) { doc in
                        Button { open(doc) } label: { DocTile(doc: doc) }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Изменить", systemImage: "pencil") { editing = doc }
                                Button("Удалить", systemImage: "trash", role: .destructive) {
                                    ctx.delete(doc)
                                    try? ctx.save()
                                }
                            }
                    }
                    Button { adding = true } label: {
                        VStack(spacing: 8) {
                            Image(systemName: "plus").font(.system(size: 24, weight: .medium))
                            Text("Добавить").font(.footnote.weight(.semibold))
                        }
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 168)
                        .overlay {
                            RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous)
                                .strokeBorder(.white.opacity(0.16), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 8)
            .screenPadding()
        }
        .scrollIndicators(.hidden)
        .background(AppBackground())
        .navigationTitle("Документы")
        .sheet(isPresented: $adding) { DocEditor(doc: nil, nextOrder: (docs.map(\.order).max() ?? -1) + 1) }
        .sheet(item: $editing) { DocEditor(doc: $0, nextOrder: 0) }
        .fullScreenCover(item: $viewing) { DocViewer(doc: $0) }
        .quickLookPreview($pdfURL)
    }

    private func open(_ doc: CarDocument) {
        guard let data = doc.data else { editing = doc; return }
        if doc.isPDF {
            pdfURL = attachmentURL(data, id: doc.id, isPDF: true)
        } else {
            viewing = doc
        }
    }
}

struct DocTile: View {
    let doc: CarDocument

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Color.white.opacity(0.06)
                if let data = doc.data, !doc.isPDF, let img = UIImage(data: data) {
                    Image(uiImage: img).resizable().scaledToFill()
                } else if doc.data != nil {
                    Image(systemName: "doc.richtext").font(.system(size: 30)).foregroundStyle(.secondary)
                } else {
                    Image(systemName: "camera").font(.system(size: 26)).foregroundStyle(.secondary)
                }
            }
            .frame(height: 104)
            .frame(maxWidth: .infinity)
            .clipped()

            VStack(alignment: .leading, spacing: 2) {
                Text(doc.title).font(.system(size: 15, weight: .semibold)).lineLimit(2)
                Text(doc.isPDF ? "PDF" : doc.data == nil ? "нет файла" : "фото")
                    .font(.caption).foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .card()
        .contentShape(Rectangle())
    }
}

/// Фото документа на весь экран, яркость на максимум
struct DocViewer: View {
    let doc: CarDocument
    @Environment(\.dismiss) private var dismiss
    @State private var savedBrightness: CGFloat?
    @State private var scale: CGFloat = 1
    @GestureState private var pinch: CGFloat = 1

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            if let data = doc.data, let img = UIImage(data: data) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale * pinch)
                    .gesture(MagnifyGesture()
                        .updating($pinch) { v, s, _ in s = v.magnification }
                        .onEnded { v in scale = min(max(scale * v.magnification, 1), 4) })
                    .onTapGesture(count: 2) { withAnimation { scale = scale > 1 ? 1 : 2 } }
                    .ignoresSafeArea()
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white)
            .glassEffect(.regular.interactive(), in: Circle())
            .padding(.trailing, 18)
            .padding(.top, 8)
            .accessibilityLabel("Закрыть")
        }
        .onAppear {
            guard let screen = currentScreen else { return }
            savedBrightness = screen.brightness
            screen.brightness = 1
        }
        .onDisappear {
            if let b = savedBrightness { currentScreen?.brightness = b }
        }
    }

    private var currentScreen: UIScreen? {
        (UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive } as? UIWindowScene)?.screen
    }
}

/// Новый документ или изменение
struct DocEditor: View {
    let doc: CarDocument?
    let nextOrder: Int
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var data: Data?
    @State private var isPDF = false
    @State private var showCamera = false
    @State private var showFiles = false
    @State private var photoItem: PhotosPickerItem?

    private let presets = ["СТС", "Права", "ОСАГО", "Диагностическая карта", "ПТС"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Название", text: $title)
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(presets, id: \.self) { p in
                                Button(p) { title = p }
                                    .font(.footnote.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .foregroundStyle(title == p ? Palette.background : Palette.soft)
                                    .background(Capsule().fill(title == p ? Palette.text : Color.white.opacity(0.08)))
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                }
                .glassRows()

                Section("Файл") {
                    if let data {
                        HStack(spacing: 12) {
                            AttachmentThumb(data: data, isPDF: isPDF, width: 48, height: 60)
                            Text(isPDF ? "PDF-файл" : "Фото").foregroundStyle(.secondary)
                            Spacer()
                            Button(role: .destructive) {
                                withAnimation { self.data = nil }
                            } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Убрать файл")
                        }
                    }
                    HStack(spacing: 8) {
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button { showCamera = true } label: { sourceLabel("Камера", "camera") }
                                .buttonStyle(.borderless)
                        }
                        PhotosPicker(selection: $photoItem, matching: .images) { sourceLabel("Фото", "photo") }
                            .buttonStyle(.borderless)
                        Button { showFiles = true } label: { sourceLabel("Файл", "doc") }
                            .buttonStyle(.borderless)
                    }
                    .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
                }
                .glassRows()
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle(doc == nil ? "Новый документ" : "Документ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Закрыть")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: { Image(systemName: "checkmark") }
                        .buttonStyle(.glassProminent)
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityLabel("Сохранить")
                }
            }
            .onAppear {
                guard let doc else { return }
                title = doc.title
                data = doc.data
                isPDF = doc.isPDF
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let d = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: d) {
                        data = compressedDoc(img)
                        isPDF = false
                    }
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { img in
                    data = compressedDoc(img)
                    isPDF = false
                }
                .ignoresSafeArea()
            }
            .fileImporter(isPresented: $showFiles, allowedContentTypes: [.pdf, .image]) { result in
                guard case .success(let url) = result else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                guard let d = try? Data(contentsOf: url) else { return }
                if UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) == true {
                    data = d
                    isPDF = true
                } else if let img = UIImage(data: d) {
                    data = compressedDoc(img)
                    isPDF = false
                }
            }
        }
    }

    private func save() {
        let t = title.trimmingCharacters(in: .whitespaces)
        if let doc {
            doc.title = t
            doc.data = data
            doc.isPDF = isPDF
        } else {
            ctx.insert(CarDocument(title: t, data: data, isPDF: isPDF, order: nextOrder))
        }
        try? ctx.save()
        dismiss()
    }

    private func sourceLabel(_ title: String, _ symbol: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 18))
            Text(title).font(.caption.weight(.semibold))
        }
        .foregroundStyle(.white.opacity(0.85))
        .frame(maxWidth: .infinity)
        .frame(height: 60)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.06)))
    }
}

/// Документ сохраняем чётче, чем чек: до 2400 px
func compressedDoc(_ image: UIImage) -> Data? {
    let maxSide: CGFloat = 2400
    let scale = min(1, maxSide / max(image.size.width, image.size.height))
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let out = UIGraphicsImageRenderer(size: size, format: format).image { _ in
        image.draw(in: CGRect(origin: .zero, size: size))
    }
    return out.jpegData(compressionQuality: 0.85)
}

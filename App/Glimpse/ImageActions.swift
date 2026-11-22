import SwiftUI
import UniformTypeIdentifiers
import GlimpseCore

#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Copy actions for a search result.
@MainActor
enum ImageActions {
    /// Copies the full image to the clipboard. Falls back to the decoded,
    /// screen-sized copy when the original's format cannot be read here.
    static func copyImage(_ image: ImageResult) async {
        var platformImage: PlatformImage?
        if let original = await ImageLoader.shared.originalData(for: image.imageURL) {
            platformImage = PlatformImage(data: original.data)
        }
        if platformImage == nil {
            platformImage = await ImageLoader.shared.image(for: image.imageURL)
        }
        guard let platformImage else { return }
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([platformImage])
        #else
        UIPasteboard.general.image = platformImage
        #endif
    }

    static func copyAddress(_ url: URL) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
        #else
        UIPasteboard.general.url = url
        #endif
    }
}

/// Save, copy and share items for a result, for context menus and the
/// slideshow's "More" menu.
struct ImageActionsMenu: View {
    let image: ImageResult
    /// Starts saving; the view showing the menu presents the save dialog.
    let onSave: (ImageResult) -> Void
    var showsSourcePage = true
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            onSave(image)
        } label: {
            Label("Save Image…", systemImage: "square.and.arrow.down")
        }
        Button {
            Task { await ImageActions.copyImage(image) }
        } label: {
            Label("Copy Image", systemImage: "doc.on.doc")
        }
        Button {
            ImageActions.copyAddress(image.imageURL)
        } label: {
            Label("Copy Image Address", systemImage: "link")
        }
        ShareLink(item: image.imageURL) {
            Label("Share…", systemImage: "square.and.arrow.up")
        }
        if showsSourcePage, let page = image.sourcePageURL {
            Divider()
            Button {
                openURL(page)
            } label: {
                Label("Open Source Page", systemImage: "safari")
            }
        }
    }
}

/// The downloaded bytes of an image, handed to the system save dialog.
struct ImageFile: FileDocument {
    static var readableContentTypes: [UTType] { [.image] }
    static var writableContentTypes: [UTType] { [.jpeg, .png, .gif, .webP, .heic, .tiff, .bmp, .image] }

    let data: Data
    let contentType: UTType
    let filename: String

    /// `detectedType` comes from the bytes; the server's MIME type and the
    /// URL's extension are only used, in that order, when it is missing, and
    /// only when they name an image type.
    init(data: Data, detectedType: UTType?, mimeType: String?, source: ImageResult) {
        self.data = data
        let candidates: [UTType?] = [
            detectedType,
            mimeType.flatMap { UTType(mimeType: $0) },
            UTType(filenameExtension: source.imageURL.pathExtension),
        ]
        contentType = candidates.lazy.compactMap { $0 }.first { $0.conforms(to: .image) } ?? .jpeg
        filename = Self.filename(for: source)
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
        contentType = configuration.contentType
        filename = "Image"
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }

    /// The URL's file name without its extension, else the title, else "Image".
    /// The save dialog adds the extension for `contentType`.
    private static func filename(for image: ImageResult) -> String {
        let fromURL = image.imageURL.deletingPathExtension().lastPathComponent
        let candidates = [fromURL, image.title]
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.newlines).union(.controlCharacters)
        for candidate in candidates {
            let cleaned = candidate.components(separatedBy: invalid).joined(separator: " ")
                .trimmingCharacters(in: .whitespaces)
            if cleaned.count >= 2, cleaned != "/" {
                return String(cleaned.prefix(80))
            }
        }
        return "Image"
    }
}

/// Downloads the image in `request` and presents the save dialog for it.
private struct SaveImageModifier: ViewModifier {
    @Binding var request: ImageResult?
    @State private var file: ImageFile?
    @State private var failed = false
    @State private var saveError: String?

    func body(content: Content) -> some View {
        content
            .task(id: request) {
                guard let image = request else { return }
                let original = await ImageLoader.shared.originalData(for: image.imageURL)
                // A newer request cancelled this one: leave its state alone.
                guard !Task.isCancelled, request == image else { return }
                if let original {
                    file = ImageFile(
                        data: original.data,
                        detectedType: original.type,
                        mimeType: original.mimeType,
                        source: image
                    )
                } else {
                    request = nil
                    failed = true
                }
            }
            .fileExporter(
                isPresented: Binding(
                    get: { file != nil },
                    set: { isPresented in
                        if !isPresented {
                            file = nil
                            request = nil
                        }
                    }
                ),
                document: file,
                contentType: file?.contentType ?? .jpeg,
                defaultFilename: file?.filename
            ) { result in
                file = nil
                request = nil
                if case .failure(let error) = result {
                    saveError = error.localizedDescription
                }
            }
            .alert("Couldn’t Download the Image", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The site hosting it did not send the image. Try Open Source Page instead.")
            }
            .alert(
                "Couldn’t Save the Image",
                isPresented: Binding(
                    get: { saveError != nil },
                    set: { if !$0 { saveError = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(saveError ?? "")
            }
    }
}

extension View {
    /// Presents a save dialog for the image in `request` once it is downloaded.
    func saveImage(_ request: Binding<ImageResult?>) -> some View {
        modifier(SaveImageModifier(request: request))
    }
}

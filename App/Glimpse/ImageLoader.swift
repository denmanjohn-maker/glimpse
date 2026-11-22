import SwiftUI
import ImageIO
import UniformTypeIdentifiers

#if os(macOS)
import AppKit
typealias PlatformImage = NSImage
#else
import UIKit
typealias PlatformImage = UIImage
#endif

extension Image {
    init(platformImage: PlatformImage) {
        #if os(macOS)
        self.init(nsImage: platformImage)
        #else
        self.init(uiImage: platformImage)
        #endif
    }
}

/// Downloads slideshow images and keeps the most recent ones in memory, so
/// the next slide can be fetched while the current one is on screen.
actor ImageLoader {
    static let shared = ImageLoader()

    /// Longest side, in pixels, an image is decoded at. Covers a 5K display;
    /// search results can be far larger than any screen.
    static let maxPixelSize = 3072
    /// Memory budget for decoded images kept for reuse.
    static let cacheByteLimit = 256 * 1024 * 1024

    private struct Decoded {
        let image: PlatformImage
        /// Size of the decoded bitmap in bytes.
        let cost: Int
    }

    private let cache = NSCache<NSURL, PlatformImage>()
    private var inFlight: [URL: Task<Decoded?, Never>] = [:]
    private let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 45
        // Many image hosts turn away clients that do not look like a browser.
        configuration.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.6 Safari/605.1.15",
            "Accept": "image/avif,image/webp,image/png,image/jpeg,image/*;q=0.8,*/*;q=0.5",
        ]
        // Decoded images are cached in memory below; nothing goes to disk,
        // which also keeps Incognito searches off it.
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: configuration)
        cache.countLimit = 24
        cache.totalCostLimit = Self.cacheByteLimit
    }

    /// The image at `url`, or nil when it cannot be downloaded or decoded.
    /// Concurrent requests for the same URL share one download.
    func image(for url: URL) async -> PlatformImage? {
        if let cached = cache.object(forKey: url as NSURL) { return cached }
        if let running = inFlight[url] { return await running.value?.image }

        let task = Task<Decoded?, Never> { [session] in
            guard let (data, response) = try? await session.data(from: url),
                  let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode) else {
                return nil
            }
            return Self.decode(data)
        }
        inFlight[url] = task
        let decoded = await task.value
        inFlight[url] = nil
        guard let decoded else { return nil }
        cache.setObject(decoded.image, forKey: url as NSURL, cost: decoded.cost)
        return decoded.image
    }

    /// The original, undecoded bytes at `url`, for saving or copying the full
    /// image, with the image type read from the bytes and the server's MIME
    /// type. Nil unless the bytes are an image ImageIO can read, so an HTML
    /// error or hotlink page is never saved as one. Not cached.
    func originalData(for url: URL) async -> (data: Data, type: UTType, mimeType: String?)? {
        guard let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              let identifier = CGImageSourceGetType(source) as String?,
              let type = UTType(identifier),
              type.conforms(to: .image) else {
            return nil
        }
        return (data, type, http.mimeType)
    }

    /// Decodes `data` scaled down to at most `maxPixelSize` on its longest
    /// side (smaller images keep their size), so a 24 megapixel photo does
    /// not hold ~100 MB of memory to fill a screen.
    private static func decode(_ data: Data) -> Decoded? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ] as [CFString: Any] as CFDictionary
        guard let bitmap = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        #if os(macOS)
        let image = NSImage(cgImage: bitmap, size: NSSize(width: bitmap.width, height: bitmap.height))
        #else
        let image = UIImage(cgImage: bitmap)
        #endif
        return Decoded(image: image, cost: bitmap.bytesPerRow * bitmap.height)
    }
}

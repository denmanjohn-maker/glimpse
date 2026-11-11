import Foundation

/// Pure, platform independent slideshow state. The UI layer owns the timer and
/// calls `advance()` every `interval` seconds while `isPlaying` is true.
public struct Slideshow: Equatable, Sendable {
    public static let minimumInterval: TimeInterval = 1
    public static let maximumInterval: TimeInterval = 60

    public private(set) var images: [ImageResult]
    public private(set) var currentIndex: Int
    public var isPlaying: Bool
    /// When true, the slideshow wraps around at either end.
    public var loops: Bool
    public var interval: TimeInterval {
        didSet { interval = Self.clamp(interval) }
    }

    public init(images: [ImageResult], startIndex: Int = 0, interval: TimeInterval = 5, loops: Bool = true, isPlaying: Bool = true) {
        self.images = images
        self.currentIndex = images.isEmpty ? 0 : min(max(startIndex, 0), images.count - 1)
        self.interval = Self.clamp(interval)
        self.loops = loops
        self.isPlaying = isPlaying && !images.isEmpty
    }

    public var current: ImageResult? {
        images.indices.contains(currentIndex) ? images[currentIndex] : nil
    }

    public var isEmpty: Bool { images.isEmpty }

    /// Human friendly position, e.g. "3 / 20".
    public var positionDescription: String {
        images.isEmpty ? "0 / 0" : "\(currentIndex + 1) / \(images.count)"
    }

    public var hasNext: Bool { !images.isEmpty && (loops || currentIndex < images.count - 1) }
    public var hasPrevious: Bool { !images.isEmpty && (loops || currentIndex > 0) }

    /// Moves to the next image. Stops playback at the end when not looping.
    public mutating func advance() {
        guard !images.isEmpty else { return }
        if currentIndex < images.count - 1 {
            currentIndex += 1
        } else if loops {
            currentIndex = 0
        } else {
            isPlaying = false
        }
    }

    public mutating func goBack() {
        guard !images.isEmpty else { return }
        if currentIndex > 0 {
            currentIndex -= 1
        } else if loops {
            currentIndex = images.count - 1
        }
    }

    public mutating func jump(to index: Int) {
        guard images.indices.contains(index) else { return }
        currentIndex = index
    }

    public mutating func togglePlayback() {
        isPlaying = images.isEmpty ? false : !isPlaying
    }

    /// Removes an image (e.g. one that failed to load) keeping the position stable.
    public mutating func remove(_ image: ImageResult) {
        guard let index = images.firstIndex(of: image) else { return }
        images.remove(at: index)
        if images.isEmpty {
            currentIndex = 0
            isPlaying = false
        } else if index < currentIndex {
            currentIndex -= 1
        } else if currentIndex >= images.count {
            currentIndex = loops ? 0 : images.count - 1
        }
    }

    private static func clamp(_ value: TimeInterval) -> TimeInterval {
        min(max(value, minimumInterval), maximumInterval)
    }
}

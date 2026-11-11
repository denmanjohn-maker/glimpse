import Foundation

/// A single image returned by an image search provider.
public struct ImageResult: Identifiable, Hashable, Codable, Sendable {
    public var id: URL { imageURL }

    /// Human readable title / caption for the image.
    public let title: String
    /// Full size image URL.
    public let imageURL: URL
    /// Smaller preview image URL, if the provider returned one.
    public let thumbnailURL: URL?
    /// Web page the image was found on, if known.
    public let sourcePageURL: URL?
    public let width: Int?
    public let height: Int?

    public init(
        title: String,
        imageURL: URL,
        thumbnailURL: URL? = nil,
        sourcePageURL: URL? = nil,
        width: Int? = nil,
        height: Int? = nil
    ) {
        self.title = title
        self.imageURL = imageURL
        self.thumbnailURL = thumbnailURL
        self.sourcePageURL = sourcePageURL
        self.width = width
        self.height = height
    }
}

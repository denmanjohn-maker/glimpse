import XCTest
@testable import GlimpseCore

final class SlideshowTests: XCTestCase {
    private let images = (1...3).map {
        ImageResult(title: "Image \($0)", imageURL: URL(string: "https://img.example.com/\($0).jpg")!)
    }

    func testAdvanceWrapsWhenLooping() {
        var slideshow = Slideshow(images: images)
        XCTAssertEqual(slideshow.current, images[0])
        XCTAssertTrue(slideshow.isPlaying)

        slideshow.advance()
        slideshow.advance()
        XCTAssertEqual(slideshow.positionDescription, "3 / 3")
        slideshow.advance()
        XCTAssertEqual(slideshow.current, images[0])

        slideshow.goBack()
        XCTAssertEqual(slideshow.current, images[2])
    }

    func testStopsAtEndWhenNotLooping() {
        var slideshow = Slideshow(images: images, startIndex: 2, loops: false)
        XCTAssertFalse(slideshow.hasNext)
        slideshow.advance()
        XCTAssertEqual(slideshow.current, images[2])
        XCTAssertFalse(slideshow.isPlaying)

        slideshow.jump(to: 0)
        XCTAssertFalse(slideshow.hasPrevious)
        slideshow.goBack()
        XCTAssertEqual(slideshow.current, images[0])
    }

    func testEmptySlideshow() {
        var slideshow = Slideshow(images: [])
        XCTAssertNil(slideshow.current)
        XCTAssertFalse(slideshow.isPlaying)
        XCTAssertEqual(slideshow.positionDescription, "0 / 0")
        slideshow.advance()
        slideshow.goBack()
        slideshow.togglePlayback()
        XCTAssertFalse(slideshow.isPlaying)
    }

    func testClampsStartIndexAndInterval() {
        var slideshow = Slideshow(images: images, startIndex: 99, interval: 0)
        XCTAssertEqual(slideshow.currentIndex, 2)
        XCTAssertEqual(slideshow.interval, Slideshow.minimumInterval)
        slideshow.interval = 1_000
        XCTAssertEqual(slideshow.interval, Slideshow.maximumInterval)
    }

    func testRemoveKeepsPositionStable() {
        var slideshow = Slideshow(images: images, startIndex: 1)
        slideshow.remove(images[0])
        XCTAssertEqual(slideshow.current, images[1])

        slideshow.remove(images[2])
        XCTAssertEqual(slideshow.current, images[1])

        slideshow.remove(images[1])
        XCTAssertTrue(slideshow.isEmpty)
        XCTAssertFalse(slideshow.isPlaying)
    }

    func testRemovingCurrentLastImageWraps() {
        var slideshow = Slideshow(images: images, startIndex: 2)
        slideshow.remove(images[2])
        XCTAssertEqual(slideshow.current, images[0])

        var nonLooping = Slideshow(images: images, startIndex: 2, loops: false)
        nonLooping.remove(images[2])
        XCTAssertEqual(nonLooping.current, images[1])
    }
}

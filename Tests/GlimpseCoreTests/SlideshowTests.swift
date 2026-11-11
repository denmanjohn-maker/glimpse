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

    func testUpcomingIsTheImageAdvanceMovesTo() {
        var slideshow = Slideshow(images: images)
        XCTAssertEqual(slideshow.upcoming, images[1])
        slideshow.jump(to: 2)
        XCTAssertEqual(slideshow.upcoming, images[0])

        let nonLooping = Slideshow(images: images, startIndex: 2, loops: false)
        XCTAssertNil(nonLooping.upcoming)
        XCTAssertNil(Slideshow(images: [images[0]]).upcoming)
        XCTAssertNil(Slideshow(images: []).upcoming)
    }

    func testShuffleKeepsTheCurrentImageFirst() {
        let many = (1...20).map {
            ImageResult(title: "Image \($0)", imageURL: URL(string: "https://img.example.com/\($0).jpg")!)
        }
        var slideshow = Slideshow(images: many, startIndex: 7)
        slideshow.shuffle()

        XCTAssertEqual(slideshow.currentIndex, 0)
        XCTAssertEqual(slideshow.current, many[7])
        XCTAssertEqual(Set(slideshow.images), Set(many))
        XCTAssertEqual(slideshow.images.count, many.count)

        var single = Slideshow(images: [many[0]])
        single.shuffle()
        XCTAssertEqual(single.current, many[0])
    }

    func testRestoreOrderUndoesAShuffleAndKeepsTheCurrentImage() {
        let many = (1...20).map {
            ImageResult(title: "Image \($0)", imageURL: URL(string: "https://img.example.com/\($0).jpg")!)
        }
        var slideshow = Slideshow(images: many, startIndex: 7)
        slideshow.shuffle()
        slideshow.advance()
        let shown = slideshow.current

        slideshow.restoreOrder(many)

        XCTAssertEqual(slideshow.images, many)
        XCTAssertEqual(slideshow.current, shown)
    }

    func testRestoreOrderSkipsRemovedImages() {
        var slideshow = Slideshow(images: [images[2], images[0], images[1]], startIndex: 1)
        slideshow.remove(images[1])

        slideshow.restoreOrder(images)

        XCTAssertEqual(slideshow.images, [images[0], images[2]])
        XCTAssertEqual(slideshow.current, images[0])
    }
}

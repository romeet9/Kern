import AppKit
import SwiftUI
import XCTest
@testable import Search

/// The colour picker's field: every place its colour, every look its dots,
/// and what the dots make kept as a gradient an older Search reads.
@MainActor
final class DotFieldTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    func testAColourKeepsItsPlaceAndAPlaceItsColour() throws {
        for (_, hex) in DotField.ring {
            let place = DotField.place(of: try XCTUnwrap(OKLab(hex: hex)))
            let back = try XCTUnwrap(OKLab(hex: DotField.hex(at: place))), was = try XCTUnwrap(OKLab(hex: hex))
            XCTAssertLessThan(hypot(back.a - was.a, back.b - was.b), 0.06, hex)
        }
        XCTAssertEqual(DotField.name(at: DotField.point(turn: 0)), "Red")
        XCTAssertEqual(DotField.name(at: DotField.point(turn: 359)), "Red")
        XCTAssertEqual(DotField.name(at: DotField.point(turn: 216)), "Blue")
        XCTAssertEqual(DotField.hex(at: CGPoint(x: 76.4, y: 183)).count, 7)
    }

    func testOneTwoAndThreeDots() throws {
        let one = [DotField.point(turn: 216)]
        let single = try XCTUnwrap(DotField.gradient(one, keeping: nil))
        XCTAssertEqual(single.colours.count, 2, "one colour is written as two alike, which an older Kern draws")
        XCTAssertEqual(single.colours[0], single.colours[1])
        XCTAssertTrue(single.usable)
        XCTAssertEqual(single.dots?.count, 1)
        let two = DotField.resized(one, to: 2), three = DotField.resized(two, to: 3)
        XCTAssertEqual([two.count, three.count], [2, 3])
        XCTAssertEqual(three[DotField.main(of: 3)], one[0], "the main colour stays put")
        XCTAssertEqual(DotField.resized(three, to: 1), one)
        XCTAssertEqual(DotField.resized(one, to: 0), [])
        XCTAssertNil(DotField.gradient([], keeping: nil))
        let right = try XCTUnwrap(DotField.gradient([CGPoint(x: 50, y: 100), CGPoint(x: 200, y: 100)], keeping: nil))
        XCTAssertEqual(right.angle, 90, accuracy: 0.001)
    }

    func testKeptAndRead() throws {
        var made = try XCTUnwrap(DotField.gradient(DotField.resized([DotField.point(turn: 40)], to: 3), keeping: nil))
        made.grainAmount = 0.6
        let read = try JSONDecoder().decode(SpaceGradient.self, from: JSONEncoder().encode(made))
        XCTAssertEqual(read, made)
        let before = try JSONDecoder().decode(SpaceGradient.self, from: Data(##"{"colours":["#0088FF","#6155F5"],"angle":90,"grain":true}"##.utf8))
        XCTAssertNil(before.dots)
        XCTAssertEqual(before.grainAmount, 1.0 / 3, accuracy: 0.001, "on is the grain there was")
        let written = String(decoding: try JSONEncoder().encode(before), as: UTF8.self)
        XCTAssertFalse(written.contains("spots") || written.contains("noise"), "one from before is written as before")
        let broken = try JSONDecoder().decode(SpaceGradient.self, from: Data(##"{"colours":["#0088FF","#6155F5"],"spots":"no","noise":"no"}"##.utf8))
        XCTAssertTrue(broken.usable)
        XCTAssertNil(broken.dots)
        let short = try JSONDecoder().decode(SpaceGradient.self, from: Data(##"{"colours":["#0088FF","#6155F5"],"spots":[[0.1]]}"##.utf8))
        XCTAssertNil(short.dots)
    }

    func testAColourFromBeforeHasADot() {
        var space = Space(id: UUID(), name: "A", colour: 1)
        XCTAssertEqual(DotField.dots(of: space).count, 1)
        space.colour = 0
        XCTAssertEqual(DotField.dots(of: space), [])
        space.gradient = SpaceGradient.presets[3].gradient
        XCTAssertEqual(DotField.dots(of: space).count, 3)
    }

    /// By hand, in a window nobody sees: a click brings a colour, and a drag
    /// carries it, to be kept when let go.
    func testADotIsDragged() async throws {
        _ = NSApplication.shared
        let browser = Browser(record: WindowRecord())
        defer { browser.closeAll() }
        browser.prefs.usesSpaces = true
        let id = browser.space.id
        browser.chooseLook(id, .none)
        let host = NSHostingView(rootView: SpaceLookPicker(browser: browser, id: id))
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(300))
        // The field is at the top of the card, as far in as from its sides.
        let inset = (host.frame.width - DotField.side) / 2
        func mouse(_ kind: NSEvent.EventType, _ p: CGPoint) async throws {
            let at = NSPoint(x: inset + p.x, y: host.frame.height - inset - p.y)
            window.sendEvent(try XCTUnwrap(NSEvent.mouseEvent(
                with: kind, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)))
            try await Task.sleep(for: .milliseconds(60))
        }
        func dots() -> [CGPoint] { DotField.dots(of: browser.space) }
        let from = CGPoint(x: 90, y: 110), to = CGPoint(x: 200, y: 190)
        try await mouse(.leftMouseDown, from)
        try await mouse(.leftMouseUp, from)
        XCTAssertEqual(dots().count, 1, "a click brings one")
        XCTAssertLessThan(DotField.distance(try XCTUnwrap(dots().first), from), 4)
        try await mouse(.leftMouseDown, from)
        for step in 1...5 {
            let part = CGFloat(step) / 5
            try await mouse(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * part, y: from.y + (to.y - from.y) * part))
        }
        try await mouse(.leftMouseUp, to)
        XCTAssertEqual(dots().count, 1)
        XCTAssertLessThan(DotField.distance(try XCTUnwrap(dots().first), to), 4, "it went where it was let go")
    }

    /// Pictures of the card for looking at beside its design, only when
    /// asked for: SEARCH_PICTURES is the folder they go in.
    func testPictures() throws {
        guard let folder = ProcessInfo.processInfo.environment["SEARCH_PICTURES"] else { throw XCTSkip("no pictures asked for") }
        _ = NSApplication.shared
        let browser = Browser(record: WindowRecord())
        defer { browser.closeAll() }
        browser.prefs.usesSpaces = true
        let id = browser.space.id
        let one = [DotField.point(turn: 216)]
        for (name, dots) in [("none", []), ("one", one), ("two", [DotField.point(turn: 28), DotField.point(turn: 342)]),
                             ("three", DotField.resized([DotField.point(turn: 150, radius: 78)], to: 3))] as [(String, [CGPoint])] {
            browser.chooseLook(id, .none)
            if var gradient = DotField.gradient(dots, keeping: nil) {
                gradient.grainAmount = 0.25
                browser.setSpaceGradient(id, to: gradient)
            }
            browser.setSpaceStrength(id, to: .rich)
            for dark in [false, true] {
                let view = SpaceLookPicker(browser: browser, id: id)
                    .background(dark ? Color(white: 0.12) : Color(red: 0.96, green: 0.95, blue: 0.98), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .environment(\.colorScheme, dark ? .dark : .light)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                let image = try XCTUnwrap(renderer.cgImage)
                try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: folder).appendingPathComponent("dots-\(name)-\(dark ? "dark" : "light").png"))
            }
        }
    }
}

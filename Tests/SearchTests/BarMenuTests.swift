import AppKit
import SwiftUI
import XCTest
@testable import Search

/// The column's foot with its buttons in one menu (BarMenu.swift): the
/// space and its colour in one pill, the colours in its place, the dots
/// beside the address. Clicked for real, in a window off every screen.
@MainActor
final class BarMenuTests: XCTestCase {
    private var browser: Browser!
    private var window: NSWindow!
    private var restore: (() -> Void)?
    static let height: CGFloat = 560

    override func tearDown() async throws {
        window?.close()
        browser?.closeAll()
        restore?()
        window = nil
        browser = nil
        try await super.tearDown()
    }

    private struct Column: View {
        let browser: Browser
        @ObservedObject var prefs: Preferences
        let ground: Color
        var body: some View {
            SideBar(browser: browser, prefs: prefs)
                .frame(width: prefs.columnWidth, height: BarMenuTests.height)
                .background(ground)
        }
    }

    private func column(width: CGFloat = 244, dark: Bool = false) throws -> Preferences {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let prefs = Shared.prefs
        let old = (prefs.sidebar, prefs.usesSpaces, prefs.spaceButtons, prefs.doorsUp, prefs.sideWidth, prefs.addressPlace, prefs.addressLine,
                   prefs.sideIcons, prefs.barMenu, prefs.usesArcSidebar, prefs.roomyTabs, prefs.twoLineTabs, prefs.evenHelm, prefs.foldButton)
        restore = {
            (prefs.sidebar, prefs.usesSpaces, prefs.spaceButtons, prefs.doorsUp, prefs.sideWidth, prefs.addressPlace, prefs.addressLine,
             prefs.sideIcons, prefs.barMenu, _, prefs.roomyTabs, prefs.twoLineTabs, prefs.evenHelm, prefs.foldButton) = old
        }
        (prefs.sidebar, prefs.usesSpaces, prefs.spaceButtons, prefs.doorsUp, prefs.addressPlace, prefs.addressLine) = (true, true, false, false, .side, true)
        (prefs.sideIcons, prefs.barMenu, prefs.roomyTabs, prefs.twoLineTabs, prefs.evenHelm, prefs.foldButton) = (false, true, true, false, false, false)
        prefs.sideWidth = width
        browser = Browser(record: WindowRecord())
        browser.welcoming = false
        browser.folded = false
        browser.tabs.last?.restore(url: URL(string: "https://github.com/")!, title: "GitHub")
        browser.chooseLook(browser.space.id, .none)
        let host = NSHostingView(rootView: Column(browser: browser, prefs: prefs, ground: dark ? Color(red: 0.13, green: 0.25, blue: 0.33) : Color(red: 0.8, green: 0.89, blue: 0.98)))
        window = NSWindow(contentRect: NSRect(x: -20_000, y: -20_000, width: width, height: Self.height), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        browser.window = window
        window.orderFrontRegardless()
        return prefs
    }

    /// A click at a point from the column's top left, through the app's own
    /// event path so what listens for clicks elsewhere hears it.
    private func click(_ x: CGFloat, _ y: CGFloat) async throws {
        for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: kind, location: NSPoint(x: x, y: Self.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
            NSApp.sendEvent(event)
            try await Task.sleep(for: .milliseconds(60))
        }
        try await Task.sleep(for: .milliseconds(350))
    }

    private func picture(_ name: String) throws {
        guard let folder = ProcessInfo.processInfo.environment["SEARCH_PICTURES"], let host = window.contentView else { return }
        host.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
    }

    func testTheColoursOpenPickAndClose() async throws {
        _ = try column()
        try await Task.sleep(for: .milliseconds(500))
        let inset = MacLook.foot(browser), y = Self.height - MacLook.footDown(browser) - 13
        try picture("rest")
        XCTAssertNil(browser.space.tint, "no colour to begin with")
        try await click(inset + 2 + 26 + 13, y)
        try picture("colours")
        let cell = (244 - 2 * inset - 6) / 10
        try await click(inset + 3 + cell * 6.5, y)
        XCTAssertEqual(DotField.dots(of: browser.space).count, 1, "one colour")
        XCTAssertLessThan(DotField.distance(try XCTUnwrap(DotField.dots(of: browser.space).first), DotField.point(turn: 216)), 3, "blue")
        XCTAssertEqual(browser.space.strength, .rich, "strong enough to be seen")
        try picture("blue")
        try await click(inset + 3 + cell * 1.5, y)
        XCTAssertLessThan(DotField.distance(try XCTUnwrap(DotField.dots(of: browser.space).first), DotField.point(turn: 0)), 3, "the row stays for another: red")
        try await click(inset + 3 + cell * 0.5, y)
        XCTAssertNil(browser.space.tint, "and none")
        // Elsewhere puts the row away: the same place is a button again, not a colour.
        try await click(120, 400)
        try await click(inset + 3 + cell * 4.5, y)
        XCTAssertNil(browser.space.tint, "put away by a click elsewhere")
    }

    func testTheDotsStandByTheAddressOrAtTheFoot() throws {
        let prefs = try column()
        XCTAssertTrue(prefs.menuAtAddress(width: 244))
        XCTAssertFalse(prefs.menuAtAddress(width: 150), "too narrow: at the foot")
        prefs.addressPlace = .page
        XCTAssertFalse(prefs.menuAtAddress(width: 244), "the address above the page: at the foot")
        prefs.addressPlace = .side
        prefs.doorsUp = true
        XCTAssertFalse(prefs.usesBarMenu, "Buttons at the top has its own row")
        prefs.doorsUp = false
        prefs.barMenu = false
        XCTAssertFalse(prefs.menuAtAddress(width: 244), "turned off")
    }

    func testTheMenuDoesWhatItSays() async throws {
        _ = try column()
        let menu = BarMenu.menu(for: browser)
        XCTAssertEqual(menu.items.map(\.title).filter { !$0.isEmpty }, ["Bookmarks", "Extensions", "Downloads", "Settings…", "Choose Buttons…"])
        func press(_ title: String) async throws {
            menu.performActionForItem(at: menu.indexOfItem(withTitle: title))
            try await Task.sleep(for: .milliseconds(400))
        }
        try await press("Bookmarks")
        XCTAssertTrue(browser.bookmarksOpen)
        browser.bookmarksOpen = false
        let how = browser.prefs.downloadsOpening
        browser.prefs.downloadsOpening = .popover
        try await press("Downloads")
        XCTAssertTrue(browser.downloadsHanging)
        browser.downloadsHanging = false
        browser.prefs.downloadsOpening = how
        try await press("Choose Buttons…")
        XCTAssertTrue(browser.tuning)
        XCTAssertEqual(browser.settingsPage, .buttons)
    }

    func testPictures() async throws {
        guard ProcessInfo.processInfo.environment["SEARCH_PICTURES"] != nil else { throw XCTSkip("no pictures asked for") }
        for (name, width, dark) in [("light", 244, false), ("dark", 244, true), ("wide", 340, true), ("narrow", 190, true), ("narrower", 150, false), ("least", 120, true)] as [(String, CGFloat, Bool)] {
            _ = try column(width: width, dark: dark)
            QuickColours.pick(6, in: browser)
            try await Task.sleep(for: .milliseconds(500))
            try picture(name)
            if width >= 200 {
                try await click(MacLook.foot(browser) + 41, Self.height - MacLook.footDown(browser) - 13)
                try picture(name + "-colours")
            }
            window.close(); browser.closeAll(); restore?()
        }
    }
}

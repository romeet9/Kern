import AppKit
import SwiftUI
import XCTest
@testable import Search

/// Settings' pages hold every setting there is, each once, and each page can
/// be reached.
@MainActor
final class SettingsMapTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    private var placed: [String] {
        SettingsMap.pages.flatMap { SettingsMap.cards(of: $0) }.flatMap(\.rows).compactMap {
            if case .setting(let id, _, _) = $0 { return id } else { return nil }
        }
    }

    func testEverySettingIsOnOnePage() {
        XCTAssertEqual(placed.count, Set(placed).count, "none twice")
        let known = Set(SettingsIndex.written.map(\.id))
        for id in placed { XCTAssertTrue(known.contains(id), "\(id) is in the index") }
        for item in SettingsIndex.written where item.kind != .note {
            if SettingsMap.spots[item.id] != nil { continue }
            // A row that only held others: they are the settings now.
            let held = SettingsIndex.written.filter { $0.within == item.id }
            XCTAssertFalse(held.isEmpty, "\(item.id) is on no page")
            for line in held { XCTAssertNotNil(SettingsMap.spots[line.id], "\(line.id) is on no page") }
        }
    }

    func testEveryPageIsReached() {
        var doors: [SettingsPanel.Page: SettingsPanel.Page] = [:]
        for page in SettingsMap.pages {
            for case .door(let to, _) in SettingsMap.cards(of: page).flatMap(\.rows) {
                XCTAssertNil(doors[to], "\(to) has one door")
                doors[to] = page
            }
        }
        for page in SettingsMap.pages where page.parent != nil && page != .signIns && page != .whatsNew {
            XCTAssertEqual(doors[page], page.parent, "\(page)")
            XCTAssertFalse(SettingsMap.cards(of: page).isEmpty, "\(page)")
        }
        for page in SettingsPanel.Page.allCases where page != .ai && page != .themes && page != .browsing {
            XCTAssertTrue(SettingsMap.pages.contains(page), "\(page)")
            XCTAssertEqual(SettingsPanel.Page.named(page.rawValue), page, "found by its name in an address")
        }
        XCTAssertEqual(SettingsPanel.Page.named("themes"), .home)
        XCTAssertEqual(SettingsPanel.Page.named("browsing"), .websites)
        for extra in SettingsMap.Extra.allCases { XCTAssertNotNil(SettingsMap.page(of: extra), extra.rawValue) }
    }

    /// A setting goes by the name on its page, and its old one still finds it.
    func testOldAndNewWordsFind() throws {
        for item in SettingsIndex.written where SettingsIndex.item(item.id) != nil {
            let now = try XCTUnwrap(SettingsIndex.item(item.id))
            if let spot = SettingsMap.spots[item.id] { XCTAssertEqual(now.title, spot.title) }
            for title in [item.title, now.title] {
                XCTAssertTrue(SettingsIndex.find(title).contains { $0.id == item.id }, "“\(title)” finds \(item.id)")
            }
        }
        XCTAssertEqual(SettingsIndex.item("home.theme")?.place, .home)
        XCTAssertEqual(SettingsIndex.item("autoscroll")?.place, .scrolling)
        XCTAssertEqual(SettingsMap.extras(finding: "proxy"), [.proxy])
        XCTAssertEqual(SettingsMap.extras(finding: "ublock"), [.filters])
        let one = SettingsIndex.onPages(SettingsIndex.find("⌃Tab switcher"))
        XCTAssertTrue(one.allSatisfy { $0.id != "tabs.switcher" }, "a row that only held others isn't shown")
    }

    /// The pages as they are drawn, in light and dark, when a folder for
    /// them is asked for: SEARCH_PICTURES.
    func testPictures() async throws {
        guard let folder = ProcessInfo.processInfo.environment["SEARCH_PICTURES"] else { throw XCTSkip("no pictures asked for") }
        _ = NSApplication.shared
        let browser = Browser(record: WindowRecord())
        defer { browser.closeAll() }
        let prefs = browser.prefs
        prefs.usesSpaces = true; prefs.glass = true; prefs.sidebar = true
        let only = ProcessInfo.processInfo.environment["PAGES"]?.split(separator: ",").map(String.init)
        for dark in [false, true] {
            for page in SettingsMap.pages where only?.contains(page.rawValue) ?? true {
                try await picture(SettingsPanel(browser: browser, prefs: prefs, asked: page.rawValue).environment(\.asTab, true),
                                  CGSize(width: 921, height: 906), dark, "\(folder)/set-\(page.rawValue)-\(dark ? "dark" : "light").png")
            }
            if only == nil || only?.contains("found") == true {
                try await picture(SettingsPanel(browser: browser, prefs: prefs, asked: "general", found: "video").environment(\.asTab, true),
                                  CGSize(width: 921, height: 906), dark, "\(folder)/set-found-\(dark ? "dark" : "light").png")
            }
        }
    }

    /// The site's popup in each of its views, the same way.
    func testPopupPictures() async throws {
        guard let folder = ProcessInfo.processInfo.environment["SEARCH_PICTURES"] else { throw XCTSkip("no pictures asked for") }
        _ = NSApplication.shared
        let browser = Browser(record: WindowRecord())
        defer { browser.closeAll() }
        let tab = try XCTUnwrap(browser.active)
        tab.restore(url: URL(string: "https://github.com/office-commun/search")!, title: "office-commun/search")
        for dark in [false, true] {
            for step in [SiteCard.Step.front, .connection, .permissions, .more] {
                try await picture(SiteCard(browser: browser, tab: tab, step: step) {}.fixedSize(), CGSize(width: 340, height: 620),
                                  dark, "\(folder)/card-\(step)-\(dark ? "dark" : "light").png")
            }
        }
    }

    private func picture(_ view: some View, _ size: CGSize, _ dark: Bool, _ path: String) async throws {
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20_000, y: -20_000), size: size),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height).background(Palette.ground))
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(450))
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}

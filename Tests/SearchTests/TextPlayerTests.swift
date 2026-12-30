import AppKit
import SwiftUI
import WebKit
import XCTest
@testable import Search

/// What plays in another tab, in words at the sidebar's foot
/// (TextPlayer.swift). Real clicks and drags, in a window off every screen;
/// every sound is a muted element of silence made in the page.
@MainActor
final class TextPlayerTests: XCTestCase {
    private var browser: Browser!
    private var window: NSWindow!
    private var pages: [NSWindow] = []
    private var restore: (() -> Void)?
    private static let height: CGFloat = 460

    override class func setUp() { TestWorld.enter(); super.setUp() }

    override func tearDown() async throws {
        for page in pages { page.contentView = nil; page.close() }
        pages = []
        window?.contentView = nil
        window?.close()
        browser?.closeAll()
        CornerSpeaker.hovered = []
        restore?()
        window = nil
        browser = nil
        try await Task.sleep(for: .milliseconds(150))
        try await super.tearDown()
    }

    private struct Column: View {
        let browser: Browser
        @ObservedObject var prefs: Preferences
        let ground: Color
        var body: some View {
            SideBar(browser: browser, prefs: prefs).frame(width: prefs.columnWidth, height: TextPlayerTests.height).background(ground)
        }
    }

    private func column(dark: Bool = false, tabs count: Int = 4) async throws -> [Search.Tab] {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let prefs = Shared.prefs
        let old = (prefs.sidebar, prefs.usesSpaces, prefs.spaceButtons, prefs.doorsUp, prefs.sideWidth, prefs.addressPlace, prefs.addressLine,
                   prefs.sideIcons, prefs.barMenu, prefs.roomyTabs, prefs.twoLineTabs, prefs.showsPlayer, prefs.showsSpotifyPlayer, prefs.listsPins)
        restore = {
            (prefs.sidebar, prefs.usesSpaces, prefs.spaceButtons, prefs.doorsUp, prefs.sideWidth, prefs.addressPlace, prefs.addressLine,
             prefs.sideIcons, prefs.barMenu, prefs.roomyTabs, prefs.twoLineTabs, prefs.showsPlayer, prefs.showsSpotifyPlayer, prefs.listsPins) = old
        }
        (prefs.sidebar, prefs.usesSpaces, prefs.spaceButtons, prefs.doorsUp, prefs.addressPlace, prefs.addressLine) = (true, true, false, false, .side, true)
        (prefs.sideIcons, prefs.barMenu, prefs.roomyTabs, prefs.twoLineTabs, prefs.showsPlayer, prefs.showsSpotifyPlayer, prefs.listsPins) = (false, true, true, false, true, false, false)
        prefs.sideWidth = 264
        browser = Browser(record: WindowRecord())
        browser.welcoming = false
        browser.folded = false
        let names = ["(66) a playlist for living a quiet life", "EooCoo Clear Case for Apple", "Figma", "Book a workshop"]
        let made = (0..<count).map { i -> Search.Tab in
            let tab = Search.Tab(configuration: Web.configuration(space: browser.spaceID))
            tab.setAddressOptimistically(URL(string: "https://example.com/\(i)")!)
            tab.name = i < names.count ? names[i] : "Page \(i)"
            browser.prepare(tab)
            browser.insert(tab, at: i)
            return tab
        }
        browser.select(made[1])
        let host = NSHostingView(rootView: Column(browser: browser, prefs: prefs, ground: dark ? Color(red: 0.15, green: 0.27, blue: 0.36) : Color(red: 0.8, green: 0.89, blue: 0.98)))
        window = NSWindow(contentRect: NSRect(x: -20_000, y: -20_000, width: 264, height: Self.height), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        browser.window = window
        window.orderFrontRegardless()
        try await Task.sleep(for: .milliseconds(500))
        return made
    }

    private func plays(_ tab: Search.Tab) async throws {
        tab.noisy = true
        browser.heard(tab, noisy: true, stilled: false)
        try await Task.sleep(for: .milliseconds(700))
    }

    /// Half a minute of silence, muted, playing in the tab's page.
    private func silence(in tab: Search.Tab) async throws {
        // A page in no window at all never loads its sound.
        let page = NSWindow(contentRect: NSRect(x: -20_000, y: -19_000, width: 300, height: 200), styleMask: .borderless, backing: .buffered, defer: false)
        page.isReleasedWhenClosed = false
        page.contentView = tab.web
        page.orderFrontRegardless()
        pages.append(page)
        tab.web.loadHTMLString("<title>quiet</title><body></body>", baseURL: URL(string: "https://example.com/0"))
        try await Task.sleep(for: .milliseconds(700))
        _ = try await tab.web.callAsyncJavaScript("""
        const r = 8000, n = r * 30, b = new ArrayBuffer(44 + n * 2), d = new DataView(b);
        const s = (o, t) => { for (let i = 0; i < t.length; i++) d.setUint8(o + i, t.charCodeAt(i)) };
        s(0, 'RIFF'); d.setUint32(4, 36 + n * 2, true); s(8, 'WAVEfmt '); d.setUint32(16, 16, true);
        d.setUint16(20, 1, true); d.setUint16(22, 1, true); d.setUint32(24, r, true); d.setUint32(28, r * 2, true);
        d.setUint16(32, 2, true); d.setUint16(34, 16, true); s(36, 'data'); d.setUint32(40, n * 2, true);
        const a = document.createElement('audio'); a.id = 't'; a.muted = true;
        let text = ''; const bytes = new Uint8Array(b);
        for (let i = 0; i < bytes.length; i += 4096) text += String.fromCharCode(...bytes.subarray(i, i + 4096));
        a.src = 'data:audio/wav;base64,' + btoa(text); document.body.appendChild(a);
        await new Promise(done => { a.onloadedmetadata = done; setTimeout(done, 3000) });
        // A window off every screen may not play: held as the row's pause holds it.
        window.__officeStilled = [a]; a.play().catch(() => {}); return true
        """, contentWorld: Web.world)
        try await Task.sleep(for: .milliseconds(500))
    }

    private func position(_ tab: Search.Tab) async throws -> Double {
        try await tab.web.callAsyncJavaScript("return document.getElementById('t').currentTime", contentWorld: Web.world) as? Double ?? -1
    }

    private func send(_ kind: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) async throws {
        let event = try XCTUnwrap(NSEvent.mouseEvent(
            with: kind, location: NSPoint(x: x, y: Self.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: kind == .leftMouseUp ? 0 : 1))
        NSApp.sendEvent(event)
        try await Task.sleep(for: .milliseconds(40))
    }

    private func picture(_ name: String) throws {
        guard let folder = ProcessInfo.processInfo.environment["SEARCH_PICTURES"], let host = window.contentView else { return }
        host.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
    }

    /// The player on its own, at a known place: 244 wide, its top at 40.
    private struct Alone: View {
        let browser: Browser
        let tab: Search.Tab
        @State var grown = false
        var body: some View {
            VStack(spacing: 0) {
                Color.clear.frame(height: 40)
                WebTextPlayer(browser: browser, prefs: Shared.prefs, tab: tab, grown: $grown)
                Spacer(minLength: 0)
            }.frame(width: 244, height: TextPlayerTests.height)
        }
    }

    private func alone(_ tab: Search.Tab) async throws {
        window.contentView = NSHostingView(rootView: Alone(browser: browser, tab: tab))
        try await Task.sleep(for: .milliseconds(600))
    }

    private func click(_ x: CGFloat, _ y: CGFloat) async throws {
        try await send(.leftMouseDown, x, y)
        try await send(.leftMouseUp, x, y)
        try await Task.sleep(for: .milliseconds(300))
    }

    func testPauseStepSlideAndGo() async throws {
        let tabs = try await column()
        try await silence(in: tabs[0])
        try await plays(tabs[0])
        XCTAssertEqual(browser.players.map(\.id), [tabs[0].id])
        XCTAssertNotNil(CornerSpeaker.frames[tabs[0].id], "its row keeps its speaker")
        try await alone(tabs[0])
        let title: CGFloat = 61, line: CGFloat = 91
        // At rest the pause is at the end, and there is no slider to hit.
        try await click(100, line)
        var now = try await position(tabs[0])
        XCTAssertEqual(now, 0, accuracy: 3)
        Bench.hoverPlayers[tabs[0].id]?(true)
        // Only just open: a press where the pause was isn't a seek.
        try await Task.sleep(for: .milliseconds(300))
        try await click(222, line)
        now = try await position(tabs[0])
        XCTAssertLessThan(now, 5, "too soon after it opened to be meant for the slider")
        XCTAssertEqual(browser.activeID, tabs[1].id)
        try await Task.sleep(for: .milliseconds(900))

        let start: CGFloat = 10 + 7, span: CGFloat = 224 - 14
        try await send(.leftMouseDown, start + 4, line)
        for part in [0.2, 0.4, 0.6, 0.8] as [CGFloat] { try await send(.leftMouseDragged, start + span * part, line) }
        try await send(.leftMouseUp, start + span * 0.8, line)
        try await Task.sleep(for: .milliseconds(300))
        now = try await position(tabs[0])
        XCTAssertEqual(now, 24, accuracy: 2, "dragged to four fifths of half a minute")
        XCTAssertEqual(browser.activeID, tabs[1].id, "without going to it")
        // Steps and pause: 28 each, 4 apart, 6 from the end.
        try await click(244 - 6 - 14 - 64, title)
        let back = try await position(tabs[0])
        XCTAssertEqual(back, now - 10, accuracy: 2, "back ten seconds")
        try await click(244 - 6 - 14, title)
        let on = try await position(tabs[0])
        XCTAssertEqual(on, back + 10, accuracy: 2, "and on again")
        try await click(244 - 6 - 14 - 32, title)
        XCTAssertTrue(tabs[0].stilled, "the pause pauses it")
        XCTAssertEqual(browser.players.map(\.id), [tabs[0].id], "and it stays")
        try await click(244 - 6 - 14 - 32, title)
        try await Task.sleep(for: .milliseconds(500))
        let plays = try await tabs[0].web.callAsyncJavaScript("return !document.getElementById('t').paused", contentWorld: Web.world) as? Bool
        XCTAssertEqual(plays, true, "the same place plays it")
        try await click(40, title)
        XCTAssertEqual(browser.activeID, tabs[0].id, "the title goes to it")
        XCTAssertTrue(browser.players.isEmpty, "on screen it has none")
    }

    func testAtRestThePauseIsAtTheEnd() async throws {
        let tabs = try await column()
        try await silence(in: tabs[0])
        try await plays(tabs[0])
        try await alone(tabs[0])
        try await click(244 - 6 - 14, 61)
        XCTAssertTrue(tabs[0].stilled)
        XCTAssertEqual(browser.activeID, tabs[1].id)
    }

    func testWords() {
        XCTAssertEqual(WebTextPlayer.plain("(66) a playlist"), "a playlist")
        XCTAssertEqual(WebTextPlayer.plain("(500) Days of Summer"), "Days of Summer")
        XCTAssertEqual(WebTextPlayer.plain("(66) "), "(66) ")
        let page = URL(string: "https://www.youtube.com/watch")
        XCTAssertEqual(WebTextPlayer.byline(artist: "Slow Mornings", page: page, muted: false), "Slow Mornings")
        XCTAssertEqual(WebTextPlayer.byline(artist: "", page: page, muted: false), "youtube.com")
        XCTAssertEqual(WebTextPlayer.byline(artist: nil, page: page, muted: true), "Muted · youtube.com")
        XCTAssertEqual(WebTextPlayer.byline(artist: nil, page: nil, muted: true), "Muted")
    }

    /// In the column, light and dark: at rest, open, paused, two at once,
    /// and with the rows full to the foot.
    func testPictures() async throws {
        guard ProcessInfo.processInfo.environment["SEARCH_PICTURES"] != nil else { throw XCTSkip("no pictures asked for") }
        for dark in [false, true] {
            let ending = dark ? "-dark" : ""
            let tabs = try await column(dark: dark, tabs: 14)
            try await silence(in: tabs[0])
            try await plays(tabs[0])
            try await Task.sleep(for: .milliseconds(400))
            try picture("text-rest" + ending)
            Bench.hoverPlayers[tabs[0].id]?(true)
            try await Task.sleep(for: .milliseconds(1300))
            try picture("text-open" + ending)
            tabs[0].still()
            try await Task.sleep(for: .milliseconds(400))
            Bench.hoverPlayers[tabs[0].id]?(false)
            try await Task.sleep(for: .milliseconds(700))
            try await plays(tabs[2])
            try picture("text-two" + ending)
            var source = SpotifySource.quiet
            source.running = { 42 }
            source.permission = { _, _ in .allowed }
            source.query = { .playing(SpotifyTrack(title: "With You by Zeeshan Khan Rumi", artist: "Zeeshan")) }
            source.timeline = { MediaTimeline(60, 180) }
            let player = SpotifyPlayer(source: source)
            await player.refresh()
            window.contentView = NSHostingView(rootView: SpotifyTextPlayer(prefs: Shared.prefs, player: player, grown: .constant(false)).padding(10).frame(width: 264, height: 100))
            try await Task.sleep(for: .milliseconds(500))
            try picture("text-spotify" + ending)
            browser.closeAll()
            restore?()
        }
    }
}

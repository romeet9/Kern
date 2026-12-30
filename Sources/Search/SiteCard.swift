import AppKit
import Combine
import SecurityInterface
import SwiftUI

// The site card: what a click on the tab you are on shows under its address,
// in the column and in the bar across the top alike — whether the connection
// is private, and the few things that belong to the page (copy its address,
// print it, its zoom, whether the blocker works there, whether it may play
// sound by itself, whether its videos float out), and, with spaces on,
// whether its sign-in is shared with the profile's signed-out spaces.
// Right-click › Site Information… opens the same. It goes as soon as you
// type, when the address is left, or when one of its lines is used.
// From #56, whose bar it came with; the bar itself stayed out, since Search
// has the column or the strip, never a second row over the page.

/// The card's own small window, under the tab's address. It never takes the
/// keys: the address stays in the tab being edited, the caret where it was,
/// and a click on the card is only a click.
@MainActor
enum SiteCardPanel {
    private static var panel: Panel?
    private static var resign: Any?

    static var isShown: Bool { panel != nil }

    /// Whether the card is up in `window`: the folded column holds itself
    /// out while the card hangs from one of its squares (see Fold.holding).
    static func isShown(in window: NSWindow?) -> Bool { panel?.parent === window }

    /// The tab the card that is up is about.
    private(set) static weak var shownTab: Tab?

    // MARK: - a pin's square

    /// A pin drawn as a square has no address to open, so the card hangs
    /// from the square itself (idea 1081): where each square is in its
    /// window, from the top left, as the square last measured itself.
    /// Kept as a place rather than as a view of the square's own: SwiftUI
    /// let go of those views as it drew the squares again — for a pin
    /// brought back at launch, the one you are on, or one put down — and
    /// Site Information… did nothing on them (idea 1118).
    private static var squares: [Tab.ID: (frame: CGRect, owner: UUID)] = [:]
    /// Where each row is, the same way: only a tab's glance hangs from
    /// one (PinPreview.swift, #1834). Kept apart from the squares, as
    /// Site Information… on a row opens under its address instead.
    private static var rows: [Tab.ID: (frame: CGRect, owner: UUID)] = [:]
    /// What the card hangs from under a square: a view of no size to speak
    /// of, never hit, moved onto the square each time.
    private static var mark: NSView?

    /// The square's place in `window`, made into a view the card can hang
    /// from; nil when the square isn't drawn there.
    static func square(for id: Tab.ID, in window: NSWindow?) -> NSView? {
        spot(squares[id]?.frame, in: window)
    }

    /// A tab's square, or its row: what its glance hangs from.
    static func pin(for id: Tab.ID, in window: NSWindow?) -> NSView? {
        square(for: id, in: window) ?? spot(rows[id]?.frame, in: window)
    }

    private static func spot(_ frame: CGRect?, in window: NSWindow?) -> NSView? {
        guard let window, let content = window.contentView, let frame,
              frame.width > 0, frame.height > 0 else { return nil }
        let rect = content.isFlipped ? frame
            : CGRect(x: frame.minX, y: content.bounds.height - frame.maxY, width: frame.width, height: frame.height)
        guard content.bounds.intersects(rect) else { return nil }
        let view = mark ?? Spot()
        mark = view
        if view.superview !== content { view.removeFromSuperview(); content.addSubview(view) }
        view.frame = rect
        return view
    }

    /// Whether `id` has a square drawn somewhere to hang the card from.
    static func hasSquare(_ id: Tab.ID) -> Bool { squares[id] != nil }

    /// On a pin's square (or a tile of the column of icons): says where it
    /// is, for its card. The map of every space's rows draws the squares
    /// too, and leaves this out.
    struct Square: ViewModifier {
        let id: Tab.ID
        /// Off for a square only drawn, as another space's are.
        var on = true
        /// A pinned row rather than a square.
        var row = false
        @State private var me = UUID()
        @State private var registered: Tab.ID?

        // A space can put a different tab at exactly the same place.
        private struct Position: Equatable {
            let id: Tab.ID
            let frame: CGRect
        }

        private func put(_ id: Tab.ID, _ place: (frame: CGRect, owner: UUID)?) {
            if row { rows[id] = place } else { squares[id] = place }
        }

        private func placed(_ id: Tab.ID) -> (frame: CGRect, owner: UUID)? {
            row ? rows[id] : squares[id]
        }

        private func update(_ position: Position?) {
            if registered != position?.id {
                if let registered, placed(registered)?.owner == me { put(registered, nil) }
                registered = position?.id
            }
            if let position { put(position.id, (position.frame, me)) }
        }

        func body(content: Content) -> some View {
            content
                // With tab previews off, a loose row has no card. Reading
                // its global frame would track every step of the scroll.
                .onGeometryChange(for: Position?.self) { [on, id] proxy in
                    on ? Position(id: id, frame: proxy.frame(in: .global)) : nil
                } action: { update($0) }
                .onDisappear { update(nil) }
        }
    }

    private final class Spot: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    /// The card under a pin's square, from its menu's Site Information…;
    /// a click anywhere but the card puts it away, as the address bar's
    /// button's does.
    static func show(for tab: Tab, in browser: Browser) {
        // After the edit any other tab had is let go of (follow hides the
        // card as an edit ends), so this card isn't put away with it; and
        // where the square is once picking it has settled.
        DispatchQueue.main.async {
            guard let square = square(for: tab.id, in: browser.window) else { return }
            toggle(for: tab, in: browser, under: square, button: square)
        }
    }

    /// Where the card is and the field with the caret it should hang from,
    /// on the screen, for the bench: [x, y, width, height] each.
    static func geometry(_ browser: Browser) -> [String: [Double]] {
        var out: [String: [Double]] = [:]
        let rect = { (r: NSRect) in [r.minX, r.minY, r.width, r.height].map { Double($0) } }
        if let panel { out["card"] = rect(panel.frame) }
        if let window = browser.window ?? Links.window { out["window"] = rect(window.frame) }
        if let window = browser.window ?? Links.window,
           let field = (window.firstResponder as? NSTextView)?.delegate as? NSTextField ?? anchor, field.window != nil {
            out["field"] = rect(window.convertToScreen(field.convert(field.bounds, to: nil)))
        }
        return out
    }

    // MARK: - when

    /// The field the address is being edited in. SwiftUI can make it and
    /// throw it away several times as the edit begins, so the card follows
    /// the browser's edit rather than any one field, and stands under the one
    /// with the caret.
    private static weak var anchor: NSView?
    /// The address as the edit began with it.
    private static var original: String?

    static func follow(_ browser: Browser, anchor field: NSView) {
        anchor = field
        guard browser.siteCardWatch == nil else { return }
        browser.siteCardWatch = browser.$editingTab.combineLatest(browser.$tabDraft)
            .receive(on: DispatchQueue.main)
            .sink { [weak browser] editing, draft in
                MainActor.assumeIsolated {
                    guard let browser else { return }
                    guard let id = editing, !browser.renamingTab,
                          let tab = browser.tabs.first(where: { $0.id == id }), tab.isWeb
                    else { original = nil; hide(); return }
                    if original == nil {
                        // The edit began: the card comes up under the field once it
                        // is in its window.
                        original = draft
                        if browser.tabEditCard { place(tab, browser, tries: 0) }
                    } else if draft != original {
                        // Typing somewhere else: the card was about the page you are on.
                        hide()
                    }
                }
            }
    }

    /// Shown once the field it hangs from is on the window and has stopped
    /// moving: the same place at two looks a moment apart. A double-click
    /// on a tab you aren't on picks it with the first click and opens its
    /// address with the second, while the row is still settling around the
    /// tab now in front, and the field may not be where it ends up yet: the
    /// card came up near the middle of the screen (#1310).
    private static func place(_ tab: Tab, _ browser: Browser, tries: Int, last: NSRect? = nil) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
            guard original != nil, browser.editingTab == tab.id, browser.tabDraft == original else { return }
            guard let field = field(in: browser), let spot = spot(of: field) else {
                if tries < 15 { place(tab, browser, tries: tries + 1) }
                return
            }
            if spot != last, tries < 15 { return place(tab, browser, tries: tries + 1, last: spot) }
            show(for: tab, in: browser, under: field)
            keepUnder(browser)
        }
    }

    /// The field with the caret in it, the one on screen; failing that, the
    /// latest one made.
    private static func field(in browser: Browser) -> NSView? {
        let focused = ((browser.window ?? Links.window)?.firstResponder as? NSTextView)?.delegate as? NSTextField
        return focused ?? anchor
    }

    /// Where `field` is on the screen, when it is somewhere the card can hang
    /// from: in a window, shown, with a size, and inside the window's content.
    private static func spot(of field: NSView) -> NSRect? {
        guard let window = field.window, !field.isHiddenOrHasHiddenAncestor, !field.bounds.isEmpty,
              let content = window.contentView else { return nil }
        let inWindow = field.convert(field.bounds, to: nil)
        guard content.frame.intersects(inWindow), !field.visibleRect.isEmpty else { return nil }
        return window.convertToScreen(inWindow)
    }

    /// While the card is up, it goes where the field goes: the row moving on
    /// as a tab opens, closes or settles beside it.
    private static var follower: Timer?
    private static func keepUnder(_ browser: Browser) {
        follower?.invalidate()
        follower = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak browser] timer in
            MainActor.assumeIsolated {
                // With the browser or the card gone there is nothing left to follow.
                guard let browser, panel != nil else { return timer.invalidate() }
                guard let panel, let field = field(in: browser), let spot = spot(of: field) else { return }
                let (origin, _) = placement(panel.frame.size, under: spot, on: field.window?.screen)
                if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
            }
        }
    }

    /// Under the address, lined up with the tab's own edge — or over it,
    /// for a tab too near the bottom of the screen to have the room. Only
    /// ever beside the field: pushed up onto it, the card covered the
    /// address being edited, and what was typed there with it. True when
    /// it is over the field. `trailing`: its right edge lined up with the
    /// spot's instead, for the address bar across the top, as wide as a
    /// row of tabs, whose Site Settings button is at its right end: the
    /// card came up under the bar's left end, far from it (#1967).
    static func placement(_ size: NSSize, under spot: NSRect, on screen: NSScreen?, trailing: Bool = false) -> (NSPoint, Bool) {
        var origin = NSPoint(x: trailing ? spot.maxX - size.width : spot.minX - 12, y: spot.minY - 12 - size.height)
        var above = false
        if let screen = screen?.visibleFrame {
            origin.x = min(max(origin.x, screen.minX + 8), screen.maxX - size.width - 8)
            if origin.y < screen.minY + 8 {
                above = true
                origin.y = min(spot.maxY + 12, screen.maxY - size.height - 8)
            }
        }
        return (origin, above)
    }

    /// From a button of its own, the address bar's (AddressLine.swift): the
    /// card under `line`, or put away if it is up. There is no edit to end
    /// it there, so a click anywhere but the card, or the button again,
    /// puts it away. `trailing`: lined up with the line's right end, where
    /// the button is (#1967).
    static func toggle(for tab: Tab, in browser: Browser, under line: NSView, button: NSView, trailing: Bool = false) {
        guard !isShown else { return hide() }
        show(for: tab, in: browser, under: line, trailing: trailing)
        clicks = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak button] event in
            MainActor.assumeIsolated {
                // The button's own click toggles it; the card's is the card's.
                let onButton = button.map { $0.window === event.window && $0.bounds.contains($0.convert(event.locationInWindow, from: nil)) } ?? false
                if event.window !== panel, !onButton { hide() }
            }
            return event
        }
    }
    private static var clicks: Any?

    /// Under `field`, the tab's address, in `browser`'s window.
    private static func show(for tab: Tab, in browser: Browser, under field: NSView, trailing: Bool = false) {
        guard let window = field.window else { return }
        hide()
        shownTab = tab
        let card = SiteCard(browser: browser, tab: tab) {
            SiteCardPanel.hide()
            browser.cancelTabEdit()
        }
        let host = FirstClick(rootView: AnyView(card.fixedSize()))
        let size = host.fittingSize
        let ground = NSView(frame: NSRect(origin: .zero, size: size))
        let glass = GlassCard.glass(ground.bounds)
        glass.autoresizingMask = [.width, .height]
        ground.addSubview(glass)
        host.frame = ground.bounds
        host.autoresizingMask = [.width, .height]
        ground.addSubview(host)

        let panel = Panel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = ground
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = true
        let (origin, above) = placement(size, under: window.convertToScreen(field.convert(field.bounds, to: nil)), on: window.screen, trailing: trailing)
        panel.setFrameOrigin(origin)
        window.addChildWindow(panel, ordered: .above)
        // Its size follows the card, keeping the edge nearest the address
        // where it is, and the right one when it is lined up there.
        host.onResize = { [weak panel] fitted in
            guard let panel, fitted.width > 0, fitted.height > 0,
                  panel.frame.size != fitted else { return }
            var frame = panel.frame
            if !above { frame.origin.y += frame.height - fitted.height }
            if trailing { frame.origin.x += frame.width - fitted.width }
            frame.size = fitted
            panel.setFrame(frame, display: true)
        }
        self.panel = panel
        resign = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { SiteCardPanel.hide() }
        }
    }

    static func hide() {
        shownTab = nil
        follower?.invalidate()
        follower = nil
        if let resign { NotificationCenter.default.removeObserver(resign) }
        resign = nil
        if let clicks { NSEvent.removeMonitor(clicks) }
        clicks = nil
        guard let panel else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        self.panel = nil
    }

    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }

    /// Takes the first click even though its window never becomes key, and
    /// says when what it shows changes size.
    private final class FirstClick: NSHostingView<AnyView> {
        var onResize: ((NSSize) -> Void)?
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func layout() {
            super.layout()
            // SwiftUI can lay out a different card without invalidating the
            // host's intrinsic size. Measure after layout and resize outside it.
            let fitted = fittingSize
            let size = NSSize(width: ceil(fitted.width), height: ceil(fitted.height))
            guard size != frame.size else { return }
            DispatchQueue.main.async { [weak self] in self?.onResize?(size) }
        }
    }
}

/// The site the tab is on, in groups, as drawn in Figma: whose page it is
/// and how private the connection is; copy, share and print; the switches
/// used most; and one step in, what the connection means, the site's
/// permissions, and the rare switches (More).
struct SiteCard: View {
    let browser: Browser
    @ObservedObject var prefs: Preferences
    @ObservedObject var tab: Tab
    let close: () -> Void

    /// What the card shows: its front, or one step in.
    enum Step { case front, connection, permissions, more }
    @State private var step: Step
    @ObservedObject private var notifications = SiteNotifications.shared
    @ObservedObject private var developer = DevMode.shared
    /// Whether this Mac trusts the site's certificate. Unknown until it has
    /// been asked, off the main thread: asking can go to the network.
    @State private var certified: Bool?

    static let width: CGFloat = 312

    init(browser: Browser, tab: Tab, step: Step = .front, close: @escaping () -> Void) {
        self.browser = browser
        self.prefs = browser.prefs
        self.tab = tab
        self.close = close
        _step = State(initialValue: step)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch step {
            case .permissions: permissions
            case .connection:
                if let safety { security(safety) } else { front }
            case .more: more
            case .front: front
            }
        }
        .padding(12)
        .frame(width: Self.width, alignment: .leading)
        .fixedSize()
        .transition(.opacity)
        .animation(Motion.quick, value: step)
        .onAppear(perform: certify)
    }

    /// The host as a person says it, without the www. A page with no host —
    /// a file, about:blank — is named by what it is.
    static func site(_ url: URL) -> String {
        if let host = url.host(), !host.isEmpty {
            return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        }
        if url.isFileURL { return "File" }
        return url.scheme ?? url.absoluteString
    }

    /// The page's address, when it is a website's.
    private var webAddress: URL? {
        guard let url = tab.pageAddress, ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        return url
    }

    // MARK: - the front

    @ViewBuilder private var front: some View {
        header
        HStack(spacing: 8) {
            Tile(symbol: "link", title: "Copy Link", shortcut: "tabs.copyAddress") { after { browser.copyAddress() } }
            Tile(symbol: "square.and.arrow.up", title: "Share", shortcut: "file.share") { after { browser.share(tab, atPointer: true) } }
            Tile(symbol: "printer", title: "Print", shortcut: "file.print") { after { browser.printPage() } }
        }
        Block {
            zoom
            if let host = Self.blockerHost(tab, browser) {
                Hairline()
                Blocker(host: host) { tab.reload() }.id(host)
            }
            if browser.canDusk(tab) {
                Hairline()
                Line("moon.fill", "Darken this site") {
                    Switch(on: Binding(get: { tab.dusked }, set: { browser.dusk($0, tab) }))
                }
                .shortcutHelp("Darken This Site", "view.dusk")
            }
            if let host = soundHost {
                Hairline()
                Sound(host: host).id(host)
            }
            if let host = floatHost {
                Hairline()
                Float(host: host).id(host)
            }
        }
        if webAddress != nil || hasMore {
            Block {
                if webAddress != nil {
                    Door("video.fill", "Permissions", says: permissionsLine) { step = .permissions }
                }
                if hasMore {
                    if webAddress != nil { Hairline() }
                    Door("ellipsis", "More") { step = .more }
                }
            }
        }
    }

    /// Whose page it is, and its connection: a click says what that means.
    @ViewBuilder private var header: some View {
        if let url = tab.pageAddress {
            let label = HStack(spacing: 11) {
                Mark(icon: tab.icon, letter: tab.monogram, size: 30)
                    .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(SiteCard.site(url))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1).truncationMode(.middle)
                    if let safety {
                        HStack(spacing: 4) {
                            Image(systemName: safety.symbol)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(safety.tint)
                            Text(safety.title)
                                .font(.system(size: 12))
                                .foregroundStyle(safety.good ? AnyShapeStyle(.secondary) : AnyShapeStyle(safety.tint))
                                .lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 4)
                if safety != nil { Chevron() }
            }
            .padding(.leading, 6).padding(.trailing, 12)
            .padding(.top, 4).padding(.bottom, 2)
            .contentShape(Rectangle())
            if safety != nil {
                Button { step = .connection } label: { label }.buttonStyle(.plain)
            } else {
                label
            }
        }
    }

    /// The page's size, remembered for the site (see Tab.rememberZoom). The
    /// number puts it back to the size every site starts at.
    private var zoom: some View {
        Line("plus.magnifyingglass", "Zoom") {
            HStack(spacing: 2) {
                Round(symbol: "minus", help: "Zoom Out", shortcut: "view.zoomOut") { browser.zoom(by: 1 / 1.1) }
                Button { browser.resetZoom() } label: {
                    Text("\(Int((tab.zoom * 100).rounded()))%")
                        .font(.system(size: 13, weight: .medium).monospacedDigit())
                        .foregroundStyle(.primary)
                        .frame(width: 46)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .shortcutHelp("Actual Size", "view.actualSize")
                Round(symbol: "plus", help: "Zoom In", shortcut: "view.zoomIn") { browser.zoom(by: 1.1) }
            }
        }
    }

    /// The site the blocker line is about, when the card has that line.
    static func blockerHost(_ tab: Tab, _ browser: Browser) -> String? {
        guard !tab.shy, browser.prefs.shielded, Shield.shared.trouble == nil,
              let url = tab.pageAddress, ["http", "https"].contains(url.scheme?.lowercased())
        else { return nil }
        return browser.curtain.host(of: url)
    }

    /// Whether the site may play sound by itself (see Autoplay). Not in a
    /// private tab, which remembers nothing, and only under Settings ›
    /// Autoplay's Stop videos with sound: Never lets no site play, and
    /// Allow All lets every one.
    private var soundHost: String? {
        guard !tab.shy, !Store.settings.bool(forKey: Preferences.waitsKey),
              !Store.settings.bool(forKey: Preferences.soundKey) else { return nil }
        return webAddress?.host()
    }

    /// Whether the site's videos float out on their own (see Grounded).
    /// Only on a streaming site, or one playing a video now (they float
    /// from any site since idea 1248), with one of the ways to float on,
    /// and not in a private tab.
    private var floatHost: String? {
        guard !tab.shy, prefs.floatsOnLeave || prefs.floatsAway || prefs.floatsScrolled,
              let url = webAddress, Players.knows(url) || tab.playingVideo || tab.noisy else { return nil }
        return url.host()
    }

    // MARK: - one step in: permissions

    private static let kinds: [(kind: CaptureChoices.Kind, symbol: String)] = [
        (.camera, "video.fill"), (.microphone, "mic.fill"), (.location, "location.fill"), (.notifications, "bell.fill"),
    ]

    private var origin: String? {
        guard let url = webAddress, let scheme = url.scheme, let host = url.host() else { return nil }
        return Browser.origin(scheme, host, url.port ?? 0)
    }

    /// How many are allowed here, beside the door to them.
    private var permissionsLine: String? {
        guard !tab.shy, let origin else { return nil }
        let allowed = Self.kinds.filter { CaptureChoices.choice($0.kind, origin: origin) == .allow }.count
        return allowed == 0 ? "None" : "\(allowed) allowed"
    }

    private static func said(_ choice: CaptureChoices.Choice) -> String {
        choice == .refuse ? "Don’t allow" : choice.title
    }

    @ViewBuilder private var permissions: some View {
        Back("Permissions") { step = .front }
        if tab.shy {
            Note("Permissions aren’t saved in a private tab.")
        } else if let origin {
            Block {
                ForEach(Array(Self.kinds.enumerated()), id: \.element.kind) { index, row in
                    if index > 0 { Hairline() }
                    let now = CaptureChoices.choice(row.kind, origin: origin)
                    Line(row.symbol, row.kind.title) {
                        Menu {
                            Button("Ask") { browser.setSitePermission(nil, kind: row.kind, origin: origin) }
                            Button("Allow") { browser.setSitePermission(true, kind: row.kind, origin: origin) }
                                .disabled(row.kind == .notifications && !prefs.siteNotifications)
                            Button("Don’t Allow") { browser.setSitePermission(false, kind: row.kind, origin: origin) }
                        } label: {
                            HStack(spacing: 5) {
                                Text(Self.said(now)).font(.system(size: 13))
                                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
                            }
                            .foregroundStyle(.secondary)
                            .contentShape(Rectangle())
                        }
                        .menuStyle(.button)
                        .buttonStyle(.plain)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .accessibilityLabel("\(row.kind.title): \(Self.said(now))")
                    }
                }
            }
            if !prefs.siteNotifications {
                Note("Notifications are off for every site, in Settings › Websites › Permissions.")
            }
            if Self.kinds.contains(where: { CaptureChoices.choice($0.kind, origin: origin) == .different }) {
                Note("Different means two choices are saved for this site. Pick one to keep.")
            }
        }
    }

    // MARK: - one step in: the rare switches

    /// Sharing this site's sign-in with the profile's signed-out spaces
    /// (SharedSignIns.swift). Only when spaces are on and one has its own
    /// cookies: with every space signed in alike there is nothing to share
    /// into, and a private tab remembers nothing.
    private var signInSite: String? {
        guard !tab.shy, prefs.usesSpaces, browser.spaces.count > 1,
              browser.spaces.contains(where: { Spaces.ownsStore($0.id) }) else { return nil }
        return SharedSignIns.site(of: tab.pageAddress)
    }
    private var offersAwake: Bool { prefs.keepsSitesAwake && tab.awakeHost != nil }
    private var offersDeveloper: Bool { DevMode.host(of: tab.pageAddress) != nil }
    private var hasMore: Bool { signInSite != nil || offersAwake || offersDeveloper }

    @ViewBuilder private var more: some View {
        Back("More") { step = .front }
        Block {
            if let site = signInSite {
                ShareSignIn(site: site, browser: browser, tab: tab)
            }
            if offersAwake {
                if signInSite != nil { Hairline() }
                Line("sun.max.fill", "Keep this site awake",
                     sub: tab.shy ? "Until this private tab closes" : "It won’t sleep or close by itself") {
                    Switch(on: Binding(get: { browser.keepsAwake(tab) }, set: { browser.keepAwake($0, for: tab) }))
                }
                .help("Uses more memory. You can still close the tab.")
            }
            if offersDeveloper {
                if signInSite != nil || offersAwake { Hairline() }
                Line("wrench.fill", "Developer mode") {
                    Switch(on: Binding(get: { developer.isOn(tab) }, set: { developer.set($0, for: tab.pageAddress, shy: tab.shy) }))
                }
                .shortcutHelp("Developer Mode", "view.developerMode")
                // The site's requests to a server on this Mac (LocalServers.swift).
                if developer.offersReach(tab.pageAddress, shy: tab.shy) {
                    Hairline()
                    Line("display", "Reach servers on this Mac", sub: "Only for sites you trust") {
                        Switch(on: Binding(get: { developer.reachesLocal(tab.pageAddress, shy: tab.shy) }, set: { developer.setReachesLocal($0, for: tab) }))
                    }
                    .help("Lets this site talk to servers running on your Mac, at localhost or 127.0.0.1. The page reloads")
                }
            }
        }
    }

    // MARK: - one step in: the connection

    @ViewBuilder private func security(_ safety: Safety) -> some View {
        Back("Connection") { step = .front }
        VStack(spacing: 6) {
            Image(systemName: safety.symbol)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(safety.tint)
                .frame(width: 56, height: 56)
                .background(safety.tint.opacity(0.14), in: Circle())
            Text(safety.title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
            Text(safety.detail)
                .font(.system(size: 12))
                .lineSpacing(2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 12)
        .frame(maxWidth: .infinity)
        if let trust = safety.trust {
            Block {
                Door(certified == false ? "exclamationmark.triangle.fill" : "checkmark.seal.fill",
                     "Show certificate", says: certified == false ? "Not valid" : nil) {
                    after { SiteCard.show(trust) }
                }
            }
        }
    }

    // MARK: - the connection

    /// What there is to say about the connection, from a page's own address
    /// and what WebKit knows of how it came.
    private struct Safety {
        let symbol: String
        let title: String
        let detail: String
        let tint: Color
        /// The certificate the page came with, for an https page.
        let trust: SecTrust?
        var good = false
    }

    /// Asked when the card opens: a page that pulls in something over plain
    /// http after that is not worth a card that changes under you.
    private var safety: Safety? {
        switch tab.pageAddress?.scheme {
        case "https":
            let trust = tab.built?.serverTrust
            // Only a certificate this Mac refused and you let through anyway
            // (see Dialogs.trust) gets this far untrusted.
            if certified == false {
                return Safety(
                    symbol: "lock.open.fill", title: "Connection is not secure",
                    detail: "This site's certificate isn't trusted by this Mac. Someone could be reading what you send.",
                    tint: Palette.unsafe, trust: trust
                )
            }
            if tab.built?.hasOnlySecureContent == false {
                return Safety(
                    symbol: "lock.trianglebadge.exclamationmark.fill", title: "Parts of this page are not secure",
                    detail: "The page came privately, but some of what it shows was fetched over plain http, where anyone on the network could read or change it.",
                    tint: Palette.unsafe, trust: trust
                )
            }
            return Safety(
                symbol: "lock.fill", title: "Connection is secure",
                detail: "What you send to this site, like passwords and card numbers, stays private on the way.",
                tint: Palette.safe, trust: trust, good: true
            )
        case "http":
            return Safety(
                symbol: "lock.open.fill", title: "Connection is not secure",
                detail: "Don't enter passwords or credit card numbers here: anything sent to this site can be read on the way.",
                tint: Palette.unsafe, trust: nil
            )
        default:
            return nil
        }
    }

    /// Asks whether this Mac trusts the certificate, the way it would for
    /// any app. Off the main thread: the answer can need a revocation check.
    private func certify() {
        guard certified == nil, let trust = tab.built?.serverTrust else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = SecTrustEvaluateWithError(trust, nil)
            DispatchQueue.main.async { certified = ok }
        }
    }

    /// The system's own certificate sheet, over the window.
    private static func show(_ trust: SecTrust) {
        guard let window = Links.window else { return }
        SFCertificatePanel.shared().beginSheet(
            for: window, modalDelegate: nil, didEnd: nil, contextInfo: nil, trust: trust, showGroup: false
        )
    }

    /// The card goes first, then the thing is done: a print panel or a sheet
    /// coming up under a popover still on its way out lands behind it.
    private func after(_ act: @escaping () -> Void) {
        close()
        DispatchQueue.main.async(execute: act)
    }

    // MARK: - the lines that keep something of their own

    /// On, this site's sign-in is kept in step with every space's; off, it
    /// is this space's alone. Turning it on takes the sign-in in front, or
    /// the first one another space has, and writes it to the rest.
    private struct ShareSignIn: View {
        let site: String
        let browser: Browser
        let tab: Tab
        @State private var on: Bool

        init(site: String, browser: Browser, tab: Tab) {
            self.site = site
            self.browser = browser
            self.tab = tab
            _on = State(initialValue: SharedSignIns.isShared(site, of: browser.profileID))
        }

        var body: some View {
            Line("person.2.fill", "Share this sign-in", sub: "Your other spaces use it too") {
                Switch(on: Binding(
                    get: { on },
                    set: { value in
                        if value {
                            on = true
                            SharedSignIns.share(site, from: tab.store, profile: browser.profileID)
                        } else {
                            SharedSignIns.askToUnshare(site, of: browser.profileID,
                                                       preferring: browser.spaceID)
                        }
                    }
                ))
            }
            .help("Signing in or out here changes it in every space. Storage other than cookies stays in each space.")
            .onReceive(NotificationCenter.default.publisher(for: SharedSignIns.changed)) { note in
                guard (note.object as? UUID) == browser.profileID else { return }
                on = SharedSignIns.isShared(site, of: browser.profileID)
            }
            .onChange(of: site) { _, site in
                on = SharedSignIns.isShared(site, of: browser.profileID)
            }
        }
    }

    /// WebKit takes it as a page loads, so a page already open stays as it
    /// came, and the line says so once flipped.
    private struct Sound: View {
        let host: String
        private let was: Bool
        @State private var on: Bool

        init(host: String) {
            self.host = host
            was = Autoplay.allowed(host)
            _on = State(initialValue: was)
        }

        var body: some View {
            Line("speaker.wave.2.fill", "Play sound by itself", sub: on != was ? "From the next page" : nil) { Switch(on: $on) }
                .onChange(of: on) { _, value in Autoplay.set(value, for: host) }
        }
    }

    /// On is the blocker at work here (see Shield.pause). The page reloads,
    /// as the blocker is decided for a page as it starts (#861).
    private struct Blocker: View {
        let host: String
        let reload: () -> Void
        @State private var on: Bool

        init(host: String, reload: @escaping () -> Void) {
            self.host = host
            self.reload = reload
            _on = State(initialValue: !Shield.shared.isPaused(on: host))
        }

        var body: some View {
            Line("hand.raised.fill", "Block ads and trackers", sub: on ? nil : "Off here, so ads are showing") { Switch(on: $on) }
                .help("Turn off here if the site breaks; the page reloads")
                .onChange(of: on) { _, value in
                    if value { Shield.shared.resumeBlocking(on: host) }
                    else { Shield.shared.pause(host, true) }
                    reload()
                }
        }
    }

    /// Asked each time a video would float, so it holds at once, for the
    /// page already open too. On is floating: Grounded keeps the opposite.
    private struct Float: View {
        let host: String
        @State private var on: Bool

        init(host: String) {
            self.host = host
            _on = State(initialValue: !Grounded.holds(host))
        }

        var body: some View {
            Line("pip.enter", "Float videos") { Switch(on: $on) }
                .onChange(of: on) { _, value in Grounded.set(!value, for: host) }
        }
    }

    // MARK: - pieces

    /// A group: lines on a soft ground of their own.
    private struct Block<Content: View>: View {
        @ViewBuilder let content: () -> Content
        var body: some View {
            VStack(spacing: 0) { content() }
                .background(SiteCard.ground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    /// Black or white with alpha, so the glass shows through.
    fileprivate static let ground = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor.white.withAlphaComponent(0.08) : NSColor.black.withAlphaComponent(0.045)
    })

    private struct Hairline: View {
        var body: some View {
            Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1)
                .padding(.leading, 41).padding(.trailing, 8)
        }
    }

    /// One line: its symbol, what it is, a few words when they are needed,
    /// and what it is set to.
    private struct Line<End: View>: View {
        let symbol: String
        let title: String
        let sub: String?
        @ViewBuilder let end: () -> End

        init(_ symbol: String, _ title: String, sub: String? = nil, @ViewBuilder end: @escaping () -> End) {
            self.symbol = symbol
            self.title = title
            self.sub = sub
            self.end = end
        }

        var body: some View {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 22)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(.primary)
                    if let sub { Text(sub).font(.system(size: 11)).foregroundStyle(.secondary) }
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                end()
            }
            .padding(.leading, 10).padding(.trailing, 12)
            .frame(height: sub == nil ? 40 : 46)
            .environment(\.rowTitle, title)
        }
    }

    /// A line that opens more.
    private struct Door: View {
        let symbol: String
        let title: String
        let says: String?
        let act: () -> Void
        @State private var hovering = false

        init(_ symbol: String, _ title: String, says: String? = nil, act: @escaping () -> Void) {
            self.symbol = symbol
            self.title = title
            self.says = says
            self.act = act
        }

        var body: some View {
            Button(action: act) {
                Line(symbol, title) {
                    HStack(spacing: 6) {
                        if let says { Text(says).font(.system(size: 12)).foregroundStyle(.secondary) }
                        Chevron()
                    }
                }
                .background(Color.primary.opacity(hovering ? 0.05 : 0))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .animation(Motion.quick, value: hovering)
        }
    }

    private struct Chevron: View {
        var body: some View {
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
        }
    }

    /// One of the three across the top.
    private struct Tile: View {
        let symbol: String
        let title: String
        let shortcut: String
        let act: () -> Void
        @State private var hovering = false

        var body: some View {
            Button(action: act) {
                VStack(spacing: 4) {
                    Image(systemName: symbol).font(.system(size: 15, weight: .medium)).frame(height: 20)
                    Text(title).font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
                .frame(height: 58)
                .background(SiteCard.ground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.primary.opacity(hovering ? 0.05 : 0)))
                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .animation(Motion.quick, value: hovering)
            .shortcutHelp(title, shortcut)
        }
    }

    /// A small round button: a step of the zoom, or the way back.
    private struct Round: View {
        let symbol: String
        let help: String
        var shortcut: String? = nil
        var size: CGFloat = 26
        let act: () -> Void
        @State private var hovering = false

        var body: some View {
            Button(action: act) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: size, height: size)
                    .background(Color.primary.opacity(hovering ? 0.13 : 0.07), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .animation(Motion.quick, value: hovering)
            .shortcutHelp(help, shortcut)
            .accessibilityLabel(help)
        }
    }

    /// The head of a step in: the way back, and where you are.
    private struct Back: View {
        let title: String
        let act: () -> Void

        init(_ title: String, act: @escaping () -> Void) {
            self.title = title
            self.act = act
        }

        var body: some View {
            HStack(spacing: 10) {
                Round(symbol: "chevron.left", help: "Back", size: 30, act: act)
                Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(.primary)
            }
            .padding(.leading, 2).padding(.top, 2)
        }
    }

    private struct Note: View {
        let words: String
        init(_ words: String) { self.words = words }
        var body: some View {
            Text(words)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10).padding(.bottom, 4)
        }
    }
}

/// A menu's measurements, as macOS lays out an NSMenu (measured from one:
/// NSMenu.size with the same items), so the card sits beside the tab's
/// right-click menu as one of its own.
enum MenuMetrics {
    static let font = Font(NSFont.menuFont(ofSize: 0))
    /// One item.
    static let row: CGFloat = 24
    /// A separator's band.
    static let separator: CGFloat = 11
    /// Above the first item and under the last.
    static let pad: CGFloat = 5
    /// Where the highlight starts, from the menu's edge.
    static let inset: CGFloat = 5
    /// Where an item's text starts, from the menu's edge: a context menu
    /// without a checkmark column, as the tab's right-click is.
    static let text: CGFloat = 17
    /// From the end of the text, or of its key equivalent, to the menu's edge.
    static let trailing: CGFloat = 17
    /// A separator's line, in from either edge.
    static let rule: CGFloat = 16
    static let highlight: CGFloat = 6
    static let corner: CGFloat = 12
    /// The line under the pointer: the accent colour as a menu shows it over
    /// its glass, lighter than the accent itself (111, 162, 249 for blue).
    static let selection = Color(nsColor: NSColor(name: nil) { appearance in
        let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .systemBlue
        return appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? accent.blended(withFraction: 0.15, of: .black) ?? accent
            : accent.blended(withFraction: 0.42, of: .white) ?? accent
    })
    /// The panel's hairline edge.
    static let edge = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor.white.withAlphaComponent(0.18) : NSColor.black.withAlphaComponent(0.26)
    }
}

extension Browser {
    /// Whether a tab's menu offers Site Information…: a tab with a page,
    /// a pin's too (idea 1081), whose blocker and the rest were out of reach.
    static func offersSiteInformation(_ tab: Tab) -> Bool {
        !tab.isBlank && tab.address != nil
    }

    /// The tab's menu › Site Information…: the card a click on the tab you
    /// are on shows under its address. A pin drawn as a square has no
    /// address to open, and its own click goes back to its page: the card
    /// hangs from the square instead.
    func showSiteInformation(_ tab: Tab) {
        if activeID != tab.id { select(tab, taking: true) }
        // The column of icons has no address in a tile either: the card
        // hangs from the tile, as from a square.
        if tab.pin != nil || prefs.iconColumn || prefs.iconsOpened, SiteCardPanel.hasSquare(tab.id) {
            if editingTab != nil { cancelTabEdit() }
            SiteCardPanel.show(for: tab, in: self)
        } else {
            beginTabEdit(tab, card: true)
        }
    }
}

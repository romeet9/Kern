import SwiftUI

// The column's foot with one menu for its buttons (Preferences.barMenu): the
// space and its colour together in one pill, Claude at the other end, and
// Bookmarks, Extensions, Downloads and Settings behind three dots, in a
// circle beside the address, or at the foot when the address isn't there.

extension Preferences {
    /// Buttons at the top (doorsUp) lays the foot out its own way.
    var usesBarMenu: Bool { barMenu && sidebar && !doorsUp }

    /// The dots stand beside the address: only where it keeps room for a
    /// site's name. Otherwise they are at the foot.
    func menuAtAddress(width: CGFloat) -> Bool {
        usesBarMenu && addressLine && !toolbar && !iconColumn && !iconsOpened && width >= BarMenu.leastWidth
    }
}

/// The three dots. The lists they open hang from them, so the doors that
/// carry those lists aren't drawn anywhere else.
struct BarMenu: View {
    @ObservedObject var browser: Browser
    @ObservedObject var prefs: Preferences
    /// Beside the address: its height, round, on its ground.
    var circle = false
    /// Whether this is where the extensions' list hangs from.
    let edge: Edge
    @Environment(\.greys) private var greys
    @State private var hovering = false
    @State private var spot = Spot()

    private final class Spot { weak var view: NSView? }

    static let leastWidth: CGFloat = 180
    /// What the address gives up for the circle.
    static let room: CGFloat = MacLook.control + 6

    var body: some View {
        Button(action: open) {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(hovering ? Palette.ink : circle ? Palette.ink.opacity(0.75) : greys.muted)
                .frame(width: circle ? MacLook.control : 26, height: circle ? MacLook.control : 26)
                .background {
                    if circle {
                        Circle().fill(hovering ? greys.wash : greys.hover)
                            .overlay(Circle().strokeBorder(Palette.edge, lineWidth: 1))
                    } else {
                        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(hovering ? greys.hover : .clear)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.quick, value: hovering)
        .help("More")
        .accessibilityLabel("More")
        .background(MenuSpot { spot.view = $0 })
        .background {
            // Not drawn: what the bookmarks and the extensions hang from.
            if !prefs.toolbar, !prefs.extensionsAtTopShown {
                ExtensionSlot(browser: browser, edge: edge, room: 0, puzzle: false).allowsHitTesting(false)
            }
        }
        .modifier(BookmarksHang(browser: browser, edge: edge, on: !prefs.hidesBookmarksDoor))
    }

    private func open() {
        guard let view = spot.view, view.window != nil else { return }
        let menu = Self.menu(for: browser)
        // Under the button, or over it at the foot, as the Mac turns it.
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: view.isFlipped ? view.bounds.maxY + 6 : -6), in: view)
    }

    private final class Run: NSObject {
        let run: () -> Void
        init(_ run: @escaping () -> Void) { self.run = run }
        @objc func fire() { run() }
    }

    static func menu(for browser: Browser) -> NSMenu {
        let menu = NSMenu()
        func add(_ title: String, _ symbol: String, key: String = "", _ run: @escaping () -> Void) {
            // Once the menu has gone: a popover shown while it tracks closes with it.
            let act = Run { DispatchQueue.main.async(execute: run) }
            let item = NSMenuItem(title: title, action: #selector(Run.fire), keyEquivalent: key)
            item.target = act
            item.representedObject = act
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            item.showImageAlways()
            menu.addItem(item)
        }
        if !browser.prefs.hidesBookmarksDoor {
            add("Bookmarks", "bookmark") { [weak browser] in browser?.toggleBookmarks() }
        }
        if #available(macOS 15.4, *), !browser.prefs.hidesExtensionsDoor {
            add("Extensions", "puzzlepiece.extension") { [weak browser] in browser?.toggleExtensionsMenu() }
        }
        add("Downloads", "arrow.down.circle") { [weak browser] in browser?.showDownloads(toggles: true) }
        menu.addItem(.separator())
        add("Settings…", "gearshape", key: ",") { [weak browser] in browser?.tuning = true }
        add("Choose Buttons…", "switch.2") { [weak browser] in
            browser?.settingsPage = .buttons
            browser?.tuning = true
        }
        return menu
    }
}

/// The bookmarks' list, or the card for one, hanging from what stands for
/// the bookmarks' button (BookmarkDoor hangs its own).
private struct BookmarksHang: ViewModifier {
    @ObservedObject var browser: Browser
    let edge: Edge
    let on: Bool

    func body(content: Content) -> some View {
        content.popover(isPresented: Binding(get: { on && browser.bookmarksOpen }, set: { browser.bookmarksOpen = $0 }), hangingFrom: edge) {
            if let id = browser.bookmarkCard {
                BookmarkCard(browser: browser, bookmarks: browser.bookmarks, id: id)
            } else {
                BookmarksDropdown(browser: browser, bookmarks: browser.bookmarks)
            }
        }
    }
}

/// The view under a button, for a menu to open at.
private struct MenuSpot: NSViewRepresentable {
    let found: (NSView) -> Void

    final class Under: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    func makeNSView(context: Context) -> Under {
        let view = Under()
        found(view)
        return view
    }

    func updateNSView(_ view: Under, context: Context) { found(view) }
}

/// The space and its colour, side by side: the icon opens the space's menu,
/// the dot its colours.
struct SpacePill: View {
    @ObservedObject var browser: Browser
    var vertical = false
    /// A button for each space in it (SpaceButtons) rather than the one.
    var buttons = false
    var width: CGFloat = 0
    /// Without the colour: a column too narrow for both.
    var plain = false
    let pick: () -> Void
    @Environment(\.greys) private var greys
    @State private var hovering = false

    var body: some View {
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            if buttons {
                SpaceButtons(browser: browser, vertical: vertical, squeezes: !vertical, plus: false, width: width)
            } else {
                SpaceDot(browser: browser, bare: true)
            }
            if !plain { dot }
        }
        .padding(vertical ? .vertical : .horizontal, 2)
        .background(Capsule().fill(greys.hover))
        .overlay(Capsule().strokeBorder(Palette.edge, lineWidth: 1).allowsHitTesting(false))
    }

    /// The colour as it was picked, not as the column's ground softens it.
    private var colour: Color? {
        let space = browser.washSpace, dots = DotField.dots(of: space)
        guard space.tint != nil, !dots.isEmpty else { return nil }
        return SpaceLookPicker.colour(DotField.hex(at: dots[DotField.main(of: dots.count)]))
    }

    private var dot: some View {
        Button(action: pick) {
            SpaceColourDot(colour: colour, ring: true)
                .scaleEffect(hovering ? 1.12 : 1)
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.quick, value: hovering)
        .help("Change Color")
        .accessibilityLabel("Change Color")
    }
}

/// A round colour, or, for none, an empty ring with a line through it.
struct SpaceColourDot: View {
    let colour: Color?
    var ring = false
    var size: CGFloat = 14
    @Environment(\.greys) private var greys

    var body: some View {
        if let colour {
            Circle().fill(colour)
                .frame(width: size, height: size)
                .background { if ring { Circle().fill(.white).padding(-2).shadow(color: .black.opacity(0.2), radius: 1.5, y: 0.5) } }
        } else {
            Image(systemName: "circle.slash")
                .font(.system(size: size - 1, weight: .regular))
                .foregroundStyle(greys.muted)
        }
    }
}

/// The other spaces, a small dot each in its own colour.
struct OtherSpaces: View {
    @ObservedObject var browser: Browser
    /// How many there is room for.
    let most: Int

    var body: some View {
        let here = browser.spaceHeading ?? browser.spaceID
        HStack(spacing: 0) {
            ForEach(browser.spaces.filter { $0.id != here }.prefix(max(0, most))) { space in
                One(space: space) { browser.goToSpace(space.id) }
            }
        }
    }

    static let step: CGFloat = 16

    private struct One: View {
        let space: Space
        let go: () -> Void
        @Environment(\.greys) private var greys
        @State private var hovering = false

        var body: some View {
            Button(action: go) {
                Circle().fill(space.tint ?? greys.muted)
                    .frame(width: 7, height: 7)
                    .scaleEffect(hovering ? 1.35 : 1)
                    .frame(width: OtherSpaces.step, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .animation(Motion.quick, value: hovering)
            .help(space.name)
            .accessibilityLabel(space.name)
        }
    }
}

/// The colours in a row where the foot's buttons were: none, the eight, and
/// the whole field (SpaceLookPicker) behind the last. The column changes as
/// one is picked; a click anywhere else, or Escape, puts them away.
struct QuickColours: View {
    @ObservedObject var browser: Browser
    let done: () -> Void
    @Environment(\.greys) private var greys
    @State private var watch: Any?
    @State private var frame: CGRect = .zero

    /// The least column they fit across.
    static let leastWidth: CGFloat = 200

    var body: some View {
        let space = browser.space
        let dots = DotField.dots(of: space)
        HStack(spacing: 0) {
            Cell(name: "No Color", on: space.tint == nil, act: { choose(nil) }) {
                SpaceColourDot(colour: nil, size: 14)
            }
            ForEach(DotField.row, id: \.self) { at in
                let place = DotField.point(turn: Double(at) * 36)
                Cell(name: DotField.ring[at].name, on: dots.count == 1 && DotField.distance(dots[0], place) < 3, act: { choose(at) }) {
                    Circle().fill(SpaceLookPicker.colour(DotField.ring[at].hex)).frame(width: 14, height: 14)
                }
            }
            Cell(name: "More Colors…", on: false, act: more) {
                Image(systemName: "circle.grid.3x3.fill").font(.system(size: 11)).foregroundStyle(greys.muted)
            }
        }
        .padding(.horizontal, 3)
        .frame(height: 28)
        .background(Capsule().fill(greys.hover))
        .overlay(Capsule().strokeBorder(Palette.edge, lineWidth: 1).allowsHitTesting(false))
        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { frame = $0 }
        .onAppear(perform: listen)
        .onDisappear(perform: deafen)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Space Colors")
    }

    static func pick(_ at: Int?, in browser: Browser) {
        let space = browser.space
        guard let at, let gradient = DotField.gradient([DotField.point(turn: Double(at) * 36)], keeping: space.gradient) else {
            return browser.chooseLook(space.id, .none)
        }
        let first = space.tint == nil
        browser.setSpaceGradient(space.id, to: gradient)
        // A first colour shows well enough to be seen as chosen.
        if first, space.strength == nil { browser.setSpaceStrength(space.id, to: .rich) }
    }

    private func choose(_ at: Int?) { withAnimation(Motion.quick) { Self.pick(at, in: browser) } }

    private func more() {
        SpaceLookPopover.anchor = NSEvent.mouseLocation
        SpaceLookPopover.show(for: browser)
    }

    private func listen() {
        deafen()
        watch = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { event in
            MainActor.assumeIsolated {
                if event.type == .keyDown {
                    guard event.keyCode == 53, !SpaceLookPopover.isShown else { return event }
                    done()
                    return nil
                }
                // The field's own card is another window: picking there keeps these.
                guard let window = event.window, window === browser.window, let view = window.contentView else { return event }
                let at = event.locationInWindow
                if !frame.insetBy(dx: -4, dy: -4).contains(CGPoint(x: at.x, y: view.bounds.height - at.y)) { done() }
                return event
            }
        }
    }

    private func deafen() {
        if let watch { NSEvent.removeMonitor(watch) }
        watch = nil
    }

    private struct Cell<Mark: View>: View {
        let name: String
        let on: Bool
        let act: () -> Void
        @ViewBuilder let mark: () -> Mark
        @State private var hovering = false

        var body: some View {
            Button(action: act) {
                mark()
                    .background { if on { Circle().fill(.white).padding(-2.5).shadow(color: .black.opacity(0.22), radius: 2, y: 1) } }
                    .scaleEffect(hovering ? 1.15 : 1)
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .animation(Motion.quick, value: hovering)
            .animation(Motion.quick, value: on)
            .help(name)
            .accessibilityLabel(name)
            .accessibilityAddTraits(on ? .isSelected : [])
        }
    }
}

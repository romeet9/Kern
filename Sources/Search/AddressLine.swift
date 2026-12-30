import AppKit
import SwiftUI

// The address of the page in front, always in sight, for whoever wants it
// (Settings › Appearance › Window › Always show the address bar, #1227,
// #1240), with the site card's button at its end. Off unless asked for:
// Search shows the address when you go to change it, with ⌘L. On, it sits
// at the top of the column, as tall as a tab and in line with them, or
// before the tabs across the top, Small or Medium. With the tabs down a
// side it can go above the page instead, in a row of its own with back,
// forward and reload before it and the extensions after (Toolbar.swift).
//
// A click there is ⌘L's editing, in place: the same field, the address in
// it to type over, and the same suggestions hanging under the line rather
// than in the middle of the page (Browser.inlineEdit). ⌘L can use this line
// or the floating field (#2200). A click anywhere else puts editing away,
// as Escape does. Search's own pages show their own address, and a tab with
// nothing in it what to type.

enum AddressWidth: String, CaseIterable, Identifiable {
    case small, medium

    var id: String { rawValue }

    var title: String {
        switch self {
        case .small: return "Small"
        case .medium: return "Medium"
        }
    }

    var width: CGFloat {
        switch self {
        case .small: return 190
        case .medium: return 340
        }
    }
}

/// Where the address sits with the tabs down a side (Preferences.addressPlace).
enum AddressPlace: String, CaseIterable, Identifiable {
    case side, page

    var id: String { rawValue }

    var title: String {
        switch self {
        case .side: return "Sidebar"
        case .page: return "Above the page"
        }
    }
}

struct AddressLine: View {
    @ObservedObject var browser: Browser
    /// A tab's height in the column; the row's across the top.
    var height: CGFloat = 28
    /// With Show only the site, the site leans towards the window's middle,
    /// as Arc's does above the page. Not in the column, where the window's
    /// middle is off past the line's end: there it sits in the line's
    /// middle and stays there (#2339, #2394).
    var towardsWindow = true
    var trailing: AnyView? = nil
    /// The site card under the button's end of the line rather than its
    /// start: across the top, where the line is a row's width (#1967).
    var cardAtEnd = false
    /// One page of a split's own line (PaneToolbar); nil, the page in front.
    var tab: Tab? = nil

    /// The room after it, before the tabs across the top.
    static let after: CGFloat = 8

    /// The words as last drawn and the width they ask for, and the line
    /// round them, in the window. Test runs only.
    @MainActor static var drawn: (label: CGRect, wants: CGFloat)?
    @MainActor static var drawnLine: CGRect?
    /// How the line last drew the site, for the bench. Test runs only.
    @MainActor static var drawnLook: Look?

    /// How the site is drawn. Show only the site centres it, as Arc's line
    /// above the page; with the column's Arc look on as well, the column's
    /// line is Arc's pill instead (#2578): the site at the start on a soft
    /// filled ground, the copy link at the end under the pointer.
    enum Look: String { case full, centred, pill }

    static func look(siteOnly: Bool, arc: Bool, inColumn: Bool) -> Look {
        guard siteOnly else { return .full }
        return arc && inColumn ? .pill : .centred
    }

    /// Where the words are cut when they don't fit. The site alone (Show
    /// only the site, Arc's pill) loses its start, never its end: the end is
    /// the part that says whose site it is, so in a narrow column
    /// paypal.com.evil.example reads "…evil.example", never "paypal.com…".
    /// A whole address on the web is cut in its path first (see addressParts);
    /// any other keeps its middle cut.
    static func truncation(siteOnly: Bool) -> Text.TruncationMode { siteOnly ? .head : .middle }

    /// The port kept after a host written right to left: its digits otherwise
    /// join the host's run and read before it. Only in the words drawn.
    static func portAfterHost(_ shown: String) -> String {
        let start = shown.range(of: "://")?.upperBound ?? shown.startIndex
        let end = shown[start...].firstIndex(where: { "/?#".contains($0) }) ?? shown.endIndex
        guard let colon = shown[start..<end].lastIndex(of: ":") else { return shown }
        let digits = shown[shown.index(after: colon)..<end]
        guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return shown }
        return shown[..<colon] + "\u{200E}" + shown[colon...]
    }

    /// Keep the scheme and authority ahead of the less useful path.
    /// These are displayed words, not a new address to navigate to or copy.
    static func addressParts(_ shown: String) -> (scheme: String, authority: String, rest: String)? {
        guard let marker = shown.range(of: "://"),
              ["http", "https"].contains(shown[..<marker.lowerBound].lowercased()) else { return nil }
        // On the web a backslash ends the site as a slash does.
        let end = shown[marker.upperBound...].firstIndex(where: { "/?#\\".contains($0) }) ?? shown.endIndex
        guard end > marker.upperBound else { return nil }
        return (String(shown[..<marker.upperBound]), String(shown[marker.upperBound..<end]), String(shown[end...]))
    }

    /// The words without the direction marks they are drawn with, as they
    /// are read aloud.
    static func unmarked(_ shown: String) -> String { shown.replacingOccurrences(of: "\u{200E}", with: "") }

    /// A whole web address: all of it; else the site whole and what fits of
    /// the path; else the site alone, cut at its start: its end is the part
    /// that says whose site it is.
    struct Whole: View {
        let shown: String
        /// Leave out https://, as Safari does: http:// is still said.
        var quiet = false

        var body: some View {
            let marked = shown.hasPrefix("\u{200E}")
            let direction = marked ? "\u{200E}" : ""
            if let parts = AddressLine.addressParts(marked ? String(shown.dropFirst()) : shown) {
                let scheme = quiet && parts.scheme == "https://" ? "" : parts.scheme
                ViewThatFits(in: .horizontal) {
                    Text(verbatim: direction + scheme + parts.authority + parts.rest).fixedSize(horizontal: true, vertical: false)
                    HStack(spacing: 0) {
                        Text(verbatim: direction + scheme + parts.authority)
                            .fixedSize(horizontal: true, vertical: false)
                        Text(verbatim: direction + parts.rest)
                            .truncationMode(.tail)
                            .frame(minWidth: 24, idealWidth: 24, maxWidth: .infinity, alignment: .leading)
                    }
                    HStack(spacing: 0) {
                        Text(verbatim: direction + scheme)
                            .fixedSize(horizontal: true, vertical: false)
                        Text(verbatim: direction + parts.authority)
                            .truncationMode(.head)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: AddressLine.unmarked(shown)))
            }
        }
    }

    /// A split pane keeps its own address. The shared line follows the
    /// page already in view, even before its space takes the keys.
    var displayedTab: Tab? { tab ?? browser.pageAhead ?? browser.active }

    var body: some View {
        SwipeSided(side: browser.aheadDrawn) { _ in
            ZStack {
                if let shown = displayedTab {
                    Shown(browser: browser, prefs: browser.prefs, tab: shown, pane: tab != nil,
                          height: height, trailing: trailing, cardAtEnd: cardAtEnd, towardsWindow: towardsWindow)
                        .id(shown.id)
                        .transition(.opacity)
                }
            }
        }
    }

    private struct Shown: View {
        @ObservedObject var browser: Browser
        @ObservedObject var prefs: Preferences
        @ObservedObject var tab: Tab
        /// A split page's own line: only the line of the page in front edits.
        let pane: Bool
        let height: CGFloat
        let trailing: AnyView?
        let cardAtEnd: Bool
        let towardsWindow: Bool
        @Environment(\.greys) private var greys
        /// Across the top of the window: a capsule of glass.
        @Environment(\.glassRow) private var glass
        @State private var frame: CGRect = .zero
        @State private var hovered = false
        /// The pill's link just copied: a check for a moment, as Arc's.
        @State private var copied = false
        @State private var copies = 0
        /// Where the site's room is, for centring it on the window.
        @State private var middle: CGRect = .zero
        /// How wide the site and its link are, in that room.
        @State private var site: CGFloat = 0
        @State private var clicks: Any?
        /// The line and its site button, for the site card to hang under.
        @State private var line = ViewAnchor.Box()
        @State private var options = ViewAnchor.Box()

        /// The capsule at the head of the column of tabs (MacLook).
        private var column: Bool { !towardsWindow && !glass }
        /// The magnifying glass, the larger type and the quiet https:// of
        /// the row above the page, in the column too.
        private var kit: Bool { glass || column }
        /// A page sent in the clear. The column shows only the site at rest,
        /// so the http:// that said so is a mark instead.
        private var unsafe: Bool { column && tab.isWeb && pageURL?.scheme?.lowercased() == "http" && !local }
        private var local: Bool {
            guard let host = pageURL?.host()?.lowercased() else { return false }
            return host == "localhost" || host.hasSuffix(".localhost") || host == "127.0.0.1" || host == "::1" || host == "[::1]"
        }

        private var pageURL: URL? { tab.page?.url ?? tab.address }
        private var address: String { pageURL?.absoluteString ?? "" }

        /// With Show only the site: the host without www., for a web page;
        /// anything else as it is.
        /// Read left to right whatever its letters, as the fields are: a host
        /// that starts with a right-to-left label otherwise turns the whole
        /// line around, and its labels read in another order.
        private var shown: String {
            let text = pageURL.map { Address.displayed($0, siteOnly: siteOnly && tab.isWeb) } ?? ""
            return text.allSatisfy(\.isASCII) ? text : "\u{200E}" + AddressLine.portAfterHost(text)
        }

        /// Only the site beside the tabs across the top, where there is room
        /// for no more, and in the column until the pointer is on it.
        private var siteOnly: Bool { prefs.siteOnlyAddress || (glass && !prefs.sidebar) || (column && !hovered) }

        /// Arc's line: only the site, with no field around it at rest.
        private var bare: Bool { prefs.siteOnlyAddress && tab.isWeb && !address.isEmpty }

        private var look: AddressLine.Look {
            AddressLine.look(siteOnly: prefs.siteOnlyAddress, arc: prefs.usesArcSidebar, inColumn: !towardsWindow)
        }

        /// Arc's pill (see Look): only for a web page's site; an empty tab
        /// or Search's own page keeps the line it had.
        private var pill: Bool { look == .pill && bare }

        /// The words, and dragged out, the page's link (#2447). Nothing to
        /// drag on Search's own pages or in a tab with nothing in it.
        @ViewBuilder private var label: some View {
            if let link = Browser.draggedLink(URL(string: address), named: Browser.ownTitle(of: tab)) {
                words.onDrag { link }
            } else {
                words
            }
        }

        /// Short where the line is: beside the tabs across the top.
        private var prompt: String { column || glass && !prefs.sidebar ? "Search" : "Search or enter address" }

        private var words: some View {
            Group {
                if !bare, AddressLine.addressParts(AddressLine.unmarked(shown)) != nil {
                    Whole(shown: shown, quiet: kit)
                } else {
                    Text(address.isEmpty ? prompt : shown)
                        .truncationMode(AddressLine.truncation(siteOnly: bare || (siteOnly && tab.isWeb)))
                        .accessibilityLabel(Text(verbatim: address.isEmpty ? prompt : AddressLine.unmarked(shown)))
                }
            }
                .font(.system(size: bare || kit ? 13 : 12, weight: !column && (bare || glass) ? .medium : .regular))
                .foregroundStyle(address.isEmpty ? (kit ? greys.muted : greys.faint) : bare || kit || prefs.highContrastText ? Palette.ink : greys.muted)
                .lineLimit(1)
                // Where it is drawn, for the bench (`columnscroll`). Test runs only.
                .background {
                    if Store.testing {
                        Color.clear
                            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { label in
                                let wants = NSAttributedString(string: address.isEmpty ? prompt : shown,
                                                               attributes: [.font: NSFont.systemFont(ofSize: bare || kit ? 13 : 12, weight: !column && (bare || glass) ? .medium : .regular)]).size().width
                                AddressLine.drawn = (label, wants)
                            }
                    }
                }
        }

        /// How far the site moves to sit at the window's middle, no further
        /// than a quarter of its room either way, nor past the room's edge:
        /// in the column, the window's middle is off past the line's end
        /// (#2339).
        private var toCentre: CGFloat {
            // Read when the body is, so a stale answer stood until the
            // pointer came over the line and moved the site then (#2394):
            // in the column, no lean at all.
            guard towardsWindow, let width = line.view?.window?.contentView?.bounds.width, middle.width > 0 else { return 0 }
            let shift = width / 2 - middle.midX
            let most = min(middle.width / 4, max(0, (middle.width - site) / 2))
            return min(max(shift, -most), most)
        }

        private var editing: Bool { browser.editingInline && browser.activeID == tab.id }

        var body: some View {
            HStack(spacing: column && kit ? MacLook.iconGap(prefs) : column ? 8 : 6) {
                if kit {
                    Image(systemName: unsafe && !editing ? "lock.slash" : "magnifyingglass")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(greys.muted)
                        // In the column, over the tabs' icons.
                        .frame(width: column ? MacLook.icon(prefs) : nil)
                        .help(unsafe && !editing ? "This page isn't encrypted" : "")
                        .accessibilityLabel(Text("Not secure"))
                        .accessibilityHidden(!unsafe || editing)
                }
                if editing {
                    AddressField(browser: browser, size: kit ? 13 : 12)
                    if column { ClearTyped(browser: browser, typing: browser.typing) }
                } else if pill {
                    label
                    Spacer(minLength: 0)
                    if let trailing { trailing }
                    if hovered || copied {
                        button(copied ? "checkmark" : "link", help: copied ? "Copied" : "Copy Address") { copyFromPill() }
                            .transition(.opacity)
                    }
                    siteCard.opacity(hovered ? 1 : 0.5)
                } else {
                    // Show only the site, as Arc with Show Full URLs off: the
                    // site centred, a link before it that copies the whole
                    // address. A click on the line still edits the full one.
                    if prefs.siteOnlyAddress, !column {
                        // Centred on the window, not between the buttons, as
                        // Arc's: in full screen, right under the notch. A
                        // split page's own line, on its page.
                        HStack(spacing: 2) {
                            if tab.isWeb {
                                button("link", help: "Copy Address") { browser.copyAddress(of: tab) }
                            }
                            label
                        }
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { site = $0 }
                        .frame(maxWidth: .infinity)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { middle = $0 }
                        .offset(x: pane ? 0 : toCentre)
                    } else {
                        label
                        Spacer(minLength: 0)
                    }
                    if let trailing { trailing }
                    // The site card (#1240), for a page on the web.
                    if tab.isWeb { siteCard }
                }
            }
            .font(.system(size: 12))
            .padding(.leading, kit && !column ? 12 : 10)
            .padding(.trailing, editing || !tab.isWeb ? 10 : kit ? 8 : 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: height)
            // With Show only the site, Arc's bare line: the site on the
            // row's own ground, the field's grey only under the pointer
            // and while it's typed in.
            // Arc's pill keeps a ground of its own at rest, a shade more
            // under the pointer.
            .background(kit ? Color.clear : pill && !editing ? greys.hover.opacity(hovered ? 1 : 0.6)
                         : bare && !editing && !hovered ? .clear : greys.hover,
                        in: RoundedRectangle(cornerRadius: pill ? 10 : 9, style: .continuous))
            .modifier(GlassField(on: glass, editing: editing))
            .modifier(ColumnField(on: column, editing: editing, hovered: hovered))
            .animation(.easeOut(duration: 0.15), value: hovered)
            .animation(.easeOut(duration: 0.15), value: copied)
            .onHover { hovered = $0 }
            .background(ViewAnchor(box: line))
            .contentShape(Rectangle())
            .onTapGesture {
                // One fading out, or whose space isn't here yet, edits nothing:
                // the field would be another page's.
                guard pane || browser.activeID == tab.id else { return }
                // A split page's line edits that page's address.
                if pane, browser.activeID != tab.id { browser.focusPane(tab) }
                // Or over the page, as Arc's (Preferences.floatingAddressOnClick).
                if !browser.editing {
                    let floating = prefs.floatingAddressOnClick
                    browser.edit(inAddressLine: !floating, floating: floating)
                }
            }
            .shortcutHelp("Type an address or a search", "file.openAddress")
            // ⌘L's suggestions, hanging under the line at its width.
            .overlay(alignment: .topLeading) {
                if editing {
                    Omnibox(browser: browser, over: false, listOnly: frame.width)
                        .environment(\.glassRow, false)
                        .offset(y: height + 4)
                }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                frame = $0
                if Store.testing {
                    AddressLine.drawnLine = $0
                    AddressLine.drawnLook = pill ? .pill : look == .pill ? .centred : look
                }
            }
            .onChange(of: editing, initial: true) { _, on in watch(on) }
            .onDisappear { watch(false) }
        }

        /// While it is being typed in, a click anywhere but the line and its
        /// suggestions puts it away, as Escape does; the click goes on to
        /// whatever it was for.
        private func watch(_ on: Bool) {
            if let clicks { NSEvent.removeMonitor(clicks) }
            clicks = nil
            guard on else { return }
            clicks = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
                MainActor.assumeIsolated {
                    guard browser.editingInline, let view = event.window?.contentView else { return }
                    let at = event.locationInWindow
                    let point = CGPoint(x: at.x, y: view.bounds.height - at.y)
                    // The line, and the room under it its suggestions take:
                    // a row is about 44 points, the list's edge 12 more.
                    let below = browser.offers.isEmpty ? 0 : CGFloat(browser.offers.count) * 44 + 16
                    let room = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: frame.height + below)
                    guard !room.contains(point) else { return }
                    browser.dismiss()
                }
                return event
            }
        }

        /// The site card's button (#1240).
        private var siteCard: some View {
            button(column ? "switch.2" : "slider.horizontal.3", help: "Site Settings") {
                guard let under = line.view, let from = options.view else { return }
                SiteCardPanel.toggle(for: tab, in: browser, under: under, button: from, trailing: cardAtEnd)
            }
            .background(ViewAnchor(box: options))
        }

        /// The whole address copied from the pill, its check shown a moment;
        /// a second copy meanwhile keeps it up from then.
        private func copyFromPill() {
            browser.copyAddress(of: tab)
            copied = true
            copies += 1
            let copy = copies
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                if copy == copies { copied = false }
            }
        }

        private func button(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
            Button(action: action) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(greys.muted)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(help)
        }
    }
}

/// The address as a capsule of glass, ringed in blue while it is typed in.
private struct GlassField: ViewModifier {
    let on: Bool
    let editing: Bool

    func body(content: Content) -> some View {
        if on {
            content
                .modifier(GlassShape(shape: Capsule()))
                .overlay { if editing { Capsule().strokeBorder(Palette.accent, lineWidth: 2).allowsHitTesting(false) } }
        } else {
            content
        }
    }
}

/// The address at the head of the column: a plain capsule on the column's own
/// ground, darker under the pointer, ringed in blue while it is typed in.
private struct ColumnField: ViewModifier {
    let on: Bool
    let editing: Bool
    let hovered: Bool
    @Environment(\.greys) private var greys

    func body(content: Content) -> some View {
        if on {
            content
                .background(editing ? Palette.raised : hovered ? greys.wash : greys.hover, in: Capsule())
                .overlay {
                    Capsule().strokeBorder(editing ? Palette.accent : Palette.edge, lineWidth: editing ? 2 : 1).allowsHitTesting(false)
                }
        } else {
            content
        }
    }
}

/// Empties the field while something is typed in it.
private struct ClearTyped: View {
    let browser: Browser
    @ObservedObject var typing: FieldState

    var body: some View {
        if !typing.typed.isEmpty {
            Button { browser.typed = "" } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.muted)
                    .frame(width: 20, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Clear")
            .accessibilityLabel(Text("Clear"))
        }
    }
}

/// The AppKit view under a SwiftUI one, for a window to hang beside it.
private struct ViewAnchor: NSViewRepresentable {
    final class Box { weak var view: NSView? }
    let box: Box

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        box.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { box.view = view }
}

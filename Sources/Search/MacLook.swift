import SwiftUI
import AppKit

// The look of this build: Apple's macOS 26 kit, as drawn in Figma. The
// shapes and materials the window shares: the glass its toolbar's buttons
// and address are made of, the pane the column of tabs is, and the grouped
// boxes Settings, History and Downloads list things in.
//
// Liquid Glass is macOS 26's; before it, the same shapes are drawn solid
// with a hairline, so nothing changes place.

enum MacLook {
    /// A glass button or field across the top of the window.
    static let control: CGFloat = 36
    /// Back and Forward, each half of their capsule.
    static let half: CGFloat = 34
    /// Between two pieces of glass side by side, with the tabs across the
    /// top; beside the column there is room for more.
    static let gap: CGFloat = 8
    static let wideGap: CGFloat = 12
    /// The row above the page beside the floating column: the glass on the
    /// line of the window's buttons, 26 points down, and under it the same 8
    /// points to the page as there are round the page (Metrics.cardGap).
    static let row: CGFloat = 52
    /// What the row has over its glass more than under it.
    static let rowDrop: CGFloat = 0
    /// The widest the address gets above the page.
    static let address: CGFloat = 520
    /// A grouped box's corners.
    static let box: CGFloat = 12
    /// Over the pinned squares, under the window's buttons; and between
    /// them and the tabs, where only that air tells one from the other.
    static let pinsTop: CGFloat = 8
    static let pinsFoot: CGFloat = 14
    /// The address at the head of the column (Address bar position: Sidebar):
    /// under the window's buttons, and over what comes next.
    static let addressTop: CGFloat = 4
    static let addressFoot: CGFloat = 10
    /// A tab of two lines: its height, its icon, and its title's size.
    static let tab: CGFloat = 46
    static let tabIcon: CGFloat = 22
    static let tabTitle: CGFloat = 13
    /// Beside two-line tabs, a row that has only the one: New Tab, a folder.
    static let line: CGFloat = 34
    /// The floating column's first row: the window's buttons, and back,
    /// forward and reload without a row above the page. Its middle is the
    /// middle of that row, 26 points down the window.
    static let columnTop: CGFloat = 36
    /// How far the window's buttons move, in and down, for the floating
    /// column: not at all. 26 points in and 26 down is where macOS 26 puts
    /// them in a window with a toolbar and a sidebar.
    static let lightsIn: CGFloat = 0
    static let lightsDown: CGFloat = 0
    /// A pinned site's square, and between two of them.
    static let pin: CGFloat = 46
    static let pinIcon: CGFloat = 24
    static let pinGap: CGFloat = 6
    /// The column's foot, in from its edges and up from its end. Floating,
    /// the first door stands under the tabs' icons, and is as far from the
    /// column's end as from its side: `edge` is the rows' own, and a door is
    /// 26 points wide.
    @MainActor static func foot(_ browser: Browser) -> CGFloat {
        guard browser.columnFloats else { return 17 }
        return (browser.glassUnder ? glassEdge : edge) + 10 + icon(browser.prefs) / 2 - 13
    }
    @MainActor static func footDown(_ browser: Browser) -> CGFloat { browser.columnFloats ? foot(browser) : 10 }
    /// The column's one edge: the address, the pinned squares, the lines and
    /// the rows all start and end on it. On glass no pane is drawn round the
    /// column, and the gap it stands in by read as a second margin: taken
    /// there, everything is 10 points from the window's edge and the page.
    static let edge: CGFloat = 10
    static let glassEdge: CGFloat = 2
    /// A row's icon, and between it and the title: New Tab's plus and the
    /// address's glass take the same room, so every title starts on one line.
    @MainActor static func icon(_ prefs: Preferences) -> CGFloat {
        prefs.twoLineTabs ? tabIcon : prefs.roomyTabs ? 18 : 16
    }
    @MainActor static func iconGap(_ prefs: Preferences) -> CGFloat {
        prefs.usesArcSidebar && !prefs.twoLineTabs ? 10 : 8
    }

    /// Back, forward and reload in glass, as wide as Settings leaves them:
    /// the first two share a capsule, reload is a circle of its own.
    @MainActor static func helm(_ prefs: Preferences) -> CGFloat {
        let pair = CGFloat((prefs.hidesBack ? 0 : 1) + (prefs.hidesForward ? 0 : 1)) * half
        let last: CGFloat = prefs.hidesReload ? 0 : control
        return pair + last + (pair > 0 && last > 0 ? gap : 0)
    }
}

/// Glass in a shape, that gives under the pointer.
struct GlassShape<S: Shape>: ViewModifier {
    let shape: S

    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.glassEffect(.regular.interactive(), in: shape)
        } else {
            content
                .background(Palette.raised, in: shape)
                .overlay(shape.stroke(Palette.edge, lineWidth: 1))
                .shadow(color: .black.opacity(0.08), radius: 5, y: 1)
        }
    }
}

/// The column's ground: one plain colour, standing in from the window's
/// edges. Not Liquid Glass, which takes on the colours of whatever is behind
/// it and so shaded the column from top to bottom.
struct ColumnPane: View {
    let corner: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        shape
            .fill(Palette.column)
            .overlay(shape.strokeBorder(Palette.edge, lineWidth: 1))
    }
}

/// A pinned site's square: raised off the column, brighter when it is the
/// page in front.
struct PinPane: View {
    let corner: CGFloat
    let hovering: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        shape
            .fill(Palette.raised)
            .overlay(shape.fill(Color.primary.opacity(hovering ? 0.05 : 0)))
            .overlay(shape.strokeBorder(Palette.edge, lineWidth: 1))
            .shadow(color: .black.opacity(0.07), radius: 3, y: 1)
    }
}

/// A pinned site's square at rest under Liquid Glass: the clear glass the
/// live tab stands on (LiquidTab.swift), with the same faint shade and rim
/// in a light window, where clear glass alone hardly shows.
struct PinGlass: View {
    let corner: CGFloat
    let hovering: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if #available(macOS 26, *) {
            let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
            shape
                .fill(Color.primary.opacity(hovering ? 0.06 : 0))
                .overlay(shape.strokeBorder(Color.black.opacity(scheme == .light ? 0.12 : 0), lineWidth: 0.5))
                .glassEffect(.clear.tint(scheme == .light ? Color.black.opacity(0.07) : nil), in: shape)
        } else {
            PinPane(corner: corner, hovering: hovering)
        }
    }
}

/// The ground of a tab pinned with its name, two across under the squares:
/// plain at rest, in its site's colour under the pointer and while it is the
/// page in front, which has a ring of it too. A black, white or grey site
/// takes grey for its colour.
struct PinBox: View {
    static let corner: CGFloat = 10
    /// The narrowest column with two boxes to a line; under it, one.
    static let twoAcross: CGFloat = 190

    let icon: NSImage?
    let live: Bool
    let hovering: Bool
    /// Clear glass at rest, as the pinned squares are (PinGlass).
    let glass: Bool
    /// The pane of Liquid Glass is under the live one (LiquidTab.swift).
    let lens: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.greys) private var greys

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.corner, style: .continuous)
        let tint = live || hovering ? icon.flatMap(IconBackdrop.tint) : nil
        let dark = scheme == .dark
        ZStack {
            if !(live && lens) {
                if glass { PinGlass(corner: Self.corner, hovering: false) }
                else { shape.fill(greys.bold ? greys.tile : Palette.ink.opacity(0.07)) }
            }
            if live {
                shape.fill(tint.map { $0.opacity(dark ? 0.42 : 0.24) } ?? Palette.ink.opacity(0.12))
                shape.strokeBorder(tint.map { $0.opacity(0.9) } ?? Palette.ink.opacity(0.4), lineWidth: 1.5)
            } else if hovering {
                shape.fill(tint.map { $0.opacity(dark ? 0.32 : 0.2) } ?? Palette.ink.opacity(0.08))
            }
        }
    }

    /// Where each box goes: two to a line, and an odd last one the whole
    /// line, so no place is left empty and its name has the room.
    static func cells(_ count: Int, room: CGFloat, height: CGFloat) -> [CGRect] {
        let gap = MacLook.pinGap
        let across = room >= twoAcross ? 2 : 1
        let half = max(20, (room - CGFloat(across - 1) * gap) / CGFloat(across))
        return (0..<max(0, count)).map { index in
            let alone = index == count - 1 && index % across == 0
            return CGRect(x: CGFloat(index % across) * (half + gap), y: CGFloat(index / across) * (height + gap),
                          width: alone ? max(20, room) : half, height: height)
        }
    }
}

/// The line between two of the column's groups: the pinned squares, the tabs
/// pinned as rows, and the tabs that come and go. In a little from the edges
/// of the rows, and midway between what is seen over and under it: a square shows
/// its own edge, a row only its icon, further in the taller the rows are.
struct GroupRule: View {
    /// Each dash, and the room between two.
    private static let dash = CGSize(width: 6, height: 1.5)
    private static let gap: CGFloat = 4
    /// Left clear at each end, so the line stands in from the rows' edges;
    /// none in the column of icons, where so little would be left.
    private static let short: CGFloat = 15
    @Environment(\.colorSchemeContrast) private var contrast
    static let besideRow: CGFloat = 8
    static func underSquares(row: CGFloat, icon: CGFloat) -> CGFloat {
        besideRow + max(0, ((row - icon) / 2).rounded() - 2)
    }

    var body: some View {
        // Dashes, faint: enough to part the groups, and quieter than a line.
        Canvas { context, size in
            // As many as fit between the ends, evenly.
            let inset = size.width >= 6 * Self.short ? Self.short : 0
            let room = size.width - 2 * inset
            let count = max(2, Int(((room + Self.gap) / (Self.dash.width + Self.gap)).rounded()))
            let step = (room - Self.dash.width) / CGFloat(count - 1)
            var dashes = Path()
            for index in 0..<count {
                let at = CGPoint(x: inset + CGFloat(index) * step, y: (size.height - Self.dash.height) / 2)
                dashes.addRoundedRect(in: CGRect(origin: at, size: Self.dash),
                                      cornerSize: CGSize(width: Self.dash.height / 2, height: Self.dash.height / 2))
            }
            context.fill(dashes, with: .color(Palette.ink.opacity(contrast == .increased ? 0.5 : 0.2)))
        }
            .frame(height: Self.dash.height)
            .frame(height: 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// What a two-line tab says at its end while it is neither loading nor under
/// the pointer: that it plays, how much waits in it, that it sleeps.
struct TabEnd: View {
    @ObservedObject var tab: Tab
    let hovering: Bool
    let asleep: Bool

    var body: some View {
        HStack(spacing: 6) {
            if CornerSpeaker.shows(for: tab) { CornerSpeaker(tab: tab, size: 20, plain: true) }
            if !hovering {
                if let count = tab.unread {
                    Text(count)
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(Palette.muted)
                        .accessibilityLabel(Text("\(count) unread"))
                }
                if asleep {
                    Image(systemName: "moon.fill")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Palette.muted)
                        .accessibilityLabel(Text("Asleep"))
                }
            }
        }
        .fixedSize()
    }

    /// The room it takes, kept clear of the title.
    static func width(_ tab: Tab, asleep: Bool) -> CGFloat {
        let count = tab.unread.map { CGFloat($0.count) * 7 } ?? 0
        let parts = [CornerSpeaker.shows(for: tab) ? 20 : 0, count, asleep ? 13 : 0].filter { $0 > 0 }
        return parts.isEmpty ? 0 : parts.reduce(0, +) + CGFloat(parts.count - 1) * 6
    }
}

extension Tab {
    /// The site under a two-line tab's title: nil for Search's own pages, a
    /// file, or a tab with nowhere to be yet.
    var siteLine: String? {
        guard let at = restAddress, let scheme = at.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = at.host(), !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// The site's own name, where its title says it ("Blog | WebKit" at
    /// webkit.org is WebKit), with what waits in front: for a pinned box,
    /// too narrow for most whole titles. nil for a tab you named, or a title
    /// that doesn't say it.
    var siteName: String? {
        guard (name ?? "").isEmpty, page == nil, let host = siteLine else { return nil }
        func plain(_ text: some StringProtocol) -> String { text.lowercased().filter { $0.isLetter || $0.isNumber } }
        let parts = host.split(separator: ".").dropLast().map(plain)
        guard !parts.isEmpty else { return nil }
        let names = Set(parts + [parts.joined(), parts.reversed().joined()])
        var title = labelWithoutCount
        for mark in [" | ", " · ", " • ", " – ", " — ", " - ", ": "] {
            title = title.replacingOccurrences(of: mark, with: "\n")
        }
        guard let said = title.split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) })
            .first(where: { names.contains(plain($0)) }) else { return nil }
        return unread.map { "(\($0)) \(said)" } ?? said
    }

    /// The title without the count at its front, which a two-line tab says
    /// at its end.
    var labelWithoutCount: String {
        guard unread != nil, Unread.count(in: label) != nil, let close = label.firstIndex(of: ")") else { return label }
        let rest = label[label.index(after: close)...].trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? label : rest
    }
}

private struct GlassRowKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Whether the buttons and the address here are glass: across the top of
    /// the window, never in the column or in what hangs from them.
    var glassRow: Bool {
        get { self[GlassRowKey.self] }
        set { self[GlassRowKey.self] = newValue }
    }
}

import AppKit
import SwiftUI
import WebKit

// The window as glass, as Arc and Zen have it: the ground the page's card
// and the column sit on lets what is behind the window through, blurred,
// under a tint and a grain. Only for whoever turns it on (Settings ›
// Appearance › Window › Glass); off, nothing here is drawn and the window
// is as opaque as it always was.
//
// In either layout. The glass is laid once, under everything, as the
// window's ground; the column and the bookmarks bar, which paint a ground
// of their own, leave it out while there is glass, and the page stays as
// opaque as it always is. Not in full screen, where there is nothing
// behind the window to see, and not for a folded column (see glassUnder),
// which is out over the page when it shows at all, where the desktop would
// show through the page.
//
// The layers, bottom up: the Mac's own blur of what is behind the window,
// the tint and the grain. The tint is the space's own colour or gradient:
// the wash the column, the strip and the bars lay over a solid ground is
// far too faint to read on glass, so on glass they leave it out and the
// glass wears the colour instead, once, under all of them. Transparency
// takes the colour off, down to the glass alone; the blur is always whole.
// Transparency and Grain are chosen where the colour is, in the space's
// Colour… (see SpaceLookPicker), and hold for every space; with spaces off,
// where there is no Colour…, in Settings under Glass.

extension Browser {
    /// Whether this window is glass right now.
    var glassy: Bool { prefs.glass && !fullScreen }

    /// Settings › Glass › Pages on the glass, and the glass on now: the
    /// stage under the pages is left clear, as for a Home background.
    var pagesOnGlass: Bool { glassy && prefs.glassPages }

    /// Settings › Glass › Glass behind Claude, and the glass on now: Claude
    /// beside the page leaves out its ground, as the column does, and both
    /// show the one glass laid under the window.
    var claudeOnGlass: Bool { glassy && prefs.glassClaude }

    /// Whether the column lies on the glass, and so leaves out a ground of
    /// its own: not while it is folded, when it is out over the page
    /// whenever it shows, sliding out or back in included.
    var glassUnder: Bool { glassy && !folded }

    /// The column on its way off the glass with ⌘S, over the page that
    /// already has its room, sliding or fading: it brings the glass along,
    /// a pane of its own. Left to the window's, it had none while the page
    /// waited to be drawn, and the page, white, showed through it; folded,
    /// mid-slide, it took the opaque ground of a column out over the page,
    /// and snapped from glass to a flat colour (idea 1317). Frosted either
    /// way: Liquid Glass of its own would bend the page under it.
    var columnGlass: Bool { glassy && leavingOnGlass }

    /// Whether the column lays its own opaque ground and wash.
    var columnGround: Bool { !glassUnder && !columnGlass }

    /// The column wearing the glass while it leaves, or back to what it
    /// wears at rest: at once, or `after` the slide.
    func leaveOnGlass(_ on: Bool, after delay: TimeInterval = 0) {
        leaveTicket += 1
        let ticket = leaveTicket
        let set = { [weak self] in
            guard let self, ticket == self.leaveTicket, self.leavingOnGlass != on else { return }
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { self.leavingOnGlass = on }
        }
        if delay <= 0 { set() } else { DispatchQueue.main.asyncAfter(deadline: .now() + delay) { MainActor.assumeIsolated { set() } } }
    }

    /// Whether the window should be marked opaque to the window server.
    ///
    /// Glass windows are clear so the Mac's blur shows behind them. In native
    /// full screen (⌃⌘F) on a ProMotion (> 60 Hz) display, marking the window
    /// opaque lets WindowServer enter Fullscreen Direct Scanout with variable
    /// refresh rate, which freezes animations on macOS 26/27 until a floating
    /// overlay (such as a NotificationCenter banner) forces compositing back
    /// (#2002). Leaving `isOpaque` false in native full screen on > 60 Hz
    /// displays keeps WindowServer on the regular compositing path while
    /// keeping the solid ground colour and without enabling any glass blur.
    nonisolated static func prefersOpaqueBacking(glassy: Bool, fullScreen: Bool, maxRefreshRate: Int) -> Bool {
        guard !glassy else { return false }
        if fullScreen, maxRefreshRate > 60 { return false }
        return true
    }

    /// The window under the views: clear for glass, otherwise the colour of
    /// the ground, so a resize or a slide never shows another colour at the
    /// edge for a frame.
    func paintGround(_ window: NSWindow?, maxRefreshRate: Int? = nil) {
        guard let window else { return }
        let rate = maxRefreshRate ?? window.screen?.maximumFramesPerSecond ?? NSScreen.main?.maximumFramesPerSecond ?? 60
        let inFullScreen = fullScreen || window.styleMask.contains(.fullScreen)
        let opaque = Self.prefersOpaqueBacking(glassy: glassy, fullScreen: inFullScreen, maxRefreshRate: rate)
        if window.isOpaque != opaque { window.isOpaque = opaque }
        let color = glassy ? NSColor.clear : (asCards ? Palette.NS.frame : Palette.NS.ground)
        if window.backgroundColor != color { window.backgroundColor = color }
        // Off and staying off, the pages are left as they are: Dusk keeps
        // the shade it gave under them.
        let clear = pagesOnGlass
        guard clear || ClearPages.on else { return }
        let dim = prefs.glassDark > ClearPages.dimmest
        let turned = ClearPages.on != clear || ClearPages.dim != dim
        ClearPages.on = clear
        ClearPages.dim = dim
        for tab in tabs {
            guard let web = tab.built else { continue }
            ClearPages.apply(web)
            if turned { ClearPages.ask(web) }
        }
    }
}

/// Settings › Appearance › Glass › Pages on the glass: a page leaves out the
/// ground WebKit draws under it, so the glass shows wherever the site itself
/// paints nothing.
///
/// Only a page that reads on the glass. Plenty of sites paint no ground and
/// count on the browser's white paper: without it their black writing lay on
/// dark glass. So each page is asked how the writing that would lie on the
/// glass is coloured, and one that wouldn't be read keeps its paper. Asked
/// as it comes in, and again as it draws more or changes its look.
///
/// Nor one Search has darkened. Its site was made for white paper, whether
/// it says so or not, and is shown the same page in the dark: clear, whole
/// sites lost their background to the window's.
@MainActor
enum ClearPages {
    static var on = false
    /// The glass is darkened (Settings › Glass › Darkness) past what black
    /// writing reads on: in the light look every page keeps its paper.
    static var dim = false
    static let dimmest = 0.35

    /// The pages that keep their paper.
    private static let papered = NSHashTable<WKWebView>.weakObjects()
    /// The ones that have said they read on the glass. Neither, a page
    /// hasn't said yet, and is no proof of anything (see Dusk.look).
    private static let sure = NSHashTable<WKWebView>.weakObjects()

    /// The ones Search has darkened.
    private static let dusked = NSHashTable<WKWebView>.weakObjects()

    static func darkened(_ web: WKWebView, _ on: Bool) {
        if on { dusked.add(web) } else { dusked.remove(web) }
        if on { heard(false, from: web) }
    }

    static func readsOnGlass(_ web: WKWebView) -> Bool { sure.contains(web) }

    /// Another document in the view, which has said nothing yet.
    static func arrived(_ web: WKWebView) {
        sure.remove(web)
        ask(web)
    }

    /// Whether this page is without its paper now.
    static func clears(_ web: WKWebView) -> Bool { on && !papered.contains(web) }

    static func apply(_ web: WKWebView) {
        guard web.responds(to: NSSelectorFromString("_setDrawsBackground:")) else { return }
        let clear = clears(web)
        // The hole under it goes, or may come (GlassPanes).
        if (web.value(forKey: "drawsBackground") as? Bool) == clear { GlassPanes.unsettle(web.window) }
        web.setValue(!clear, forKey: "drawsBackground")
        web.underPageBackgroundColor = clear ? .clear : (dusked.contains(web) ? Dusk.underPage : nil)
    }

    /// What a page said of itself (see `script`).
    static func heard(_ reads: Bool, from web: WKWebView) {
        if reads { sure.add(web) } else { sure.remove(web) }
        guard on, reads == papered.contains(web) else { return }
        if reads { papered.remove(web) } else { papered.add(web) }
        apply(web)
        // A page with its paper can be left out of the blur (GlassPanes).
        GlassPanes.unsettle(web.window)
    }

    /// The page asked, and `then` once it has answered; at once with the
    /// pages off the glass.
    static func ask(_ web: WKWebView?, then: (() -> Void)? = nil) {
        guard on, let web else { then?(); return }
        web.evaluateInSearch("window.__officeGlassDim = \(dim);" + script) { said in
            MainActor.assumeIsolated {
                if let reads = said as? Bool { heard(reads, from: web) }
                then?()
            }
        }
    }

    /// True, the page reads on the glass; false, it needs its paper; null,
    /// there is nothing on it yet to say. It stays in the page, and says so
    /// again by itself when that changes (DuskRelay takes it).
    static let script = #"""
    (function () {
      if (window.__officeGlass) return window.__officeGlass();
      var doc = document, root = doc.documentElement, scheme = matchMedia('(prefers-color-scheme: dark)');
      var pen = doc.createElement('canvas').getContext('2d', { willReadFrequently: true }), known = {};
      var rgba = function (colour) {
        if (known[colour]) return known[colour];
        pen.clearRect(0, 0, 1, 1);
        pen.fillStyle = 'rgba(0, 0, 0, 0)';
        pen.fillStyle = colour;
        pen.fillRect(0, 0, 1, 1);
        return (known[colour] = pen.getImageData(0, 0, 1, 1).data);
      };
      var linear = function (c) { c /= 255; return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4); };
      var light = function (colour) {
        var p = rgba(colour);
        return 0.2126 * linear(p[0]) + 0.7152 * linear(p[1]) + 0.0722 * linear(p[2]);
      };
      var skip = { SCRIPT: 1, STYLE: 1, NOSCRIPT: 1, TEMPLATE: 1 };
      var verdict = function () {
        if (!doc.body) return null;
        // Darkened by Search: it keeps its paper, dark.
        if (window.__officeDusk && window.__officeDusk.dark()) return false;
        if (!scheme.matches && window.__officeGlassDim) return false;
        // In the dark, only one that says it is dark: any other has white
        // paper in every browser, whatever is written over its pictures.
        var meta = doc.querySelector('meta[name="color-scheme"]');
        var says = /dark/.test(getComputedStyle(root).colorScheme + ' ' + (meta ? meta.content : ''));
        if (scheme.matches && !says) return doc.readyState === 'loading' ? null : false;
        var dark = scheme.matches, good = 0, all = 0, looked = 0, bare = new Map();
        // Whether what an element writes lies on the page's own paper.
        var onPaper = function (el) {
          if (!el) return true;
          if (bare.has(el)) return bare.get(el);
          var style = getComputedStyle(el);
          var said = rgba(style.backgroundColor)[3] < 128 && style.backgroundImage === 'none' && onPaper(el.parentElement);
          bare.set(el, said);
          return said;
        };
        var walker = doc.createTreeWalker(doc.body, NodeFilter.SHOW_TEXT), node;
        while ((node = walker.nextNode()) && looked < 1500 && all < 4000) {
          var words = node.data.trim().length, el = node.parentElement;
          if (!words || !el || skip[el.tagName]) continue;
          looked++;
          var box = el.getBoundingClientRect();
          if (box.width < 2 || box.height < 2 || box.bottom < 0 || box.top > innerHeight * 2) continue;
          if (!onPaper(el)) continue;
          var style = getComputedStyle(el);
          if (style.visibility !== 'visible') continue;
          var ink = light(style.color), n = Math.min(words, 200);
          all += n;
          if (dark ? ink > 0.18 : ink < 0.4) good += n;
        }
        if (all) return good >= all * 0.85;
        if (doc.readyState !== 'complete') return null;
        // Nothing written on the paper: it is as dark as the page says.
        return true;
      };
      var last = null, waiting = 0, cost = 0;
      var check = function () {
        var start = performance.now(), now = verdict();
        cost = performance.now() - start;
        if (now === null || now === last) return now;
        last = now;
        try { webkit.messageHandlers.officeDusk.postMessage({ glass: now }); } catch (e) {}
        return now;
      };
      var soon = function () {
        if (waiting) return;
        waiting = setTimeout(function () { waiting = 0; check(); }, Math.max(last === null ? 30 : 250, cost * 20));
      };
      // What it draws, until a while after it has loaded; its theme, for
      // as long as it is up.
      var grows = new MutationObserver(soon);
      grows.observe(root, { childList: true, subtree: true });
      var enough = function () { setTimeout(function () { grows.disconnect(); }, 15000); };
      if (doc.readyState === 'complete') enough(); else addEventListener('load', function () { soon(); enough(); });
      var themes = new MutationObserver(soon), watched = null;
      var watch = function () {
        if (doc.body === watched) return;
        watched = doc.body;
        [root, watched].forEach(function (el) {
          if (el) themes.observe(el, { attributes: true, attributeFilter: ['class', 'data-theme', 'data-color-mode', 'data-mode'] });
        });
      };
      watch();
      doc.addEventListener('DOMContentLoaded', function () { watch(); soon(); });
      doc.addEventListener('load', function (e) { if (e.target.nodeName === 'LINK') soon(); }, true);
      scheme.addEventListener('change', soon);
      // Back or Forward to a page kept whole says it again.
      addEventListener('pageshow', function (e) { if (e.persisted) { last = null; soon(); } });
      window.__officeGlass = check;
      return check();
    })()
    """#
}

/// The glass the card and the column sit on, tinted with the space's
/// colour or gradient (its menu › Colour…), or the plain ground for a space
/// with none, as much as Transparency leaves, under the Grain.
struct GlassGround: View {
    @ObservedObject var prefs: Preferences
    let look: SpaceLook?
    /// The Mac's frosted blur whatever the style (see Browser.columnGlass).
    var frosted = false
    /// The window's, for the colour to go with a swipe (WashMix.swift).
    var mix: WashMix? = nil
    @Environment(\.washStrength) private var strength
    @Environment(\.colorScheme) private var scheme

    /// The colour at Transparency nought: as much as there can be and the
    /// window still reads as glass rather than as a painted one.
    static let mostTint = 0.31
    /// Grain at one: past the gradient's faint grain, and no further than
    /// still reads as glass rather than as noise.
    static let mostGrain = 0.113

    var body: some View {
        ZStack {
            // The blur is always whole; Transparency takes the colour off it,
            // down to the glass alone.
            material
            // Under the colour, so a space keeps its hue on the darker glass.
            if prefs.glassDark > 0 {
                Color.black.opacity(prefs.glassDark)
            }
            Group {
                if let mix {
                    WashCrossfade(mix: mix, look: look) { tint($0).opacity($1) }
                } else {
                    tint(look)
                }
            }
            .opacity((1 - prefs.glassClear) * Self.mostTint)
            if prefs.glassGrain > 0 {
                Image(nsImage: Grain.tile)
                    .resizable(resizingMode: .tile)
                    .opacity(prefs.glassGrain * Self.mostGrain)
            }
        }
        .allowsHitTesting(false)
        .animation(Motion.quick, value: look)
    }

    @ViewBuilder private var material: some View {
        if !frosted, prefs.glassStyle == .liquid, #available(macOS 26, *) {
            LiquidGlass()
        } else {
            // The window's own ground leaves the page's card out of its blur
            // (GlassPanes); the column's, out over the page, doesn't.
            BehindWindow(holed: !frosted)
        }
    }

    /// The colour itself, at its full strength: Transparency says how much
    /// of it lies on the glass.
    /// Toned as the wash tones it (Subtle, Rich, Vivid or Bold), so a space keeps
    /// the hue it has without glass.
    @ViewBuilder private func tint(_ look: SpaceLook?) -> some View {
        let dark = scheme == .dark
        switch look {
        case .colour(let colour)? where Spaces.wash(colour, dark: dark) != nil:
            Spaces.toned(colour, strength, dark: dark)
        case .gradient(let gradient)?:
            GeometryReader { geo in
                WindowGradient(gradient: gradient, frame: geo.frame(in: .global)) { ends in
                    LinearGradient(stops: gradient.stops(strength: strength, dark: dark), startPoint: ends.start, endPoint: ends.end)
                }
            }
            .id(gradient)
            .transition(.opacity)
        default:
            Palette.frame
        }
    }
}

/// A floating panel's ground (⌘L's and ⌘K's field and the list under it,
/// the ⌃Tab switcher): with the window on glass, a pane of the same glass,
/// Liquid or frosted as Settings › Glass › Style has it, over the page
/// rather than the desktop; otherwise the plain ground it always had.
struct PanelGround: View {
    /// The window is glass right now (Browser.glassy).
    let glassy: Bool
    let style: GlassStyle
    let cornerRadius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if glassy {
            if style == .liquid, #available(macOS 26, *) {
                LiquidPanel(cornerRadius: cornerRadius)
            } else {
                FrostedPanel().clipShape(shape)
            }
        } else {
            shape.fill(Palette.ground)
        }
    }
}

/// Liquid Glass, rounded as the panel is, bending what lies under it.
@available(macOS 26, *)
private struct LiquidPanel: NSViewRepresentable {
    let cornerRadius: CGFloat

    func makeNSView(context: Context) -> NSGlassEffectView {
        let view = NSGlassEffectView()
        view.style = .regular
        view.cornerRadius = cornerRadius
        return view
    }

    func updateNSView(_ view: NSGlassEffectView, context: Context) {
        view.cornerRadius = cornerRadius
    }
}

/// The Mac's frosted blur of what is in the window under the panel.
private struct FrostedPanel: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .withinWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// What is behind the window, blurred by the Mac. Kept active when the
/// window isn't key, as Arc keeps it: glass that turned grey whenever
/// another app came forward would be a different window each time.
private struct BehindWindow: NSViewRepresentable {
    var holed = false

    func makeNSView(context: Context) -> NSView {
        holed ? GlassPanes() : GlassPanes.pane()
    }

    func updateNSView(_ view: NSView, context: Context) {
        (view as? GlassPanes)?.unsettle()
    }
}

/// The window's glass, blurred everywhere but under the page.
///
/// The blur is the window server's: each time anything in its area is
/// drawn again, what is behind the window is read and blurred afresh. Laid
/// whole under the window, that was the whole page's area for every frame
/// a page scrolled or played, under a card that hides it all (reported:
/// glass with the page as a card lagged on an M1 MacBook Air, WindowServer
/// the top user of the GPU, and was smooth with both off). So the blur
/// is four panes around a hole under the page, the hole
/// well inside the page's opaque card (`inset` past its round corners), and
/// a page scrolling no longer touches the blur at all, short of the band at
/// the card's edge.
///
/// It looks the same: the hole is only ever where an opaque page covers
/// it. Whenever anything moves — the window resized, the column sliding,
/// the card closing in, a tab switched — the blur is whole again at once,
/// and the hole is cut again only once everything has stood still for a
/// moment, measured as Core Animation will draw it. No page in a single
/// stage (Split View, Search's own pages, a page that draws no ground of
/// its own, full screen) leaves the blur whole.
final class GlassPanes: NSView {
    /// Past the card's round corners (Metrics.cardRadius), and a little
    /// more for the hairline at its edge.
    static let inset: CGFloat = 16
    /// How long everything must stand still before the hole is cut.
    static let calm: TimeInterval = 0.3

    private let panes = (0..<4).map { _ in GlassPanes.pane() }
    private var settleTicket = 0
    /// The hole, in this view's coordinates; nil while the blur is whole.
    private(set) var hole: CGRect?
    private static let all = NSHashTable<GlassPanes>.weakObjects()

    static func pane() -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        for pane in panes { addSubview(pane) }
        Self.all.add(self)
        whole()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Something in the window moved: whole now, a hole once it is still.
    /// For the bench: each glass in the window, its hole and its panes.
    static func report(_ window: NSWindow?) -> [[String: Any]] {
        all.allObjects.filter { $0.window === window }.map { glass in
            let box = { (r: CGRect) in [r.minX, r.minY, r.width, r.height].map { Double($0) } }
            return ["bounds": box(glass.bounds), "hole": glass.hole.map(box) ?? [], "why": why,
                    "panes": glass.panes.map { box($0.frame) }]
        }
    }

    static func hasPanes(in window: NSWindow?) -> Bool {
        guard all.count > 0, let window else { return false }
        return all.allObjects.contains { $0.window === window }
    }

    static func unsettle(_ window: NSWindow?) {
        guard all.count > 0 else { return }
        for glass in all.allObjects where glass.window === window { glass.unsettle() }
    }

    func unsettle() {
        settleTicket += 1
        // Always whole: with no hole the one pane must still match the view's
        // size at each layout. Born at zero, the window had no blur until the
        // cut, 0.3 s on, after full screen and at launch (3 Dec 2026).
        if hole != nil || panes[0].frame != bounds {
            whole()
        }
        let ticket = settleTicket
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.calm) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, ticket == self.settleTicket else { return }
                self.cut()
            }
        }
    }

    override func layout() {
        super.layout()
        unsettle()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        unsettle()
    }

    private func whole() {
        hole = nil
        panes[0].frame = bounds
        for pane in panes.dropFirst() { pane.frame = .zero }
    }

    private func cut() {
        guard let found = Self.opaquePage(in: window, under: self) else { whole(); return }
        let rect = found.insetBy(dx: Self.inset, dy: Self.inset).intersection(bounds)
        guard rect.width > 40, rect.height > 40 else { whole(); return }
        hole = rect
        // Top and bottom the whole width; left and right between them.
        panes[0].frame = CGRect(x: 0, y: 0, width: bounds.width, height: rect.minY)
        panes[1].frame = CGRect(x: 0, y: rect.maxY, width: bounds.width, height: bounds.height - rect.maxY)
        panes[2].frame = CGRect(x: 0, y: rect.minY, width: rect.minX, height: rect.height)
        panes[3].frame = CGRect(x: rect.maxX, y: rect.minY, width: bounds.width - rect.maxX, height: rect.height)
    }

    /// The page on show in the window's one stage, in `view`'s coordinates
    /// as Core Animation places it (the slide's offsets included), when it
    /// is there whole, opaque and drawing its own ground; nil otherwise.
    /// Why the last cut left the blur whole, for the bench.
    private(set) static var why = ""

    static func opaquePage(in window: NSWindow?, under view: NSView) -> CGRect? {
        why = "no window"
        guard let window, !window.styleMask.contains(.fullScreen), let content = window.contentView,
              let mine = view.layer else { return nil }
        // The window's stage holds a slot (a StageView) for each page on
        // show: one, unless two are side by side in Split View.
        var stages: [StageView] = []
        func walk(_ v: NSView) {
            if let stage = v as? StageView {
                if !stage.isHidden, stage.frame.width > 0, stage.frame.height > 0 { stages.append(stage) }
                return
            }
            for sub in v.subviews { walk(sub) }
        }
        walk(content)
        why = "\(stages.count) stages"
        guard stages.count == 1, let stage = stages.first, !stage.isHiddenOrHasHiddenAncestor,
              stage.layer?.mask == nil, let stageLayer = stage.layer else { return nil }
        why = "page"
        let pages = stage.subviews.compactMap { $0 as? WKWebView }.filter { !$0.isHidden && $0.alphaValue >= 1 }
        // Every page there, not only the one on top: one on its way out or in
        // is seen through a clear one.
        guard let page = pages.last, page.frame.contains(stage.bounds.insetBy(dx: 1, dy: 1)),
              pages.allSatisfy({ !ClearPages.clears($0) && $0.value(forKey: "drawsBackground") as? Bool != false }) else { return nil }
        // Seen fully: nothing between it and the window faded.
        var layer: CALayer? = stageLayer
        while let at = layer {
            if at.opacity < 1 || at.isHidden { why = "faded \(type(of: at.delegate as Any))"; return nil }
            layer = at.superlayer
        }
        why = ""
        return mine.convert(stageLayer.bounds, from: stageLayer)
    }
}

/// The glass's kind: the Mac's frosted blur, or Liquid Glass.
enum GlassStyle: String, CaseIterable, Identifiable {
    case frosted, liquid

    var id: String { rawValue }

    var title: String {
        switch self {
        case .frosted: return "Frosted"
        case .liquid: return "Liquid"
        }
    }

    /// Liquid Glass is the Mac's from macOS 26; before that there is only
    /// frosted, and the choice isn't offered.
    static var liquidAvailable: Bool {
        if #available(macOS 26, *) { return true }
        return false
    }
}

/// Liquid Glass, macOS 26's: one pane of it under the whole window, square
/// at its edges, which the window's own corners round.
@available(macOS 26, *)
private struct LiquidGlass: NSViewRepresentable {
    func makeNSView(context: Context) -> NSGlassEffectView {
        let view = NSGlassEffectView()
        view.style = .regular
        view.cornerRadius = 0
        return view
    }

    func updateNSView(_ view: NSGlassEffectView, context: Context) {}
}

import SwiftUI
import WebKit

// Ambient light: the strongest colours of the page in front, glowing softly
// from behind its card into the window's ground. The colours are read off a
// small picture of the page, each where it is on the page; white, black and
// grey are left out, so a plain page has next to none. The glow is worked out
// once as a tiny picture and stretched, never blurred as it is drawn, so a
// page scrolling over it costs what it did without it.

/// The light's size. It shows in the gap the card has anyway, and under the
/// row above the page.
enum Ambient {
    /// How far past the card the light is drawn.
    static let reach: CGFloat = 80
    /// How softly it fades, as a blur's deviation.
    static let softness: CGFloat = 26
    /// The glow's picture, a point of it for this many of the window's.
    static let grain: CGFloat = 8
}

extension Browser {
    /// Settings › Appearance › Ambient light, with the page as a card on the
    /// window's plain ground, the column out or folded away: not edge to
    /// edge, on glass, or over Home's own background.
    var hasAmbientLight: Bool {
        prefs.ambientLight && asCards && !glassy && !homeCanShow
    }
}

/// The colours round a page: one for each place along its edge.
struct AmbientColours: Equatable, Sendable {
    struct Lamp: Equatable, Sendable {
        /// Where it stands on the page, 0 to 1 each way.
        var x: Double, y: Double
        var r: Double, g: Double, b: Double
        /// How much colour there is near it, 0 to 1.
        var strength: Double
    }
    var lamps: [Lamp]

    /// Six along the top and the foot, two more down each side.
    static let places: [(Double, Double)] = {
        let across = (0..<6).map { Double($0) / 5 }
        return across.map { ($0, 0) } + across.map { ($0, 1) } + [1.0 / 3, 2.0 / 3].flatMap { [(0, $0), (1, $0)] }
    }()

    /// How much two readings differ, 0 to 1: an unchanged page isn't drawn again.
    func differs(from other: AmbientColours) -> Double {
        guard lamps.count == other.lamps.count, !lamps.isEmpty else { return 1 }
        return zip(lamps, other.lamps).map { one, two in
            max(abs(one.r * one.strength - two.r * two.strength), abs(one.g * one.strength - two.g * two.strength),
                abs(one.b * one.strength - two.b * two.strength))
        }.max() ?? 0
    }

    /// Read off a picture of the page. Each place takes the strongest hue
    /// near it, not the average of all of them, which is mud.
    static func read(_ picture: CGImage) -> AmbientColours? {
        let w = 96, h = max(8, min(128, 96 * picture.height / max(1, picture.width)))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .low
        ctx.draw(picture, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let data = ctx.data else { return nil }
        let px = data.bindMemory(to: UInt8.self, capacity: w * h * 4)
        struct Speck { var x, y, r, g, b, chroma: Double; var hue: Int }
        var specks: [Speck] = []
        for row in 0..<h {
            for col in 0..<w {
                let i = (row * w + col) * 4
                let r = Double(px[i]) / 255, g = Double(px[i + 1]) / 255, b = Double(px[i + 2]) / 255
                let most = max(r, g, b), chroma = most - min(r, g, b)
                guard chroma > 0.14 else { continue }
                var hue = most == r ? (g - b) / chroma : most == g ? 2 + (b - r) / chroma : 4 + (r - g) / chroma
                if hue < 0 { hue += 6 }
                specks.append(Speck(x: (Double(col) + 0.5) / Double(w), y: (Double(row) + 0.5) / Double(h),
                                    r: r, g: g, b: b, chroma: chroma, hue: min(11, Int(hue * 2))))
            }
        }
        let all = Double(w * h)
        // What there is of each hue on the whole page. One that is all over
        // counts for less, so a rarer one still lights its own corner.
        var whole = [Double](repeating: 0, count: 12)
        for speck in specks { whole[speck.hue] += speck.chroma * speck.chroma }
        let share = whole.map { 1 / max(1e-6, $0 + all * 0.0002).squareRoot() }
        // A few coloured buttons on a white page light it faintly, a page
        // full of colour fully; next to no colour at all, not at all.
        let colour = whole.reduce(0, +) / all
        let strength = colour < 0.0003 ? 0 : 0.5 + 0.5 * min(1, colour / 0.05)
        let lamps = places.map { place -> Lamp in
            var bins = [(weight: Double, r: Double, g: Double, b: Double)](repeating: (0, 0, 0, 0), count: 12)
            for speck in specks {
                let dx = speck.x - place.0, dy = speck.y - place.1
                let weight = speck.chroma * speck.chroma * share[speck.hue] * exp(-(dx * dx + dy * dy) / 0.12)
                bins[speck.hue].weight += weight
                bins[speck.hue].r += speck.r * weight
                bins[speck.hue].g += speck.g * weight
                bins[speck.hue].b += speck.b * weight
            }
            guard let best = bins.max(by: { $0.weight < $1.weight }), best.weight > 0 else {
                return Lamp(x: place.0, y: place.1, r: 0, g: 0, b: 0, strength: 0)
            }
            var (r, g, b) = (best.r / best.weight, best.g / best.weight, best.b / best.weight)
            // As light, not paint: a dark red glows red, not brown.
            let most = max(r, g, b, 0.01), lift = max(1, 0.82 / most)
            (r, g, b) = (min(1, r * lift), min(1, g * lift), min(1, b * lift))
            return Lamp(x: place.0, y: place.1, r: r, g: g, b: b, strength: strength)
        }
        return AmbientColours(lamps: lamps)
    }

    /// Several pages' pictures as one, each where its page is in the card.
    static func together(_ pictures: [(CGImage, CGRect)], in whole: CGRect) -> CGImage? {
        guard !pictures.isEmpty, whole.width > 0, whole.height > 0 else { return nil }
        let scale = 192 / whole.width
        guard let ctx = CGContext(data: nil, width: 192, height: max(8, Int(whole.height * scale)), bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        for (picture, place) in pictures {
            ctx.draw(picture, in: CGRect(x: (place.minX - whole.minX) * scale, y: (place.minY - whole.minY) * scale,
                                         width: place.width * scale, height: place.height * scale))
        }
        return ctx.makeImage()
    }

    /// The glow round a card of this size, `Ambient.reach` past it each way.
    func glow(card: CGSize, corner: CGFloat, dark: Bool) -> CGImage? {
        let grain = Double(Ambient.grain), reach = Double(Ambient.reach)
        let w = Int((Double(card.width) + 2 * reach) / grain), h = Int((Double(card.height) + 2 * reach) / grain)
        guard w > 4, h > 4, w < 2000, h < 2000 else { return nil }
        let across = Double(card.width), down = Double(card.height), round = Double(corner)
        let full = dark ? 0.95 : 0.85
        var px = [UInt8](repeating: 0, count: w * h * 4)
        for row in 0..<h {
            let y = (Double(row) + 0.5) * Double(card.height + 2 * Ambient.reach) / Double(h) - reach
            for col in 0..<w {
                let x = (Double(col) + 0.5) * Double(card.width + 2 * Ambient.reach) / Double(w) - reach
                // How far outside the card, its round corners counted.
                let qx = abs(x - across / 2) - across / 2 + round, qy = abs(y - down / 2) - down / 2 + round
                let out = hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - round
                // Behind the card, where nothing shows.
                if out < -3 * grain { continue }
                let fade = 0.5 * erfc((out - 6) / (Double(Ambient.softness) * 2.0.squareRoot()))
                guard fade > 0.002 else { continue }
                var r = 0.0, g = 0.0, b = 0.0, lit = 0.0, near = 0.0
                for lamp in lamps {
                    let dx = x / across - lamp.x, dy = y / down - lamp.y
                    let weight = exp(-(dx * dx + dy * dy) / 0.045)
                    near += weight
                    lit += weight * lamp.strength
                    r += weight * lamp.strength * lamp.r
                    g += weight * lamp.strength * lamp.g
                    b += weight * lamp.strength * lamp.b
                }
                guard lit > 0.0001, near > 0 else { continue }
                let alpha = min(1, fade * full * lit / near)
                let i = (row * w + col) * 4
                px[i] = UInt8(min(255, r / lit * alpha * 255))
                px[i + 1] = UInt8(min(255, g / lit * alpha * 255))
                px[i + 2] = UInt8(min(255, b / lit * alpha * 255))
                px[i + 3] = UInt8(min(255, alpha * 255))
            }
        }
        guard let provider = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// Reads the page in front for its window's light. After a load, a scroll or
/// a press it looks soon; left alone, less and less often, and never while the
/// app is in the background or the window can't be seen.
@MainActor final class AmbientReader: ObservableObject {
    @Published private(set) var colours: AmbientColours?
    /// How many times a page was looked at, for the bench.
    static var looks = 0
    static var lastMs = 0.0

    /// The pages in the card: one, or every page of a split.
    private var panes: [Weak] = []
    private struct Weak { weak var tab: Tab? }
    private var tabs: [Tab] { panes.compactMap(\.tab) }
    private var kept: [Tab.ID: AmbientColours] = [:]
    private var timer: Timer?
    private var wait = 1.0
    private var looking = false
    private var monitor: Any?
    private var ticket = 0

    private static let soonest = 1.0, latest = 15.0

    func follow(_ new: [Tab]) {
        if monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .leftMouseUp, .keyDown]) { [weak self] event in
                MainActor.assumeIsolated {
                    guard let self, let window = event.window, window === self.tabs.first?.built?.window else { return }
                    self.soon(event.type == .scrollWheel ? 0.25 : 0.7)
                }
                return event
            }
        }
        guard new.isEmpty || new.map(\.id) != tabs.map(\.id) else { soon(0.3); return }
        panes = new.map { Weak(tab: $0) }
        ticket += 1
        looking = false
        if kept.count > 200 { kept = [:] }
        show(new.first.flatMap { $0.isWeb ? kept[$0.id] : nil })
        soon(0.3)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        panes = []
        ticket += 1
        looking = false
    }

    private func show(_ new: AmbientColours?) {
        if new != colours { colours = new }
    }

    /// Look again shortly. Asked for on every frame of a scroll, it isn't
    /// put off by the next: one look at least every so often.
    func soon(_ delay: Double) {
        wait = Self.soonest
        if let timer, timer.isValid, timer.fireDate.timeIntervalSinceNow <= delay { return }
        plan(delay)
    }

    private func plan(_ delay: Double) {
        timer?.invalidate()
        let next = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.look() }
        }
        next.tolerance = delay * 0.2
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    private func again() {
        // A Mac saving power reads a page as it loads and is used, no more.
        guard !Motion.savingPower else { return }
        plan(wait)
        wait = min(Self.latest, wait * 1.6)
    }

    private func look() {
        let tabs = tabs
        guard let first = tabs.first, !looking else { return }
        guard tabs.contains(where: \.isWeb) else { show(nil); return }
        let webs = tabs.filter(\.isWeb).compactMap(\.built).filter {
            $0.window != nil && $0.bounds.width > 40 && $0.bounds.height > 40 && !$0.unpainted && $0.url != nil
        }
        guard let window = webs.first?.window,
              Store.testing || (NSApp.isActive && window.occlusionState.contains(.visible)) else {
            again()
            return
        }
        looking = true
        Self.looks += 1
        let asked = ticket, id = first.id, start = CACurrentMediaTime()
        // Side by side, each page's picture goes where the page is.
        let places = webs.map { $0.convert($0.bounds, to: nil) }
        let whole = places.dropFirst().reduce(places[0]) { $0.union($1) }
        var pictures: [(CGImage, CGRect)] = []
        var left = webs.count
        for (web, place) in zip(webs, places) {
            let config = WKSnapshotConfiguration()
            config.snapshotWidth = 96
            config.afterScreenUpdates = false
            web.takeSnapshot(with: config) { [weak self] image, _ in
                MainActor.assumeIsolated {
                    if let picture = image?.cgImage(forProposedRect: nil, context: nil, hints: nil) { pictures.append((picture, place)) }
                    left -= 1
                    if left == 0 { self?.took(pictures, of: whole, asked: asked, id: id, start: start) }
                }
            }
        }
    }

    private func took(_ pictures: [(CGImage, CGRect)], of whole: CGRect, asked: Int, id: Tab.ID, start: Double) {
        let picture = pictures.count == 1 ? pictures[0].0 : AmbientColours.together(pictures, in: whole)
        Task.detached(priority: .utility) {
            let read = picture.flatMap { AmbientColours.read($0) }
            await MainActor.run { [weak self] in
                guard let self, self.ticket == asked else { return }
                self.looking = false
                Self.lastMs = (CACurrentMediaTime() - start) * 1000
                if let read {
                    if let now = self.colours, read.differs(from: now) < 0.06 {
                        // Much the same: left as it is.
                    } else {
                        self.wait = Self.soonest
                        self.kept[id] = read
                        self.show(read)
                    }
                }
                self.again()
            }
        }
    }
}

/// The light, drawn behind the page's card.
struct AmbientLight: View {
    @ObservedObject var browser: Browser
    /// Where the card lies in the window.
    let insets: EdgeInsets
    let corner: CGFloat

    @StateObject private var reader = AmbientReader()
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var size: CGSize = .zero
    @State private var glow: CGImage?
    @State private var turn = 0

    private var panes: [Tab] {
        if let split = browser.activeSplit { return split.tabs.compactMap { id in browser.tabs.first { $0.id == id } } }
        return browser.active.map { [$0] } ?? []
    }

    private struct Wanted: Equatable {
        var colours: AmbientColours?
        var size: CGSize
        var dark: Bool
    }

    var body: some View {
        ZStack {
            if let glow, contrast != .increased {
                Image(decorative: glow, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .id(turn)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(-Ambient.reach)
        .onGeometryChange(for: CGSize.self) { geo in
            // To the nearest 40 points: between them the picture stretches.
            CGSize(width: (geo.size.width / 40).rounded() * 40, height: (geo.size.height / 40).rounded() * 40)
        } action: { size = $0 }
        .padding(insets)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .background { ForEach(panes) { Follow(tab: $0, reader: reader) } }
        .onAppear { reader.follow(panes) }
        .onDisappear { reader.stop() }
        .onChange(of: panes.map(\.id)) { _, _ in reader.follow(panes) }
        .onChange(of: Wanted(colours: reader.colours, size: size, dark: scheme == .dark)) { old, new in
            let next = new.size.width > 0 ? new.colours?.glow(card: new.size, corner: corner, dark: new.dark) : nil
            // A new size alone is the same light: no fade between the two.
            if old.colours == new.colours, old.dark == new.dark { glow = next; return }
            withAnimation(.easeInOut(duration: 0.7)) {
                glow = next
                turn += 1
            }
        }
    }

    /// Looks again as the page in front loads and arrives.
    private struct Follow: View {
        @ObservedObject var tab: Tab
        let reader: AmbientReader

        var body: some View {
            Color.clear
                .onChange(of: tab.address) { _, _ in reader.soon(0.4) }
                .onChange(of: tab.title) { _, _ in reader.soon(0.4) }
                .onChange(of: tab.nav.loading) { _, _ in reader.soon(0.25) }
        }
    }
}

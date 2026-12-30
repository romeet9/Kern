import SwiftUI

// The light round the page while Claude is at work in it: warm, in the colour
// of its mark, from behind the page's card as Ambient light is, and a little
// inside its edge. It comes with the first thing Claude looks at or does
// there, wanders slowly, and goes when the answer is done, while it waits on
// you, or when another tab is in front. Drawn as Ambient light is: worked out
// once as tiny pictures and stretched, only their opacity moving after.

/// Which tab Claude is at work in, apart from the chat, so that a word of an
/// answer doesn't draw the window again.
@MainActor final class ClaudeLamp: ObservableObject {
    @Published var tab: Tab.ID?

    private static let all = NSMapTable<Browser, ClaudeLamp>.weakToStrongObjects()
    static func of(_ browser: Browser) -> ClaudeLamp {
        if let lamp = all.object(forKey: browser) { return lamp }
        let lamp = ClaudeLamp()
        all.setObject(lamp, forKey: browser)
        return lamp
    }
}

/// The page's own light steps back while Claude's is on: two would be mud.
struct ClaudeDims: ViewModifier {
    @ObservedObject var browser: Browser
    @ObservedObject var lamp: ClaudeLamp

    func body(content: Content) -> some View {
        let lit = lamp.tab != nil && lamp.tab == browser.activeID
        content.opacity(lit ? 0.15 : 1).animation(Motion.timed(.easeInOut(duration: 0.8)), value: lit)
    }
}

/// The light inside the page's edge steps back once the edge itself is drawn.
struct ClaudeSoftens: ViewModifier {
    @ObservedObject var marks: ClaudeMarks

    func body(content: Content) -> some View {
        content.opacity(marks.phase == .acting ? 0.4 : 1).animation(Motion.timed(.easeInOut(duration: 0.6)), value: marks.phase)
    }
}

struct ClaudeLight: View {
    enum Side { case behind, inside }
    @ObservedObject var browser: Browser
    @ObservedObject var lamp: ClaudeLamp
    let side: Side
    var insets = EdgeInsets()
    let corner: CGFloat

    @Environment(\.colorScheme) private var scheme
    @State private var size: CGSize = .zero
    private var lit: Bool { lamp.tab != nil && lamp.tab == browser.activeID }

    var body: some View {
        ZStack {
            if lit, size.width > 0 {
                Wander(side: side, size: size, corner: corner, dark: scheme == .dark)
                    .clipShape(RoundedRectangle(cornerRadius: side == .inside ? corner : 0, style: .continuous))
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(side == .behind ? -Ambient.reach : 0)
        .onGeometryChange(for: CGSize.self) { geo in
            CGSize(width: (geo.size.width / 40).rounded() * 40, height: (geo.size.height / 40).rounded() * 40)
        } action: { size = $0 }
        .padding(insets)
        .animation(Motion.timed(.easeInOut(duration: 0.8)), value: lit)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Two pictures of the light, brightest at opposite corners; the second
    /// comes and goes over the first. Still with less motion asked for, or
    /// on a Mac saving power.
    private struct Wander: View {
        let side: Side, size: CGSize, corner: CGFloat, dark: Bool
        @State private var one: CGImage?
        @State private var two: CGImage?
        @State private var away = false

        var body: some View {
            ZStack {
                if let one { picture(one).opacity(away ? 0.35 : 1) }
                if let two { picture(two).opacity(away ? 1 : 0.35) }
            }
            .onAppear {
                draw()
                guard !Motion.reduced, !Motion.savingPower else { return }
                withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { away = true }
            }
            .onChange(of: size) { draw() }
            .onChange(of: dark) { draw() }
        }

        private func picture(_ image: CGImage) -> some View { Image(decorative: image, scale: 1).resizable().interpolation(.high) }

        private func draw() {
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) {
                one = ClaudeGlow.picture(side, size: size, corner: corner, dark: dark, turned: false)
                two = ClaudeGlow.picture(side, size: size, corner: corner, dark: dark, turned: true)
            }
        }
    }
}

enum ClaudeGlow {
    static let coral = (0.90, 0.47, 0.32), amber = (1.0, 0.70, 0.38)

    /// How bright it is at a place on the page (0 to 1 each way), and how
    /// far from coral to amber.
    static func lit(_ x: Double, _ y: Double, turned: Bool) -> (strength: Double, warmth: Double) {
        let along = (turned ? (1 - x) + y : x + y) / 2
        let wave = 0.5 + 0.5 * cos(along * 2 * .pi)
        return (0.35 + 0.65 * wave, 1 - wave)
    }

    static func colours(turned: Bool) -> AmbientColours {
        AmbientColours(lamps: AmbientColours.places.map { x, y in
            let (strength, warmth) = lit(x, y, turned: turned)
            func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * warmth }
            return .init(x: x, y: y, r: mix(coral.0, amber.0), g: mix(coral.1, amber.1), b: mix(coral.2, amber.2), strength: strength)
        })
    }

    static func picture(_ side: ClaudeLight.Side, size: CGSize, corner: CGFloat, dark: Bool, turned: Bool) -> CGImage? {
        side == .behind ? colours(turned: turned).glow(card: size, corner: corner, dark: dark) : inside(size, corner: Double(corner), dark: dark, turned: turned)
    }

    /// The light just inside the page's edge, gone by a couple of lines in.
    private static func inside(_ size: CGSize, corner: Double, dark: Bool, turned: Bool) -> CGImage? {
        let grain = 4.0, across = Double(size.width), down = Double(size.height)
        let w = Int(across / grain), h = Int(down / grain)
        guard w > 4, h > 4, w < 2000, h < 2000 else { return nil }
        let full = dark ? 0.42 : 0.5, depth = 13.0
        var px = [UInt8](repeating: 0, count: w * h * 4)
        for row in 0..<h {
            let y = (Double(row) + 0.5) * grain
            for col in 0..<w {
                let x = (Double(col) + 0.5) * grain
                let qx = abs(x - across / 2) - across / 2 + corner, qy = abs(y - down / 2) - down / 2 + corner
                let within = -(hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - corner)
                guard within < 60 else { continue }
                let (strength, warmth) = lit(x / across, y / down, turned: turned)
                let alpha = full * strength * exp(-pow(max(0, within) / depth, 1.3))
                guard alpha > 0.004 else { continue }
                func byte(_ a: Double, _ b: Double) -> UInt8 { UInt8((a + (b - a) * warmth) * alpha * 255) }
                let i = (row * w + col) * 4
                px[i] = byte(coral.0, amber.0); px[i + 1] = byte(coral.1, amber.1); px[i + 2] = byte(coral.2, amber.2)
                px[i + 3] = UInt8(alpha * 255)
            }
        }
        guard let provider = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider, decode: nil,
                       shouldInterpolate: true, intent: .defaultIntent)
    }
}

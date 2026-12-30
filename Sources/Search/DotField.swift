import AppKit
import SwiftUI

// The space's colour picker: a field of dots where every place has a colour
// of its own. A click puts a colour there, dragging it finds another, and up
// to three run into each other. Under the field, ready-made colours and
// blends, how strongly the colour shows, and its grain. Drawn in Figma,
// "Dot field". What it makes is a SpaceGradient, read and written as the
// one before it was: a single colour is a gradient from itself to itself,
// which a Search from before draws alike.

/// Where each colour is: Apple's own round the middle, red to the right and
/// on through the hues, paler the further out.
enum DotField {
    static let side: CGFloat = 288
    static let across = 22
    static let first: CGFloat = 12
    static var gap: CGFloat { (side - first * 2) / CGFloat(across - 1) }
    static let middle = CGPoint(x: side / 2, y: side / 2)
    /// Where a ready-made colour stands, from the middle.
    static let radius: CGFloat = 60

    /// Apple's system colours, in the order of their hues.
    static let ring: [(name: String, hex: String)] = [
        ("Red", "#FF383C"), ("Orange", "#FF8D28"), ("Yellow", "#FFCC00"), ("Green", "#34C759"), ("Mint", "#00C8B3"),
        ("Cyan", "#00C0E8"), ("Blue", "#0088FF"), ("Indigo", "#6155F5"), ("Purple", "#CB30E0"), ("Pink", "#FF2D55"),
    ]
    /// The eight in the row, by their place in the ring.
    static let row = [0, 1, 2, 3, 5, 6, 7, 8]

    private static let parts: [(Double, Double, Double)] = ring.map { colour in
        let value = UInt32(colour.hex.dropFirst(), radix: 16) ?? 0
        return (Double((value >> 16) & 0xFF), Double((value >> 8) & 0xFF), Double(value & 0xFF))
    }

    static func turn(_ p: CGPoint) -> Double {
        let degrees = atan2(p.y - middle.y, p.x - middle.x) * 180 / .pi
        return degrees < 0 ? degrees + 360 : degrees
    }

    static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    static func point(turn: Double, radius: CGFloat = DotField.radius) -> CGPoint {
        let a = turn * .pi / 180
        return CGPoint(x: middle.x + cos(a) * radius, y: middle.y + sin(a) * radius)
    }

    /// The colour at a place.
    static func hex(at p: CGPoint) -> String {
        let spot = turn(p) / 36
        let at = Int(spot) % parts.count, t = spot - spot.rounded(.down)
        let a = parts[at], b = parts[(at + 1) % parts.count]
        let pale = 0.5 * min(1, distance(p, middle) / 200)
        func channel(_ x: Double, _ y: Double) -> Int {
            let c = x + (y - x) * t
            return Int((c + (255 - c) * pale).rounded())
        }
        return String(format: "#%02X%02X%02X", channel(a.0, b.0), channel(a.1, b.1), channel(a.2, b.2))
    }

    /// What it is called: the nearest of the ring, or the one between
    /// purple and pink.
    static func name(at p: CGPoint) -> String {
        let spot = turn(p) / 36
        if spot > 8.3, spot < 8.75 { return "Magenta" }
        return ring[Int(spot.rounded()) % ring.count].name
    }

    private static let places: [(CGPoint, OKLab)] = stride(from: 0.0, to: 360, by: 4).flatMap { turn in
        stride(from: 20, through: 140, by: 20).compactMap { radius in
            let p = point(turn: turn, radius: CGFloat(radius))
            return OKLab(hex: hex(at: p)).map { (p, $0) }
        }
    }

    /// The place nearest a colour chosen before there was a field.
    static func place(of colour: OKLab) -> CGPoint {
        func far(_ o: OKLab) -> Double {
            let l = (o.L - colour.L) * 0.5, a = o.a - colour.a, b = o.b - colour.b
            return l * l + a * a + b * b
        }
        return places.min { far($0.1) < far($1.1) }?.0 ?? middle
    }

    /// Kept inside the field, its ring whole.
    static func held(_ p: CGPoint, edge: CGFloat = 22) -> CGPoint {
        CGPoint(x: min(max(p.x, edge), side - edge), y: min(max(p.y, edge), side - edge))
    }

    /// The main colour's place in the run: the middle one of three.
    static func main(of count: Int) -> Int { count == 3 ? 1 : 0 }

    /// The dots a space's look stands for: those kept, or the places
    /// nearest its colours.
    static func dots(of space: Space) -> [CGPoint] {
        if let gradient = space.gradient, gradient.usable {
            if let dots = gradient.dots { return dots.map { held(CGPoint(x: $0.x * side, y: $0.y * side), edge: 13) } }
            return gradient.drawn.map { held(place(of: $0), edge: 13) }
        }
        guard space.colour > 0, Spaces.colours.indices.contains(space.colour),
              let c = NSColor(Spaces.colours[space.colour]).usingColorSpace(.sRGB) else { return [] }
        return [held(place(of: OKLab(r: c.redComponent, g: c.greenComponent, b: c.blueComponent)))]
    }

    /// The gradient the dots make: their colours, running the way the dots
    /// lie. The grain is `old`'s.
    static func gradient(_ dots: [CGPoint], keeping old: SpaceGradient?) -> SpaceGradient? {
        guard let from = dots.first, let to = dots.last else { return nil }
        var colours = dots.map(hex(at:))
        if colours.count == 1 { colours.append(colours[0]) }
        var angle = old?.angle ?? SpaceGradient.defaultAngle
        if distance(from, to) > 4 {
            angle = atan2(to.x - from.x, -(to.y - from.y)) * 180 / .pi
            if angle < 0 { angle += 360 }
        }
        var made = SpaceGradient(colours: colours, angle: angle, grain: old?.grain ?? false)
        made.noise = old?.noise
        made.spots = dots.map { [Double($0.x / side), Double($0.y / side)] }
        return made
    }

    /// One more, or one fewer: beside the main one, as far from the middle.
    static func resized(_ dots: [CGPoint], to count: Int) -> [CGPoint] {
        guard count > 0, let lead = dots.isEmpty ? nil : dots[main(of: dots.count)] else { return [] }
        let out = max(distance(lead, middle), 30), at = turn(lead)
        let near = { (by: Double) in held(point(turn: at + by, radius: out), edge: 15) }
        switch count {
        case 1: return [lead]
        case 2: return [lead, dots.count == 3 ? dots[0] : near(-45)]
        default: return [near(-42), lead, near(42)]
        }
    }
}

extension SpaceGradient {
    /// The dots it was made with, one a colour, across the field from 0 to
    /// 1; nil for one from before, or for places that don't fit its colours.
    var dots: [CGPoint]? {
        guard let spots, !spots.isEmpty, spots.count <= Self.most,
              spots.allSatisfy({ $0.count == 2 && $0.allSatisfy { $0.isFinite } }),
              spots.count == colours.count || (spots.count == 1 && colours.count == 2 && colours[0] == colours[1])
        else { return nil }
        return spots.map { CGPoint(x: $0[0], y: $0[1]) }
    }

    /// How much grain, 0 to 1: a third is the grain there was when it was
    /// only on or off.
    var grainAmount: Double {
        get { grain ? min(max(noise ?? 1.0 / 3, 0), 1) : 0 }
        set { grain = newValue > 0.001; noise = grain ? min(newValue, 1) : nil }
    }
}

// MARK: - the card

struct SpaceLookPicker: View {
    @ObservedObject var browser: Browser
    @ObservedObject private var prefs: Preferences
    let id: UUID

    static let width: CGFloat = 312
    static let height: CGFloat = 432

    @Environment(\.colorScheme) private var scheme
    @State private var blends: Bool
    @State private var drag: Drag?
    @State private var dial: Double?

    /// A dot being carried: which, where all of them were, where it began.
    private struct Drag {
        var index: Int
        var start: [CGPoint]
        var dots: [CGPoint]
        var moved = false
    }

    init(browser: Browser, id: UUID) {
        self.browser = browser
        self.prefs = browser.prefs
        self.id = id
        let space = browser.spaces.first { $0.id == id } ?? browser.space
        _blends = State(initialValue: DotField.dots(of: space).count == 2)
    }

    private var space: Space { browser.spaces.first { $0.id == id } ?? browser.space }
    private var dots: [CGPoint] { drag?.dots ?? DotField.dots(of: space) }
    private var dark: Bool { scheme == .dark }
    private func ink(_ alpha: Double) -> Color { (dark ? Color.white : .black).opacity(alpha) }
    private var carrying: Bool { drag?.moved == true }

    var body: some View {
        let dots = self.dots
        let lead = dots.isEmpty ? nil : dots[DotField.main(of: dots.count)]
        let tint = lead.map { colour(DotField.hex(at: $0)) } ?? ink(0.2)
        return ZStack(alignment: .topLeading) {
            field(dots).offset(x: 12, y: 12)
            swatches(dots).offset(y: 310)
            Group {
                StrengthLine(strength: dots.isEmpty ? .subtle : space.washStrength, tint: tint, dark: dark) { browser.setSpaceStrength(id, to: $0) }
                    .offset(x: 13, y: 364)
                GrainDial(value: grain, tint: tint, dark: dark).offset(x: 228, y: 354)
            }
            .opacity(dots.isEmpty ? 0.4 : 1)
            .disabled(dots.isEmpty)
        }
        .frame(width: Self.width, height: Self.height, alignment: .topLeading)
    }

    /// With the window as glass, the grain is the glass's own, the one
    /// that shows; otherwise this space's.
    private var grain: Binding<Double> {
        browser.glassy ? $prefs.glassGrain : Binding(
            get: { space.gradient?.grainAmount ?? 0 },
            set: { value in
                guard var gradient = DotField.gradient(dots, keeping: space.gradient) else { return }
                gradient.grainAmount = value
                browser.setSpaceGradient(id, to: gradient)
            })
    }

    // MARK: the field

    private func field(_ dots: [CGPoint]) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let main = DotField.main(of: dots.count)
        return ZStack(alignment: .topLeading) {
            shape.fill(dark ? Color.black.opacity(0.14) : Color.white.opacity(0.55))
            ZStack(alignment: .topLeading) {
                ForEach(dots.indices, id: \.self) { at in
                    let size: CGFloat = at == main ? 250 : 200
                    Circle().fill(colour(DotField.hex(at: dots[at])))
                        .frame(width: size, height: size)
                        .blur(radius: 32)
                        .opacity(0.6)
                        .position(dots[at])
                }
                Lattice(dots: dots, dark: dark, carrying: carrying)
            }
            .frame(width: DotField.side, height: DotField.side)
            .clipShape(shape)
            .allowsHitTesting(false)
            shape.strokeBorder(ink(dark ? 0.08 : 0.06), lineWidth: 1).allowsHitTesting(false)

            if dots.isEmpty {
                Text("Click anywhere\nto add a color")
                    .font(.system(size: 13, weight: .medium))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(ink(0.6))
                    .position(x: 144, y: 143)
                    .allowsHitTesting(false)
            }
            if let drag, drag.moved, drag.start.indices.contains(drag.index) {
                Circle().strokeBorder(Color.white.opacity(0.8), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    .frame(width: 26, height: 26)
                    .position(drag.start[drag.index])
                    .allowsHitTesting(false)
            }
            ForEach(dots.indices, id: \.self) { at in
                dot(at, dots, main: main)
            }
            if let drag, drag.moved, dots.indices.contains(drag.index) {
                let p = dots[drag.index]
                let over = drag.index == main ? 48.0 : 36.0
                Text(DotField.name(at: p))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(ink(0.85))
                    .padding(.horizontal, 11).frame(height: 24)
                    .background(dark ? Color(white: 0.25) : .white, in: Capsule())
                    .shadow(color: .black.opacity(0.15), radius: 4, y: 1)
                    .fixedSize()
                    .position(x: min(max(p.x, 40), DotField.side - 40), y: p.y > over + 14 ? p.y - over : p.y + over)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: DotField.side, height: DotField.side)
        .contentShape(shape)
        .gesture(carry)
        .overlay(alignment: .top) {
            HStack(spacing: 4) {
                look(.system, "sparkles", "Light or dark with your Mac")
                look(.light, "sun.max", "Always light, in every space")
                look(.dark, "moon.fill", "Always dark, in every space")
            }
            .padding(.top, 12)
            .opacity(carrying ? 0 : 1)
        }
        .overlay(alignment: .bottom) {
            HStack(spacing: 8) {
                sign("minus", "Remove a color", on: !dots.isEmpty) { resize(dots.count - 1) }
                sign("plus", "Add a color", on: dots.count < SpaceGradient.most) { dots.isEmpty ? add() : resize(dots.count + 1) }
            }
            .padding(.bottom, 14)
            .opacity(carrying ? 0 : 1)
        }
        .animation(Motion.quick, value: carrying)
    }

    private func dot(_ at: Int, _ dots: [CGPoint], main: Int) -> some View {
        let lead = at == main
        let held = carrying && drag?.index == at
        let size: CGFloat = lead ? (held ? 48 : 38) : (held ? 32 : 26)
        return Circle().fill(colour(DotField.hex(at: dots[at])))
            .overlay(Circle().strokeBorder(.white, lineWidth: lead ? 4 : 3))
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.22), radius: 5, y: 2)
            .animation(Motion.quick, value: size)
            .position(dots[at])
            .zIndex(lead ? 1 : 0)
            .accessibilityElement()
            .accessibilityLabel(lead ? "Color" : "Second color")
            .accessibilityValue(DotField.name(at: dots[at]))
            .accessibilityAdjustableAction { way in
                let by = way == .increment ? 12.0 : -12.0
                let p = DotField.point(turn: DotField.turn(dots[at]) + by, radius: max(20, DotField.distance(dots[at], DotField.middle)))
                put(moved(dots, at, to: p))
            }
    }

    /// A click where there is no dot brings the main one there; from a dot,
    /// that one is carried.
    private var carry: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { touch in
                if drag == nil {
                    let now = DotField.dots(of: space)
                    let main = DotField.main(of: now.count)
                    let near = now.indices.min { DotField.distance(now[$0], touch.startLocation) < DotField.distance(now[$1], touch.startLocation) }
                    let reach = { (at: Int) -> CGFloat in at == main ? 24 : 18 }
                    if let near, DotField.distance(now[near], touch.startLocation) <= reach(near) {
                        drag = Drag(index: near, start: now, dots: now)
                    } else {
                        let first = now.isEmpty
                        let there = DotField.held(touch.startLocation)
                        let next = first ? [there] : moved(now, main, to: there)
                        drag = Drag(index: main, start: next, dots: next)
                        put(next, saving: false)
                        if first { strengthen() }
                    }
                }
                guard var carried = drag, carried.moved || hypot(touch.translation.width, touch.translation.height) > 3 else { return }
                let from = carried.start[carried.index]
                carried.moved = true
                carried.dots = moved(carried.start, carried.index,
                                     to: CGPoint(x: from.x + touch.translation.width, y: from.y + touch.translation.height))
                drag = carried
                put(carried.dots, saving: false)
            }
            .onEnded { _ in
                if let drag { put(drag.dots) }
                drag = nil
            }
    }

    /// The main one takes the others round with it; another moves alone.
    private func moved(_ dots: [CGPoint], _ at: Int, to place: CGPoint) -> [CGPoint] {
        let main = DotField.main(of: dots.count)
        var out = dots
        let there = DotField.held(place, edge: at == main ? 22 : 15)
        out[at] = there
        guard at == main, dots.count > 1 else { return out }
        let by = DotField.turn(there) - DotField.turn(dots[main])
        let was = max(DotField.distance(dots[main], DotField.middle), 12)
        let now = max(DotField.distance(there, DotField.middle), 12)
        for other in dots.indices where other != main {
            let far = max(DotField.distance(dots[other], DotField.middle), 12) * now / was
            out[other] = DotField.held(DotField.point(turn: DotField.turn(dots[other]) + by, radius: min(far, 170)), edge: 15)
        }
        return out
    }

    // MARK: changes

    private func put(_ dots: [CGPoint], saving: Bool = true) {
        guard let gradient = DotField.gradient(dots, keeping: space.gradient) else { return browser.chooseLook(id, .none) }
        browser.setSpaceGradient(id, to: gradient, saving: saving)
    }

    /// A space's first colour shows well enough to be seen as chosen; the
    /// line under the field takes it down again.
    private func strengthen() {
        if space.strength == nil { browser.setSpaceStrength(id, to: .rich) }
    }

    private func add() {
        put([DotField.point(turn: 216)])
        strengthen()
    }

    private func resize(_ count: Int) {
        withAnimation(Motion.quick) { put(DotField.resized(dots, to: count)) }
    }

    // MARK: pieces

    private func look(_ look: Look, _ symbol: String, _ help: String) -> some View {
        let on = prefs.look == look
        return Button { prefs.look = look } label: {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(ink(on ? 0.85 : 0.55))
                .frame(width: 32, height: 32)
                .background {
                    if on {
                        Circle().fill(Color.white.opacity(dark ? 0.2 : 0.9))
                            .shadow(color: .black.opacity(dark ? 0 : 0.12), radius: 2, y: 1)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(look.title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func sign(_ symbol: String, _ name: String, on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(ink(on ? 0.6 : 0.2))
                .frame(width: 28, height: 28)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!on)
        .help(name)
        .accessibilityLabel(name)
    }

    /// Eight at a time: the colours, then blends of two neighbours.
    private func swatches(_ dots: [CGPoint]) -> some View {
        HStack(spacing: 0) {
            arrow("chevron.left", "Colors", on: blends) { blends = false }
            Spacer(minLength: 0)
            HStack(spacing: 9.4) {
                ForEach(DotField.row.indices, id: \.self) { at in
                    let from = DotField.row[at], to = DotField.row[(at + 1) % DotField.row.count]
                    let places = blends ? [DotField.point(turn: Double(from) * 36), DotField.point(turn: Double(to) * 36)]
                        : [DotField.point(turn: Double(from) * 36)]
                    let on = dots.count == places.count && zip(dots, places).allSatisfy { DotField.distance($0, $1) < 3 }
                    let name = blends ? "\(DotField.ring[from].name) and \(DotField.ring[to].name)" : DotField.ring[from].name
                    Button {
                        let first = dots.isEmpty
                        withAnimation(Motion.quick) { put(places) }
                        if first { strengthen() }
                    } label: {
                        Circle()
                            .fill(blends
                                ? AnyShapeStyle(LinearGradient(colors: [colour(DotField.ring[from].hex), colour(DotField.ring[to].hex)],
                                                               startPoint: .topLeading, endPoint: .bottomTrailing))
                                : AnyShapeStyle(colour(DotField.ring[from].hex)))
                            .frame(width: 20, height: 20)
                            .background {
                                if on {
                                    Circle().fill(.white).padding(-3).shadow(color: .black.opacity(0.22), radius: 2.5, y: 1)
                                }
                            }
                            .contentShape(Circle().inset(by: -4))
                    }
                    .buttonStyle(.plain)
                    .help(name)
                    .accessibilityLabel(name)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            Spacer(minLength: 0)
            arrow("chevron.right", "Blends", on: !blends) { blends = true }
        }
        .padding(.horizontal, 10)
        .frame(width: Self.width, height: 28)
    }

    private func arrow(_ symbol: String, _ name: String, on: Bool, _ act: @escaping () -> Void) -> some View {
        Button { withAnimation(Motion.quick) { act() } } label: {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(ink(on ? 0.55 : 0.2))
                .frame(width: 28, height: 28)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!on)
        .help(name)
        .accessibilityLabel(name)
    }

    private func colour(_ hex: String) -> Color { Self.colour(hex) }
    static func colour(_ hex: String) -> Color {
        guard let lab = OKLab(hex: hex) else { return .gray }
        let (r, g, b) = lab.srgb
        return Color(.sRGB, red: r, green: g, blue: b)
    }
}

/// The dots of the field: quiet, and lit and larger near a colour. None are
/// drawn under the buttons or the words.
private struct Lattice: View {
    let dots: [CGPoint]
    let dark: Bool
    let carrying: Bool

    var body: some View {
        Canvas { context, _ in
            var rest = Path(), lit = Path()
            let top = CGRect(x: 88, y: 6, width: 112, height: 44)
            let foot = CGRect(x: 106, y: 240, width: 76, height: 36)
            let words = CGRect(x: 80, y: 116, width: 128, height: 54)
            let reach: CGFloat = carrying ? 78 : 62
            for x in 0..<DotField.across {
                for y in 0..<DotField.across {
                    let p = CGPoint(x: DotField.first + CGFloat(x) * DotField.gap, y: DotField.first + CGFloat(y) * DotField.gap)
                    if !carrying, top.contains(p) || foot.contains(p) { continue }
                    if dots.isEmpty, words.contains(p) { continue }
                    let near = dots.map { DotField.distance($0, p) }.min() ?? .infinity
                    let r = near < reach ? 1 + 2 * (1 - near / reach) : 1
                    let dot = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
                    if near < reach { lit.addEllipse(in: dot) } else { rest.addEllipse(in: dot) }
                }
            }
            context.fill(rest, with: .color((dark ? Color.white : .black).opacity(dark ? 0.2 : 0.17)))
            context.fill(lit, with: .color(.white.opacity(0.85)))
        }
        .frame(width: DotField.side, height: DotField.side)
    }
}

/// How strongly the colour shows: a line that swells, and a knob on it that
/// rests at Subtle, Rich, Vivid or Bold.
private struct StrengthLine: View {
    let strength: SpaceStrength
    let tint: Color
    let dark: Bool
    let choose: (SpaceStrength) -> Void
    private static let length: CGFloat = 184
    private static let inset: CGFloat = 11

    private struct Wave: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            for step in 0...184 {
                let x = CGFloat(step), swell = 1.5 + 6 * x / rect.width
                let p = CGPoint(x: x * rect.width / 184, y: rect.midY - sin(x / 20.4 * 2 * .pi) * swell)
                if step == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            return path
        }
    }

    var body: some View {
        let all = SpaceStrength.allCases
        let share = CGFloat(all.firstIndex(of: strength) ?? 0) / CGFloat(all.count - 1)
        let x = share * Self.length
        let line = StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
        return ZStack(alignment: .leading) {
            Wave().stroke((dark ? Color.white : .black).opacity(0.18), style: line)
                .frame(width: Self.length, height: 20).offset(x: Self.inset)
            Wave().stroke(tint, style: line)
                .frame(width: Self.length, height: 20)
                .mask(alignment: .leading) { Rectangle().frame(width: x + 2, height: 30).offset(x: -2) }
                .offset(x: Self.inset)
            Circle().fill(.white)
                .frame(width: 22, height: 22)
                .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
                .offset(x: x)
        }
        .frame(width: Self.length + Self.inset * 2, height: 40, alignment: .leading)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { touch in
            let to = min(max((touch.location.x - Self.inset) / Self.length, 0), 1)
            let next = all[Int((to * CGFloat(all.count - 1)).rounded())]
            if next != strength { choose(next) }
        })
        .animation(Motion.quick, value: strength)
        .help("How strongly the color shows: \(strength.name)")
        .accessibilityElement()
        .accessibilityLabel("Strength")
        .accessibilityValue(strength.name)
        .accessibilityAdjustableAction { way in
            let at = (all.firstIndex(of: strength) ?? 0) + (way == .increment ? 1 : -1)
            if all.indices.contains(at) { choose(all[at]) }
        }
    }
}

/// The grain: turned round, none at the top.
private struct GrainDial: View {
    @Binding var value: Double
    let tint: Color
    let dark: Bool
    private static let ticks = 20
    private static let side: CGFloat = 60
    @State private var last: Double?

    var body: some View {
        let on = Int((value * Double(Self.ticks)).rounded())
        return ZStack {
            ForEach(0..<Self.ticks, id: \.self) { at in
                Circle().fill(at < on ? tint : (dark ? Color.white : .black).opacity(0.2))
                    .frame(width: 3, height: 3)
                    .offset(y: -27.5)
                    .rotationEffect(.degrees(Double(at) * 18))
            }
            Circle().fill(dark ? Color(white: 0.29) : .white)
                .frame(width: 38, height: 38)
                .shadow(color: .black.opacity(0.18), radius: 4, y: 1.5)
            Circle().fill((dark ? Color.white : .black).opacity(0.55))
                .frame(width: 5, height: 5)
                .offset(y: -12)
                .rotationEffect(.degrees(value * 360))
        }
        .frame(width: Self.side, height: Self.side)
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { touch in
            var turn = atan2(touch.location.x - Self.side / 2, -(touch.location.y - Self.side / 2)) / (2 * .pi)
            if turn < 0 { turn += 1 }
            // Past the top it stops, at none or at all, rather than jump
            // from one to the other.
            if let last, abs(turn - last) > 0.5 { turn = last > 0.5 ? 1 : 0 } else { last = turn }
            let next = (turn * Double(Self.ticks)).rounded() / Double(Self.ticks)
            if abs(next - value) > 0.001 { value = next }
        }.onEnded { _ in last = nil })
        .help("Grain: \(on == 0 ? "None" : "\(Int((value * 100).rounded()))%")")
        .accessibilityElement()
        .accessibilityLabel("Grain")
        .accessibilityValue("\(Int((value * 100).rounded())) percent")
        .accessibilityAdjustableAction { way in value = min(max(value + (way == .increment ? 0.1 : -0.1), 0), 1) }
    }
}

// MARK: - its window

/// The picker on a card of glass beside the column, so the column shows
/// what is picked. A click elsewhere keeps it; Escape puts back what was
/// there.
@MainActor
enum SpaceLookPopover {
    private static var panel: NSPanel?
    private static var watches: [Any] = []
    private static var resign: Any?
    /// Where the space's menu was last opened, on screen: the icon.
    static var anchor: NSPoint?

    static var isShown: Bool { panel != nil }

    /// `below`: under the button pressed, in Settings, rather than beside
    /// the column.
    static func show(for browser: Browser, space id: UUID? = nil, below: Bool = false) {
        // A probe's window is never shown (Tests/space_gradient.py chooses
        // through the bench), and a card is a window.
        guard ProcessInfo.processInfo.environment["SEARCH_PROBE"] == nil,
              let window = browser.window, window.isVisible,
              let space = browser.spaces.first(where: { $0.id == id ?? browser.space.id }) else { return }
        hide()
        let before = (look: browser.prefs.look, grain: browser.prefs.glassGrain)
        let card = GlassCard.panel(SpaceLookPicker(browser: browser, id: space.id))
        let size = card.frame.size
        let at = anchor ?? NSPoint(x: window.frame.minX + 24, y: window.frame.minY + 24)
        var origin: NSPoint
        if below {
            origin = NSPoint(x: at.x - size.width / 2, y: at.y - 18 - size.height)
        } else if browser.prefs.sidebar {
            let wide = browser.prefs.columnWidth + 12
            origin = NSPoint(x: browser.prefs.sidePosition == .right ? window.frame.maxX - wide - size.width : window.frame.minX + wide,
                             y: at.y - size.height / 2)
        } else {
            origin = NSPoint(x: at.x - 24, y: at.y - 18 - size.height)
        }
        if let screen = window.screen?.visibleFrame {
            origin.x = min(max(origin.x, screen.minX + 8), screen.maxX - size.width - 8)
            origin.y = min(max(origin.y, max(screen.minY, window.frame.minY) + 12), screen.maxY - size.height - 8)
        }
        card.setFrameOrigin(origin)
        window.addChildWindow(card, ordered: .above)
        panel = card

        let keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak browser] event in
            guard event.keyCode == 53 else { return event }
            MainActor.assumeIsolated {
                if let browser {
                    browser.restoreLook(space.id, colour: space.colour, gradient: space.gradient, strength: space.strength)
                    if browser.prefs.look != before.look { browser.prefs.look = before.look }
                    if browser.prefs.glassGrain != before.grain { browser.prefs.glassGrain = before.grain }
                }
                hide()
            }
            return nil
        }
        let clicks = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            MainActor.assumeIsolated { if event.window !== panel { hide() } }
            return event
        }
        watches = [keys, clicks].compactMap { $0 }
        resign = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { hide() }
        }
    }

    static func hide() {
        watches.forEach(NSEvent.removeMonitor)
        watches = []
        if let resign { NotificationCenter.default.removeObserver(resign) }
        resign = nil
        if let panel {
            panel.parent?.removeChildWindow(panel)
            panel.orderOut(nil)
        }
        panel = nil
    }
}

/// A card of Liquid Glass in a small window of its own: the site's popup
/// (SiteCard.swift) and the colour picker.
@MainActor
enum GlassCard {
    static let corner: CGFloat = 28

    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }

    /// Takes the first click though its window never becomes key.
    private final class Host: NSHostingView<AnyView> {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    static func panel(_ view: some View) -> NSPanel {
        let host = Host(rootView: AnyView(view.fixedSize()))
        let size = host.fittingSize
        let ground = NSView(frame: NSRect(origin: .zero, size: size))
        let back = glass(ground.bounds)
        for view in [back, host] {
            view.frame = ground.bounds
            view.autoresizingMask = [.width, .height]
            ground.addSubview(view)
        }
        let panel = Panel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = ground
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = true
        panel.isReleasedWhenClosed = false
        return panel
    }

    /// What the card stands on: Liquid Glass, or before macOS 26 the Mac's
    /// own blur with a hairline round it.
    static func glass(_ frame: NSRect) -> NSView {
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView(frame: frame)
            glass.style = .regular
            glass.cornerRadius = corner
            // Enough of the window's own ground that small words read over
            // a page of any colour, and the glass still bends what is under.
            glass.tintColor = Palette.NS.ground.withAlphaComponent(0.45)
            return glass
        }
        let glass = NSVisualEffectView(frame: frame)
        glass.material = .popover
        glass.state = .active
        glass.wantsLayer = true
        glass.layer?.cornerRadius = corner
        glass.layer?.cornerCurve = .continuous
        glass.layer?.masksToBounds = true
        glass.layer?.borderWidth = 0.5
        glass.layer?.borderColor = MenuMetrics.edge.cgColor
        // The material behind the window ignores the layer's corners: a mask
        // rounds it, and the window's shadow with it.
        glass.maskImage = Self.rounded(corner)
        return glass
    }

    /// A rounded rectangle that stretches to any size, its corners kept.
    private static func rounded(_ corner: CGFloat) -> NSImage {
        let side = corner * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: corner, yRadius: corner).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: corner, left: corner, bottom: corner, right: corner)
        image.resizingMode = .stretch
        return image
    }
}

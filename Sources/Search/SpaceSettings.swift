import SwiftUI

/// Settings › Spaces & Pins: the window's profile's spaces in the order the
/// swipe, ⌃1–⌃9 and the space menu follow, with arrows to move each one and
/// a handle to carry it.
struct SpaceList: View {
    @ObservedObject var browser: Browser
    @State private var dragging: UUID?

    var body: some View {
        VStack(spacing: 0) {
            ForEach(browser.spaces) { space in
                SpaceRow(browser: browser, space: space, index: index(of: space), count: browser.spaces.count,
                         dragging: $dragging) { step in
                    withAnimation(Motion.settle) {
                        browser.moveSpace(space.id, to: index(of: space) + step)
                    }
                }
                .onDrop(of: [.text], delegate: SpaceOrderDrop(browser: browser, target: space.id,
                                                              dragging: $dragging))
            }
        }
        .animation(Motion.settle, value: browser.spaces.map(\.id))
    }

    private func index(of space: Space) -> Int {
        browser.spaces.firstIndex { $0.id == space.id } ?? 0
    }
}

/// One space in the list: its colours and symbol, its name, the arrows to
/// move it, the handle to carry it and the way to its colours. One view per space, so a change of order moves
/// the row.
private struct SpaceRow: View {
    let browser: Browser
    let space: Space
    let index: Int
    let count: Int
    @Binding var dragging: UUID?
    let move: (Int) -> Void
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 0) {
            if index > 0 { Rule(inset: 48) }
            HStack(spacing: 12) {
                swatch
                VStack(alignment: .leading, spacing: 2) {
                    Text(space.name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Palette.ink)
                    // Said only where it is not as the others are.
                    if Spaces.ownsStore(space.id) {
                        Text("Has its own sign-ins")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.muted)
                    }
                }
                Spacer(minLength: 8)
                if count > 1 {
                    OrderButtons(name: space.name, index: index, count: count, move: move)
                    handle
                }
                Pill("Color…") {
                    let pointer = NSEvent.mouseLocation
                    SpaceLookPopover.anchor = NSPoint(x: pointer.x - 156, y: pointer.y - 18)
                    SpaceLookPopover.show(for: browser, space: space.id, below: true)
                }
                .accessibilityLabel("Color of \(space.name)")
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 45)
        }
    }

    /// The space's colours, as its column wears them, round its symbol.
    private var swatch: some View {
        Circle()
            .fill(colours.isEmpty ? AnyShapeStyle(Palette.button)
                  : AnyShapeStyle(LinearGradient(colors: colours, startPoint: .topLeading, endPoint: .bottomTrailing)))
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
            .overlay {
                Image(systemName: space.symbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(colours.isEmpty ? AnyShapeStyle(Palette.muted) : AnyShapeStyle(.white))
                    .shadow(color: .black.opacity(colours.isEmpty ? 0 : 0.25), radius: 1)
            }
            .frame(width: 22, height: 22)
            .accessibilityHidden(true)
    }

    private var colours: [Color] { DotField.dots(of: space).map { Color(hex: DotField.hex(at: $0)) } }

    /// Carried up or down the list; the rows it passes make room as it comes.
    /// Two columns of three dots, as a grip handle: SF Symbols has no 2×3.
    private var handle: some View {
        HStack(spacing: 3) {
            ForEach(0..<2, id: \.self) { _ in
                VStack(spacing: 2.5) {
                    ForEach(0..<3, id: \.self) { _ in
                        Circle()
                            .fill(hovering ? Palette.ink.opacity(0.75) : Palette.muted)
                            .frame(width: 2.5, height: 2.5)
                    }
                }
            }
        }
        .frame(width: 24, height: 24)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(hovering ? Palette.hover : .clear)
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .animation(Motion.quick, value: hovering)
        .help("Drag to reorder")
        .accessibilityLabel("Reorder \(space.name)")
        .onDrag {
            dragging = space.id
            return NSItemProvider(object: space.id.uuidString as NSString)
        } preview: {
            HStack(spacing: 8) {
                Image(systemName: space.symbol)
                    .foregroundStyle(space.tint ?? Palette.muted)
                Text(space.name)
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Palette.ground, in: Capsule())
            .overlay(Capsule().strokeBorder(Palette.hairline, lineWidth: 1))
            .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
        }
    }
}

/// A space carried over another takes its place as it comes, as a tab
/// carried over another row does.
private struct SpaceOrderDrop: DropDelegate {
    let browser: Browser
    let target: UUID
    @Binding var dragging: UUID?

    func dropEntered(info: DropInfo) {
        guard let dragging, dragging != target,
              let to = browser.spaces.firstIndex(where: { $0.id == target }) else { return }
        withAnimation(Motion.settle) {
            browser.moveSpace(dragging, to: to)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: dragging == nil ? .forbidden : .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        withAnimation(Motion.quick) { dragging = nil }
        return true
    }
}

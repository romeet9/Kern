import SwiftUI

// What plays in another tab, or in the Spotify app, at the foot of the
// sidebar: just text. Its title, who it's by and a pause, with no box around
// them. Under the pointer it opens upwards: a slider with the time under it,
// and a step back and on beside the pause.

/// The player's words, slider and buttons.
struct TextPlayer: View {
    /// A button beside the pause.
    struct Step {
        let symbol: String
        let label: String
        let action: () -> Void
    }

    let title: String
    let subtitle: String
    let paused: Bool
    /// None for a live stream: no slider then.
    let time: MediaTimeline?
    /// None where there is nothing to step through, or no room.
    let back: Step?
    let forward: Step?
    @Binding var open: Bool
    @Binding var dragging: Bool
    /// Open with a slider: the column's rows end higher (SideBar).
    @Binding var grown: Bool
    let go: () -> Void
    let play: () -> Void
    let seek: (Double) -> Void
    /// Whose it is, for a test run's pointer (Bench.hoverPlayers).
    var id: Tab.ID?

    @State private var inside = false
    @State private var overPause = false
    /// Open long enough for a press on the slider to be meant.
    @State private var armed = false
    @State private var draft: Double?

    static let height: CGFloat = 42
    static let growth: CGFloat = 36

    /// Not while the pointer is on the pause: opening moves it, and a press
    /// meant for it would land on the slider.
    private var wanted: Bool { dragging || (inside && (open || !overPause)) }
    private var tall: Bool { open && time != nil }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                words
                if open, let back { TextPlayerKey(step: back).transition(.opacity) }
                TextPlayerKey(step: Step(symbol: paused ? "play.fill" : "pause.fill", label: paused ? "Play" : "Pause", action: play), size: 17)
                    .onHover { overPause = $0 }
                if open, let forward { TextPlayerKey(step: forward).transition(.opacity) }
            }
            .padding(.trailing, 6)
            .frame(height: Self.height)
            if tall, let time { along(time).transition(.opacity) }
        }
        .padding(.leading, 10)
        .frame(height: tall ? Self.height + Self.growth : Self.height, alignment: .top)
        .contentShape(Rectangle())
        .onHover { inside = $0 }
        .task(id: wanted) {
            if open != wanted {
                do { try await Task.sleep(for: .milliseconds(wanted ? 160 : 120)) } catch { return }
                armed = false
                withAnimation(Motion.glide) { open = wanted }
            }
            guard wanted, !armed else { return }
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            armed = true
        }
        .onChange(of: tall) { _, now in withAnimation(Motion.glide) { grown = now } }
        .onAppear { if Store.testing, let id { Bench.hoverPlayers[id] = { inside = $0 } } }
        .onDisappear {
            if Store.testing, let id { Bench.hoverPlayers[id] = nil }
            if tall { grown = false }
            open = false
            dragging = false
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Now playing")
    }

    private var words: some View {
        Button(action: go) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.ink.opacity(0.95))
                if !subtitle.isEmpty {
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(Palette.ink.opacity(0.72))
                }
            }
            .lineLimit(1).truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(subtitle.isEmpty ? title : title + " · " + subtitle)
        .accessibilityHint("Goes to it")
    }

    private func along(_ time: MediaTimeline) -> some View {
        let now = draft ?? time.position
        return VStack(spacing: 1) {
            TextPlayerSlider(time: time, draft: $draft, dragging: $dragging, seek: seek)
                .allowsHitTesting(armed || dragging)
            HStack {
                Text(MediaTimeline.clock(now))
                Spacer(minLength: 4)
                Text("−" + MediaTimeline.clock(time.duration - now))
            }
            .font(.system(size: 11).monospacedDigit())
            .foregroundStyle(Palette.ink.opacity(0.72))
            .lineLimit(1)
            .accessibilityHidden(true)
        }
        .padding(.trailing, 10)
        .frame(height: Self.growth, alignment: .top)
    }
}

/// A plain symbol with a faint disc under the pointer, and room to hit.
private struct TextPlayerKey: View {
    let step: TextPlayer.Step
    var size: CGFloat = 14
    @State private var hovering = false

    var body: some View {
        Button(action: step.action) {
            Image(systemName: step.symbol).font(.system(size: size, weight: .medium))
                .foregroundStyle(Palette.ink.opacity(hovering ? 1 : 0.92))
                .frame(width: 28, height: 28)
                .background(Palette.ink.opacity(hovering ? 0.1 : 0), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.quick, value: hovering)
        .help(step.label).accessibilityLabel(step.label)
    }
}

/// How far along it is, dragged to move: a thin line and a round knob.
private struct TextPlayerSlider: View {
    let time: MediaTimeline
    @Binding var draft: Double?
    @Binding var dragging: Bool
    let seek: (Double) -> Void

    private static let knob: CGFloat = 14

    var body: some View {
        let part = min(1, max(0, (draft ?? time.position) / time.duration))
        GeometryReader { geo in
            let span = max(1, geo.size.width - Self.knob)
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.ink.opacity(0.18)).frame(height: 4)
                Capsule().fill(Palette.ink.opacity(0.85)).frame(width: span * part + Self.knob / 2, height: 4)
                Circle().fill(.white).frame(width: Self.knob, height: Self.knob)
                    .shadow(color: .black.opacity(0.28), radius: 2, y: 1)
                    .offset(x: span * part)
            }
            .frame(height: geo.size.height)
            .contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance: 0)
                .onChanged { point in
                    dragging = true
                    draft = time.target((point.location.x - Self.knob / 2) / span)
                }
                .onEnded { point in
                    seek(time.target((point.location.x - Self.knob / 2) / span))
                    draft = nil
                    dragging = false
                })
        }
        .frame(height: 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Playback position")
        .accessibilityValue(MediaTimeline.clock(time.position) + " of " + MediaTimeline.clock(time.duration))
        .accessibilityAdjustableAction { way in
            seek(min(time.duration, max(0, time.position + (way == .increment ? 10 : -10))))
        }
    }
}

/// A tab playing out of sight (Player.swift).
struct WebTextPlayer: View {
    @ObservedObject var browser: Browser
    @ObservedObject var prefs: Preferences
    @ObservedObject var tab: Tab
    @Binding var grown: Bool
    @State private var media: WebPlayback?
    @State private var open = false
    @State private var dragging = false

    /// Narrower, the title needs the steps' room.
    static let stepsFrom: CGFloat = 220

    /// Without the count some sites keep in front: "(66) a playlist".
    static func plain(_ title: String) -> String {
        let rest = title.replacingOccurrences(of: #"^\(\d+\+?\)\s+"#, with: "", options: .regularExpression)
        return rest.isEmpty ? title : rest
    }

    /// Who it's by, or else the site.
    static func byline(artist: String?, page: URL?, muted: Bool) -> String {
        var by = artist ?? ""
        if by.isEmpty { by = page?.host() ?? "" }
        if by.hasPrefix("www.") { by.removeFirst(4) }
        return muted ? (by.isEmpty ? "Muted" : "Muted · " + by) : by
    }

    private struct Key: Equatable { let page: URL?; let label: String; let on: Bool }

    var body: some View {
        let named = media?.title ?? ""
        let steps = media?.timeline != nil && prefs.columnWidth >= Self.stepsFrom
        TextPlayer(title: named.isEmpty ? Self.plain(tab.label) : named,
                   subtitle: Self.byline(artist: media?.artist, page: tab.pageAddress, muted: tab.muted),
                   paused: tab.stilled, time: media?.timeline,
                   back: steps ? .init(symbol: "gobackward.10", label: "Back 10 Seconds") { step(-10) } : nil,
                   forward: steps ? .init(symbol: "goforward.10", label: "Forward 10 Seconds") { step(10) } : nil,
                   open: $open, dragging: $dragging, grown: $grown,
                   go: { browser.goToPlayer(tab) },
                   play: { if tab.stilled { tab.playAgain() } else { tab.still() } },
                   seek: seek, id: tab.id)
            // What it plays, once as it changes; how far along, once a
            // second and only under the pointer.
            .task(id: Key(page: tab.pageAddress, label: tab.label, on: open)) {
                while !Task.isCancelled {
                    let next = await WebPlayback.current(tab)
                    guard !Task.isCancelled else { return }
                    if !dragging { media = next }
                    guard open else { return }
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                }
            }
            .contextMenu {
                Button("Go to Tab", systemImage: "macwindow") { browser.goToPlayer(tab) }
                Button(tab.muted ? "Unmute Tab" : "Mute Tab", systemImage: tab.muted ? "speaker.wave.2" : "speaker.slash") { tab.toggleMute() }
                if tab.stilled { Button("Put Away", systemImage: "xmark") { tab.handPause() } }
            }
    }

    private func seek(_ seconds: Double) {
        media?.seek(seconds)
        media?.timeline?.position = seconds
    }

    private func step(_ by: Double) {
        guard let time = media?.timeline else { return }
        seek(min(time.duration, max(0, time.position + by)))
    }
}

/// The Spotify app's song (Spotify.swift).
struct SpotifyTextPlayer: View {
    @ObservedObject var prefs: Preferences
    @ObservedObject var player: SpotifyPlayer
    @Binding var grown: Bool
    @State private var timing: MediaTimeline?
    @State private var open = false
    @State private var dragging = false

    private struct Key: Equatable { let track: SpotifyTrack?; let on: Bool }

    var body: some View {
        let steps = prefs.columnWidth >= WebTextPlayer.stepsFrom
        TextPlayer(title: player.track?.title ?? "Spotify", subtitle: player.track?.artist ?? "",
                   paused: player.pausedFromHere, time: timing,
                   back: steps ? .init(symbol: "backward.fill", label: "Previous", action: player.previousFromRow) : nil,
                   forward: steps ? .init(symbol: "forward.fill", label: "Next", action: player.nextFromRow) : nil,
                   open: $open, dragging: $dragging, grown: $grown,
                   go: player.activate,
                   play: { if player.pausedFromHere { player.playFromRow() } else { player.pauseFromRow() } },
                   seek: { seconds in
                       player.seekFromRow(seconds)
                       timing?.position = seconds
                   })
            .onChange(of: player.track) { timing = nil }
            .task(id: Key(track: player.track, on: open)) {
                guard open else { return }
                while !Task.isCancelled {
                    let sample = await player.timingFromRow()
                    guard !Task.isCancelled else { return }
                    if !dragging { timing = sample }
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                }
            }
            .contextMenu {
                Button("Next", systemImage: "forward.fill") { player.nextFromRow() }
                Button("Previous", systemImage: "backward.fill") { player.previousFromRow() }
                Divider()
                Button("Open Spotify", systemImage: "arrow.up.forward.app") { player.activate() }
                Button("Put Away", systemImage: "xmark") { player.close() }
            }
    }
}

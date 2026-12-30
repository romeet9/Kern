import AppKit
import Carbon
import SwiftUI

// The Spotify app on this Mac, at the foot of the sidebar beside the tabs
// that play out of sight (TextPlayer.swift): its song, its pause and play,
// and a click to bring Spotify forward.
//
// Nothing is connected to a Spotify account and nothing is asked over the
// network. Spotify has an AppleScript dictionary of its own (Spotify.sdef,
// in the app) that says what is playing and takes play, pause, next track
// and previous track. Sending it an Apple event is what macOS asks
// permission for once: Search says why in its Info.plist
// (NSAppleEventsUsageDescription), and the answer lives in System Settings ›
// Privacy & Security › Automation. Until that is allowed, and while the
// setting is off, no event is sent.
//
// Spotify doesn't announce changes, so while the setting is on and the app
// is open the player asks once every interval, off the main thread. Asking
// for an app that isn't open would launch it, so a running process is found
// first and the script only ever runs when there is one. A song change or a
// pause from the row shows up within that interval; a failed or slow ask is
// left as it was rather than flickering the row.

struct SpotifyTrack: Equatable {
    let title: String
    let artist: String
    /// The track's album cover's address, as Spotify's apple event gives it.
    let artworkURL: String?

    init(title: String, artist: String, artworkURL: String? = nil) {
        self.title = title
        self.artist = artist
        self.artworkURL = artworkURL
    }

    /// What the thin row says, as a browser's now playing usually does.
    var label: String {
        artist.isEmpty ? title : "\(title) · \(artist)"
    }
}

enum SpotifyCommand: String {
    case previous = "previous track"
    case pause
    case play
    case next = "next track"
}

/// What one look at Spotify found.
enum SpotifyReply: Equatable {
    case notRunning
    case stopped
    case playing(SpotifyTrack)
    case paused
    case denied
    case failed
}

/// What macOS said about letting Search send Spotify Apple events.
enum SpotifyPermissionReply: Equatable {
    case allowed
    case denied
    case notRunning
    case undetermined
    case failed
}

/// Everything the player asks of the Mac. The live one talks to Spotify's
/// own scripting dictionary; tests hand in their own answers so they never
/// open Spotify, prompt for Automation or wait on a timer.
@MainActor
struct SpotifySource {
    /// The running Spotify app's process, nil when it isn't open. Checked
    /// before any Apple event, since asking a script by bundle id would
    /// launch the app.
    var running: () -> pid_t?
    /// Whether Search may control Spotify; ask brings up macOS's question
    /// when it hasn't been answered yet.
    var permission: (pid_t, Bool) async -> SpotifyPermissionReply
    var query: () async -> SpotifyReply
    /// Sent without waiting: the next look picks up whether it worked.
    var send: (SpotifyCommand) -> Void
    var activate: () -> Void
    /// False for the shared player in a test run: it never starts a timer.
    var polls = true
    var timeline: () async -> MediaTimeline? = { nil }
    var seek: (Double) -> Void = { _ in }

    static let live = SpotifySource(
        running: { SpotifyBridge.running?.processIdentifier },
        permission: { pid, ask in await SpotifyBridge.shared.permission(pid: pid, ask: ask) },
        query: { await SpotifyBridge.shared.query() },
        send: { command in
            guard SpotifyBridge.running != nil else { return }
            SpotifyBridge.shared.send(command)
        },
        activate: { SpotifyBridge.running?.activate(options: []) },
        timeline: { await SpotifyBridge.shared.timeline() },
        seek: { SpotifyBridge.shared.seek($0) }
    )

    static let quiet = SpotifySource(
        running: { nil },
        permission: { _, _ in .notRunning },
        query: { .notRunning },
        send: { _ in },
        activate: {},
        polls: false
    )
}

/// The Apple events themselves, on one background queue so a slow or
/// unanswered Spotify never holds the window and only one ask is in flight.
final class SpotifyBridge: @unchecked Sendable {
    static let bundleID = "com.spotify.client"
    static let shared = SpotifyBridge()

    private let queue = DispatchQueue(label: "io.github.romeet9.kern.spotify", qos: .utility)

    @MainActor
    static var running: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .first { !$0.isTerminated }
    }

    func permission(pid: pid_t, ask: Bool) async -> SpotifyPermissionReply {
        await withCheckedContinuation { continuation in
            queue.async {
                // The address has to name a running app, which SpotifyBridge.running
                // checked on the main thread before this was asked.
                let target = NSAppleEventDescriptor(processIdentifier: pid)
                guard let address = target.aeDesc else {
                    continuation.resume(returning: .failed)
                    return
                }
                let status = AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, ask)
                let reply: SpotifyPermissionReply
                switch status {
                case noErr: reply = .allowed
                case OSStatus(errAEEventNotPermitted): reply = .denied
                case OSStatus(errAEEventWouldRequireUserConsent): reply = .undetermined
                case OSStatus(procNotFound): reply = .notRunning
                default: reply = .failed
                }
                continuation.resume(returning: reply)
            }
        }
    }

    func query() async -> SpotifyReply {
        await withCheckedContinuation { continuation in
            queue.async {
                let (text, error) = Self.run(Self.queryScript)
                if let error {
                    continuation.resume(returning: Self.reply(for: error))
                    return
                }
                // character id 31 separates the fields, leaving commas and
                // anything else in a song's name as it is.
                let parts = (text ?? "").components(separatedBy: "\u{1f}")
                switch parts.first {
                case "playing":
                    guard parts.count >= 3, !parts[1].isEmpty else {
                        continuation.resume(returning: .failed)
                        return
                    }
                    let artwork = parts.count > 3 && !parts[3].isEmpty ? parts[3] : nil
                    continuation.resume(returning: .playing(SpotifyTrack(title: parts[1], artist: parts[2], artworkURL: artwork)))
                case "paused":
                    continuation.resume(returning: .paused)
                case "stopped":
                    continuation.resume(returning: .stopped)
                default:
                    continuation.resume(returning: .failed)
                }
            }
        }
    }

    func send(_ command: SpotifyCommand) {
        queue.async {
            _ = Self.run(Self.script(command))
        }
    }

    private static func reply(for error: Int) -> SpotifyReply {
        switch error {
        case errAEEventNotPermitted: return .denied
        case procNotFound: return .notRunning
        default: return .failed
        }
    }

    /// Returns the script's text, or its AppleScript error number.
    private static func run(_ source: String) -> (String?, Int?) {
        guard let script = NSAppleScript(source: source) else { return (nil, nil) }
        var info: NSDictionary?
        let result = script.executeAndReturnError(&info)
        if let info {
            return (nil, (info[NSAppleScript.errorNumber] as? NSNumber)?.intValue)
        }
        return (result.stringValue, nil)
    }

    // Read timing only while the card is open. AppleScript rounds position to
    // milliseconds so locale decimal separators never affect parsing.
    static let timingScript = """
    with timeout of 2 seconds
      tell application id "com.spotify.client"
        set elapsedMS to round (player position * 1000)
        return (elapsedMS as text) & "|" & ((duration of current track) as text)
      end tell
    end timeout
    """

    static func timing(_ text: String) -> MediaTimeline? {
        let fields = text.split(separator: "|")
        guard fields.count == 2, let ms = Double(fields[0]), let duration = Double(fields[1]) else { return nil }
        return MediaTimeline(ms / 1000, duration / 1000)
    }

    func timeline() async -> MediaTimeline? {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: Self.run(Self.timingScript).0.flatMap(Self.timing)) }
        }
    }

    static func seekScript(_ seconds: Double) -> String {
        """
        with timeout of 2 seconds
          tell application id "com.spotify.client" to set player position to (\(Int(seconds * 1000)) / 1000)
        end timeout
        """
    }

    func seek(_ seconds: Double) { queue.async { _ = Self.run(Self.seekScript(seconds)) } }

    static let queryScript = """
    with timeout of 5 seconds
      tell application id "com.spotify.client"
        if player state is playing then
          set t to current track
          set art to ""
          try
            set art to (artwork url of t) as text
          end try
          return "playing" & (character id 31) & (name of t) & (character id 31) & (artist of t) & (character id 31) & art
        else if player state is paused then
          return "paused"
        else
          return "stopped"
        end if
      end tell
    end timeout
    """

    static func script(_ command: SpotifyCommand) -> String {
        """
        with timeout of 2 seconds
          tell application id "com.spotify.client" to \(command.rawValue)
        end timeout
        """
    }
}

/// The Spotify app's playing song and what the sidebar's row is for. Shared
/// by every window, as the app itself is; a window draws the row only while
/// the sidebar has room for titles and the setting is on (see Player.swift).
@MainActor
final class SpotifyPlayer: ObservableObject {
    static let shared = SpotifyPlayer(source: Store.testing ? .quiet : .live)
    nonisolated static let settingKey = "sidebar.spotify"
    /// How often the open app is asked what it plays.
    static let interval: Duration = .milliseconds(1500)

    enum State: Equatable {
        case notRunning
        case stopped
        case playing
        case paused
    }

    enum Permission: Equatable {
        case unknown
        case allowed
        case denied
    }

    @Published private(set) var state: State = .notRunning
    @Published private(set) var track: SpotifyTrack?
    @Published private(set) var permission: Permission = .unknown
    /// Paused from the row, so it stays with its play, as a tab's row does,
    /// until it plays again or is closed.
    @Published private(set) var pausedByUs = false
    /// Closed while this song plays: hidden until another song starts.
    @Published private var hiddenTrack: SpotifyTrack?

    private let source: SpotifySource
    private var task: Task<Void, Never>?
    private var nudge: Task<Void, Never>?
    private var enabled = false
    /// Bumped by a command or reset, so a look that started before either
    /// can't put back the state it was asked to leave.
    private var look = 0

    init(source: SpotifySource) {
        self.source = source
    }

    /// The row's title: song and artist, as last heard.
    var label: String { track?.label ?? "Spotify" }

    /// Whether the row itself has something to show: playing, or paused
    /// from the row and not closed, and this song not closed.
    var showsRow: Bool {
        guard let track, track != hiddenTrack else { return false }
        switch state {
        case .playing: return true
        case .paused: return pausedByUs
        case .notRunning, .stopped: return false
        }
    }

    /// Whether it was paused from this row, so the button is a play.
    var pausedFromHere: Bool { state == .paused && pausedByUs }

    /// Whether this window's sidebar shows the row: the setting on, and the
    /// same room the tabs' rows have (titles down a side, not icons only).
    static func hasRoom(in prefs: Preferences) -> Bool {
        prefs.showsSpotifyPlayer && prefs.showsPlayer && prefs.sidebar && !prefs.iconColumn && !prefs.iconsOpened
    }

    func shows(in prefs: Preferences) -> Bool { Self.hasRoom(in: prefs) && showsRow }

    /// The setting turned on or off. Off, the timer stops and the row goes;
    /// on, it starts at once, asking macOS for permission if not asked yet.
    func setEnabled(_ on: Bool) {
        guard on != enabled else { return }
        enabled = on
        if on {
            if source.polls { start() }
        } else {
            task?.cancel()
            task = nil
            nudge?.cancel()
            nudge = nil
            reset()
        }
    }

    private func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                if Task.isCancelled { break }
                do { try await Task.sleep(for: Self.interval) } catch { break }
            }
        }
    }

    /// One look at Spotify: whether the app is open, whether macOS lets
    /// Search control it, and what it plays. Called by the timer, and by
    /// the tests directly.
    func refresh() async {
        guard let pid = source.running() else {
            if Task.isCancelled { return }
            apply(.notRunning)
            return
        }
        if permission == .denied {
            // Checked without asking again, in case it was allowed in
            // System Settings › Privacy & Security › Automation since.
            let status = await source.permission(pid, false)
            if Task.isCancelled { return }
            switch status {
            case .allowed: setPermission(.allowed)
            case .notRunning: apply(.notRunning); return
            case .undetermined: setPermission(.unknown); return
            case .denied, .failed: return
            }
        }
        if permission == .unknown {
            let status = await source.permission(pid, true)
            if Task.isCancelled { return }
            switch status {
            case .allowed: setPermission(.allowed)
            case .denied: setPermission(.denied); apply(.denied); return
            case .notRunning: apply(.notRunning); return
            case .undetermined, .failed: return
            }
        }
        guard permission == .allowed else { return }
        look &+= 1
        let token = look
        let reply = await source.query()
        if Task.isCancelled || token != look { return }
        apply(reply)
    }

    private func apply(_ reply: SpotifyReply) {
        switch reply {
        case .notRunning, .stopped:
            reset()
        case .denied:
            setPermission(.denied)
            reset()
        case .failed:
            // A slow or busy Spotify keeps what the row last showed.
            break
        case .paused:
            if state != .paused { state = .paused }
        case .playing(let now):
            if let hidden = hiddenTrack, hidden != now { hiddenTrack = nil }
            if pausedByUs { pausedByUs = false }
            if track != now { track = now }
            if state != .playing { state = .playing }
        }
    }

    private func reset() {
        look &+= 1
        if state != .notRunning { state = .notRunning }
        if track != nil { track = nil }
        if pausedByUs { pausedByUs = false }
        if hiddenTrack != nil { hiddenTrack = nil }
    }

    private func setPermission(_ value: Permission) {
        if permission != value { permission = value }
    }

    /// Sends a command and, when polling, looks again sooner than the next
    /// interval: a skip changes the song's name, and play or pause should
    /// be confirmed as it took at Spotify rather than waiting out the beat.
    private func send(_ command: SpotifyCommand) {
        look &+= 1
        source.send(command)
        guard source.polls else { return }
        nudge?.cancel()
        nudge = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await self?.refresh()
        }
    }

    /// The row's pause: Spotify paused, the row kept with its play.
    func pauseFromRow() {
        guard state == .playing, track != nil else { return }
        send(.pause)
        pausedByUs = true
        state = .paused
    }

    /// The row's play: Spotify asked to play again, the row playing until
    /// the next look says otherwise.
    func playFromRow() {
        guard pausedFromHere else { return }
        send(.play)
        pausedByUs = false
        if track != nil { state = .playing }
    }

    func timingFromRow() async -> MediaTimeline? {
        guard showsRow, permission == .allowed, source.running() != nil else { return nil }
        return await source.timeline()
    }

    func seekFromRow(_ seconds: Double) {
        guard seconds.isFinite, (0...1e10).contains(seconds), showsRow,
              permission == .allowed, source.running() != nil else { return }
        source.seek(seconds)
    }

    /// The row's previous track. Works while paused from the row too, as
    /// Spotify's own player buttons do; the next look tells what it plays.
    func previousFromRow() {
        guard state == .playing || pausedFromHere else { return }
        send(.previous)
    }

    /// The row's next track, as above.
    func nextFromRow() {
        guard state == .playing || pausedFromHere else { return }
        send(.next)
    }

    /// The row's close: while this song plays, hidden until another song
    /// starts; while paused from the row, hidden until Spotify plays again.
    /// Closing never pauses or stops the music itself.
    func close() {
        guard showsRow else { return }
        if state == .playing, let track {
            hiddenTrack = track
        } else {
            pausedByUs = false
        }
    }

    /// A click on the row brings the Spotify app to the front.
    func activate() {
        source.activate()
    }
}

import AppKit
import SwiftUI

// Connecting Claude, a step at a time, at the bottom of its panel: install
// Claude Code, sign in there, and see what it may do. Search runs neither
// command: you copy them and run them in Terminal, and it looks every few
// seconds whether they are done. It never sees the sign-in, only Claude
// Code's word that there is one.

/// Where connecting stands.
@MainActor
final class ClaudeConnecting: ObservableObject {
    enum Screen: String, CaseIterable {
        case looking
        case install, installing, missing, offline, update, installed
        case signIn, signingIn, failed, ways, signedOut, signedIn
        case choose, ready

        /// Which of the three steps it belongs to; none once it is all done.
        var step: Int? {
            switch self {
            case .looking, .install, .installing, .missing, .offline, .update, .installed: 1
            case .signIn, .signingIn, .failed, .ways, .signedOut, .signedIn: 2
            case .choose: 3
            case .ready: nil
            }
        }
    }

    enum Way: CaseIterable { case account, api, work }

    static let installer = "curl -fsSL https://claude.ai/install.sh | bash"
    static let guide = URL(string: "https://code.claude.com/docs/en/setup")!
    /// Set once all three steps are done: from then on, straight to the chat.
    static let settled = "claude.settled"

    @Published private(set) var screen = Screen.looking
    @Published private(set) var way = Way.account
    /// The lines of the list on screen that have been done.
    @Published private(set) var done: Set<Int> = []
    /// The line under the pointer, whose command is shown.
    @Published var pointed: Int?
    /// When the wait on screen began.
    @Published private(set) var since = Date()
    /// Steps finished before, so going back shows them finished.
    @Published private(set) var finished = 0
    /// Come to with the back arrow.
    @Published private(set) var returned = false
    /// Told when a wait is over, as the panel may be closed by then.
    var ended: (Screen) -> Void = { _ in }
    private var program: URL?
    private var wait: Task<Void, Never>?
    private var watch: Task<Void, Never>?

    /// The commands of the list on screen, by line; nil is Open Terminal.
    var lines: [(title: String, command: String?)] {
        let command = switch screen {
        case .update: "\(ClaudeCode.name(program)) update"
        case _ where screen.step == 1: Self.installer
        default: "\(ClaudeCode.name(program)) auth login" + (way == .api ? " --console" : way == .work ? " --sso" : "")
        }
        return [("Copy the command", command), ("Open Terminal", nil)]
    }

    /// The first line still to do.
    var next: Int? { lines.indices.first { !done.contains($0) } }

    /// How much of the three steps is behind you.
    var progress: Double {
        let here: Double = switch screen {
        case .looking, .install, .offline: 0.12
        case .installing, .missing, .update: 0.6
        case .installed: 1
        case .signIn, .failed, .ways, .signedOut: 1.12
        case .signingIn: 1.6
        case .signedIn: 2
        case .choose: 2.5
        case .ready: 3
        }
        return max(here, Double(finished))
    }

    // MARK: looking

    /// The panel has come up: where things really stand, once.
    func begin() {
        guard screen == .looking, watch == nil else { return }
        look()
    }

    func restart() {
        way = .account
        finished = 0
        show(.looking)
        look()
    }

    /// Logged out here: straight to signing in, with any account.
    func loggedOut() {
        way = .account
        finished = 1
        show(.signIn)
        look()
    }

    /// Signed out in the middle of a chat.
    func signInAgain() { restart() }

    private func look() {
        watch?.cancel()
        watch = Task { [weak self] in
            await self?.check()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2.5))
                guard !Task.isCancelled, let self else { return }
                guard ![.installed, .signedIn, .choose, .ready].contains(self.screen) else { continue }
                await self.check()
            }
        }
    }

    /// One look at this Mac, and to the screen that fits what it finds. What
    /// you are in the middle of stays up until it is done.
    func check() async {
        program = ClaudeCode.find()
        let here = screen
        guard let program else {
            finished = 0
            let up = ClaudeTalk.Network.up
            switch here {
            case .install, .installing, .missing: if !up { show(.offline) } else if here == .installing, waited > 120 { show(.missing) }
            case .offline: if up { show(.install) }
            default: show(up ? .install : .offline)
            }
            return
        }
        let signed = await ClaudeCode.signedIn(program)
        // Gone elsewhere while it was asked.
        guard screen == here, !Task.isCancelled else { return }
        let settled = Store.settings.bool(forKey: Self.settled)
        switch signed {
        case nil:
            if here != .update { show(.update) }
        case true?:
            finished = 2
            if settled { return end(.ready) }
            if here == .looking { show(.signedIn) } else { end(.signedIn) }
        case false?:
            finished = max(finished, 1)
            if [.install, .installing, .missing, .offline, .update].contains(here) { end(.installed) }
            else if here == .looking { show(settled ? .signedOut : .signIn) }
            else if here == .signingIn, waited > 300 { show(.failed) }
        }
    }

    private var waited: TimeInterval { Date().timeIntervalSince(since) }

    func show(_ screen: Screen) {
        wait?.cancel()
        self.screen = screen
        done = []
        pointed = nil
        returned = false
        since = Date()
        switch screen {
        case .installed: finished = max(finished, 1)
        case .signedIn: finished = max(finished, 2)
        case .ready:
            finished = 3
            watch?.cancel()
            watch = nil
            Store.settings.set(true, forKey: Self.settled)
        default: break
        }
    }

    func pick(_ way: Way) { self.way = way }

    /// A line's button: its command copied, or Terminal opened.
    func press(_ line: Int) {
        guard lines.indices.contains(line) else { return }
        if let command = lines[line].command {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(command, forType: .string)
        } else {
            Self.openTerminal()
        }
        tick(line)
    }

    /// The line done; once they all are, the wait shows.
    func tick(_ line: Int) {
        done.insert(line)
        guard next == nil, screen != .update else { return }
        let waiting: Screen = screen.step == 1 ? .installing : .signingIn
        wait?.cancel()
        wait = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.show(waiting)
        }
    }

    /// Terminal alone: the command is yours to paste and run.
    static func openTerminal() {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }

    var canGoBack: Bool { (screen.step ?? 1) > 1 }

    func back() {
        switch screen {
        case .signIn where way != .account: show(.ways)
        case .signIn, .failed, .signedOut, .signedIn: show(.installed)
        case .signingIn, .ways:
            way = .account
            show(.signIn)
        case .choose: show(.signedIn)
        default: return
        }
        returned = true
    }

    var canGoOn: Bool { [.installed, .ways, .signedIn, .choose].contains(screen) }

    func goOn() {
        switch screen {
        case .installed: show(finished > 1 ? .signedIn : .signIn)
        case .ways: show(.signIn)
        case .signedIn: show(.choose)
        case .choose: show(.ready)
        default: break
        }
    }

    private func end(_ screen: Screen) {
        show(screen)
        ended(screen)
    }
}

/// The step on screen, in its card at the bottom of the panel.
struct ClaudeConnect: View {
    let browser: Browser
    @ObservedObject var talk: ClaudeTalk
    @ObservedObject var flow: ClaudeConnecting
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            card
        }
        .padding(10)
        .frame(maxWidth: 440)
        .frame(maxWidth: .infinity)
        .onChange(of: flow.screen) {
            AccessibilityNotification.Announcement(title).post()
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 14) {
            bar
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(said).font(.system(size: 13)).lineSpacing(2)
                    .foregroundStyle(pasting ? Palette.ink : Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 10) { content }
                .frame(maxWidth: .infinity, alignment: .top)
            Spacer(minLength: 0)
            if flow.screen == .ready {
                wide("Start Chatting", height: 36) { talk.step = .chat }
            } else {
                arrows
            }
        }
        .padding(16)
        .frame(minHeight: 292)
        .fixedSize(horizontal: false, vertical: true)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.box))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.boxEdge))
    }

    // MARK: the words

    /// Every line is done and only pasting is left.
    private var pasting: Bool { [.install, .update, .signIn, .signedOut, .failed].contains(flow.screen) && flow.next == nil }

    private var title: String {
        switch flow.screen {
        case .looking: "Connect Claude"
        case .install, .missing, .offline: "Install Claude Code"
        case .update: "Update Claude Code"
        case .installing: "Installing Claude Code"
        case .installed: "Claude Code is installed"
        case .signIn:
            switch flow.way {
            case .account: "Sign in to Claude"
            case .api: "Sign in to the Claude Console"
            case .work: "Sign in with your company"
            }
        case .signingIn, .failed: "Sign in to Claude"
        case .signedOut: "Your sign-in has run out"
        case .ways: "How do you use Claude?"
        case .signedIn: "You\u{2019}re signed in"
        case .choose: "What Claude may do"
        case .ready: "Claude is ready"
        }
    }

    private var said: String {
        if pasting {
            return "Now paste it into Terminal and press Return."
        }
        switch flow.screen {
        case .looking: return "Kern talks to Claude through Claude Code, a program on your Mac."
        case .update: return "This version is too old to work with Kern. Copy the command and paste it into Terminal."
        case .signedOut: return "Sign in again to carry on, the same way as before."
        case .install: return "Copy the command, paste it into Terminal and press Return."
        case .installing: return "This can take a minute. Keep browsing if you like, Kern will tell you when it\u{2019}s done."
        case .missing: return "Still nothing. See if Terminal is asking for something."
        case .offline: return "The installer needs the internet."
        case .installed: return flow.returned ? "You\u{2019}ve already done this step." : "Next, sign in with your Claude account."
        case .signIn: return "Paste it into Terminal and press Return, then finish in your browser."
        case .signingIn: return "Finish in the browser window that opened."
        case .failed: return "Paste it again to get a new link."
        case .ways: return "Pick one and the command changes to match."
        case .signedIn: return "Your sign-in stays with Claude Code. Kern never sees it."
        case .choose: return "Claude can look at your tabs and do things there. It asks before it buys, sends or deletes."
        case .ready: return "Open any page and ask about it. What you ask and the text of the tabs you show it go to Claude."
        }
    }

    // MARK: what to do

    @ViewBuilder private var content: some View {
        switch flow.screen {
        case .looking:
            waiting("Looking for Claude Code", clock: false, terminal: false)
        case .install, .update:
            commands
        case .signIn, .signedOut:
            commands
            otherWays
        case .installing:
            waiting("Looking for Claude Code", clock: true)
        case .signingIn:
            waiting("Waiting for you to sign in", clock: false)
            otherWays
        case .missing:
            status("Kern can\u{2019}t find Claude Code yet", colour: Palette.unsafe)
            wide("Look Again") { flow.show(.installing) }
            link("Get Help Installing") { browser.open(ClaudeConnecting.guide, foreground: true) }
        case .offline:
            status("You\u{2019}re not connected", "This step carries on once you\u{2019}re back.", colour: Palette.unsafe)
        case .failed:
            status("Sign-in didn\u{2019}t finish", colour: Color(nsColor: .systemRed))
            commands
        case .ways:
            VStack(spacing: 5) {
                choice(.account, "person", "Claude account", "Your Pro, Max or Team plan.")
                choice(.api, "key", "API account", "Pay for what you use.")
                choice(.work, "person.2", "Work account", "Your company\u{2019}s sign-in page (SSO).")
            }
        case .installed:
            ClaudeLines {
                row("Claude Code", strong: true) { tick("Installed") }
                ClaudeLines<EmptyView>.divider
                row("Sign in to Claude", quiet: true) { side(flow.finished > 1 ? "Done" : "Next") }
            }
        case .signedIn:
            ClaudeLines {
                row("Claude account", strong: true) { tick("Signed in") }
                ClaudeLines<EmptyView>.divider
                row("See what Claude may do", quiet: true) { side("Next") }
            }
        case .choose:
            ClaudeLines {
                row("See the tabs you show it", strong: true) { tick("Yes") }
                ClaudeLines<EmptyView>.divider
                row("See private tabs") { side("Never") }
                ClaudeLines<EmptyView>.divider
                row("Click and type in them") { side("Asks first") }
            }
        case .ready:
            ClaudeLines {
                row("Claude account", strong: true) { tick("Connected") }
                ClaudeLines<EmptyView>.divider
                row("What Claude may do", strong: true) { side("Asks before acting") }
            }
        }
    }

    /// The lines to do, in order: the next one's button in the accent, and a
    /// tick in place of the ones behind it.
    private var commands: some View {
        ClaudeLines {
            ForEach(Array(flow.lines.enumerated()), id: \.offset) { i, line in
                if i > 0 { ClaudeLines<EmptyView>.divider }
                let done = flow.done.contains(i)
                row(line.title, quiet: done) {
                    if done {
                        tick(line.command == nil ? "Opened" : "Copied")
                    } else {
                        pill(line.command == nil ? "Open" : "Copy", main: flow.next == i) { flow.press(i) }
                            .accessibilityLabel(line.command.map { "Copy \($0)" } ?? "Open Terminal")
                    }
                }
                .background(Palette.ink.opacity(flow.pointed == i ? 0.07 : 0))
                .onHover { over in
                    if over, line.command != nil { flow.pointed = i } else if flow.pointed == i { flow.pointed = nil }
                }
            }
        }
        .overlay(alignment: .topLeading) {
            if let i = flow.pointed, flow.lines.indices.contains(i), let command = flow.lines[i].command {
                Text(command).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(Palette.ink)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .padding(.horizontal, 12).frame(height: 32)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.raised)
                        .shadow(color: .black.opacity(0.22), radius: 8, y: 3))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Palette.edge))
                    .offset(y: CGFloat(i) * 37 - 37)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .zIndex(1)
    }

    private func waiting(_ text: String, clock: Bool, terminal: Bool = true) -> some View {
        ClaudeLines {
            HStack(spacing: 9) {
                ClaudeBreathing(still: still)
                Text(text).font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.ink)
                Spacer(minLength: 0)
                if clock {
                    TimelineView(.periodic(from: flow.since, by: 1)) { now in
                        let gone = max(0, Int(now.date.timeIntervalSince(flow.since)))
                        Text(String(format: "%d:%02d", gone / 60, gone % 60))
                            .font(.system(size: 12)).monospacedDigit().foregroundStyle(Palette.muted)
                    }
                }
            }
            .padding(.leading, 10).padding(.trailing, 14).frame(height: 36)
            if terminal { ClaudeLines<EmptyView>.divider }
            if terminal { row("Terminal") { pill("Show", main: false) { ClaudeConnecting.openTerminal() }.accessibilityLabel("Show Terminal") } }
        }
    }

    private var otherWays: some View {
        link("Other Ways to Sign In") { flow.show(.ways) }
    }

    // MARK: pieces

    private func row(_ text: String, strong: Bool = false, quiet: Bool = false, @ViewBuilder end: () -> some View) -> some View {
        HStack(spacing: 8) {
            Text(text).font(.system(size: 13, weight: strong ? .medium : .regular))
                .foregroundStyle(quiet ? Palette.muted : Palette.ink)
                .lineLimit(1)
            Spacer(minLength: 0)
            end()
        }
        .padding(.leading, 12).padding(.trailing, 8).frame(height: 36)
    }

    private func side(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.muted)
            .lineLimit(1).padding(.trailing, 4)
    }

    private func tick(_ text: String) -> some View {
        HStack(spacing: 5) {
            Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.muted)
            Image(systemName: "checkmark.circle.fill").font(.system(size: 14)).foregroundStyle(Palette.safe)
                .accessibilityHidden(true)
        }
        .fixedSize().padding(.trailing, 4)
    }

    private func pill(_ text: String, main: Bool, act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(main ? .white : Palette.ink)
                .padding(.horizontal, 11).frame(height: 26)
                .background(Capsule().fill(main ? Palette.accent : Palette.ink.opacity(0.12)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain).fixedSize()
    }

    private func wide(_ text: String, height: CGFloat = 32, act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(text).font(.system(size: 13, weight: .medium)).foregroundStyle(.white)
                .frame(maxWidth: .infinity).frame(height: height)
                .background(Capsule().fill(Palette.accent))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func link(_ text: String, act: @escaping () -> Void) -> some View {
        Button(text, action: act)
            .buttonStyle(.plain)
            .font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.accent)
    }

    private func status(_ text: String, _ more: String? = nil, colour: Color) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "exclamationmark.triangle").font(.system(size: 14, weight: .semibold)).foregroundStyle(colour)
                .frame(width: 18, height: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(text).font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.ink)
                if let more { Text(more).font(.system(size: 12)).foregroundStyle(Palette.muted) }
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 10).padding(.trailing, 12).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.ink.opacity(0.06)))
        .accessibilityElement(children: .combine)
    }

    private func choice(_ way: ClaudeConnecting.Way, _ icon: String, _ name: String, _ more: String) -> some View {
        let on = flow.way == way
        return Button { flow.pick(way) } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 14, weight: .medium))
                    .foregroundStyle(on ? Palette.accent : Palette.muted).frame(width: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.ink)
                    Text(more).font(.system(size: 12)).foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 0)
                mark(on)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, 10).padding(.trailing, 12).padding(.vertical, 8).frame(minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? Palette.accent.opacity(0.14) : Palette.ink.opacity(0.06)))
            .overlay { if on { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Palette.accent) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func mark(_ on: Bool) -> some View {
        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 15, weight: .medium))
            .foregroundStyle(on ? Palette.accent : Palette.muted)
            .accessibilityHidden(true)
    }

    // MARK: the bar and the arrows

    private var bar: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { i in
                GeometryReader { room in
                    Capsule().fill(Palette.ink.opacity(0.14))
                    Capsule().fill(Palette.accent)
                        .frame(width: room.size.width * min(1, max(0, flow.progress - Double(i))))
                }
                .frame(height: 4)
            }
        }
        .animation(still ? nil : .easeOut(duration: 0.3), value: flow.progress)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue(flow.screen.step.map { "Step \($0) of 3" } ?? "Done")
    }

    private var arrows: some View {
        HStack(spacing: 8) {
            arrow("arrow.left", "Back", main: false, on: flow.canGoBack) { flow.back() }
            Text("Step \(flow.screen.step ?? 3) of 3")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.muted)
                .frame(maxWidth: .infinity)
            arrow("arrow.right", "Next", main: true, on: flow.canGoOn) { flow.goOn() }
        }
    }

    private func arrow(_ icon: String, _ name: String, main: Bool, on: Bool, act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold))
                .foregroundStyle(!on ? Palette.muted.opacity(0.6) : main ? .white : Palette.ink)
                .frame(width: 36, height: 36)
                .background(Circle().fill(on && main ? Palette.accent : Palette.ink.opacity(on ? 0.14 : 0.05)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!on)
        .help(name)
        .accessibilityLabel(name)
    }
}

/// A short list in one box, its lines apart by a hairline.
private struct ClaudeLines<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .background(Palette.ink.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    static var divider: some View {
        Rectangle().fill(Palette.ink.opacity(0.1)).frame(height: 1).accessibilityHidden(true)
    }
}

/// Claude's mark while something is waited for; at rest with Reduce Motion.
private struct ClaudeBreathing: View {
    let still: Bool
    @State private var dim = false

    var body: some View {
        ClaudeMark(size: 18)
            .opacity(dim ? 0.45 : 1)
            .animation(still ? nil : .easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: dim)
            .onAppear { dim = !still }
    }
}

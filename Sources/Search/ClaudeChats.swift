import AppKit
import SwiftUI

// Claude's chats and its settings, in the side panel. The arrow in a chat
// goes back to the list of them; the gear there opens the settings: who is
// signed in, what Claude may do, and what is kept.
//
// Chats are kept in one file on this Mac, with the profile each was had in,
// unless that is turned off: what was written on both sides and what was
// done, never a picture of a page or what a page said.

/// The chats, in every window.
@MainActor
final class ClaudeChats: ObservableObject {
    static let shared = ClaudeChats()
    private static let keepsKey = "claude.keeps", most = 200

    @Published private(set) var all: [ClaudeTalk.Chat] = []
    @Published private(set) var keeps = Store.settings.object(forKey: keepsKey) as? Bool ?? true

    private static var file: URL { Store.file("ClaudeChats.json") }
    private static let writing = DispatchQueue(label: "Search.claude.chats", qos: .utility)

    private init() {
        guard keeps, let data = try? Data(contentsOf: Self.file) else { return }
        all = Self.read(data)
    }

    func of(_ profile: UUID) -> [ClaudeTalk.Chat] { all.filter { $0.profile == profile }.sorted { $0.at > $1.at } }

    func put(_ chat: ClaudeTalk.Chat) {
        var chat = chat
        // The name you gave it stays.
        if let i = all.firstIndex(where: { $0.id == chat.id }) {
            chat.title = all[i].title
            all[i] = chat
        } else {
            all.append(chat)
        }
        if all.count > Self.most { all = Array(all.sorted { $0.at > $1.at }.prefix(Self.most)) }
        save()
    }

    func rename(_ id: UUID, to title: String) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, let i = all.firstIndex(where: { $0.id == id }) else { return }
        all[i].title = String(title.prefix(80))
        save()
    }

    func remove(_ id: UUID) {
        all.removeAll { $0.id == id }
        save()
    }

    func removeAll(of profile: UUID) {
        all.removeAll { $0.profile == profile }
        save()
    }

    /// Off, and the file goes at once; the chats stay until Search quits.
    func keep(_ on: Bool) {
        keeps = on
        Store.settings.set(on, forKey: Self.keepsKey)
        save()
    }

    private func save() {
        let file = Self.file
        guard keeps, !all.isEmpty else {
            Self.writing.async { try? FileManager.default.removeItem(at: file) }
            return
        }
        let chats = all.map(Saved.init)
        Self.writing.async {
            let coder = JSONEncoder()
            coder.dateEncodingStrategy = .secondsSince1970
            guard let data = try? coder.encode(chats) else { return }
            try? data.write(to: file, options: .atomic)
            // Yours alone to read.
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        }
    }

    static func read(_ data: Data) -> [ClaudeTalk.Chat] {
        let coder = JSONDecoder()
        coder.dateDecodingStrategy = .secondsSince1970
        return ((try? coder.decode([Saved].self, from: data)) ?? []).map(\.chat)
    }

    static func written(_ chats: [ClaudeTalk.Chat]) -> Data? {
        let coder = JSONEncoder()
        coder.dateEncodingStrategy = .secondsSince1970
        return try? coder.encode(chats.map(Saved.init))
    }

    /// A chat as it is written down.
    private struct Saved: Codable {
        struct Step: Codable { var kind: String, icon: String, verb: String, object: String, detail: String, state: String, seconds: Int? }
        struct Source: Codable { var title: String, site: String }
        struct Line: Codable {
            var at: Date
            var mine: String?, quote: String?
            var text: String?, state: String?, took: Double?, thought: Int?, wrote: Int?
            var steps: [Step]?, sources: [Source]?
        }
        var id: UUID, title: String, at: Date, profile: UUID, site: String, lines: [Line]

        @MainActor init(_ chat: ClaudeTalk.Chat) {
            id = chat.id
            title = chat.title
            at = chat.at
            profile = chat.profile
            site = chat.site
            lines = chat.lines.compactMap { line in
                switch line.what {
                case .mine(let text): return Line(at: line.at, mine: text, quote: line.quote)
                case .trouble: return nil
                case .answer(let a):
                    // One still being given is kept as far as it got.
                    return Line(at: a.began, text: a.text, state: a.state == .done ? "done" : a.state == .cut ? "cut" : "stopped",
                                took: (a.ended ?? Date()).timeIntervalSince(a.began), thought: a.thought, wrote: a.wrote,
                                steps: a.steps.map { Step(kind: "\($0.kind)", icon: $0.icon, verb: $0.verb, object: $0.object, detail: String($0.detail.prefix(4000)),
                                                          state: $0.state == .doing ? "stopped" : "\($0.state)", seconds: $0.seconds) },
                                sources: a.sources.map { Source(title: $0.title, site: $0.site) })
                }
            }
        }

        @MainActor var chat: ClaudeTalk.Chat {
            ClaudeTalk.Chat(id: id, title: title, at: at, profile: profile, site: site, lines: lines.map { line in
                if let mine = line.mine { return ClaudeTalk.Line(at: line.at, what: .mine(mine), quote: line.quote) }
                var a = ClaudeTalk.Answer(text: line.text ?? "")
                a.state = line.state == "done" ? .done : line.state == "cut" ? .cut : .stopped
                a.began = line.at
                a.ended = line.at.addingTimeInterval(line.took ?? 0)
                a.thought = line.thought
                a.wrote = line.wrote
                a.steps = (line.steps ?? []).map { s in
                    ClaudeStep(kind: s.kind == "looks" ? .looks : s.kind == "thinks" ? .thinks : .acts, icon: s.icon, verb: s.verb, object: s.object, detail: s.detail,
                               state: ["done": .done, "failed": .failed, "refused": .refused, "yours": .yours][s.state] ?? .stopped, seconds: s.seconds)
                }
                a.sources = (line.sources ?? []).map { ClaudeTalk.Source(title: $0.title, site: $0.site) }
                return ClaudeTalk.Line(at: line.at, what: .answer(a))
            })
        }
    }
}

// MARK: the list

/// Down a line, as what Claude does is: each chat with the last thing said in
/// it. The one Claude is at work in has Claude's own mark, moving, for its
/// icon. The message box below begins a new one.
struct ClaudeList: View {
    @ObservedObject var browser: Browser
    @ObservedObject var talk: ClaudeTalk
    @ObservedObject private var chats = ClaudeChats.shared
    @State private var naming: UUID?

    var body: some View {
        let mine = chats.of(browser.profileID)
        ClaudeDesk(browser: browser, talk: talk, starts: true) {
            if mine.isEmpty {
                nothing("No chats yet", chats.keeps ? "Ask something below, and it will be kept here." : "Ask something below. Chats are here until you quit Kern.")
            } else {
                let want = talk.finding ?? ""
                let found = want.isEmpty ? mine : mine.filter { $0.has(want) }
                VStack(spacing: 0) {
                    if talk.finding != nil {
                        ClaudeFind(text: Binding(get: { talk.finding ?? "" }, set: { talk.finding = $0 })) { talk.finding = nil }
                            .padding(.horizontal, 16).padding(.vertical, 6)
                    }
                    if found.isEmpty {
                        nothing("Nothing about \u{201C}\(want)\u{201D}", "Try another word.")
                    } else {
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 0) {
                                ForEach(Self.byDay(found), id: \.name) { day in
                                    Text(day.name).font(.system(size: 12)).foregroundStyle(Palette.muted)
                                        .padding(.top, 14).padding(.bottom, 10)
                                        .accessibilityAddTraits(.isHeader)
                                    ForEach(day.chats) { chat in
                                        ClaudeListRow(chat: chat, talk: talk, tail: chat.id != day.chats.last?.id, naming: $naming)
                                    }
                                }
                            }
                            .padding(.horizontal, 16).padding(.bottom, 14)
                        }
                    }
                }
            }
        }
    }

    private func nothing(_ title: String, _ more: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Spacer(minLength: 0)
            Text(title).font(.system(size: 20, weight: .semibold)).foregroundStyle(Palette.ink)
            Text(more).font(.system(size: 13)).foregroundStyle(Palette.muted)
        }
        .padding(.horizontal, 16).padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    static func byDay(_ chats: [ClaudeTalk.Chat], now: Date = Date()) -> [(name: String, chats: [ClaudeTalk.Chat])] {
        let calendar = Calendar.current, today = calendar.startOfDay(for: now)
        let names = ["Today", "Yesterday", "Last 7 days", "Earlier"]
        let grouped = Dictionary(grouping: chats) { chat -> Int in
            let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: chat.at), to: today).day ?? 0
            return days <= 0 ? 0 : days == 1 ? 1 : days <= 7 ? 2 : 3
        }
        return names.indices.compactMap { i in grouped[i].map { (names[i], $0) } }
    }

    static func when(_ date: Date, now: Date = Date()) -> String {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        return date.formatted(days <= 1 ? .dateTime.hour().minute() : days < 7 ? .dateTime.weekday(.abbreviated) : .dateTime.day().month(.abbreviated))
    }

    static func icon(_ chat: ClaudeTalk.Chat) -> some View {
        Mark(icon: Favicons.shared.cached(chat.site), letter: String((chat.site.isEmpty ? chat.title : chat.site).prefix(1)).uppercased(), size: 16)
    }
}

private struct ClaudeFind: View {
    @Binding var text: String
    let close: () -> Void
    @FocusState private var typing: Bool

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.muted).accessibilityHidden(true)
            TextField("Find a chat", text: $text).textFieldStyle(.plain).font(.system(size: 13)).foregroundStyle(Palette.ink)
                .focused($typing)
                .onExitCommand(perform: close)
            Button(action: close) { Image(systemName: "xmark").font(.system(size: 9, weight: .semibold)).foregroundStyle(Palette.muted).frame(width: 18, height: 18).contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityLabel("Stop finding")
        }
        .padding(.leading, 11).padding(.trailing, 7).frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.box))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Palette.boxEdge))
        .onAppear { typing = true }
    }
}

private struct ClaudeListRow: View {
    let chat: ClaudeTalk.Chat
    @ObservedObject var talk: ClaudeTalk
    let tail: Bool
    @Binding var naming: UUID?
    @State private var hovering = false
    @State private var name = ""
    @FocusState private var typing: Bool
    /// Claude is at work in it, and may be waiting on you there.
    private var live: Bool { talk.answering && chat.id == talk.chatID }
    private var asks: Bool { live && talk.question != nil }

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            VStack(spacing: 5) {
                if live { ClaudeTurning(size: 16, moves: !asks).transition(.opacity) } else { ClaudeList.icon(chat) }
                if tail { Rectangle().fill(Palette.ink.opacity(0.13)).frame(width: 1).frame(minHeight: 8, maxHeight: .infinity) }
            }
            .padding(.bottom, tail ? 5 : 0)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    if naming == chat.id {
                        TextField("Name", text: $name).textFieldStyle(.plain).focused($typing)
                            .font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.ink)
                            .onSubmit { ClaudeChats.shared.rename(chat.id, to: name); talk.renamed(chat.id); naming = nil }
                            .onExitCommand { naming = nil }
                            .onAppear { name = chat.title; typing = true }
                    } else {
                        Text(chat.title).font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.ink).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    // The time gives way to the dots under the pointer.
                    ZStack(alignment: .trailing) {
                        Text(ClaudeList.when(chat.at)).font(.system(size: 11)).foregroundStyle(Palette.muted).opacity(hovering ? 0 : 1)
                        if hovering {
                            Menu { more } label: {
                                Image(systemName: "ellipsis").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.muted)
                                    .frame(width: 24, height: 16).contentShape(Rectangle())
                            }
                            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                            .accessibilityLabel("More")
                        }
                    }
                }
                Text(asks ? "Waiting for you" : live ? talk.doing : chat.gist).font(.system(size: 12)).foregroundStyle(asks ? Palette.unsafe : Palette.muted).lineLimit(1)
            }
            .padding(.bottom, tail ? 16 : 0)
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(alignment: .top) {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.ink.opacity(hovering ? 0.06 : 0))
                .padding(.horizontal, -8).padding(.top, -7).padding(.bottom, tail ? 9 : -7)
        }
        .contentShape(Rectangle())
        .onTapGesture { if naming != chat.id { talk.open(chat) } }
        .onHover { hovering = $0 }
        .contextMenu { more }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { talk.open(chat) }
    }

    @ViewBuilder private var more: some View {
        Button("Rename") { naming = chat.id }
        Button("Copy as Text") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(chat.words, forType: .string)
        }
        Divider()
        Button("Delete\u{2026}", role: .destructive) { talk.confirming = .delete(chat) }
    }
}

// MARK: the settings

struct ClaudeSettings: View {
    let browser: Browser
    @ObservedObject var talk: ClaudeTalk
    @ObservedObject private var chats = ClaudeChats.shared
    @AppStorage(ClaudeWatch.selectsKey, store: Store.settings) private var selects = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                group("Account") {
                    row(talk.account?.email ?? "Signed in", sub: "Signed in through Claude Code") {
                        if let plan = talk.account?.plan { value(plan) }
                    }
                    Self.divider
                    press("Switch Account\u{2026}", icon: "chevron.right") { talk.confirming = .logOut(another: true) }
                    Self.divider
                    press("Log Out\u{2026}", danger: true) { talk.confirming = .logOut(another: false) }
                }
                group("Claude") {
                    row("Model") {
                        if talk.models.isEmpty { value("Default") } else {
                            choice(talk.models.first { $0.id == talk.model }.map { $0.id == "default" ? "Default" : $0.name } ?? "Default", "Model") {
                                Picker("Model", selection: Binding(get: { talk.model }, set: { talk.choose($0) })) {
                                    ForEach(talk.models) { Text($0.name).tag($0.id) }
                                }
                            }
                        }
                    }
                    Self.divider
                    row("What Claude may do") {
                        choice(talk.acts ? "Ask before acting" : "Read only", "What Claude may do") {
                            Picker("What Claude May Do", selection: Binding(get: { talk.acts }, set: { talk.letAct($0) })) {
                                Text("Ask Before Acting").tag(true)
                                Text("Read Only").tag(false)
                            }
                        }
                    }
                    Self.divider
                    turn("Light around the page", Binding(get: { talk.lights }, set: { talk.letLight($0) }))
                    Self.divider
                    turn("Ask about words you select", $selects)
                }
                group("Chats") {
                    turn("Keep chats on this Mac", Binding(get: { chats.keeps }, set: { chats.keep($0) }),
                         sub: chats.keeps ? nil : "They go when you quit Kern.")
                    if !chats.of(browser.profileID).isEmpty {
                        Self.divider
                        press("Delete All Chats\u{2026}", danger: true) { talk.confirming = .deleteAll }
                    }
                }
                group("Usage") {
                    press("See usage on claude.ai", icon: "arrow.up.right") { browser.open(ClaudePanel.usage, foreground: true) }
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 16)
        }
        .task { await talk.whoIsIn() }
    }

    private static var divider: some View { Rectangle().fill(Palette.ink.opacity(0.1)).frame(height: 1).accessibilityHidden(true) }

    private func group<Content: View>(_ name: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name).font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.muted).padding(.leading, 8)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) { content() }
                .background(Palette.ink.opacity(0.07))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(.top, 14)
    }

    private func row<End: View>(_ title: String, sub: String? = nil, danger: Bool = false, @ViewBuilder end: () -> End) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(danger ? Color(nsColor: .systemRed) : Palette.ink)
                    .lineLimit(1).truncationMode(.middle)
                if let sub { Text(sub).font(.system(size: 11)).foregroundStyle(Palette.muted) }
            }
            Spacer(minLength: 0)
            end()
        }
        .padding(.horizontal, 12).frame(height: sub == nil ? 38 : 52)
        .contentShape(Rectangle())
    }

    private func press(_ title: String, icon: String? = nil, danger: Bool = false, act: @escaping () -> Void) -> some View {
        Button(action: act) {
            row(title, danger: danger) {
                if let icon { Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.muted).accessibilityHidden(true) }
            }
        }
        .buttonStyle(ClaudePressed())
    }

    private func turn(_ title: String, _ on: Binding<Bool>, sub: String? = nil) -> some View {
        row(title, sub: sub) { Toggle(title, isOn: on).toggleStyle(.switch).controlSize(.mini).labelsHidden() }
    }

    private func value(_ text: String) -> some View { Text(text).font(.system(size: 12)).foregroundStyle(Palette.muted).fixedSize() }

    private func choice<Content: View>(_ now: String, _ label: String, @ViewBuilder _ content: () -> Content) -> some View {
        Menu { content().pickerStyle(.inline).labelsHidden() } label: {
            HStack(spacing: 4) {
                Text(now)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .font(.system(size: 12)).foregroundStyle(Palette.muted)
            .frame(height: 26).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel(label).accessibilityValue(now)
    }
}

/// A line of a list, a little lighter while it is pressed or pointed at.
private struct ClaudePressed: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Palette.ink.opacity(configuration.isPressed ? 0.1 : hovering ? 0.05 : 0))
            .onHover { hovering = $0 }
    }
}

// MARK: asking first

/// What can't be taken back, or stops something under way.
enum ClaudeConfirm {
    case logOut(another: Bool)
    case delete(ClaudeTalk.Chat)
    case deleteAll
    /// Claude is at work, and what was pressed would stop it.
    case leave(ClaudeTalk.Chat?, say: String? = nil)

    var title: String {
        switch self {
        case .logOut(let another): another ? "Switch to another account?" : "Log out of Claude?"
        case .delete(let chat): "Delete \u{201C}\(ClaudeHands.short(chat.title, 40))\u{201D}?"
        case .deleteAll: "Delete all your chats?"
        case .leave: "Claude is still working"
        }
    }

    var more: String {
        switch self {
        case .logOut(true): "This logs Claude Code out first, everywhere on this Mac, Terminal too. Then you sign in with the other account. Your chats here stay."
        case .logOut(false): "Claude Code logs out everywhere on this Mac, Terminal too. Your chats here stay."
        case .delete: "You can\u{2019}t get this chat back."
        case .deleteAll: "You can\u{2019}t get them back."
        case .leave(let chat, _): "It can only work in one chat at a time. \(chat == nil ? "Starting a new chat" : "Opening another chat") stops it."
        }
    }

    var yes: String {
        switch self {
        case .logOut(let another): another ? "Switch" : "Log Out"
        case .delete, .deleteAll: "Delete"
        case .leave: "Stop It"
        }
    }

    /// Red for what is lost; switching only leads on.
    var danger: Bool { if case .logOut(true) = self { false } else { true } }
}

struct ClaudeConfirms: View {
    let what: ClaudeConfirm
    let reply: (Bool) -> Void

    var body: some View {
        ZStack {
            // A click beside it is a no.
            Color.black.opacity(0.18).contentShape(Rectangle()).onTapGesture { reply(false) }.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                Text(what.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text(what.more).font(.system(size: 13)).lineSpacing(2).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    button("Cancel", fill: Palette.ink.opacity(0.12), ink: Palette.ink) { reply(false) }.keyboardShortcut(.cancelAction)
                    button(what.yes, fill: what.danger ? Color(red: 0.78, green: 0.09, blue: 0.11) : Palette.accent, ink: .white) { reply(true) }
                }
            }
            .padding(16)
            .frame(maxWidth: 340)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.raised).shadow(color: .black.opacity(0.3), radius: 18, y: 8))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Palette.boxEdge))
            .padding(18)
            .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
        }
    }

    private func button(_ title: String, fill: Color, ink: Color, act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(ink).lineLimit(1)
                .frame(maxWidth: .infinity).frame(height: 32)
                .background(Capsule().fill(fill)).contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

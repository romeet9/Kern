import SwiftUI

/// Everything there is to set. Pages down the left, under a field that finds
/// any setting by its words (⌘F); one page at a time on the right, in cards.
/// A page has what people change; the rest is a step further in, behind a
/// row that says what is set now. A setting that only counts while another
/// is on is only there while it counts. Where each one is, and its words,
/// come from SettingsMap; its keys and other names from SettingsIndex, so
/// what the find field finds is exactly what the pages hold.
struct SettingsPanel: View {
    @ObservedObject var browser: Browser
    @ObservedObject var prefs: Preferences
    /// The section the tab's address names (search://settings/privacy),
    /// when Settings is a tab: asked for again, it moves there.
    var asked: String? = nil
    /// Words already in Find a setting when it opens (previews).
    var found: String? = nil
    /// The Settings tab this is drawn in: what Find a setting holds is kept
    /// for it, as only the tab on screen is drawn and going to another tab
    /// took the panel, and the words, away (#1655).
    var tabID: UUID? = nil
    /// What's New's release, for pictures; otherwise the last update's.
    var news: WhatsNew.Release? = nil
    @Environment(\.asTab) private var asTab

    @ObservedObject private var updater = Updater.shared
    @ObservedObject private var spotify = SpotifyPlayer.shared
    @ObservedObject private var shield = Shield.shared
    @ObservedObject private var sync = Sync.shared
    @ObservedObject private var icloud = ICloudSync.shared
    /// The keys rows name, as Settings › Shortcuts has them now.
    @ObservedObject private var shortcuts = ShortcutStore.shared
    @ObservedObject private var profiles = Profiles.shared
    @State private var isDefault = Links.isDefault
    /// Whether Search opens email links, and which app does now.
    @State private var mailDefault = Mail.isDefault
    @State private var mailHandler = Mail.handlerName
    /// Whether macOS lets Search use its passkeys, kept here so the row that
    /// asks goes away once it has been answered: macOS says nothing when it
    /// changes.
    @State private var passkeyAccess = Passkeys.access
    /// A site shortcut being written, kept out of Preferences until it's saved.
    @State private var draft: Keyword?
    @State private var page: Page = Page.named(Store.settings.string(forKey: "settings.page") ?? "") ?? .general
    /// The chosen section's white: one, slid from row to row as the tab
    /// column slides its live tab's (Side.swift), and never taken away. Made
    /// again under the row picked (matchedGeometryEffect), it was there at
    /// once while the last one slid down to meet it, and two showed.
    @State private var whiteAt: Page?
    /// What is typed in Find a setting.
    @State private var query = ""
    @FocusState private var finding: Bool
    /// A row gone to from a result, lit for a moment.
    @State private var lit: String?
    /// The retired switches whose line says otherwise than what is built in
    /// (Retired.earlier), as they were when Settings opened: a row stays
    /// while its switch is flipped, and goes the next time.
    @State private var earlier = Retired.earlier()
    /// What Set Up Like Arc changed, for Undo.
    @ObservedObject private var likeArc = LikeArc.shared
    /// What's New's dot, until it's opened once after an update.
    @State private var newsDot = WhatsNew.unopened()
    /// What's New › Worth a look, read once as the section opens: a row
    /// switched on there stays rather than vanishing under the hand.
    @State private var worth: [String]?

    enum Page: String, CaseIterable, Identifiable {
        // The first of these are also the families the index sorts its
        // settings by (SettingsItem.page); Themes and Browsing are only that
        // now, each with a page that took its place.
        case general, appearance, themes, tabs, browsing, spaces, signIns, passwords, privacy, ai, extensions, keyboard, about
        /// What the last update added or changed (WhatsNew.swift).
        case whatsNew
        case sidebar, search, websites
        // Further in: General
        case links, backup, sync, downloads
        // Appearance
        case home, glass, window
        // Sidebar & Toolbar
        case look, hide, music, address, bookmarks, buttons
        // Tabs
        case newtab, closing, sleep, pins, badges, clicks, peek, windows
        // Spaces & Profiles
        case spacebar, spacekeys
        // Websites
        case translate, float, fullvideo, permissions, scrolling, customize
        // Passwords, Privacy, Keyboard & Mouse, About
        case apple, blocking, advprivacy, shortcuts, developer

        var id: String { rawValue }
        var title: String {
            switch self {
            case .general: return "General"
            case .appearance: return "Appearance"
            case .themes: return "Themes"
            case .tabs: return "Tabs"
            case .browsing: return "Browsing"
            case .spaces: return "Spaces & Profiles"
            case .signIns: return "Shared Sign-Ins"
            case .passwords: return "Passwords"
            case .privacy: return "Privacy"
            case .ai: return "AI"
            case .extensions: return "Extensions"
            case .keyboard: return "Keyboard & Mouse"
            case .about: return "About"
            case .whatsNew: return "What’s New"
            case .sidebar: return "Sidebar & Toolbar"
            case .search: return "Search"
            case .websites: return "Websites"
            case .links: return "Links from Other Apps"
            case .backup: return "Export and Back Up"
            case .sync: return "iCloud and Devices"
            case .downloads: return "Downloads"
            case .home: return "New Tab Background"
            case .glass: return "Glass"
            case .window: return "Full Screen and Window"
            case .look: return "Tab Rows"
            case .hide: return "Hiding the Sidebar"
            case .music: return "Music and Video"
            case .address: return "Address Bar"
            case .bookmarks: return "Bookmarks Bar"
            case .buttons: return "Buttons"
            case .newtab: return "New Tab"
            case .closing: return "Closing Tabs"
            case .sleep: return "Sleeping Tabs"
            case .pins: return "Pinned Tabs"
            case .badges: return "Titles and Badges"
            case .clicks: return "Clicking and Switching"
            case .peek: return "Peek and Split View"
            case .windows: return "More Than One Window"
            case .spacebar: return "Spaces in the Sidebar"
            case .spacekeys: return "Switching Spaces"
            case .translate: return "Translation"
            case .float: return "Floating Video"
            case .fullvideo: return "Full-Screen Video"
            case .permissions: return "Permissions"
            case .scrolling: return "Scrolling"
            case .customize: return "Change How Sites Look and Work"
            case .apple: return "Apple Passwords"
            case .blocking: return "Sites and Filters"
            case .advprivacy: return "Links, Signals and Proxy"
            case .shortcuts: return "Keyboard Shortcuts"
            case .developer: return "Developer"
            }
        }
        /// The page this one is a step further in from.
        var parent: Page? {
            switch self {
            case .links, .backup, .sync, .downloads: return .general
            case .home, .glass, .window: return .appearance
            case .look, .hide, .music, .address, .bookmarks, .buttons: return .sidebar
            case .newtab, .closing, .sleep, .pins, .badges, .clicks, .peek, .windows: return .tabs
            case .spacebar, .spacekeys, .signIns: return .spaces
            case .translate, .float, .fullvideo, .permissions, .scrolling, .customize: return .websites
            case .apple: return .passwords
            case .blocking, .advprivacy: return .privacy
            case .shortcuts: return .keyboard
            case .developer, .whatsNew: return .about
            default: return nil
            }
        }
        /// Its name with the page it is in: Tabs › Pinned Tabs.
        var path: String { parent.map { "\($0.title)  ›  \(title)" } ?? title }
        /// The side's picture of a page; one further in has none.
        var icon: String {
            switch self {
            case .appearance: return "paintbrush"
            case .sidebar: return "sidebar.left"
            case .tabs: return "square.on.square"
            case .spaces: return "rectangle.on.rectangle"
            case .search: return "magnifyingglass"
            case .websites: return "globe"
            case .passwords: return "key"
            case .privacy: return "hand.raised.fill"
            case .ai: return "sparkles"
            case .extensions: return "puzzlepiece.extension"
            case .keyboard: return "keyboard"
            case .about: return "info.circle"
            default: return "gearshape"
            }
        }
        /// The page a family's settings went to, for the two that have none.
        var place: Page {
            switch self {
            case .themes: return .home
            case .browsing: return .websites
            default: return self
            }
        }
        /// A page by its name in an address or in the settings file, the
        /// old names included.
        static func named(_ name: String) -> Page? {
            switch name.lowercased() {
            case "profiles": return .spaces
            case "mouse": return .keyboard
            case "whatsnew", "new": return .whatsNew
            case "signins", "sign-ins", "sign ins": return .signIns
            default: return Page(rawValue: name.lowercased())?.place
            }
        }
        /// The side's row a page lights: its own, or that of the page it is
        /// further in from.
        var railPage: Page { parent ?? place }
        /// The side's three blocks: the browser, your data and tools, About.
        static var blocks: [[Page]] {
            [[.general, .appearance, .sidebar, .tabs, .spaces, .search, .websites],
             [.passwords, .privacy] + (AI.shipped ? [.ai] : []) + [.extensions, .keyboard],
             [.about]]
        }
    }

    private static let rail: CGFloat = 236
    /// The cards' width where there is room, and what is kept beside them.
    private static let column: CGFloat = 602
    private static let margin: CGFloat = 24
    private static let width: CGFloat = 900
    private static let height: CGFloat = 620
    var body: some View {
        Group {
            if asTab { tabbed } else { card }
        }
        .onChange(of: browser.settingsFind) { _, _ in
            if let tabID, browser.settingsQueries[tabID] == nil, found == nil { query = "" }
            finding = true
        }
        // Find a setting takes the keys as Settings opens, as System
        // Settings' search does: type a setting's name at once (#1611).
        // A turn later, once the tab has taken the window's keys.
        .onAppear {
            if let found { query = found } else if let tabID, let kept = browser.settingsQueries[tabID] { query = kept }
            DispatchQueue.main.async { finding = true }
        }
        .onChange(of: query) { _, words in
            if let tabID { browser.settingsQueries[tabID] = words.isEmpty ? nil : words }
        }
        .environment(\.settingsLook, true)
        .onAppear { if page == .whatsNew { sawNews() } }
        .onChange(of: page) { _, page in if page == .whatsNew { sawNews() } }
    }

    /// Where this tab keeps how far down the section on screen was read:
    /// none for the card or the find field's results.
    private var scrollKey: String? {
        guard asTab, let tabID, !searching else { return nil }
        return SettingsPanel.scrollKey(tab: tabID, page: page)
    }

    static func scrollKey(tab: UUID, page: Page) -> String { "\(tab.uuidString)/\(page.rawValue)" }

    private func sawNews() {
        if worth == nil {
            let ids = WhatsNew.worthALook(prefs)
            worth = ids
            WhatsNew.sawWorth(ids)
        }
        guard newsDot else { return }
        WhatsNew.opened()
        newsDot = false
    }

    /// In a tab of its own (see InternalPages.swift): the sections down the
    /// left, the window's whole height, and the section down the middle of
    /// the rest.
    private var tabbed: some View {
        HStack(spacing: 0) {
            pages
            tabContent
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { follow(asked) }
        .onChange(of: asked) { _, asked in follow(asked) }
        .onChange(of: page) { _, page in
            Store.settings.set(page.rawValue, forKey: "settings.page")
            browser.settingsMoved(to: page)
        }
    }

    private func restoreBookmarks() {
        let copies = Backups.bookmarkCopies(of: "bookmarks.json")
        guard !copies.isEmpty else {
            browser.announce("No bookmark backups on this Mac yet")
            return
        }
        let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 280, height: 26), pullsDown: false)
        for file in copies {
            let when = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            picker.menu?.addItem(withTitle: when?.formatted(date: .abbreviated, time: .standard) ?? file.lastPathComponent,
                                  action: nil, keyEquivalent: "")
        }
        picker.selectItem(at: 0)
        let alert = NSAlert()
        alert.messageText = "Restore missing bookmarks?"
        alert.informativeText = "Choose a backup on this Mac. Current bookmarks stay. With sync on, restored bookmarks go to your other devices too."
        alert.accessoryView = picker
        alert.addButton(withTitle: "Restore")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn, copies.indices.contains(picker.indexOfSelectedItem) else { return }
        do {
            let data = try Data(contentsOf: copies[picker.indexOfSelectedItem])
            let backup = try JSONDecoder().decode([Bookmark].self, from: data)
            let store = Profiles.bookmarks(Profile.personalID)
            let restored = BookmarkSync.join(store.roots, backup)
            let count = Bookmarks.count(restored) - store.count
            store.adopt(restored)
            browser.announce(count == 1 ? "Restored 1 bookmark" : "Restored \(count) bookmarks")
        } catch { browser.announce("Couldn't read that bookmark backup") }
    }

    private func follow(_ asked: String?) {
        guard let asked, let wanted = Page.named(asked), wanted != .ai || AI.shipped, wanted != page else { return }
        if found == nil { query = "" }
        page = wanted
    }

    private var card: some View {
        HStack(spacing: 0) {
            pages
            settingsScroll(columnWidth: .infinity)
        }
        .frame(width: SettingsPanel.width, height: SettingsPanel.height)
        .background(Palette.ground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Palette.hairline, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.16), radius: 34, y: 12)
        .onChange(of: page) { _, page in Store.settings.set(page.rawValue, forKey: "settings.page") }
    }

    // MARK: - the rail

    private var hits: [SettingsItem] { SettingsIndex.onPages(SettingsIndex.find(query)) }
    private var extraHits: [SettingsMap.Extra] { SettingsMap.extras(finding: query) }
    private var searching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    private var pages: some View {
        let counts = searching
            ? Dictionary(grouping: hits.map(\.place.railPage) + extraHits.compactMap { SettingsMap.page(of: $0)?.railPage }, by: { $0 })
                .mapValues(\.count)
            : [:]
        return VStack(alignment: .leading, spacing: 2) {
            Text("Settings")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            FindField(text: $query, focus: $finding)
                .padding(.bottom, 10)
            ForEach(Array(Page.blocks.enumerated()), id: \.offset) { index, block in
                if index > 0 {
                    Rectangle().fill(Palette.hairline).frame(height: 1)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                }
                ForEach(block) { item in
                    PageRow(page: item, on: !searching && (whiteAt ?? page).railPage == item,
                            under: !searching && (whiteAt ?? page).railPage == item,
                            count: searching ? counts[item] ?? 0 : nil,
                            dot: item == .about && newsDot) {
                        query = ""
                        page = item
                    }
                    .anchorPreference(key: RowSpots.self, value: .bounds) { [item: $0] }
                }
            }
            Spacer(minLength: 0)
        }
        .backgroundPreferenceValue(RowSpots.self) { spots in
            GeometryReader { geo in
                if let spot = spots[(whiteAt ?? page).railPage] {
                    let frame = geo[spot]
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Greys.frame.wash)
                        .frame(width: frame.width, height: frame.height)
                        .offset(x: frame.minX, y: frame.minY)
                        // Searching, the counts say where to look: no white.
                        .opacity(searching ? 0 : 1)
                        .animation(Motion.quick, value: searching)
                }
            }
        }
        .onAppear { whiteAt = page }
        // The white sets off, and on the same glide the words it leaves
        // dim as the ones it goes to light.
        .onChange(of: page) { _, page in withAnimation(slide) { whiteAt = page } }
        .padding(.horizontal, 14)
        .padding(.top, 22)
        .padding(.bottom, 14)
        .frame(width: SettingsPanel.rail, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Palette.ground)
        .overlay(alignment: .trailing) { Rectangle().fill(Palette.hairline).frame(width: 1) }
    }

    /// Where each section's row is, for the white to go to.
    private struct RowSpots: PreferenceKey {
        static let defaultValue: [Page: Anchor<CGRect>] = [:]
        static func reduce(value: inout [Page: Anchor<CGRect>], nextValue: () -> [Page: Anchor<CGRect>]) {
            value.merge(nextValue()) { $1 }
        }
    }

    /// The white's move: the tab column's own glide (Motion.glide), so
    /// the two read as one kind of thing. None with Reduce Motion, and a
    /// plain ease in Low Power Mode.
    private var slide: Animation? { Motion.glide }

    /// Find a setting: the wash, the glass, ⌘F beside it until something
    /// is typed. Escape empties it, and then lets go.
    ///
    /// What is typed is the field's own, so a key redraws the field alone;
    /// the results follow once the keys pause (`settle`), or at once when
    /// it is emptied. Every key redrew the whole of Settings, up to every
    /// row with its control, and the field lagged (idea 1333).
    private struct FindField: View {
        @Binding var text: String
        var focus: FocusState<Bool>.Binding
        @State private var typed = ""
        @State private var pending: Task<Void, Never>?

        /// How long the keys pause before the results follow them.
        static let settle: Duration = .milliseconds(120)

        var body: some View {
            field
                .onAppear { typed = text }
                // Gone before the keys paused (another tab gone to): what
                // was typed is still what Settings keeps (#1655).
                .onDisappear { if typed != text { pending?.cancel(); text = typed } }
                // Emptied or filled from outside (a section picked, a kept query).
                .onChange(of: text) { _, words in
                    guard words != typed else { return }
                    pending?.cancel()
                    typed = words
                }
                .onChange(of: typed) { _, words in
                    pending?.cancel()
                    guard words != text else { return }
                    if words.trimmingCharacters(in: .whitespaces).isEmpty { text = words; return }
                    pending = Task { @MainActor in
                        try? await Task.sleep(for: Self.settle)
                        guard !Task.isCancelled else { return }
                        text = words
                    }
                }
        }

        private var field: some View {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Palette.muted)
                ZStack(alignment: .leading) {
                    if typed.isEmpty {
                        Text("Find a setting").foregroundStyle(Palette.muted.opacity(0.8))
                    }
                    TextField("", text: $typed)
                        .textFieldStyle(.plain)
                        .foregroundStyle(Palette.ink)
                        .focused(focus)
                        // Escape empties it; empty, it lets go of the keys,
                        // for Tab and the arrows to move around Settings.
                        .onExitCommand { if typed.isEmpty { focus.wrappedValue = false } else { typed = "" } }
                        .accessibilityLabel("Find a setting")
                }
                .font(.system(size: 13))
                if typed.isEmpty {
                    Text("⌘F")
                        .font(.system(size: 10.5, design: .rounded))
                        .foregroundStyle(Palette.muted.opacity(0.8))
                } else {
                    Button { typed = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.faint)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .frame(height: 30)
            .background(Palette.button, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    private struct PageRow: View {
        let page: Page
        let on: Bool
        /// Where the white is, or is going: no grey of the pointer's there,
        /// drawn over it as it comes.
        let under: Bool
        /// While searching: how many rows of this section match.
        let count: Int?
        /// What's New, until it's opened once after an update.
        var dot = false
        let act: () -> Void
        @State private var hovering = false

        var body: some View {
            Button(action: act) {
                HStack(spacing: 8) {
                    Image(systemName: page.icon)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(on ? Palette.accent : Palette.muted)
                        .frame(width: 22)
                    Text(page.title)
                        .font(.system(size: 13, weight: .medium))
                    Spacer(minLength: 0)
                    if dot, count == nil {
                        Circle().fill(Palette.accent).frame(width: 6, height: 6)
                            .accessibilityLabel("New")
                    }
                    if let count, count > 0 {
                        Text("\(count)")
                            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(Palette.ink)
                            .padding(.horizontal, 6)
                            .frame(height: 17)
                            .background(Palette.ground, in: Capsule())
                    }
                }
                .foregroundStyle(Palette.ink)
                .opacity(count == 0 ? 0.4 : 1)
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background {
                    // The white is the rail's, laid under the rows (pages).
                    if hovering && !on && !under {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Palette.hover)
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .animation(Motion.quick, value: hovering)
        }
    }

    // MARK: - the page

    private var tabContent: some View {
        GeometryReader { geometry in
            settingsScroll(columnWidth: OwnPageMetrics.settingsWidth(in: geometry.size.width))
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
        }
    }

    private func settingsScroll(columnWidth: CGFloat) -> some View {
        let rowsWide = min(columnWidth, SettingsPanel.column + SettingsPanel.margin * 2)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                if !searching, let parent = page.parent {
                    BackDoor(title: parent.title) { page = parent }
                }
                Text(searching ? "Settings matching “\(query.trimmingCharacters(in: .whitespaces))”" : page.title)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if !asTab {
                    Door(icon: "xmark", help: "Done   esc") { browser.tuning = false }
                }
            }
            .frame(height: 28)
            .padding(.bottom, 18)
            .padding(.horizontal, SettingsPanel.margin)
            .frame(maxWidth: rowsWide)
            .frame(maxWidth: .infinity, alignment: .top)

            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if searching { results } else { section(page) }
                    }
                    .padding(.bottom, 28)
                    // Keep the rows narrow, not the scroll view: the empty
                    // space beside them must receive scrolling too.
                    .padding(.horizontal, SettingsPanel.margin)
                    .frame(maxWidth: rowsWide)
                    .frame(maxWidth: .infinity, alignment: .top)
                    // A Settings tab gone back to opens as far down as it
                    // was read, its own for each section (not the find
                    // field's results, nor a row gone to from them).
                    .modifier(SettingsScrollKept(browser: browser, key: scrollKey, goingTo: lit != nil))
                }
                .onAppear { if let lit { reader.scrollTo(lit, anchor: .center) } }
            }
            // A page of its own opens at its top. One scroll view kept for
            // them all opened Tabs as far down as General had been read.
            .id(searching ? "found" : page.rawValue)
        }
        .padding(.top, 23)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private func section(_ page: Page) -> some View {
        switch page {
        case .signIns:
            SharedSignInsSettings(browser: browser, prefs: prefs)
        case .ai:
            if AI.shipped { AISettings(browser: browser, prefs: prefs) }
        case .whatsNew:
            whatsNew
        default:
            cards(of: page)
        }
        // Last on their page, for whoever has any.
        if page == .general, !earlier.isEmpty { earlierChoices(earlier) }
        if page == .about {
            Text("Kern is a fork of Search, made by Office Commun")
                .font(.system(size: 12))
                .foregroundStyle(Palette.muted)
                .padding(.leading, 14)
        }
    }

    // MARK: - cards

    private func cards(of page: Page) -> some View {
        ForEach(SettingsMap.cards(of: page).filter { $0.rows.contains(where: shown) }) { card in
            let rows = card.rows.filter(shown)
            GroupBlock(title: card.title) {
                // The shortcuts and the extensions have cards of their own.
                if rows.count == 1, case .extra(let extra) = rows[0], extra == .shortcuts || extra == .extensions {
                    whole(extra)
                } else {
                    Card {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, one in
                            if index > 0 { Rule() }
                            line(one)
                        }
                    }
                }
            }
        }
    }

    /// Whether a row is on its page as things are set now: a dependent one
    /// only while it counts, and a way further in only while it leads to
    /// something.
    private func shown(_ row: SettingsMap.Row) -> Bool {
        switch row {
        case .setting(let id, _, _): return SettingsIndex.item(id).map(shown) ?? false
        case .door(let page, _): return SettingsMap.cards(of: page).contains { $0.rows.contains(where: shown) }
        case .extra(.yourSpaces): return prefs.usesSpaces
        case .extra(.bookmarkBackup): return browser.profileID == Profile.personalID && bookmarkBackups
        case .extra: return true
        }
    }

    private func shown(_ item: SettingsItem) -> Bool {
        SettingsIndex.applies(item, prefs) || SettingsIndex.staysDimmed.contains(item.id)
    }

    @ViewBuilder
    private func line(_ row: SettingsMap.Row) -> some View {
        switch row {
        case .setting(let id, _, _):
            if let item = SettingsIndex.item(id) {
                self.row(item)
                after(item, searched: false)
            }
        case .door(let page, let title):
            DoorRow(title: title, value: summary(of: page), lit: lit == row.id) { self.page = page }
                .id(row.id)
        case .extra(let extra):
            whole(extra)
                .background(lit == row.id ? Palette.button : .clear)
                .id(row.id)
        }
    }

    /// The parts with more to them than one control.
    @ViewBuilder
    private func whole(_ extra: SettingsMap.Extra) -> some View {
        switch extra {
        case .bookmarkBackup:
            SettingRow(title: "Missing bookmarks", detail: "From a backup on this Mac") {
                Pill("Restore…") { restoreBookmarks() }
            }
        case .yourSpaces: SpaceList(browser: browser)
        case .exportHistory:
            SettingRow(title: "Export history") { Pill("Export…") { browser.exportHistory() } }
        case .filters: ShieldSettings()
        case .wifi:
            SettingRow(title: "Notice Wi-Fi sign-in pages",
                       more: "Kern checks a new network with one request to Apple, and opens its sign-in page if it has one.") {
                Switch(on: $prefs.detectsCaptivePortals)
            }
        case .proxy: ProxySettings()
        case .extensions: ExtensionsPage(browser: browser)
        case .shortcuts: ShortcutsPage(browser: browser, store: .shared, prefs: prefs)
        }
    }

    /// What a page further in is set to, in a word or two, beside the way
    /// to it. Nothing where no one word says it.
    private func summary(of page: Page) -> String {
        switch page {
        case .links: return prefs.littleLinks ? "Small window" : "Browser tab"
        case .sync: return icloud.on ? "iCloud" : sync.on ? "Folder" : "Off"
        case .downloads: return profiles.several ? "Each profile’s folder" : prefs.downloads.lastPathComponent
        case .home: return prefs.homeTheme.family.title
        case .glass: return prefs.glass ? (GlassStyle.liquidAvailable ? prefs.glassStyle.title : "On") : "Off"
        case .look: return prefs.twoLineTabs ? "Two lines" : prefs.roomyTabs ? "Larger rows" : "One line"
        case .hide: return prefs.sideHides ? "When I’m not using it" : "With ⌘S"
        case .address: return prefs.addressLine ? "Always shown" : "Hidden"
        case .bookmarks: return prefs.sideBookmarks ? "In the sidebar" : prefs.bookmarksBar ? "On" : "Off"
        case .sleep: return Self.sleepTitle(prefs.sleepChoice)
        case .float:
            switch prefs.floatOwn {
            case .never: return "Off"
            case .tabs: return "When switching tabs"
            case .tabsOrApps: return "When switching tabs or apps"
            }
        case .apple: return prefs.applePasswords ? "On" : "Off"
        default: return ""
        }
    }

    static func sleepTitle(_ choice: SleepChoice) -> String {
        switch choice {
        case .never: return "Never"
        case .later: return "After 2 hours"
        case .normal: return "After 30 minutes"
        case .sooner: return "After 10 minutes"
        }
    }

    private var bookmarkBackups: Bool { !Backups.bookmarkCopies(of: "bookmarks.json").isEmpty }

    /// What's New: the last update in a sentence, then the settings it
    /// added or changed, each its live row, and its notable changes with
    /// nothing to set. Every version's notes are a button away.
    @ViewBuilder
    private var whatsNew: some View {
        if let release = news ?? WhatsNew.latest {
            let items = SettingsIndex.onPages(WhatsNew.items(release))
            VStack(alignment: .leading, spacing: 4) {
                Text("Kern \(release.version)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                Text((release.changes == nil ? "" : WhatsNew.summary(release) + ". ")
                     + (release.highlights.isEmpty ? "Everything is already set as it should be: try what you like, at your own pace." : "What changed, and nothing to decide."))
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 2)
            if !release.highlights.isEmpty {
                Card { HighlightList(highlights: release.highlights).padding(14) }
            }
            if !items.isEmpty {
                GroupBlock(title: "New and changed settings") {
                    Card { rows(items, searched: true) }
                }
            }
            if !release.lines.isEmpty {
                GroupBlock(title: "Also new") {
                    Card {
                        ForEach(Array(release.lines.enumerated()), id: \.offset) { index, line in
                            if index > 0 { Rule() }
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text("•").foregroundStyle(Palette.faint)
                                Text(line)
                                    .foregroundStyle(Palette.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                            }
                            .font(.system(size: 12.5))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        }
                    }
                }
            }
            let worthRows = SettingsIndex.onPages((worth ?? []).compactMap(SettingsIndex.item))
            if !worthRows.isEmpty {
                GroupBlock(title: "Worth a look") {
                    Card { rows(worthRows, searched: true) }
                }
            }
            HStack {
                Spacer()
                Pill("Every version's notes…") { browser.show(InternalPage(.notes)) }
            }
        }
    }

    private func earlierChoices(_ switches: [Retired.Switch]) -> some View {
        EarlierChoices(switches: switches, prefs: prefs, lit: lit)
    }

    /// Earlier choices whose title or the group's own words hold the words
    /// typed, for the find field.
    private var earlierHits: [Retired.Switch] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        return earlier.filter { item in
            let text = (item.title + " your earlier choices advanced retired old").lowercased()
            return words.allSatisfy { text.contains($0) }
        }
    }

    /// Goes to a row from a find result: its page, and the row lit for a
    /// moment.
    private func go(to page: Page, row: String?) {
        query = ""
        self.page = page
        lit = row
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { withAnimation(Motion.quick) { lit = nil } }
    }

    private func rows(_ items: [SettingsItem], searched: Bool) -> some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            if index > 0 { Rule() }
            row(item)
            after(item, searched: searched)
        }
    }

    private func row(_ item: SettingsItem) -> some View {
        let counts = SettingsIndex.applies(item, prefs)
        // The switch that swaps ⌘1–⌘9 and ⌃1–⌃9 names both as they were.
        let relabel: (String) -> String = item.id == "spaces.commandNumbers" ? { $0 } : shortcuts.relabel
        return SettingRow(
            title: relabel(title(of: item)),
            detail: relabel(counts ? detail(of: item) : SettingsIndex.needs(item, prefs)),
            more: counts ? item.more.map(relabel) : nil,
            wide: Self.wide.contains(item.id),
            lit: lit == item.id
        ) {
            control(item)
        }
        .disabled(!counts)
        .opacity(counts ? 1 : 0.5)
        .id(item.id)
    }

    /// The rows whose control goes under their words.
    private static let wide: Set<String> = ["look", "tabs.layout", "layout.cards", "home.theme", "sites.scripts", "news.updates", "news.iphone"]

    // MARK: - found

    @ViewBuilder
    private var results: some View {
        let all = hits
        let mine = earlierHits
        let extras = extraHits
        if all.isEmpty && mine.isEmpty && extras.isEmpty {
            Card { Nothing("No setting called that. Try other words, like dark, tabs or video") }
        }
        if !mine.isEmpty { earlierChoices(mine) }
        // What is always there and has nothing to set comes apart, after
        // the settings: among them its row with no switch read as a setting
        // gone missing (idea 483).
        let found = all.filter { $0.kind != .note }
        let always = all.filter { $0.kind == .note }
        let byPage = Dictionary(grouping: found, by: \.place)
        ForEach(SettingsMap.pages.filter { page in byPage[page] != nil || extras.contains { SettingsMap.page(of: $0) == page } }) { page in
            let here = (byPage[page] ?? []).sorted { rank($0) < rank($1) }
            let parts = extras.filter { SettingsMap.page(of: $0) == page }
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    go(to: page, row: here.first.map { $0.findOnly ? nil : $0.id } ?? parts.first.map { "extra." + $0.rawValue })
                } label: {
                    HStack(spacing: 6) {
                        Text(page.path)
                            .font(.system(size: 12, weight: .semibold))
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).opacity(0.6)
                    }
                    .foregroundStyle(Palette.muted)
                    .padding(.leading, 14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Open \(page.title)")
                Card {
                    rows(here, searched: true)
                    ForEach(Array(parts.enumerated()), id: \.element) { index, part in
                        if index > 0 || !here.isEmpty { Rule() }
                        DoorRow(title: part.found?.title ?? "") { go(to: page, row: "extra." + part.rawValue) }
                    }
                }
            }
        }
        if !always.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Always on, nothing to set")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                    .padding(.leading, 14)
                Card { rows(always, searched: true) }
            }
        }
    }

    private func rank(_ item: SettingsItem) -> Int { SettingsMap.spots[item.id]?.rank ?? .max }

    // MARK: - words that change

    private func title(of item: SettingsItem) -> String {
        switch item.id {
        case "updates.version": return versionTitle
        // ⌃ while it picks the tabs (Switching Spaces).
        case "tabs.shortcuts" where prefs.usesSpaces && prefs.spacesOnCommand: return "Show numbers while I hold ⌃"
        default: return item.title
        }
    }

    private func detail(of item: SettingsItem) -> String {
        switch item.id {
        case "general.default":
            return isDefault ? "Kern is your default browser" : item.detail
        case "mail.default":
            if mailDefault { return "They open here" }
            return mailHandler.map { "They open in \($0) now" } ?? item.detail
        case "downloads.folder":
            return profiles.several ? "Each profile’s folder" : shortPath(prefs.downloads)
        case "sync": return sync.on ? sync.summary : item.detail
        case "icloud":
            // Which profile goes up, with more than one (idea 1330): only
            // Personal's tabs, pins and bookmarks reach the iPhone.
            let summary = icloud.summary(otherwise: item.detail)
            let front = Browsers.front.flatMap { $0.isPopup ? nil : $0 }
            let line = icloud.on && icloud.available
                ? ICloudSync.profileLine(several: Profiles.shared.several,
                                         name: Profiles.shared.profile(Profile.personalID).name,
                                         elsewhere: front.map { $0.profileID != Profile.personalID } ?? false)
                : nil
            return line.map { summary + "\n" + $0 } ?? summary
        case "search.engine": return searchDetail
        case "search.shift": return shiftDetail
        case "search.suggest": return suggestDetail
        case "search.keywords": return keywordDetail
        case "passwords.save": return savingDetail
        case "passkeys":
            return !prefs.passkeysPossible
                ? "Needs an Apple entitlement this build doesn't have"
                : Passkeys.access == .denied
                ? "macOS was told no: System Settings › Privacy & Security › Passkeys"
                : item.detail
        case "shield": return shield.trouble ?? item.detail
        case "updates.version": return versionDetail
        case "devtools": return DevToolsPackages.shared.listed.isEmpty ? "Nothing to add right now" : item.detail
        case "arc.import": return arcHere ? item.detail : "Arc isn’t on this Mac"
        case SpotifyPlayer.settingKey:
            // Denied once in macOS's question: say where to allow it again.
            return prefs.showsSpotifyPlayer && spotify.permission == .denied
                ? "macOS didn't allow it: System Settings › Privacy & Security › Automation"
                : item.detail
        default: return item.detail
        }
    }

    private var arcHere: Bool { FileManager.default.fileExists(atPath: Arc.file.path) }

    // MARK: - controls

    @ViewBuilder
    private func control(_ item: SettingsItem) -> some View {
        // Always there now, with nothing to set: what the find field says.
        if item.kind == .note {
            Always()
        } else {
            pageControl(item)
        }
    }

    @ViewBuilder
    private func pageControl(_ item: SettingsItem) -> some View {
        switch item.page {
        case .general: generalControl(item.id)
        case .appearance: appearanceControl(item.id)
        case .themes: ThemesPage(prefs: prefs)
        case .tabs: tabsControl(item.id)
        case .browsing: browsingControl(item.id)
        case .spaces: spacesControl(item.id)
        case .passwords, .privacy: keptControl(item.id)
        case .keyboard, .about: otherControl(item.id)
        default: EmptyView()
        }
    }

    @ViewBuilder
    private func generalControl(_ id: String) -> some View {
        switch id {
        case "general.default":
            if isDefault {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 24)
            } else {
                Pill("Make Default", filled: true) {
                    Links.becomeDefault { worked in
                        isDefault = Links.isDefault
                        browser.announce(worked && isDefault ? "Links now open here" : "macOS didn't change it")
                    }
                }
            }
        case "mail.webmail":
            Picker("", selection: $prefs.webmail) {
                ForEach(Webmail.allCases) { mail in
                    Text(mail.title).tag(mail)
                    if mail == .none { Divider() }
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        case "mail.default":
            if mailDefault {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 24)
            } else {
                // Only ever from this click: macOS asks to confirm.
                Pill("Make Default", filled: true) {
                    Mail.becomeDefault { worked in
                        mailDefault = Mail.isDefault
                        mailHandler = Mail.handlerName
                        browser.announce(worked && mailDefault ? "Email links now open here" : "macOS didn't change it")
                    }
                }
            }
        case "general.import":
            // Coming from another browser, now or any time later: the same
            // page as File › Bring Things Over… and the Welcome's.
            Pill("Import…") { browser.lead(to: InternalPage(.importing)) }
        case "general.settingsFile":
            HStack(spacing: 8) {
                Pill("Save…") { browser.exportSettings() }
                Pill("Restore…") { browser.importSettings() }
            }
        case "general.exportSpaces":
            Pill("Export…") { browser.exportSpaces() }
        case "general.exportBookmarks":
            Pill("Export…") { browser.exportBookmarks() }
        case "sync":
            // On asks for the folder first; cancelled, it stays off. With
            // Sync with iCloud too, this Mac bridges the two (ICloudSync).
            if sync.on {
                Switch(on: Binding(get: { sync.on }, set: { $0 ? sync.choose() : sync.turnOff() }))
            } else {
                Pill("Choose Folder…") { sync.choose() }
            }
        case "handoff": Switch(on: $prefs.handoff)
        case "icloud":
            // Off limits in a build not signed for iCloud.
            let locked = !icloud.on && !icloud.available
            Switch(on: Binding(get: { icloud.on }, set: { $0 ? icloud.turnOn() : icloud.turnOff() }))
                .disabled(locked)
                .opacity(locked ? 0.4 : 1)
        case "icloud.erase":
            Pill("Delete…", tint: Palette.danger) {
                let alert = NSAlert()
                alert.messageText = "Delete Kern's data from iCloud?"
                alert.informativeText = "Open tabs, pins, spaces, bookmarks and settings leave iCloud for every device. What is on each device stays. Sync with iCloud turns off here and on your other devices."
                alert.addButton(withTitle: "Delete")
                alert.addButton(withTitle: "Cancel")
                if alert.runModal() == .alertFirstButtonReturn { icloud.erase() }
            }
        case "quit.confirm": Switch(on: $prefs.confirmsQuit)
        case "markdown.local": Switch(on: $prefs.localMarkdown)
        case "downloads.folder":
            // With several profiles, each has its own line under the row.
            if !profiles.several {
                Pill("Change…") { chooseFolder(from: prefs.downloads).map { prefs.downloads = $0 } }
            }
        case "downloads.ask": Switch(on: $prefs.asksWhereToSave)
        case "downloads.rememberFolder": Switch(on: $prefs.remembersDownloadFolder)
        case "downloads.twice": Switch(on: $prefs.warnsDownloadingTwice)
        case "downloads.button": Switch(on: $prefs.alwaysShowsDownloads)
        case "downloads.icons": Switch(on: $prefs.downloadIcons)
        case "downloads.speed": Switch(on: $prefs.showsDownloadSpeed)
        case "downloads.screenshots": ScreenshotsSwitch(prefs: prefs)
        case "downloads.open":
            Picker("Open Downloads", selection: $prefs.downloadsOpening) {
                ForEach(DownloadsOpening.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        default: EmptyView()
        }
    }

    @ViewBuilder
    private func appearanceControl(_ id: String) -> some View {
        switch id {
        case "look":
            Pictures(options: Look.allCases.map { look in
                (look, look == .system ? "Auto" : look.title, AnyView(LookPicture(look: look)))
            }, selection: $prefs.look)
        case "pages.dusk": Switch(on: $prefs.darkensPages)
        case "inspector.chrome": Switch(on: $prefs.inspectorChrome)
        case "inspector.dark": Switch(on: $prefs.inspectorDark)
        case "tabs.layout":
            Pictures(options: [TabsLayout.left, .right, .top, .icons].map { ($0, $0.title, AnyView(LayoutPicture(layout: $0))) },
                     selection: Binding(
                        get: { prefs.tabsLayout },
                        set: { layout in
                            if layout == prefs.tabsLayout {
                                Browser.showTabs(sideHides: prefs.sideHides, sidebar: prefs.sidebar)
                            }
                            withAnimation(Motion.glide) { prefs.tabsLayout = layout }
                        }
                     ))
        case "sidebar.hides": Switch(on: $prefs.sideHides)
        case "sidebar.slides": Switch(on: $prefs.slidesColumn)
        case "sidebar.liveReflow": Switch(on: $prefs.liveReflow)
        case SpotifyPlayer.settingKey: Switch(on: $prefs.showsSpotifyPlayer)
        case "sidebar.foldIcons": Choice([(false, "Hidden"), (true, "Icons only")], $prefs.foldsToIcons)
        case "sidebar.icons.pills": Switch(on: $prefs.openedIconPills)
        case "sidebar.icons.crossMiddle": Switch(on: $prefs.iconCrossInMiddle)
        case "sidebar.icons.crossEvery": Switch(on: $prefs.iconCrossOnEvery)
        case "sidebar.foldStays": Switch(on: $prefs.foldStaysPut)
        case "fold.saysOpenedBehind": Switch(on: $prefs.saysOpenedBehind)
        case "layout.cards":
            Pictures(options: [(true, "Card", AnyView(CardPicture(card: true))),
                               (false, "Edge to edge", AnyView(CardPicture(card: false)))],
                     selection: Binding(
                        get: { prefs.cards },
                        set: { on in withAnimation(Motion.glide) { prefs.cards = on } }
                     ))
        case "layout.ambient":
            Switch(on: Binding(
                get: { prefs.ambientLight },
                set: { on in withAnimation(Motion.glide) { prefs.ambientLight = on } }
            ))
        case "layout.cardsFullScreen": Switch(on: $prefs.cardsInFullScreen)
        case "sidebar.floating": Switch(on: $prefs.floatingColumn)
        case "window.lightsFullScreen": Switch(on: $prefs.lightsInFullScreen)
        case "window.menuBarOver": Switch(on: $prefs.menuBarOverPage)
        case "window.squareFolded": Switch(on: $prefs.squareFolded)
        case "address.shown": Switch(on: $prefs.addressLine)
        case "address.siteOnly": Switch(on: $prefs.siteOnlyAddress)
        case "address.pageColour": Switch(on: $prefs.pageColourAddress)
        case "address.paneToolbars": Switch(on: $prefs.paneToolbars)
        case "address.panelBeside": Switch(on: $prefs.panelToolbarBeside)
        case "address.panelToolbar": Switch(on: $prefs.panelToolbar)
        case "address.floatingOnCommand": Switch(on: $prefs.floatingAddressOnCommand)
        case "address.floatingOnClick": Switch(on: $prefs.floatingAddressOnClick)
        case "fold.loadingLine": Switch(on: $prefs.showsLoadingLine)
        case "scrollbars.fade": Switch(on: $prefs.scrollbarsFade)
        case "address.width": Choice(AddressWidth.allCases.map { ($0, $0.title) }, $prefs.addressWidth)
        case "address.place": Choice([(.side, "In the sidebar"), (.page, "Above the page")],
                                     Binding(get: { prefs.addressPlace },
                                             set: { place in withAnimation(Motion.glide) { prefs.addressPlace = place } }))
        case "window.glass": Switch(on: $prefs.glass)
        case "window.glass.pages": Switch(on: $prefs.glassPages)
        case "window.glass.claude": Switch(on: $prefs.glassClaude)
        case "window.glass.dark": SettingSlider(value: $prefs.glassDark)
        case "window.glass.style": Choice(GlassStyle.allCases.map { ($0, $0.title) }, $prefs.glassStyle)
        case "window.glass.clear": SettingSlider(value: $prefs.glassClear)
        case "window.glass.grain": SettingSlider(value: $prefs.glassGrain)
        case "toolbar.left": Switch(on: $prefs.navigationLeft)
        case "tabs.compact":
            Switch(on: Binding(
                get: { prefs.compactStrip },
                set: { on in withAnimation(Motion.glide) { prefs.compactStrip = on } }
            ))
        case "tabs.liquid": Switch(on: $prefs.liquidTabs)
        case "tabs.liquid.pins": Switch(on: $prefs.liquidPins)
        case "sidebar.twoLines":
            Switch(on: Binding(
                get: { prefs.twoLineTabs },
                set: { on in withAnimation(Motion.glide) { prefs.twoLineTabs = on } }
            ))
        case "sidebar.roomy":
            Switch(on: Binding(
                get: { prefs.roomyTabs },
                set: { on in withAnimation(Motion.glide) { prefs.roomyTabs = on } }
            ))
        case "sidebar.roomy.squares":
            Switch(on: Binding(
                get: { prefs.roomySquares },
                set: { on in withAnimation(Motion.glide) { prefs.roomySquares = on } }
            ))
        case "pins.corner":
            // Four shapes, sharp to round: the knob rests on the nearest.
            SettingSlider(value: Binding(
                get: { Double(PinCorner.allCases.firstIndex(of: prefs.pinCorner) ?? 0) / Double(PinCorner.allCases.count - 1) },
                set: { at in
                    let corner = PinCorner.allCases[Int((at * Double(PinCorner.allCases.count - 1)).rounded())]
                    if corner != prefs.pinCorner { withAnimation(Motion.quick) { prefs.pinCorner = corner } }
                }), says: prefs.pinCorner.title)
        case "pins.size":
            Choice(PinSize.allCases.map { ($0, $0.title) },
                      Binding(get: { prefs.pinSize },
                                         set: { size in withAnimation(Motion.quick) { prefs.pinSize = size } }))
        case "sidebar.foldButton": Switch(on: $prefs.foldButton)
        case "sidebar.arc":
            Switch(on: Binding(
                get: { prefs.arcSidebar },
                set: { on in withAnimation(Motion.glide) { prefs.arcSidebar = on } }
            ))
        case "sidebar.narrowIcons":
            Switch(on: Binding(
                get: { prefs.narrowsToIcons },
                set: { on in withAnimation(Motion.glide) { prefs.narrowsToIcons = on; if !on { prefs.narrowed = false } } }
            ))
        case "sidebar.narrowIcons.helm":
            Switch(on: Binding(
                get: { prefs.stripHelm },
                set: { on in withAnimation(Motion.glide) { prefs.stripHelm = on } }
            ))
        case "sidebar.doorsUp":
            Switch(on: Binding(
                get: { prefs.doorsUp },
                set: { on in withAnimation(Motion.glide) { prefs.doorsUp = on } }
            ))
        case "sidebar.barMenu":
            Switch(on: Binding(
                get: { prefs.barMenu },
                set: { on in withAnimation(Motion.glide) { prefs.barMenu = on } }
            ))
        case "sidebar.still": Switch(on: $prefs.columnStill)
        case "sidebar.evenHelm":
            Switch(on: Binding(
                get: { prefs.evenHelm },
                set: { on in withAnimation(Motion.glide) { prefs.evenHelm = on } }
            ))
        case "extensions.atAddress":
            Switch(on: Binding(
                get: { prefs.extensionsAtAddress },
                set: { on in withAnimation(Motion.glide) { prefs.extensionsAtAddress = on } }
            ))
        case "extensions.atTop":
            Switch(on: Binding(
                get: { prefs.extensionsAtTop },
                set: { on in withAnimation(Motion.glide) { prefs.extensionsAtTop = on } }
            ))
        case "helm.shown":
            Checklist(items: [("Back", Binding(get: { !prefs.hidesBack }, set: { on in withAnimation(Motion.glide) { prefs.hidesBack = !on } })),
                          ("Forward", Binding(get: { !prefs.hidesForward }, set: { on in withAnimation(Motion.glide) { prefs.hidesForward = !on } })),
                          ("Reload", Binding(get: { !prefs.hidesReload }, set: { on in withAnimation(Motion.glide) { prefs.hidesReload = !on } }))])
        case "foot.shown":
            Checklist(items: [("New tab", Binding(get: { !prefs.hidesNewTabRow }, set: { on in withAnimation(Motion.glide) { prefs.hidesNewTabRow = !on } })),
                          ("Extensions", Binding(get: { !prefs.hidesExtensionsDoor }, set: { on in withAnimation(Motion.glide) { prefs.hidesExtensionsDoor = !on } })),
                          ("Bookmarks", Binding(get: { !prefs.hidesBookmarksDoor }, set: { on in withAnimation(Motion.glide) { prefs.hidesBookmarksDoor = !on } })),
                          ("Profile", Binding(get: { !prefs.hidesProfileDoor }, set: { on in withAnimation(Motion.glide) { prefs.hidesProfileDoor = !on } }))])
        case "glyph": Choice([(.icons, "Site icon"), (.letters, "First letter")], $prefs.glyph)
        case "tabs.highContrast": Switch(on: $prefs.highContrastText)
        case "bookmarks.bar": Switch(on: $prefs.bookmarksBar)
        case "bookmarks.iconsOnly": Switch(on: $prefs.bookmarksIconsOnly)
        case "bookmarks.newTabOnly": Switch(on: $prefs.bookmarksNewTabOnly)
        case "bookmarks.side":
            Switch(on: Binding(
                get: { prefs.bookmarksInSidebar },
                set: { on in withAnimation(Motion.glide) { prefs.bookmarksInSidebar = on } }
            ))
        case "bookmarks.side.reuse": Switch(on: $prefs.sideBookmarksReuse)
        case "motion.instant": Switch(on: $prefs.instantMotion)
        case "motion.downloads": Switch(on: $prefs.animatesDownloads)
        case "motion.snappySpaces": Switch(on: $prefs.snappySpaces)
        case "note.split": Always()
        default: EmptyView()
        }
    }

    @ViewBuilder
    private func tabsControl(_ id: String) -> some View {
        switch id {
        case "tabs.newPlace":
            Picker("New tab position", selection: $prefs.newTabPlace) {
                Text("After the current tab").tag(NewTabPlace.next)
                Text(prefs.sidebar ? "At the top" : "At the left").tag(NewTabPlace.top)
                Text(prefs.sidebar ? "At the bottom" : "At the right").tag(NewTabPlace.end)
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        case "tabs.newRowTop":
            Switch(on: Binding(
                get: { prefs.newTabRowOnTop },
                set: { on in withAnimation(Motion.glide) { prefs.newTabRowOnTop = on } }
            ))
        case "tabs.privateWindow": Switch(on: $prefs.privateTabsInSeparateWindow)
        case "tabs.newPrivate": Switch(on: $prefs.newTabsArePrivate)
        case "tabs.newEveryTime": Switch(on: $prefs.newTabEveryTime)
        case "tabs.newAfterCurrent": Switch(on: $prefs.newTabAfterCurrent)
        case "tabs.groupCommandLinks": Switch(on: $prefs.groupsCommandLinks)
        case "tabs.keepWindow": Switch(on: $prefs.keepWindowAfterLast)
        case "tabs.closeWindowWithPage": Switch(on: $prefs.closesWindowWithLastPage)
        case "tabs.closeUnderField": Switch(on: $prefs.closeUnderField)
        case "tabs.closeGroupedTabs": Switch(on: $prefs.closesGroupedTabs)
        case "tabs.closeGoesBack": Choice([(false, "The next tab"), (true, "The tab I was on before")], $prefs.closeGoesBack)
        case "tabs.closeAfterApp": Switch(on: $prefs.closesLeftoverTabs)
        case "home.tiles": Switch(on: $prefs.homeTiles)
        case "tabs.switcherBehindFirst": Switch(on: $prefs.switcherBehindFirst)
        case "tabs.switcherLeavesOutPins": Switch(on: $prefs.switcherLeavesOutPins)
        case "tabs.numberStays": Switch(on: $prefs.tabNumberStays)
        case "tabs.keysLeaveOutPins":
            Picker("Pins counted by tab shortcuts", selection: $prefs.tabKeyPins) {
                Text("All pinned tabs").tag(TabKeyPins.all)
                Text("Pinned squares only").tag(TabKeyPins.squares)
                Text("No pinned tabs").tag(TabKeyPins.none)
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        case "tabs.outPinless": Switch(on: $prefs.tabsOutPinless)
        case "tabs.mirror": Switch(on: $prefs.mirrorsTabs)
        case "tabs.livePages": Switch(on: $prefs.movesLivePages)
        case "tabs.lazy": Switch(on: $prefs.lazyTabs)
        case "tabs.sleep":
            Choice([.sooner, .normal, .later, .never].map { ($0, Self.sleepTitle($0)) }, $prefs.sleepChoice)
        case "tabs.sleep.dim": Switch(on: $prefs.dimsSleepingTabs)
        case "tabs.sleep.dimWaitingPins": Switch(on: $prefs.dimsWaitingPins)
        case "tabs.keepAwakeRing": Switch(on: $prefs.ringsKeptAwakeTabs)
        case PageLimit.key: PageLimitPicker(prefs: prefs)
        case "tabs.sleep.selfSaving": Switch(on: $prefs.sleepsSelfSaving)
        case "panel.keeps": Switch(on: $prefs.keepsPanelSite)
        case "pins.colours": Switch(on: $prefs.pinColours)
        case "tabs.memory": Switch(on: $prefs.showsTabMemory)
        case "tabs.pullRequestStatus": Switch(on: $prefs.showsPullRequestStatus)
        case "tabs.close.after":
            Picker("", selection: $prefs.tabLife) {
                ForEach(TabLife.allCases) { life in
                    Text(life.title).tag(life)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        case "tabs.shortcuts": Switch(on: $prefs.showsTabShortcuts)
        case "tabs.groupColourBelow": Switch(on: $prefs.showsGroupColourBelowTabs)
        case "tabs.copySelectedAddresses": Switch(on: $prefs.copiesSelectedTabAddresses)
        case "tabs.address":
            Switch(on: Binding(
                get: { prefs.showsAddress },
                set: { on in withAnimation(Motion.glide) { prefs.showsAddress = on } }
            ))
        case "tabs.clickKeepsName": Switch(on: $prefs.tabClickKeepsName)
        case "tabs.clickRenames": Switch(on: $prefs.tabClickRenames)
        case "tabs.doubleClickTitleBar": Switch(on: $prefs.tabRowDoubleClickLikeTitleBar)
        case "tabs.clearKeepsFront": Switch(on: $prefs.clearKeepsFront)
        case "tabs.tidy": Switch(on: $prefs.tidiesTitles)
        case "note.groups", "note.awake": Always()
        default: EmptyView()
        }
    }

    @ViewBuilder
    private func browsingControl(_ id: String) -> some View {
        switch id {
        case "search.engine":
            Picker("", selection: $prefs.engine) {
                ForEach(Engine.allCases) { engine in
                    Text(engine.title).tag(engine)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        case "search.shift":
            Picker("", selection: $prefs.shiftEngine) {
                Text("Off").tag(Engine?.none)
                Divider()
                ForEach(Engine.allCases) { engine in
                    Text(engine.title).tag(Engine?.some(engine))
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        case "search.suggest": Switch(on: $prefs.engineSuggests)
        case "field.top": Switch(on: $prefs.returnTakesTop)
        case "search.keywords":
            if draft == nil {
                Pill("Add…") { draft = Keyword() }
            } else {
                HStack(spacing: 6) {
                    Pill("Cancel") { draft = nil }
                    Pill("Save", filled: true) { saveDraft() }
                        .disabled(draftProblem != nil)
                        .opacity(draftProblem == nil ? 1 : 0.4)
                }
            }
        case "links.little": ExternalLinkDestination(little: $prefs.littleLinks, usesSpaces: prefs.usesSpaces)
        case "links.little.tabs": Switch(on: $prefs.linksFindTabs)
        case "float.style": Choice([(.search, "Kern’s player"), (.system, "The Mac’s player")], $prefs.floatStyle)
        case YouTubePiPSkip.key: Switch(on: $prefs.floatYouTubeSkipAd)
        case ScrolledPast.key: Switch(on: $prefs.floatsScrolled)
        case "float.own":
            Choice([(.tabs, "Switch tabs"), (.tabsOrApps, "Switch tabs or apps"), (.never, "Never")], $prefs.floatOwn)
        case "media.click":
            Choice([(.all, "Play every video"), (.muted, "Stop videos with sound"), (.never, "Never play by itself")], $prefs.autoplay)
        case "fullscreen.escapeTwice": Switch(on: $prefs.escapeTwice)
        case "fullscreen.keepsWindow": Switch(on: $prefs.keepsWindow)
        case InWindowFullScreen.key:
            if InWindowFullScreen.available { Switch(on: $prefs.fullScreenInWindow) }
            else { Text("Unavailable on this Mac").foregroundStyle(Palette.muted) }
        case "translate.target":
            if PageTranslator.available { TranslateTargetPicker(prefs: prefs) }
            else { Text("Requires macOS 15").foregroundStyle(Palette.muted) }
        case "translate.automatic":
            if PageTranslator.available { AutomaticTranslationControl(prefs: prefs) }
            else { Text("Requires macOS 15").foregroundStyle(Palette.muted) }
        case "pageZoom":
            Zooms(value: $prefs.pageZoom)
        case "pages.120": Choice(FastPages.allCases.map { ($0, $0.title) }, $prefs.fastPages)
        case "sites.styles": SiteStylesControl(prefs: prefs)
        case "sites.scripts": UserScriptsControl(prefs: prefs)
        case "find.center": Switch(on: $prefs.findCenters)
        case "pages.capture.copyOnly": Switch(on: $prefs.copiesCapturesOnly)
        case "hiding.shapes": Switch(on: $prefs.hidingShapes)
        case "autocorrect": Switch(on: $prefs.autocorrect)
        case "inlinePredictions": Switch(on: $prefs.inlinePredictions)
        case "note.panel", "note.translate", "note.sitesearch", "note.links", "note.flick": Always()
        default: EmptyView()
        }
    }

    @ViewBuilder
    private func spacesControl(_ id: String) -> some View {
        switch id {
        case "arc.setup":
            if likeArc.undoable(prefs) {
                Pill("Undo") {
                    withAnimation(Motion.glide) { likeArc.undo(prefs) }
                    browser.announce("Put back as it was")
                }
            } else if prefs.looksLikeArc {
                Always(text: "Set up")
            } else {
                Pill("Set Up") { setUpLikeArc() }
            }
        case "arc.import":
            Pill("Import…") { browser.lead(to: InternalPage(.importing, "Arc")) }
                .disabled(!arcHere)
                .opacity(arcHere ? 1 : 0.4)
        case "spaces": Switch(on: $prefs.usesSpaces)
        case "signins.manage": Pill("Choose…") { query = ""; page = .signIns }
        case "spaces.commandNumbers": Choice([(false, "⌃1–9"), (true, "⌘1–9")], $prefs.spacesOnCommand)
        case "profiles": Pill("New Profile…") { ProfileMenu.askNew() }
        case "profiles.extensions": Switch(on: $prefs.profileExtensions)
        case "profiles.oneWindow": Switch(on: $prefs.profilesInOneWindow)
        case "spaces.links": Switch(on: $prefs.sendsLinksToSpaces)
        case "spaces.buttons": Switch(on: $prefs.spaceButtons)
        case "spaces.dots": Switch(on: $prefs.spaceDots)
        case "spaces.plus": Switch(on: $prefs.spacePlus)
        case "spaces.buttons.everyProfile": Switch(on: $prefs.spaceButtonsEveryProfile)
        case "spaces.heading": Switch(on: $prefs.spaceHeading)
        case "spaces.wrap": Switch(on: $prefs.wrapSpaces)
        case "spaces.spread": Switch(on: $prefs.spreadDoor)
        case "spaces.spreadPages": Switch(on: $prefs.spreadPages)
        case "links.ask": Switch(on: $prefs.asksSpaceForLinks)
        case "pins.sameTab": Switch(on: $prefs.pinsSameTab)
        case "pins.list": Switch(on: $prefs.listsPins)
        case "pins.listedTiles": Switch(on: $prefs.listedPinsTiles)
        case "pins.folderPeek": Switch(on: $prefs.pinFolderPeek)
        case "tabs.preview": Switch(on: $prefs.tabPreviews)
        case "pins.folderKeepsOpen": Switch(on: $prefs.folderKeepsOpen)
        case "pins.slash": Switch(on: $prefs.pinSlash)
        case "pins.commandNewTab": Switch(on: $prefs.pinCommandOpensTab)
        case "pins.linksNewTab": Switch(on: $prefs.pinLinksOpenTabs)
        case "pins.crossDeletes": Switch(on: $prefs.pinCrossDeletes)
        case "newtab.floating": Switch(on: $prefs.floatingNewTab)
        case "field.window": Switch(on: $prefs.fieldOnWindow)
        case "newtab.high": Switch(on: $prefs.newTabFieldHigh)
        case "newtab.arc": Switch(on: $prefs.arcTabPopup)
        case "field.bookmarksAfter": Switch(on: $prefs.bookmarksAfterHistory)
        case "news.note": Switch(on: $prefs.updateNote)
        case "start.fresh":
            Picker("", selection: $prefs.startupMode) {
                Text("Continue where you left off").tag(Preferences.StartupMode.continueLast)
                Text("Open a new tab").tag(Preferences.StartupMode.newTab)
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        case "note.sharedpins", "note.pinback": Always()
        default: EmptyView()
        }
    }

    @ViewBuilder
    private func keptControl(_ id: String) -> some View {
        switch id {
        case "passwords.open": Pill("Open…") { browser.lead(to: InternalPage(.passwords)) }
        case "passwords.save": Switch(on: $prefs.savesPasswords)
        case "passwords.generate": Switch(on: $prefs.generatesPasswords)
        case "passwords.fill": Switch(on: $prefs.fillsPasswords)
        case "passwords.messages": Switch(on: $prefs.offersMessageCodes)
        case "passwords.fill.prove": Switch(on: $prefs.asksBeforeFilling)
        case "passkeys": Switch(on: $prefs.passkeys)
        case "passwords.apple": Switch(on: $prefs.applePasswords)
        case "passwords.apple.keep": Switch(on: $prefs.appleStaysConnected)
        case "passwords.apple.save": Switch(on: $prefs.savesToApplePasswords)
        // Turned on, macOS is asked whether Search may read Contacts; a no,
        // or no card of yours, leaves it off and says why.
        case "contacts.fill":
            Switch(on: Binding(get: { prefs.fillsContacts }, set: { on in
                guard on else { prefs.fillsContacts = false; return }
                Task { @MainActor in
                    guard await MeCard.shared.ask() else {
                        browser.announce("Kern may not read Contacts: System Settings › Privacy & Security › Contacts")
                        return
                    }
                    guard await MeCard.shared.reload() else {
                        browser.announce("No card of yours in Contacts: pick yours there, then Card › Make This My Card")
                        return
                    }
                    prefs.fillsContacts = true
                }
            }))
        // A copy that can't keep a card in the keychain (no access group)
        // says so and stays off.
        case "cards.fill":
            Switch(on: Binding(get: { prefs.fillsCards }, set: { on in
                guard on else { prefs.fillsCards = false; return }
                guard CardKeeper.usable else {
                    browser.announce("This copy of Kern can't keep cards in the keychain")
                    return
                }
                prefs.fillsCards = true
            }))
        case "shield": Switch(on: $prefs.shielded)
        case "sites.keep": Switch(on: Binding(get: { !prefs.keepsSignIns }, set: { prefs.keepsSignIns = !$0 }))
        case "privacy.clickIDs": Switch(on: $prefs.removesClickIDs)
        case "privacy.gpc": Switch(on: $prefs.sendsPrivacySignal)
        case "privacy.httpsFirst":
            if HTTPSFirst.possible { Switch(on: $prefs.triesHTTPSFirst) }
        case "notifications.ask": Switch(on: $prefs.siteNotifications)
        case WebMIDI.key: Switch(on: $prefs.webMIDI)
        case "privacy.forget": Pill("Forget All…", tint: Palette.danger) { browser.forgetCaptureChoices() }
        case "clear.history":
            Pill("Clear…", tint: Palette.danger) { browser.clearBrowsingData() }
        case "clear.cookies": Pill("Clear…", tint: Palette.danger) { browser.clearSites() }
        case "clear.cache": Pill("Clear", tint: Palette.danger) { browser.clearCache() }
        default: EmptyView()
        }
    }

    @ViewBuilder
    private func otherControl(_ id: String) -> some View {
        switch id {
        case "links.peek":
            Picker("Peek at a link", selection: $prefs.peekChoice) {
                ForEach(PeekChoice.allCases) { choice in
                    Text(choice.title).tag(choice)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        case "links.peek.stays": Switch(on: $prefs.peekStays)
        case "links.peek.mission": Switch(on: $prefs.peekMissionControl)
        case "links.optionSplit": Switch(on: $prefs.optionClickSplits)
        case "split.controls": Switch(on: $prefs.splitControls)
        case "tabs.dropOnto": Switch(on: $prefs.splitsOnDrop)
        case "tabs.splitRow": Switch(on: $prefs.splitsSideBySide)
        case "keys.singleNavigation": Switch(on: $prefs.singleKeyNavigation)
        case "keys.backspaceBack": Switch(on: $prefs.backspaceGoesBack)
        case "keys.tabLinks": Switch(on: $prefs.tabHighlightsLinks)
        case "keys.escapeStops": Switch(on: $prefs.escapeStopsLoading)
        case "media.keepKeys": Switch(on: $prefs.keepsMediaKeys)
        case "swipe.taps": Switch(on: $prefs.swipeTaps)
        case "autoscroll": Switch(on: $prefs.autoScroll)
        case "wheel.smooth": Switch(on: $prefs.wheelGlides)
        case "pages.bounce": Switch(on: $prefs.bounces)
        case "wheel.zoom": Switch(on: $prefs.wheelZoom)
        case "bookmarks.fromMenu":
            Checklist(items: [("Bookmark", $prefs.bookmarksFromMenu),
                              ("Go to selected address", $prefs.goToSelection),
                              ("Open in another browser", $prefs.offersOtherBrowsers)], label: "Choose Items…")
        case "launcher.on": Switch(on: $prefs.launcher)
        case "launcher.key": LauncherKeyBox(prefs: prefs)
        case "launcher.little": Switch(on: $prefs.launcherLittle)
        case "launcher.inSearch": Switch(on: $prefs.launcherInSearch)
        case "note.switcher": Always()
        case "updates.version": versionControl
        case "updates.auto": Switch(on: $prefs.installsUpdates)
        case "about.feedback": Pill("Send Feedback…") { Links.writeFeedback() }
        case "about.notes": Pill("Read…") { page = .whatsNew }
        case "developer.local": Switch(on: $prefs.developerLocal)
        case "bench": Switch(on: $prefs.bench)
        case "scripting.setURL": Switch(on: $prefs.scriptsSetAddress)
        case "agents": Switch(on: $prefs.agents)
        case "news.updates": OptInSettingsField(betaOnly: false) { _ = browser.open($0, foreground: true) }
        case "news.iphone": OptInSettingsField(betaOnly: true) { _ = browser.open($0, foreground: true) }
        default: EmptyView()
        }
    }

    // MARK: - what goes under a row

    // Rows here are siblings of the one above, at its level; lists sit
    // under its words, as pictures do, their hairlines still edge to edge.

    @ViewBuilder
    private func after(_ item: SettingsItem, searched: Bool) -> some View {
        switch item.id {
        case "search.engine":
            if prefs.engine == .custom {
                templateField($prefs.customEngine, suggest: $prefs.customSuggest)
            }
        case "search.shift":
            if prefs.shiftEngine == .custom { templateField($prefs.shiftCustom) }
        case "search.keywords":
            keywordEditor
            // What ⌘T opens to, and the way back after an extension took
            // it. Only there while an extension offers a page.
            if !searched { HomePageLine(profile: browser.profileID) }
        case "shield":
            if let trouble = shield.trouble {
                Rule()
                Line(trouble, "Nothing is being blocked until this clears. Try again, or restart Kern") {
                    Pill("Try again") { shield.compile() }
                }
            }
        case "privacy.forget":
            if !searched {
                Group {
                    PermissionSites(browser: browser, prefs: prefs)
                    PopupSiteList(prefs: prefs)
                    AppSiteList(prefs: prefs)
                }
            }
        case "passkeys":
            // Until macOS has been asked, the field offers none and never
            // asks (Passkeys.wait), so the question is put from here.
            if !searched, prefs.passkeysPossible, prefs.passkeys, passkeyAccess == .notDetermined {
                Rule()
                SettingRow(title: "Let Kern use this Mac's passkeys",
                           detail: "macOS asks once. Until then, sign-in fields offer no passkeys") {
                    Pill("Allow…") {
                        Passkeys.ask {
                            passkeyAccess = Passkeys.access
                            if passkeyAccess == .denied {
                                browser.announce("macOS was told no: System Settings › Privacy & Security › Passkeys")
                            }
                        }
                    }
                }
            }
            if !searched, !Vault.never.isEmpty {
                Rule()
                SettingRow(title: "Sites never asked",
                           detail: "\(Vault.never.count) sites told to stop offering") {
                    Pill("Forget") {
                        Vault.never = []
                        browser.announce("Every site can ask again")
                    }
                }
            }
        case "bench":
            if prefs.bench, !Store.testing {
                Rule()
                Line("Bench token", "Copy it after opening the bench or restarting Kern") {
                    Pill("Copy Token") { browser.copyBenchToken() }
                }
            }
        case "agents":
            if !searched, prefs.agents { RememberedAgents() }
        case "devtools":
            DevToolsPackageList()
        case "passwords.apple":
            ApplePasswordsCard(prefs: prefs, bare: true)
        case "contacts.fill":
            if !searched, prefs.fillsCards { SavedCardsSettings(browser: browser) }
        case "downloads.folder":
            ProfileDownloads(prefs: prefs)
        case "profiles":
            if !searched || searching {
                ProfileList(browser: browser)
            }
        case "spaces.links":
            if !searched, prefs.usesSpaces, prefs.sendsLinksToSpaces {
                SpaceRouteList(prefs: prefs)
            }
        case "translate.target":
            if !searched, PageTranslator.available, prefs.automaticTranslation, !prefs.translateAlways.isEmpty {
                TranslateLanguageList(prefs: prefs)
            }
        default:
            EmptyView()
        }
    }

    /// A custom engine's address, under the row that chose Custom; and, under
    /// it, where its suggestions may come from (EngineSuggest.swift).
    private func templateField(_ text: Binding<String>, suggest: Binding<String>? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            addressField(text, placeholder: "https://example.com/search?q=%s")
            if let suggest {
                Text("Suggestions address (optional)")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Palette.muted)
                    .padding(.leading, 10)
                    .padding(.top, 2)
                addressField(suggest, placeholder: "https://example.com/suggest?q=%s")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 14)
        .padding(.bottom, 11)
    }

    private func addressField(_ text: Binding<String>, placeholder: String) -> some View {
        ZStack(alignment: .leading) {
            if text.wrappedValue.isEmpty {
                Text(placeholder)
                    .foregroundStyle(Palette.muted.opacity(0.8))
            }
            TextField("", text: text)
                .textFieldStyle(.plain)
                .foregroundStyle(Palette.ink)
        }
        .font(.system(size: 12.5))
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Palette.wash, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    @ViewBuilder
    private var keywordEditor: some View {
        if let current = draft {
            HStack(spacing: 8) {
                // Plainly examples, not an entry already there (idea 810):
                // "word" and "address", in italics, with "e.g.".
                TextField("", text: Binding(
                    get: { current.keyword },
                    set: { draft?.keyword = $0 }
                ), prompt: Text("word").italic())
                .textFieldStyle(.plain)
                .frame(width: 50)
                Text("→").foregroundStyle(Palette.muted)
                TextField("", text: Binding(
                    get: { current.template },
                    set: { draft?.template = $0 }
                ), prompt: Text("e.g. https://youtube.com/results?search_query=%s").italic())
                .textFieldStyle(.plain)
                .onSubmit(saveDraft)
            }
            .font(.system(size: 12.5))
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Palette.wash, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .padding(.leading, 14)
            .padding(.trailing, 14)
            .padding(.bottom, 6)
        }
        // The one being changed is up in the editor, not here as well.
        ForEach(prefs.keywords.filter { $0.id != draft?.id }) { entry in
            HStack(spacing: 8) {
                // Clicked, a saved shortcut opens in the editor to be
                // changed, rather than deleted and written again.
                HStack(spacing: 8) {
                    Text(entry.keyword)
                        .frame(width: 50, alignment: .leading)
                    Text("→").foregroundStyle(Palette.muted)
                    Text(entry.template)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
                .onTapGesture { draft = entry }
                .help("Click to change")
                Button {
                    prefs.keywords.removeAll { $0.id == entry.id }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Palette.faint)
                }
                .buttonStyle(.plain)
            }
            .font(.system(size: 12.5))
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Palette.wash, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .padding(.leading, 14)
            .padding(.trailing, 14)
            .padding(.bottom, 6)
        }
    }

    /// Checked when it's saved, not as it's typed into the list: a shortcut
    /// only exists once its address is one it's safe to send words to.
    private var draftProblem: String? {
        guard let draft else { return nil }
        return Keyword.problem(word: draft.keyword, template: draft.template,
                               among: prefs.keywords.filter { $0.id != draft.id })
    }

    private var keywordDetail: String {
        guard let draft else { return SettingsIndex.item("search.keywords")?.detail ?? "" }
        if draft.keyword.isEmpty, draft.template.isEmpty {
            return "Type a word, like yt, then the site's search address with %s where the words you type go"
        }
        return draftProblem ?? "\(draft.keyword.trimmingCharacters(in: .whitespacesAndNewlines)) will search \(draft.name)"
    }

    private func saveDraft() {
        guard let current = draft, draftProblem == nil else { return }
        let saved = Keyword(
            id: current.id,
            keyword: current.keyword.trimmingCharacters(in: .whitespacesAndNewlines),
            template: Keyword.address(current.template)
        )
        // One being changed keeps its place in the list.
        if let index = prefs.keywords.firstIndex(where: { $0.id == saved.id }) {
            prefs.keywords[index] = saved
        } else {
            prefs.keywords.append(saved)
        }
        draft = nil
    }

    /// Said plainly: turned on, what you type leaves the Mac as you type it.
    private var suggestDetail: String {
        guard EngineSuggest.endpoint(for: prefs.engine, custom: prefs.customSuggest) != nil else {
            guard prefs.engine == .custom else { return "No suggestions address is set, so nothing is sent" }
            return prefs.customSuggest.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "A custom engine has no suggestions until you give it an address, so nothing is sent"
                : "A custom engine's suggestions need an https address with %s, so nothing is sent"
        }
        if prefs.engine == .custom { return "Sends what you type to the suggestions address" }
        let name = prefs.engine.name(custom: prefs.customEngine)
        return "Sends what you type to \(name)"
    }

    private var searchDetail: String {
        guard prefs.engine == .custom else { return "" }
        guard Engine.accepts(Engine.written(prefs.customEngine)) else {
            return "An http or https address with %s where the words go. Until then, Google"
        }
        return "Words go to \(prefs.engine.name(custom: prefs.customEngine))"
    }

    private var shiftDetail: String {
        guard let engine = prefs.shiftEngine else {
            return SettingsIndex.item("search.shift")?.detail ?? ""
        }
        guard engine == .custom else { return "Shift-Return sends what you typed to \(engine.title)" }
        guard Engine.accepts(Engine.written(prefs.shiftCustom)) else {
            return "An http or https address with %s where the words go. Until then, Google"
        }
        return "Shift-Return sends what you typed to \(engine.name(custom: prefs.shiftCustom))"
    }

    /// Says so when a password manager extension has taken the saving over.
    private var savingDetail: String {
        if #available(macOS 15.4, *), let name = Extensions.of(browser.profileID).passwordSavingTakenBy {
            return "\(name) does the saving; it asked Kern not to offer"
        }
        if prefs.applePasswords, prefs.savesToApplePasswords {
            return "They go to Apple Passwords"
        }
        return ""
    }

    private func setUpLikeArc() {
        let changed = withAnimation(Motion.glide) { likeArc.setUp(prefs) }
        browser.announce(LikeArc.said(changed))
    }

    // MARK: - about

    /// The version line follows the newer build from found to fetched to
    /// in place; with none, it is simply this one.
    private var versionTitle: String {
        switch updater.stage {
        case .none: return "Kern \(Updater.version)"
        case .fetching(let next): return "Kern \(next.version) is downloading…"
        case .ready(let next): return "Kern \(next.version) is ready"
        case .offered(let next), .waiting(let next): return "Kern \(next.version) is out"
        }
    }

    private var versionDetail: String {
        switch updater.stage {
        case .none where !Updater.hasFeed:
            return "New versions are on Kern’s GitHub page"
        case .none:
            return updater.lastChecked.map { "Checked \($0.formatted(.relative(presentation: .named)))" }
                ?? "Checks every hour on its own"
        case .fetching(let next):
            return next.notes ?? "Quietly, in the background. Nothing you have set is touched"
        case .ready(let next):
            return next.notes ?? "It's there the next time you open Kern"
        case .offered(let next):
            return next.notes ?? "Open the disk image, the same as the first time"
        case .waiting(let next):
            return next.notes ?? "Checked and put in place when you press Install"
        }
    }

    @ViewBuilder
    private var versionControl: some View {
        switch updater.stage {
        case .none where !Updater.hasFeed:
            Pill("See Versions") { Links.openReleases() }
        case .none:
            Pill(updater.checking ? "Checking…" : "Check Now") {
                updater.check { found in
                    if found == nil { browser.announce("This is the latest one") }
                }
            }
            .disabled(updater.checking)
        case .fetching:
            Ring(size: 12)
        case .ready:
            Pill("Relaunch Now", filled: true) { updater.relaunch() }
        case .offered:
            Pill(updater.fetchingDisk ? "Downloading…" : "Download", filled: true) { updater.openDisk() }
                .disabled(updater.fetchingDisk)
        case .waiting:
            Pill("Install", filled: true) { updater.install() }
        }
    }
}

/// A downloads folder picked, starting in the one there is now.
private func chooseFolder(from folder: URL) -> URL? {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.directoryURL = folder
    panel.prompt = "Use this folder"
    guard panel.runModal() == .OK else { return nil }
    return panel.url
}

private func shortPath(_ folder: URL) -> String {
    folder.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
}

/// Settings › General › Save to, once there is more than one profile: each
/// profile's folder. Personal's is Settings' own, which the others use until
/// given one of their own; a space's own folder still comes first.
private struct ProfileDownloads: View {
    @ObservedObject var prefs: Preferences
    @ObservedObject var profiles = Profiles.shared

    var body: some View {
        if profiles.several {
            ForEach(profiles.list) { profile in
                let own = profile.downloads.map { URL(fileURLWithPath: $0) }
                Rule()
                Line(profile.name, place(of: profile, own: own)) {
                    HStack(spacing: 6) {
                        if own != nil {
                            Pill("Reset") { profiles.setDownloads(profile.id, to: nil) }
                                .help("Save to \(personal.name)'s folder again")
                        }
                        Pill("Change…") {
                            guard let picked = chooseFolder(from: own ?? prefs.downloads) else { return }
                            if profile.isPersonal { prefs.downloads = picked } else { profiles.setDownloads(profile.id, to: picked) }
                        }
                    }
                }
            }
        }
    }

    private var personal: Profile { profiles.profile(Profile.personalID) }

    private func place(of profile: Profile, own: URL?) -> String {
        if let own { return shortPath(own) }
        return profile.isPersonal ? shortPath(prefs.downloads) : "\(shortPath(prefs.downloads)), as \(personal.name)"
    }
}

// MARK: - pieces

/// A card with its small heading, where it has one.
struct GroupBlock<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !title.isEmpty {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                    .padding(.leading, 14)
                    .accessibilityAddTraits(.isHeader)
            }
            content()
        }
    }
}

/// The switches taken out on 27 Nov 2026 that this Mac had set the other
/// way: each its old title and its own switch, so a choice kept can still be
/// changed. Nobody else sees the group (Retired.earlier).
struct EarlierChoices: View {
    let switches: [Retired.Switch]
    @ObservedObject var prefs: Preferences
    var lit: String? = nil

    var body: some View {
        GroupBlock(title: "Your earlier choices") {
            Card {
                ForEach(Array(switches.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { Rule() }
                    SettingRow(title: item.title,
                               detail: "Now \(item.builtIn ? "on" : "off") for everyone; your choice is kept",
                               lit: lit == "earlier." + item.key) {
                        Switch(on: Binding(get: { prefs.retired(item.key) }, set: { prefs.setRetired(item.key, $0) }))
                    }
                    .id("earlier." + item.key)
                }
            }
        }
    }
}

private struct ExternalLinkDestination: View {
    @Binding var little: Bool
    let usesSpaces: Bool

    var body: some View {
        Picker("Open links from other apps in", selection: $little) {
            Text("Small window").tag(true)
            Text(usesSpaces ? "Tab in last-used space" : "Browser tab").tag(false)
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
    }
}

/// One setting: what it is, a line on what it does where its name can't say
/// it, and its control on the right, or under the words when it is wide. The
/// rest of the story is said when the pointer rests on the words.
struct SettingRow<Control: View>: View {
    let title: String
    var detail = ""
    var more: String? = nil
    var wide = false
    var lit = false
    @ViewBuilder let control: () -> Control

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Palette.ink)
                    if !detail.isEmpty {
                        Text(detail)
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.muted)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .help(more ?? "")
                Spacer(minLength: 8)
                if !wide { control() }
            }
            if wide { control() }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, wide ? 13 : 8)
        .frame(minHeight: 44)
        .background(lit ? Palette.button : .clear)
        .environment(\.rowTitle, title)
    }
}

/// The way to a page further in: what it is, what it is set to, a chevron.
/// The whole row is pressed.
private struct DoorRow: View {
    let title: String
    var value = ""
    var lit = false
    let act: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: act) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.ink)
                Spacer(minLength: 8)
                Text(value)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(lit || hovering ? Palette.button.opacity(lit ? 1 : 0.6) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.quick, value: hovering)
    }
}

/// Back to the page this one is further in from.
private struct BackDoor: View {
    let title: String
    let act: () -> Void
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        Button(action: act) {
            Image(systemName: "chevron.left")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .frame(width: 28, height: 28)
                .background(Palette.button, in: shape)
                .overlay(shape.fill(Color.primary.opacity(hovering ? 0.06 : 0)))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.quick, value: hovering)
        .help("Back to \(title)")
        .accessibilityLabel("Back to \(title)")
    }
}

/// One of a few, in a menu that says the one chosen.
struct Choice<Option: Hashable>: View {
    let options: [(Option, String)]
    @Binding var selection: Option
    @Environment(\.rowTitle) private var title

    init(_ options: [(Option, String)], _ selection: Binding<Option>) {
        self.options = options
        _selection = selection
    }

    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(options, id: \.0) { Text($0.1).tag($0.0) }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
    }
}

/// The page's zoom among its stops, and the one it is at when that is
/// between two.
private struct Zooms: View {
    @Binding var value: Double

    var body: some View {
        let stops = Preferences.zooms.contains(value) ? Preferences.zooms : (Preferences.zooms + [value]).sorted()
        Choice(stops.map { ($0, "\(Int(($0 * 100).rounded()))%") }, $value)
    }
}

/// A few things each shown or not, ticked in a menu that names those shown.
private struct Checklist: View {
    let items: [(String, Binding<Bool>)]
    /// What the menu says, where that isn't what is ticked.
    var label: String? = nil

    var body: some View {
        let on = items.filter { $0.1.wrappedValue }.map(\.0)
        Menu(label ?? (on.isEmpty ? "None" : on.count > 3 ? "\(on.count) buttons" : on.joined(separator: ", "))) {
            ForEach(items.indices, id: \.self) { Toggle(items[$0].0, isOn: items[$0].1) }
        }
        .fixedSize()
    }
}

/// Limit memory of open pages: Off, or a share of this Mac's memory. A view
/// of its own: one menu more in tabsControl's switch and it no longer
/// compiles in a debug build.
private struct PageLimitPicker: View {
    @ObservedObject var prefs: Preferences

    var body: some View {
        Picker("", selection: $prefs.pageLimit) {
            ForEach(PageLimit.allCases) { limit in
                Text(limit.title).tag(limit)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
    }
}

/// For a feature that is simply there: no switch, a quiet word.
struct Always: View {
    var text = "Always on"
    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(Palette.muted)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Palette.wash, in: Capsule())
    }
}

/// Choices shown as small pictures, as macOS's own Appearance pane has
/// them: a ring around the one picked, its name under each.
struct Pictures<Option: Hashable>: View {
    let options: [(Option, String, AnyView)]
    @Binding var selection: Option
    /// The pictures are drawn at 76 by 50, and shown this much larger.
    private let scale: CGFloat = 1.3

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            ForEach(options, id: \.0) { option, title, picture in
                let on = option == selection
                Button { withAnimation(Motion.settle) { selection = option } } label: {
                    VStack(spacing: 6) {
                        picture
                            .frame(width: 76, height: 50)
                            .scaleEffect(scale)
                            .frame(width: 76 * scale, height: 50 * scale)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(Palette.hairline, lineWidth: 1)
                            )
                            .padding(3)
                            .overlay(
                                RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                                    .strokeBorder(on ? Palette.accent : .clear, lineWidth: 2.5)
                            )
                        Text(title)
                            .font(.system(size: 12, weight: on ? .medium : .regular))
                            .foregroundStyle(on ? Palette.ink : Palette.muted)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// A window in miniature with the tabs where a layout puts them.
private struct LayoutPicture: View {
    let layout: TabsLayout

    var body: some View {
        let tab = Palette.ink.opacity(0.22)
        let lit = Palette.ink.opacity(0.55)
        ZStack {
            Palette.wash
            switch layout {
            case .top:
                VStack(spacing: 4) {
                    HStack(spacing: 3) {
                        lights
                        Capsule().fill(lit).frame(width: 14, height: 4)
                        Capsule().fill(tab).frame(width: 14, height: 4)
                        Capsule().fill(tab).frame(width: 10, height: 4)
                        Spacer(minLength: 0)
                    }
                    page
                }
                .padding(5)
            case .left, .right:
                HStack(spacing: 4) {
                    if layout == .right { page }
                    VStack(alignment: .leading, spacing: 3) {
                        if layout == .left { lights } else { Color.clear.frame(height: 3) }
                        Capsule().fill(lit).frame(width: 16, height: 3.5)
                        Capsule().fill(tab).frame(width: 16, height: 3.5)
                        Capsule().fill(tab).frame(width: 12, height: 3.5)
                        Spacer(minLength: 0)
                    }
                    .frame(width: 18)
                    if layout == .left { page }
                }
                .padding(5)
            case .icons:
                // A narrow column of squares, one under the other: the
                // tabs' icons, no titles.
                HStack(spacing: 4) {
                    VStack(spacing: 3) {
                        VStack(spacing: 1.5) {
                            ForEach(0..<3) { _ in Circle().fill(Palette.ink.opacity(0.25)).frame(width: 3, height: 3) }
                        }
                        .padding(.bottom, 1)
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous).fill(lit).frame(width: 6, height: 6)
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous).fill(tab).frame(width: 6, height: 6)
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous).fill(tab).frame(width: 6, height: 6)
                        Spacer(minLength: 0)
                    }
                    .frame(width: 8)
                    page
                }
                .padding(5)
            }
        }
    }

    private var lights: some View {
        HStack(spacing: 1.5) {
            ForEach(0..<3) { _ in Circle().fill(Palette.ink.opacity(0.25)).frame(width: 3, height: 3) }
        }
    }

    private var page: some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(Palette.ground)
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 2.5) {
                    Capsule().fill(Palette.ink.opacity(0.18)).frame(width: 22, height: 3)
                    Capsule().fill(Palette.ink.opacity(0.1)).frame(width: 30, height: 2.5)
                    Capsule().fill(Palette.ink.opacity(0.1)).frame(width: 26, height: 2.5)
                }
                .padding(5)
            }
    }
}

/// The page as a card, or reaching the window's edges.
private struct CardPicture: View {
    let card: Bool

    var body: some View {
        HStack(spacing: card ? 4 : 0) {
            VStack(alignment: .leading, spacing: 3) {
                Capsule().fill(Palette.ink.opacity(0.55)).frame(width: 15, height: 3.5)
                Capsule().fill(Palette.ink.opacity(0.22)).frame(width: 15, height: 3.5)
                Capsule().fill(Palette.ink.opacity(0.22)).frame(width: 11, height: 3.5)
                Spacer(minLength: 0)
            }
            .padding(.top, 8)
            .padding(.leading, card ? 0 : 5)
            .frame(width: card ? 17 : 22, alignment: .leading)
            if !card { Rectangle().fill(Palette.hairline).frame(width: 1) }
            RoundedRectangle(cornerRadius: card ? 4 : 0, style: .continuous)
                .fill(Palette.ground)
                .shadow(color: .black.opacity(card ? 0.12 : 0), radius: 1.5, y: 0.5)
        }
        .padding(card ? 5 : 0)
        .background(card ? Palette.wash : Palette.ground)
    }
}

/// Light, dark, or both halves for Auto: drawn in the look itself, not in
/// the one Search is in now.
private struct LookPicture: View {
    let look: Look

    var body: some View {
        switch look {
        case .light: Window(dark: false)
        case .dark: Window(dark: true)
        default:
            ZStack {
                Window(dark: false)
                Window(dark: true).mask(HStack(spacing: 0) { Color.clear; Color.black })
            }
        }
    }

    private struct Window: View {
        let dark: Bool
        var body: some View {
            let ground = Color(white: dark ? 0.11 : 1)
            let wash = Color(white: dark ? 0.17 : 0.93)
            let ink = Color(white: dark ? 0.93 : 0.09)
            HStack(spacing: 4) {
                VStack(alignment: .leading, spacing: 3) {
                    Capsule().fill(ink.opacity(0.55)).frame(width: 14, height: 3.5)
                    Capsule().fill(ink.opacity(0.2)).frame(width: 14, height: 3.5)
                    Spacer(minLength: 0)
                }
                .padding(.top, 8)
                .frame(width: 16)
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(ground)
                    .overlay(alignment: .topLeading) {
                        VStack(alignment: .leading, spacing: 2.5) {
                            Capsule().fill(ink.opacity(0.4)).frame(width: 20, height: 3)
                            Capsule().fill(ink.opacity(0.18)).frame(width: 28, height: 2.5)
                        }
                        .padding(5)
                    }
            }
            .padding(5)
            .background(wash)
        }
    }
}

/// A row of choices in a grey track, one of them lifted out in white. The
/// white slides to the one you pick rather than appearing there.
struct Segmented<Option: Hashable>: View {
    let options: [(Option, String)]
    @Binding var selection: Option
    /// True when the control has the whole width to itself, so the choices
    /// share it evenly instead of each taking only what its word needs.
    var wide = false

    @Namespace private var slide

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { option, title in
                Text(title)
                    .font(.system(size: 11.5, weight: option == selection ? .medium : .regular))
                    .foregroundStyle(option == selection ? Palette.ink : Palette.muted)
                    .lineLimit(1)
                    .fixedSize(horizontal: !wide, vertical: false)
                    .frame(maxWidth: wide ? .infinity : nil)
                    .padding(.horizontal, wide ? 4 : 10)
                    .padding(.vertical, 5)
                    .background {
                        if option == selection {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Palette.raised)
                                .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
                                .matchedGeometryEffect(id: "chosen", in: slide)
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .onTapGesture {
                        withAnimation(Motion.settle) { selection = option }
                    }
            }
        }
        .padding(2)
        .background(Palette.button, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .animation(Motion.settle, value: selection)
    }
}

/// On or off: the Mac's own switch, in its accent colour, reached with Tab
/// and said by VoiceOver with its row's title (see SettingRow).
struct Switch: View {
    @Binding var on: Bool
    @Environment(\.rowTitle) private var title
    @Environment(\.settingsLook) private var settings

    var body: some View {
        Toggle(title, isOn: $on)
            .toggleStyle(.switch)
            .controlSize(settings ? .regular : .small)
            .labelsHidden()
    }
}

private struct RowTitleKey: EnvironmentKey {
    static let defaultValue = ""
}

extension EnvironmentValues {
    /// What the row a control stands in is called, for VoiceOver.
    var rowTitle: String {
        get { self[RowTitleKey.self] }
        set { self[RowTitleKey.self] = newValue }
    }
}

/// A small capsule that does one thing. Grey by default; filled in blue
/// when it is the thing you came here to press.
struct Pill: View {
    let title: String
    var filled = false
    var tint: Color = Palette.ink
    /// In Liquid Glass, for a line with no ground of its own (LittleGlass).
    var glass = false
    let action: () -> Void

    @State private var hovering = false
    @Environment(\.settingsLook) private var settings

    init(_ title: String, filled: Bool = false, tint: Color = Palette.ink, glass: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.filled = filled
        self.tint = tint
        self.glass = glass
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            if glass {
                label
                    .background(hovering ? Palette.hover : .clear, in: Capsule())
                    .modifier(LittleGlass.Capsuled())
            } else {
                let shape = settings ? AnyShape(RoundedRectangle(cornerRadius: 7, style: .continuous)) : AnyShape(Capsule())
                label
                    .background(filled ? Palette.accent : Palette.button, in: shape)
                    .overlay(shape.fill(Color.primary.opacity(hovering ? 0.06 : 0)).allowsHitTesting(false))
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.quick, value: hovering)
    }

    private var label: some View {
        Text(title)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(filled ? .white : tint)
            .padding(.horizontal, 12)
            .frame(height: settings ? 26 : 24)
            .contentShape(Capsule())
    }
}

/// Settings › Privacy: saved choices, reset one permission at a time.
private struct PermissionSites: View {
    let browser: Browser
    @ObservedObject var prefs: Preferences
    @ObservedObject private var notifications = SiteNotifications.shared
    @State private var query = ""
    @FocusState private var searching: Bool
    @State private var kind: CaptureChoices.Kind?

    var body: some View {
        let saved = CaptureChoices.saved()
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let sites = Dictionary(grouping: saved.filter {
            (kind == nil || $0.kind == kind) &&
            (search.isEmpty || $0.origin.localizedCaseInsensitiveContains(search))
        }, by: \.origin)
        if !saved.isEmpty {
            Rule()
            VStack(alignment: .leading, spacing: 10) {
                Text("Reset asks again next time. Devices already in use keep running.")
                    .font(.system(size: 11.5)).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Hunt(text: $query, prompt: "Find a site", focus: $searching)
                        .accessibilityLabel("Find a site")
                    Picker("Filter by permission", selection: $kind) {
                        Text("All permissions").tag(Optional<CaptureChoices.Kind>.none)
                        ForEach(CaptureChoices.listedKinds) { permission in
                            Text(permission.title).tag(Optional(permission))
                        }
                    }
                    .labelsHidden().fixedSize()
                    .accessibilityLabel("Filter by permission")
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            if sites.isEmpty { Nothing("No matching sites") }
            ForEach(sites.keys.sorted(), id: \.self) { origin in
                Rule()
                PermissionSiteRow(origin: origin, entries: sites[origin, default: []],
                                  notificationsEnabled: prefs.siteNotifications) { entry in
                    browser.setSitePermission(nil, kind: entry.kind, origin: entry.origin)
                }
            }
        }
    }
}

private struct PermissionSiteRow: View {
    let origin: String
    let entries: [CaptureChoices.Saved]
    let notificationsEnabled: Bool
    let reset: (CaptureChoices.Saved) -> Void
    @State private var expanded = false
    @State private var hovering = false

    var body: some View {
        let count = entries.count == 1 ? "1 permission" : "\(entries.count) permissions"
        Button { expanded.toggle() } label: {
            HStack(spacing: 8) {
                Text(origin).font(.system(size: 13)).foregroundStyle(Palette.ink)
                Spacer(minLength: 8)
                Text(count).font(.system(size: 11.5)).foregroundStyle(Palette.muted)
                Image(systemName: expanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 14).frame(minHeight: 44)
            .contentShape(Rectangle())
            .background(hovering ? Palette.hover : .clear)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel("\(origin), \(count)")
        .accessibilityValue(expanded ? "Expanded" : "Collapsed")

        if expanded {
            ForEach(entries) { entry in
                let action = entry.alternativeSpelling ? "Remove record" : "Reset"
                Line(entry.kind.title, detail(entry)) {
                    Pill(action) { reset(entry) }
                        .accessibilityLabel("\(action): \(entry.kind.title) for \(entry.origin)")
                }
            }
        }
    }

    private func detail(_ entry: CaptureChoices.Saved) -> String {
        let status = entry.alternativeSpelling
            ? "Saved \(entry.choice.title) · May differ from current permission"
            : entry.choice == .different ? "Different answers; refusal applies" : entry.choice.title
        if entry.kind == .notifications && !notificationsEnabled {
            return status + " · Notifications are off"
        }
        return status
    }
}

/// The coding agents you said to always allow (AgentTrust), each with who
/// signed the program that starts it and when it was last let in, and
/// Forget. Under "Let coding agents use Search".
private struct RememberedAgents: View {
    @ObservedObject private var trust = AgentTrust.shared

    var body: some View {
        ForEach(trust.remembered) { entry in
            Rule()
            SettingRow(title: entry.client,
                       detail: (entry.suspended == true ? "Asked again since you stopped it" : "Allowed without asking")
                           + " · signed by \(entry.signer) · last used \(Self.when(entry.used)) · until \(Self.day(entry.expires))",
                       more: entry.path.isEmpty ? nil : "Started by \((entry.path as NSString).lastPathComponent) (\(entry.identifier), team \(entry.team)), last seen at \(entry.path). Let in only while that program still passes its code signature and it calls itself “\(entry.client)”.") {
                Pill("Forget") { trust.forget(entry.id) }
            }
        }
    }

    private static func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated))
    }

    private static func when(_ date: Date) -> String {
        let format = RelativeDateTimeFormatter()
        format.unitsStyle = .full
        return Date().timeIntervalSince(date) < 60 ? "just now" : format.localizedString(for: date, relativeTo: Date())
    }
}

/// A Settings tab's scroll view, kept where it was read to under `key`;
/// not taken back there when it opens on a row gone to (`goingTo`).
private struct SettingsScrollKept: ViewModifier {
    let browser: Browser
    let key: String?
    var goingTo = false

    func body(content: Content) -> some View {
        // Always there, so a key coming or going never makes the section
        // a new view (it would lose its place, and its state, itself).
        content.scrollKept(goingTo ? nil : key.flatMap { browser.settingsScrolls[$0] }) { offset in
            if let key { browser.settingsScrolls[key] = offset }
        }
    }
}

/// A setting from nought to one.
private struct SettingSlider: View {
    @Binding var value: Double
    /// What VoiceOver says for where it is, when that has a name.
    var says: String? = nil
    @Environment(\.rowTitle) private var title

    var body: some View {
        Slider(value: $value, in: 0...1)
            .labelsHidden()
            .frame(width: 180)
            .accessibilityLabel(title)
            .accessibilityValue(says ?? "\(Int((value * 100).rounded())) percent")
    }
}

private struct SettingsLookKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Inside Settings, whose controls are the Mac's own size: full
    /// switches, and buttons with square shoulders.
    var settingsLook: Bool {
        get { self[SettingsLookKey.self] }
        set { self[SettingsLookKey.self] = newValue }
    }
}

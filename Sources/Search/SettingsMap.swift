import SwiftUI

// Where every setting is, and what it is called there.
//
// Twelve pages down the side, the everyday settings on each and the rest a
// step further in, behind a row that says what is set now. SettingsIndex
// says what a setting is: its keys, its other names, when it counts. This
// says which page and card it is on, in the words it is shown with there,
// which are the words it goes by everywhere (SettingsIndex.items). A
// setting is on one page only, and SettingsMapTests holds every one of them
// to being on one.

enum SettingsMap {
    typealias Page = SettingsPanel.Page

    struct Card: Identifiable {
        let title: String
        let rows: [Row]
        var id: String { title + (rows.first?.id ?? "") }
        init(_ title: String, _ rows: [Row]) { self.title = title; self.rows = rows }
    }

    enum Row: Identifiable {
        /// A setting, by its id in SettingsIndex, its title and its line.
        case setting(String, String, String)
        /// The way to a page further in.
        case door(Page, String)
        /// Something drawn whole, with more to it than one control.
        case extra(Extra)
        var id: String {
            switch self {
            case .setting(let id, _, _): return id
            case .door(let page, _): return "page." + page.rawValue
            case .extra(let extra): return "extra." + extra.rawValue
            }
        }
    }

    enum Extra: String, CaseIterable {
        case bookmarkBackup, yourSpaces, exportHistory, filters, wifi, proxy, extensions, shortcuts

        /// What the find field looks through and shows for one of these.
        /// The spaces are found by their own setting.
        var found: (title: String, words: String)? {
            switch self {
            case .bookmarkBackup: return ("Restore missing bookmarks", "backup lost bookmarks put back")
            case .yourSpaces: return nil
            case .exportHistory: return ("Export history", "save copy json browsing")
            case .filters: return ("Allow ads on some sites, and your own filters", "sites it's off for allow list whitelist ublock adblock plus filter subscriptions rules")
            case .wifi: return ("Notice Wi-Fi sign-in pages", "captive portal hotspot hotel airport network")
            case .proxy: return ("Proxy", "http socks5 network vpn tunnel server")
            case .extensions: return ("Add or remove extensions", "chrome web store install unpacked uninstall")
            case .shortcuts: return ("Change a keyboard shortcut", "keys commands hotkeys rebind record")
            }
        }
    }

    /// The cards of a page, top to bottom.
    static func cards(of page: Page) -> [Card] { all[page] ?? [] }

    /// Every page that is one, each followed by those further in, in the
    /// order of the side: how the find field's results are ordered.
    static let pages: [Page] = Page.blocks.flatMap { $0 }.flatMap { top in
        [top] + Page.allCases.filter { $0.parent == top }
    }

    /// What a setting is called, and where it is.
    struct Spot { let page: Page; let title: String; let detail: String; let rank: Int }

    static let spots: [String: Spot] = {
        var found: [String: Spot] = [:]
        for page in pages {
            for card in cards(of: page) {
                for case .setting(let id, let title, let detail) in card.rows where found[id] == nil {
                    found[id] = Spot(page: page, title: title, detail: detail, rank: found.count)
                }
            }
        }
        return found
    }()

    /// Where one of the parts drawn whole is.
    static func page(of extra: Extra) -> Page? {
        pages.first { page in
            cards(of: page).contains { card in
                card.rows.contains { if case .extra(let one) = $0 { return one == extra }; return false }
            }
        }
    }

    /// The parts drawn whole that hold every word typed.
    static func extras(finding typed: String) -> [Extra] {
        let words = typed.lowercased().split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty, typed.trimmingCharacters(in: .whitespaces).count > 1 else { return [] }
        return Extra.allCases.filter { extra in
            guard let found = extra.found else { return false }
            let hay = (found.title + " " + found.words).lowercased()
            return words.allSatisfy { hay.contains($0) }
        }
    }

    private static let all: [Page: [Card]] = Dictionary(
        uniqueKeysWithValues: Page.allCases.map { ($0, written($0)) })

    private static func written(_ page: Page) -> [Card] {
        switch page {
        case .general: return [
            Card("", [
                .setting("general.default", "Default browser", "Kern isn’t your default browser yet"),
                .setting("start.fresh", "When Kern opens", ""),
                .setting("quit.confirm", "Ask before quitting", ""),
            ]),
            Card("From other apps and browsers", [
                .door(.links, "Links from other apps"),
                .setting("general.import", "Bring your things over", "Bookmarks, history, passwords and extensions"),
                .door(.backup, "Export and back up"),
            ]),
            Card("This Mac and your devices", [
                .door(.sync, "iCloud and devices"),
                .door(.downloads, "Downloads"),
            ]),
        ]
        case .links: return [
            Card("Web links", [
                .setting("links.little", "Open web links in", ""),
                .setting("links.little.tabs", "Use the tab that already has the page", ""),
                .setting("links.ask", "Ask which space to use", ""),
            ]),
            Card("Email links", [
                .setting("mail.webmail", "Open email links in", ""),
                .setting("mail.default", "Use Kern for email links in every app", ""),
            ]),
        ]
        case .backup: return [
            Card("Save a copy", [
                .setting("general.settingsFile", "Settings", "Layout, tabs, privacy and blocking"),
                .setting("general.exportSpaces", "Spaces", "Pins, folders and open tabs"),
                .setting("general.exportBookmarks", "Bookmarks", "A file any browser can read"),
            ]),
            Card("Put back", [
                .extra(.bookmarkBackup),
            ]),
        ]
        case .sync: return [
            Card("", [
                .setting("icloud", "Sync with iCloud", "Tabs, pins, spaces and bookmarks, on your iPhone and other Macs"),
                .setting("handoff", "Continue on iPhone and iPad", "The page you’re on shows up there"),
            ]),
            Card("Without iCloud", [
                .setting("sync", "Sync Macs through a folder", ""),
            ]),
            Card("", [
                .setting("icloud.erase", "Delete Kern’s data from iCloud", "What’s on each device stays"),
            ]),
        ]
        case .downloads: return [
            Card("Saving", [
                .setting("downloads.folder", "Save files to", "Downloads"),
                .setting("downloads.ask", "Ask where to save each file", ""),
                .setting("downloads.rememberFolder", "Start in the folder I used last", ""),
                .setting("downloads.twice", "Warn before downloading a file twice", ""),
            ]),
            Card("The downloads list", [
                .setting("downloads.open", "Open it in", ""),
                .setting("downloads.button", "Always show the downloads button", ""),
                .setting("downloads.speed", "Show download speed", ""),
                .setting("downloads.screenshots", "Include my screenshots", ""),
                .setting("downloads.icons", "Show buttons as icons", ""),
                .setting("motion.downloads", "Animate new downloads", ""),
            ]),
            Card("", [
                .setting("markdown.local", "Preview Markdown files", ""),
            ]),
        ]
        case .appearance: return [
            Card("", [
                .setting("look", "Theme", ""),
                .setting("pages.dusk", "Darken websites that stay light", ""),
            ]),
            Card("Page", [
                .setting("layout.cards", "Page shape", ""),
                .setting("layout.ambient", "Ambient light", "The page’s colors glow softly behind it"),
                .door(.home, "New tab background"),
                .door(.glass, "Glass"),
            ]),
            Card("Easier to see", [
                .setting("tabs.highContrast", "High-contrast tab titles", ""),
                .setting("motion.instant", "Reduce animations", ""),
                .door(.window, "Full screen and window"),
            ]),
        ]
        case .home: return [
            Card("", [
                .setting("home.theme", "Background", ""),
                .setting("home.tiles", "Show your sites", "Small shortcuts under the address field"),
            ]),
        ]
        case .glass: return [
            Card("", [
                .setting("window.glass", "Glass window", "See your desktop, blurred, through the sidebar"),
                .setting("window.glass.style", "Style", ""),
                .setting("window.glass.clear", "Transparency", ""),
                .setting("window.glass.grain", "Grain", ""),
                .setting("window.glass.dark", "Darken the glass", "Text is easier to read on a bright desktop"),
                .setting("window.glass.claude", "Glass behind Claude", "The same background as the sidebar"),
                .setting("window.glass.pages", "Glass behind websites too", ""),
            ]),
            Card("Glass tabs", [
                .setting("tabs.liquid", "Glass on the open tab", ""),
                .setting("tabs.liquid.pins", "Glass on pinned sites", ""),
            ]),
        ]
        case .window: return [
            Card("In full screen", [
                .setting("layout.cardsFullScreen", "Keep the card shape", ""),
                .setting("window.lightsFullScreen", "Keep the window buttons by the tabs", ""),
                .setting("window.menuBarOver", "Show the menu bar over the page", ""),
            ]),
            Card("Window", [
                .setting("window.squareFolded", "Square corners when the sidebar is hidden", ""),
                .setting("sidebar.still", "Drag the window by its top only", ""),
            ]),
            Card("Page edges", [
                .setting("fold.loadingLine", "Loading line at the top of the page", ""),
                .setting("scrollbars.fade", "Hide scroll bars when not scrolling", ""),
                .setting("pages.bounce", "Bounce at the top and bottom", ""),
            ]),
        ]
        case .sidebar: return [
            Card("", [
                .setting("tabs.layout", "Tabs", ""),
            ]),
            Card("Sidebar", [
                .door(.look, "Tab rows"),
                .door(.hide, "Hiding the sidebar"),
                .door(.music, "Music and video"),
            ]),
            Card("Toolbar", [
                .door(.address, "Address bar"),
                .door(.bookmarks, "Bookmarks bar"),
                .door(.buttons, "Buttons"),
            ]),
        ]
        case .look: return [
            Card("", [
                .setting("sidebar.twoLines", "Show the site under each title", ""),
                .setting("sidebar.roomy", "Larger rows", ""),
                .setting("glyph", "Tab icon", ""),
                .setting("tabs.address", "Show the address on the open tab", ""),
                .setting("sidebar.arc", "Arc-style sidebar", "A compact grid and a raised open tab"),
            ]),
            Card("Pinned sites", [
                .setting("pins.size", "Size", ""),
                .setting("pins.corner", "Corners", ""),
                .setting("sidebar.roomy.squares", "Grow with larger rows", ""),
            ]),
            Card("When it shows only icons", [
                .setting("sidebar.icons.crossMiddle", "Close button in the middle of the icon", ""),
                .setting("sidebar.icons.crossEvery", "Close button on every tab", ""),
                .setting("sidebar.icons.pills", "Show icon and title as one pill", ""),
            ]),
        ]
        case .hide: return [
            Card("", [
                .setting("sidebar.hides", "Hide until I point at the edge", ""),
                .setting("sidebar.foldIcons", "⌘S turns it into", ""),
                .setting("sidebar.foldStays", "Only ⌘S brings it back", ""),
                .setting("sidebar.narrowIcons", "Drag it narrow to show only icons", ""),
                .setting("sidebar.narrowIcons.helm", "Keep back and forward when narrow", ""),
            ]),
            Card("How it moves", [
                .setting("sidebar.floating", "Show it as a floating card", ""),
                .setting("sidebar.slides", "Slide gently", ""),
                .setting("sidebar.liveReflow", "Resize the page as it slides", ""),
                .setting("fold.saysOpenedBehind", "Tell me when a tab opens while it’s hidden", ""),
            ]),
        ]
        case .music: return [
            Card("", [
                .setting(SpotifyPlayer.settingKey, "Show Spotify", ""),
            ]),
        ]
        case .address: return [
            Card("", [
                .setting("address.shown", "Always show the address bar", ""),
                .setting("address.siteOnly", "Show only the site’s name", ""),
                .setting("address.pageColour", "Match the page’s color", ""),
                .setting("address.place", "Position", "With tabs at the side"),
                .setting("address.width", "Width", "With tabs at the top"),
            ]),
            Card("Edit the address in a floating field", [
                .setting("address.floatingOnClick", "When I click it", ""),
                .setting("address.floatingOnCommand", "When I press ⌘L", ""),
            ]),
            Card("More than one page", [
                .setting("address.paneToolbars", "Address bar on each page in Split View", ""),
                .setting("address.panelBeside", "Keep it beside the side panel", ""),
                .setting("address.panelToolbar", "Address bar in the side panel", ""),
            ]),
        ]
        case .bookmarks: return [
            Card("", [
                .setting("bookmarks.bar", "Show above the page", ""),
                .setting("bookmarks.newTabOnly", "Only on new tabs", ""),
                .setting("bookmarks.iconsOnly", "Icons only", ""),
            ]),
            Card("", [
                .setting("bookmarks.side", "Show in the sidebar", ""),
                .setting("bookmarks.side.reuse", "Go to the tab that’s already open", ""),
            ]),
        ]
        case .buttons: return [
            Card("Show", [
                .setting("helm.shown", "At the top", ""),
                .setting("foot.shown", "At the bottom", ""),
                .setting("sidebar.foldButton", "Sidebar button", ""),
            ]),
            Card("Position", [
                .setting("sidebar.barMenu", "Keep buttons in a ••• menu", ""),
                .setting("sidebar.doorsUp", "Move bookmarks and downloads to the top", ""),
                .setting("extensions.atTop", "Move extensions to the top", ""),
                .setting("extensions.atAddress", "Extensions next to the address", ""),
                .setting("sidebar.evenHelm", "Space the top buttons evenly", ""),
            ]),
            Card("With tabs at the top", [
                .setting("toolbar.left", "Back and forward on the left", ""),
                .setting("tabs.compact", "Shorter tab bar", ""),
            ]),
        ]
        case .tabs: return [
            Card("Open", [
                .setting("tabs.newPlace", "New tabs open", ""),
                .door(.newtab, "New tab"),
            ]),
            Card("Close", [
                .setting("tabs.closeGoesBack", "After closing a tab, go to", ""),
                .setting("tabs.close.after", "Close unused tabs", "Pinned and grouped tabs stay"),
                .door(.closing, "More about closing"),
            ]),
            Card("Save memory", [
                .door(.sleep, "Put unused tabs to sleep"),
            ]),
            Card("Organize", [
                .door(.pins, "Pinned tabs"),
                .door(.badges, "Titles and badges"),
                .door(.clicks, "Clicking and switching"),
                .door(.peek, "Peek and Split View"),
                .door(.windows, "More than one window"),
            ]),
        ]
        case .newtab: return [
            Card("⌘T", [
                .setting("newtab.floating", "Open a floating field over the page", ""),
                .setting("newtab.arc", "Find tabs that are already open", ""),
                .setting("tabs.newEveryTime", "Always open another tab", "Even if there’s an empty one"),
                .setting("tabs.newAfterCurrent", "Open after the current tab", ""),
                .setting("field.window", "Center the field in the window", ""),
                .setting("newtab.high", "Put the field near the top", ""),
            ]),
            Card("In the sidebar", [
                .setting("tabs.newRowTop", "New Tab button above the tabs", ""),
                .setting("tabs.groupCommandLinks", "Group links I ⌘-click", ""),
                .setting("tabs.lazy", "Load background tabs when I open them", ""),
            ]),
            Card("Private", [
                .setting("tabs.newPrivate", "Make every new tab private", ""),
                .setting("tabs.privateWindow", "Private tabs in their own window", ""),
            ]),
        ]
        case .closing: return [
            Card("When I press ⌘W", [
                .setting("tabs.closeGroupedTabs", "Close grouped tabs right away", ""),
                .setting("tabs.closeUnderField", "Close the tab behind the address field", ""),
            ]),
            Card("On the last tab", [
                .setting("tabs.keepWindow", "Keep the window open", ""),
                .setting("tabs.closeWindowWithPage", "Close the window with its last page", ""),
            ]),
            Card("", [
                .setting("tabs.closeAfterApp", "Close the tab after a link opens an app", "Like a Zoom invite"),
                .setting("tabs.clearKeepsFront", "Clear keeps the tab I’m on", ""),
            ]),
        ]
        case .sleep: return [
            Card("", [
                .setting("tabs.sleep", "Put unused tabs to sleep", "They come back where you left them"),
                .setting(PageLimit.key, "Limit memory for all tabs", ""),
            ]),
            Card("Include", [
                .setting("tabs.sleep.selfSaving", "Google Docs, Sheets and Slides", ""),
                .setting("panel.keeps", "Keep the side panel’s page awake", ""),
            ]),
            Card("Show", [
                .setting("tabs.sleep.dim", "Dim sleeping tabs", ""),
                .setting("tabs.sleep.dimWaitingPins", "Dim pins I haven’t opened yet", ""),
                .setting("tabs.keepAwakeRing", "Ring around tabs kept awake", ""),
            ]),
        ]
        case .pins: return [
            Card("", [
                .setting("pins.list", "Show pins as rows with names", ""),
                .setting("pins.listedTiles", "Show this space’s pins as tiles", ""),
                .setting("pins.colours", "Keep pins in full color", ""),
                .setting("pins.sameTab", "Share one tab across spaces", ""),
            ]),
            Card("When I click", [
                .setting("pins.commandNewTab", "⌘-click opens a new tab", ""),
                .setting("pins.linksNewTab", "Links in a pin open in a new tab", ""),
                .setting("pins.crossDeletes", "The × deletes the pin", ""),
                .setting("pins.slash", "Mark a pin that has left its site", ""),
            ]),
            Card("Folders", [
                .setting("pins.folderPeek", "Peek into closed folders", ""),
                .setting("pins.folderKeepsOpen", "Keep open pins showing in closed folders", ""),
            ]),
        ]
        case .badges: return [
            Card("", [
                .setting("tabs.tidy", "Shorten long titles", "With Apple Intelligence, on this Mac"),
                .setting("tabs.shortcuts", "Show numbers while I hold ⌘", ""),
                .setting("tabs.memory", "Show memory when I point at a tab", ""),
                .setting("tabs.preview", "Show a preview when I point at a tab", ""),
                .setting("tabs.pullRequestStatus", "Show GitHub pull request status", ""),
                .setting("tabs.groupColourBelow", "Extend a group’s color below its tabs", ""),
            ]),
        ]
        case .clicks: return [
            Card("Clicking a tab", [
                .setting("tabs.clickRenames", "Double-click to rename", ""),
                .setting("tabs.clickKeepsName", "Keep the title when I click the open tab", ""),
                .setting("tabs.doubleClickTitleBar", "Double-click empty space to zoom the window", ""),
                .setting("tabs.copySelectedAddresses", "Copy the addresses of all selected tabs", ""),
            ]),
            Card("Switching with the keyboard", [
                .setting("tabs.switcherBehindFirst", "⌃Tab goes to the newest background tab", ""),
                .setting("tabs.switcherLeavesOutPins", "⌃Tab skips pinned tabs", ""),
                .setting("tabs.keysLeaveOutPins", "⌘1–9 count", ""),
                .setting("tabs.numberStays", "Pressing a number again stays there", ""),
            ]),
        ]
        case .peek: return [
            Card("Peek", [
                .setting("links.peek", "Peek at a link with", ""),
                .setting("links.peek.stays", "Keep a peek with its tab", ""),
                .setting("links.peek.mission", "Show all peeks at once", ""),
            ]),
            Card("Split View", [
                .setting("links.optionSplit", "⌥-click opens a link beside the page", ""),
                .setting("tabs.dropOnto", "Drop one tab on another to split", ""),
                .setting("split.controls", "Show controls on each page", ""),
                .setting("tabs.splitRow", "Show a split as one row", ""),
            ]),
        ]
        case .windows: return [
            Card("", [
                .setting("tabs.mirror", "Same tabs in every window", ""),
                .setting("tabs.livePages", "Move the page to the window I’m using", ""),
                .setting("tabs.outPinless", "Tabs I drag out get a window without pins", ""),
            ]),
        ]
        case .spaces: return [
            Card("Spaces", [
                .setting("spaces", "Use spaces", "Separate sets of tabs, for work and home"),
                .door(.spacebar, "Spaces in the sidebar"),
                .door(.spacekeys, "Switching spaces"),
                .setting("spaces.links", "Open some sites in a chosen space", ""),
                .setting("signins.manage", "Share sign-ins across spaces", ""),
            ]),
            Card("Your spaces", [.extra(.yourSpaces)]),
            Card("Profiles", [
                .setting("profiles", "Profiles", "Each has its own sign-ins, history and bookmarks"),
                .setting("profiles.oneWindow", "Show every profile in one window", ""),
                .setting("profiles.extensions", "Separate extensions for each profile", "After you restart Kern"),
            ]),
            Card("Coming from Arc", [
                .setting("arc.setup", "Set up Kern like Arc", ""),
                .setting("arc.import", "Bring over spaces and pins", ""),
            ]),
        ]
        case .spacebar: return [
            Card("", [
                .setting("spaces.heading", "Show the space’s name above the tabs", ""),
                .setting("spaces.buttons", "A button for each space", ""),
                .setting("spaces.dots", "Show other spaces as dots", ""),
                .setting("spaces.plus", "Show a + to add a space", ""),
                .setting("spaces.buttons.everyProfile", "Include spaces from every profile", ""),
            ]),
        ]
        case .spacekeys: return [
            Card("", [
                .setting("spaces.commandNumbers", "Switch spaces with", ""),
                .setting("spaces.wrap", "Go around from last to first", ""),
                .setting("motion.snappySpaces", "Switch faster", ""),
            ]),
            Card("See them all", [
                .setting("spaces.spread", "Button to show every space at once", ""),
                .setting("spaces.spreadPages", "Include History, Bookmarks and Settings", ""),
            ]),
        ]
        case .search: return [
            Card("", [
                .setting("search.engine", "Search with", ""),
                .setting("search.shift", "Shift-Return searches with", ""),
                .setting("search.suggest", "Show search suggestions", "Sends what you type to Google"),
            ]),
            Card("In the address field", [
                .setting("search.keywords", "Site shortcuts", "Type “yt cats” to search YouTube"),
                .setting("field.top", "Return opens the top suggestion", ""),
                .setting("field.bookmarksAfter", "Show history before bookmarks", ""),
            ]),
            Card("From any app", [
                .setting("launcher.on", "Search from any app", "Opens the address field over what you’re doing"),
                .setting("launcher.key", "Shortcut", ""),
                .setting("launcher.little", "Open pages in a small window", ""),
                .setting("launcher.inSearch", "Use the shortcut inside Kern too", ""),
            ]),
        ]
        case .websites: return [
            Card("Reading", [
                .setting("pageZoom", "Page zoom", "Each site remembers its own"),
                .door(.translate, "Translation"),
            ]),
            Card("Video and sound", [
                .setting("media.click", "Autoplay", ""),
                .door(.float, "Floating video"),
                .door(.fullvideo, "Full-screen video"),
            ]),
            Card("More", [
                .door(.permissions, "Notifications, camera and location"),
                .door(.scrolling, "Scrolling"),
                .door(.customize, "Change how sites look and work"),
            ]),
        ]
        case .translate: return [
            Card("", [
                .setting("translate.target", "Translate into", "On this Mac. Pages aren’t sent anywhere"),
                .setting("translate.automatic", "Translate automatically", ""),
            ]),
        ]
        case .float: return [
            Card("", [
                .setting("float.own", "Float the video when I", ""),
                .setting(ScrolledPast.key, "Also when I scroll past it", ""),
                .setting("float.style", "Player", ""),
                .setting(YouTubePiPSkip.key, "Show YouTube’s Skip Ad button", ""),
            ]),
        ]
        case .fullvideo: return [
            Card("", [
                .setting(InWindowFullScreen.key, "Stay on this desktop", ""),
                .setting("fullscreen.keepsWindow", "Keep browsing on a separate desktop", ""),
                .setting("fullscreen.escapeTwice", "Press Esc twice to leave", ""),
                .setting("media.keepKeys", "Media keys stay with the paused tab", ""),
            ]),
        ]
        case .permissions: return [
            Card("", [
                .setting("notifications.ask", "Sites can ask to send notifications", ""),
                .setting(WebMIDI.key, "Sites can ask to use a MIDI keyboard", ""),
            ]),
            Card("", [
                .setting("privacy.forget", "What you’ve allowed", "Camera, microphone, location, notifications"),
            ]),
        ]
        case .scrolling: return [
            Card("", [
                .setting("pages.120", "Smooth scrolling at 120 Hz", ""),
                .setting("wheel.smooth", "Smooth scrolling with a mouse wheel", ""),
                .setting("wheel.zoom", "Zoom with ⌘ and the wheel", ""),
                .setting("autoscroll", "Scroll by clicking the wheel", ""),
            ]),
        ]
        case .customize: return [
            Card("", [
                .setting("hiding.shapes", "Move and resize things on a page", "With Hide Elements"),
                .setting("sites.scripts", "Run my own scripts", ""),
                .setting("sites.styles", "My own style for a site", ""),
            ]),
            Card("", [
                .setting("find.center", "Center matches when I search a page", ""),
                .setting("pages.capture.copyOnly", "Copy captures without saving a file", ""),
            ]),
        ]
        case .passwords: return [
            Card("", [
                .setting("passwords.open", "Your passwords", "Kept on this Mac, opened with Touch ID"),
                .setting("passwords.save", "Offer to save passwords", ""),
                .setting("passwords.fill", "Fill in sign-ins", ""),
                .setting("passwords.fill.prove", "Ask for Touch ID first", ""),
            ]),
            Card("Other ways to sign in", [
                .setting("passkeys", "Passkeys", ""),
                .setting("passwords.messages", "Codes from Messages", ""),
                .door(.apple, "Apple Passwords"),
            ]),
            Card("Forms", [
                .setting("contacts.fill", "Fill in my contact details", ""),
                .setting("cards.fill", "Fill in saved cards and addresses", ""),
            ]),
        ]
        case .apple: return [
            Card("", [
                .setting("passwords.apple", "Use Apple Passwords", "Suggests them while Fill in sign-ins is on"),
                .setting("passwords.apple.save", "Save new passwords there", ""),
                .setting("passwords.generate", "Suggest strong passwords", ""),
                .setting("passwords.apple.keep", "Stay connected after quitting", ""),
            ]),
        ]
        case .privacy: return [
            Card("", [
                .setting("shield", "Block ads and trackers", ""),
                .door(.blocking, "Sites and filters"),
                .setting("sites.keep", "Stop sites from following you", ""),
                .setting("privacy.httpsFirst", "Prefer secure connections", ""),
                .door(.advprivacy, "Links, signals and proxy"),
            ]),
            Card("Clear", [
                .setting("clear.history", "History", ""),
                .extra(.exportHistory),
                .setting("clear.cookies", "Cookies and sign-ins", "You’ll be signed out everywhere"),
                .setting("clear.cache", "Saved pictures and files", ""),
            ]),
        ]
        case .blocking: return [
            Card("", [
                .extra(.filters),
            ]),
        ]
        case .advprivacy: return [
            Card("", [
                .setting("privacy.clickIDs", "Remove tracking codes from links", ""),
                .setting("privacy.gpc", "Ask sites not to sell my data", ""),
                .extra(.wifi),
            ]),
            Card("Network", [
                .extra(.proxy),
            ]),
        ]
        case .extensions: return [
            Card("", [
                .extra(.extensions),
            ]),
        ]
        case .keyboard: return [
            Card("", [
                .door(.shortcuts, "Keyboard shortcuts"),
                .setting("keys.singleNavigation", "Browse with single keys", "J and K scroll, / searches"),
            ]),
            Card("Keys", [
                .setting("keys.backspaceBack", "Delete goes back a page", ""),
                .setting("keys.escapeStops", "Esc stops a page loading", ""),
                .setting("keys.tabLinks", "Tab moves through links", ""),
            ]),
            Card("Trackpad and mouse", [
                .setting("swipe.taps", "Feel a tap when swiping back", ""),
                .setting("bookmarks.fromMenu", "Right-click menu", ""),
            ]),
            Card("Typing", [
                .setting("autocorrect", "Correct spelling as I type", ""),
                .setting("inlinePredictions", "Suggest the rest of a word", ""),
            ]),
        ]
        case .shortcuts: return [
            Card("", [
                .extra(.shortcuts),
            ]),
        ]
        case .about: return [
            Card("", [
                .setting("updates.version", "Kern 1.0.31", "Up to date"),
                .setting("updates.auto", "Update automatically", ""),
                .setting("news.note", "Tell me what’s new after an update", ""),
                .setting("about.notes", "What’s new", ""),
            ]),
            Card("Stay in touch", [
                .setting("about.feedback", "Something wrong?", ""),
                .setting("news.updates", "News by email", ""),
                .setting("news.iphone", "Kern for iPhone beta", ""),
            ]),
            Card("For developers", [
                .door(.developer, "Developer"),
            ]),
        ]
        case .developer: return [
            Card("Agents and scripts", [
                .setting("agents", "Let coding agents use Kern", "They get their own tabs, and you can watch"),
                .setting("bench", "Let a script control Kern", "For testing"),
                .setting("scripting.setURL", "Scripts can change a tab’s address", ""),
            ]),
            Card("Web development", [
                .setting("devtools", "Developer tools", ""),
                .setting("developer.local", "Tools bar for local sites", ""),
                .setting("inspector.chrome", "Chrome colors in the Web Inspector", ""),
                .setting("inspector.dark", "Keep the Web Inspector dark", ""),
            ]),
        ]
        // Drawn whole, or a name kept for the way settings are grouped in
        // the index.
        case .themes, .browsing, .signIns, .ai, .whatsNew: return []
        }
    }
}

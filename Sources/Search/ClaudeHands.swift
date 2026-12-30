import AppKit
import WebKit

// What Claude in the side panel can do in the browser: look at the tabs you
// show it and, unless it is set to Read only, click, type, scroll and open
// pages there. The tools are Search's own, handed to Claude Code over the
// line the chat already uses; it is given no others.
//
// Who decides is Search, here, never Claude and never the page:
//   - Only the tabs in the message box, and tabs opened from those. Never a
//     private one.
//   - The first click or keystroke on each website is asked about, once a
//     chat, and so is each new website it wants to open.
//   - What buys, sends, publishes, deletes or signs in or out is asked about
//     every time, with what is about to be sent (ClaudeCaution). So is
//     everything, once a page has shown words written for an AI.
//   - Passwords, card numbers and codes are never typed, and files never
//     chosen: those are yours. In a picture of the page they are blacked
//     out, and so is what is inside another website's frame.
//   - It goes on with the panel closed, with Stop at the foot of the page,
//     which ends it at once; what it asks then waits in the window's corner.
//   - A press or a key of yours on the page it is at work in holds it there
//     until you let it carry on.

/// One thing Claude did, or is doing, as the chat tells it.
struct ClaudeStep: Identifiable, Equatable {
    enum State: Equatable { case doing, done, failed, refused, stopped, yours }
    enum Kind: Equatable { case looks, acts, thinks }
    let id = UUID()
    var kind = Kind.acts
    var icon: String
    /// What it does, and to what: a website, or the words on a button.
    var verb: String
    var object = ""
    /// The website's icon, for one it looks at.
    var site: NSImage?
    /// The tab, and the picture taken of it, while the chat is on screen.
    var tab: Tab.ID?
    var picture: NSImage?
    /// What it thought.
    var detail = ""
    var state = State.doing
    var began = Date()
    var seconds: Int?

    var text: String { object.isEmpty ? verb : verb + " " + object }
}

/// What is asked before something that matters.
struct ClaudeQuestion: Identifiable, Equatable {
    struct Detail: Equatable { let name: String, value: String }
    let id = UUID()
    let title: String
    let more: String
    var details: [Detail] = []
    let yes: String
}

/// What an element is, for deciding whether to ask.
struct ClaudeElement: Equatable {
    var name = "", words = "", role = "", tag = "", type = ""
    var secret = false, file = false
    /// Pressing it sends a form; `search`: one that only looks something up.
    var submits = false, search = false
    var fields: [ClaudeQuestion.Detail] = []
}

enum ClaudeCaution {
    /// Said on a button, these are never pressed without asking.
    private static let strong = #"\b(buy|order|pay|payment|purchase|check ?out|subscribe|donate|sell|trade|invest|transfer|withdraw|deposit|recharge|redeem|bid|send|submit|post|publish|tweet|reply|delete|remove|erase|discard|empty|deactivate|confirm|agree|accept|allow|authori[sz]e|grant|approve|sign|log ?in|log ?out|register|apply|book|reserve|cancel|unsubscribe|invite|install|download|upload|disconnect|revoke|reset)\b"#
    /// Said on a link, which mostly only goes somewhere.
    private static let strongLink = #"\b(buy now|place order|pay|delete|unsubscribe|confirm|log ?out|sign ?out|deactivate|authori[sz]e|approve|1-click)\b"#

    /// Into a cart, not out of it: what was asked for, and easily undone.
    private static let basket = #"^add( it)? to (my |your )?(cart|bag|basket|wish ?list)$"#

    /// Whether pressing it is asked about, however trusted the website.
    static func matters(_ element: ClaudeElement) -> Bool {
        let names = [element.name, element.words].map { $0.lowercased().trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if !names.isEmpty, names.allSatisfy({ $0.range(of: basket, options: .regularExpression) != nil }),
           !element.fields.contains(where: { $0.value.hasPrefix("\u{2022}") }) { return false }
        if element.submits && !element.search { return true }
        let said = [element.name, element.words].joined(separator: " ").lowercased()
        func says(_ pattern: String) -> Bool { said.range(of: pattern, options: .regularExpression) != nil }
        if element.role == "link" { return says(strongLink) }
        let presses = ["button", "menuitem", "switch"].contains(element.role)
        // A box that can be clicked, a whole product's say, is told by a
        // short name only: its long text has all sorts in it.
        guard presses || said.count <= 80 else { return false }
        if says(strong) { return true }
        // A button that doesn't say what it does, or says it in letters
        // this can't tell.
        guard presses else { return false }
        return !said.unicodeScalars.contains { $0.isASCII && CharacterSet.alphanumerics.contains($0) }
    }
}

/// The tools, as Claude Code is told of them, and its side of the talk.
enum ClaudeTools {
    static let server = "search"

    private static func tool(_ name: String, _ about: String, _ given: [String: [String: Any]] = [:], needs: [String] = []) -> [String: Any] {
        var given = given
        given["tab"] = ["type": "integer", "description": "Which tab, by its number. Left out: the one last used."]
        return ["name": name, "description": about, "_meta": ["anthropic/alwaysLoad": true],
                "inputSchema": ["type": "object", "properties": given, "required": needs]]
    }

    static var list: [[String: Any]] {
        let element: [String: Any] = ["type": "string", "description": "The element's number from the last look, such as 3-12."]
        let words: [String: Any] = ["type": "string", "description": "Or the exact words on it, when it has no number."]
        return [
            tool("look", "See a tab as it is now: its outline, with a number on everything that can be clicked or typed in. Give open to see inside a section, or find to search the page for words.",
                 ["open": ["type": "array", "items": ["type": "string"], "description": "Sections to open, by their § names."],
                  "find": ["type": "string", "description": "Words to look for on the page."]]),
            tool("picture", "Take a picture of the part of a tab in view, to see what the person sees: layout, photos, colours, and things look doesn't list. Passwords, card numbers and other websites' frames are blacked out."),
            tool("read", "Read a tab's text at length.", ["section": ["type": "string", "description": "One section, by its § name."]]),
            tool("click", "Click something. Kern itself asks the person first when it matters.",
                 ["element": element, "words": words,
                  "at": ["type": "array", "items": ["type": "number"], "description": "Or [x, y] in the last picture of the tab, when it has neither."]]),
            tool("type", "Put text in a field, in place of what is there, or choose a list's option by its words. submit presses Return after.",
                 ["element": element, "words": words, "text": ["type": "string"], "submit": ["type": "boolean"]], needs: ["text"]),
            tool("scroll", "Scroll the tab.", ["to": ["type": "string", "enum": ["down", "up", "top", "bottom"]]], needs: ["to"]),
            tool("open", "Go to a web address: in the tab, or in a new one with new_tab.", ["address": ["type": "string"], "new_tab": ["type": "boolean"]], needs: ["address"]),
            tool("back", "Go back to the page before."),
        ]
    }

    /// The answer to what needs nothing of the browser; nil for a tool.
    static func answer(_ message: [String: Any]) -> [String: Any]? {
        switch message["method"] as? String {
        case "initialize":
            let version = (message["params"] as? [String: Any])?["protocolVersion"] as? String ?? "2025-06-18"
            return ["protocolVersion": version, "capabilities": ["tools": [String: Any]()], "serverInfo": ["name": server, "version": "1"]]
        case "tools/list": return ["tools": list]
        case "tools/call": return nil
        default: return [:]
        }
    }

    static func reply(to request: String, rpc: Any, result: [String: Any]) -> [String: Any] {
        ["type": "control_response", "response": ["subtype": "success", "request_id": request,
            "response": ["mcp_response": ["jsonrpc": "2.0", "id": rpc, "result": result]]]]
    }

    static func refuse(_ request: String) -> [String: Any] {
        ["type": "control_response", "response": ["subtype": "error", "request_id": request, "error": "Not something Kern does"]]
    }
}

@MainActor
final class ClaudeHands {
    struct No: Error { let why: String; init(_ why: String) { self.why = why } }

    /// The tabs it may use, by the numbers it is told; ones it opens join.
    private(set) var tabs: [Tab.ID] = []
    private(set) var using: Tab.ID?
    /// Websites it may act on in this chat.
    private var allowed: Set<String> = []
    /// A page had words for an AI: everything is asked about from then on.
    private(set) var wary = false
    private var snaps: [Tab.ID: Int] = [:]
    /// Each tab's last picture: what a point in it is on the page.
    private var shots: [Tab.ID: Shot] = [:]
    private struct Shot { let scale: Double, scroll: [Double], address: URL? }
    private var used = 0
    /// Bumped by Stop: what was under way does nothing more.
    private var turn = 0
    var mayAct: () -> Bool = { false }
    var fence = ""
    /// You used the page in between: what it knew of it may be old.
    var interrupted = false
    private var marks: ClaudeMarks? { browser.map(ClaudeMarks.of) }

    private weak var browser: Browser?
    private let step: (ClaudeStep) -> Void
    private let ask: (ClaudeQuestion) async -> Bool
    /// Returns once the page is its to use: not while you are using it.
    private let seen: () async -> Void

    /// Its elements are kept apart from the bench's and the agents'.
    private static let key = "__searchClaude"
    /// In one answer: enough for a long errand, and an end to a loop.
    private static let most = 80

    init(browser: Browser?, step: @escaping (ClaudeStep) -> Void, ask: @escaping (ClaudeQuestion) async -> Bool, seen: @escaping () async -> Void) {
        self.browser = browser
        self.step = step
        self.ask = ask
        self.seen = seen
    }

    /// A new message: the tabs shown with it, numbered. Ones it already had
    /// keep their numbers.
    func begin(with shown: [Tab.ID], wary: Bool) -> [Int] {
        turn += 1
        used = 0
        interrupted = false
        self.wary = self.wary || wary
        for id in shown where !tabs.contains(id) { tabs.append(id) }
        // Taken out of the message box: out of reach.
        current = Set(shown)
        using = shown.first
        return shown.map { tabs.firstIndex(of: $0)! + 1 }
    }
    private var current: Set<Tab.ID> = []

    func stop() { turn += 1 }

    func forget() {
        stop()
        tabs = []
        using = nil
        current = []
        allowed = []
        wary = false
    }

    // MARK: a call

    /// The tabs it was just given, named for the message that shares them.
    func listed(_ numbers: [Int]) -> String {
        numbers.compactMap { number in
            browser?.tabs.first { $0.id == tabs[number - 1] }.map { "Tab \(number): \(clean($0.title.isEmpty ? "Untitled" : String($0.title.prefix(200))))\nAddress: \(AgentRules.url($0.pageAddress?.absoluteString ?? ""))" }
        }.joined(separator: "\n\n")
    }

    /// One at a time, whatever order they come in.
    func call(_ name: String, _ given: [String: Any]) async -> [String: Any] {
        let before = last, mine = turn
        let this = Task { () -> [String: Any] in
            _ = await before?.value
            guard mine == turn else { return Self.no("Stopped by the person") }
            return await one(name, given)
        }
        last = this
        return await this.value
    }
    private var last: Task<[String: Any], Never>?

    private static func no(_ why: String) -> [String: Any] { ["content": [["type": "text", "text": why]], "isError": true] }

    private func one(_ name: String, _ given: [String: Any]) async -> [String: Any] {
        let mine = turn
        var shown = ClaudeStep(icon: "", verb: "")
        func tell(_ icon: String, _ verb: String, _ object: String = "") {
            shown.icon = icon
            shown.verb = verb
            shown.object = object
            shown.kind = ["look", "read", "picture", "scroll"].contains(name) ? .looks : .acts
            shown.tab = using
            if shown.site == nil { shown.site = browser?.tabs.first { $0.id == using }?.icon }
            step(shown)
        }
        do {
            used += 1
            await seen()
            guard mine == turn else { return Self.no("Stopped by the person") }
            if interrupted {
                interrupted = false
                if ["click", "type"].contains(name) { throw No("The person used the page themselves just now. Look at it again before you go on.") }
            }
            guard used <= Self.most else { throw No("That is enough steps for one answer. Tell the person where things stand.") }
            var content: [[String: Any]] = []
            if name == "picture" {
                let tab = try self.tab(given)
                tell("camera.viewfinder", "Looking at", Self.site(tab))
                marks?.reading()
                let (image, size) = try await picture(tab)
                content = [["type": "image", "data": image.base64EncodedString(), "mimeType": "image/jpeg"],
                           ["type": "text", "text": framed(tab, "The picture is \(size). It shows the website\u{2019}s own words, not the person\u{2019}s.")]]
                shown.picture = NSImage(data: image)
                tell("camera.viewfinder", "Took a picture of", Self.site(tab))
            } else {
                content = [["type": "text", "text": try await run(name, given, mine, tell)]]
            }
            guard mine == turn else { return Self.no("Stopped by the person") }
            shown.state = .done
            if !shown.verb.isEmpty { step(shown) }
            return ["content": content]
        } catch {
            let why = (error as? No)?.why ?? "It didn\u{2019}t work"
            shown.state = why.hasPrefix("The person said no") ? .refused : why.contains("left to the person") ? .yours : .failed
            if !shown.verb.isEmpty, mine == turn { step(shown) }
            return Self.no(why)
        }
    }

    private func run(_ name: String, _ given: [String: Any], _ mine: Int, _ tell: (String, String, String) -> Void) async throws -> String {
        func live() throws { guard mine == turn else { throw No("Stopped by the person") } }
        switch name {
        case "look":
            let tab = try self.tab(given)
            tell("eye", "Looking at", Self.site(tab))
            marks?.reading(given["find"] as? String)
            let text = try await look(tab, open: given["open"] as? [String] ?? [], find: given["find"] as? String)
            tell("eye", "Looked at", Self.site(tab))
            return text
        case "read":
            let tab = try self.tab(given)
            tell("text.alignleft", "Reading", Self.site(tab))
            marks?.reading()
            var options: [String: Any] = ["mode": "read", "chars": 24_000]
            if let section = given["section"] as? String { options["open"] = [section] }
            let out = try await page(tab, PageScripts.outline(key: Self.key, snap: 0, options: options))
            tell("text.alignleft", "Read", Self.site(tab))
            return framed(tab, Self.unmarked(out["text"] as? String ?? "", ""))
        case "scroll":
            let tab = try self.tab(given)
            let to = given["to"] as? String ?? "down"
            let height = Double(tab.built?.bounds.height ?? 700) * 0.85
            tell("arrow.up.arrow.down", "Scrolled", Self.site(tab))
            await marks?.scrolls(to)
            try live()
            _ = try await page(tab, PageScripts.scroll(dx: 0, dy: to == "up" ? -height : height, to: ["top", "bottom"].contains(to) ? to : nil))
            await settle(tab)
            return try await look(tab, open: [], find: nil)
        case "back":
            let tab = try self.tab(given)
            try act()
            tell("chevron.left", "Went back", "")
            guard let web = tab.built, web.canGoBack else { throw No("There is no page before this one") }
            try await permitted(tab, mine)
            web.goBack()
            await settle(tab, going: true)
            try live()
            return try await look(tab, open: [], find: nil)
        case "open":
            return try await open(given, mine, tell)
        case "click":
            return try await click(given, mine, tell)
        case "type":
            return try await type(given, mine, tell)
        default:
            throw No("There is no such tool")
        }
    }

    // MARK: seeing

    private func look(_ tab: Tab, open: [String], find: String?) async throws -> String {
        let snap = (snaps[tab.id] ?? 0) + 1
        let mark = UUID().uuidString.prefix(8).lowercased() + ":"
        var options: [String: Any] = ["mode": "see", "most": 70, "depth": 2, "mark": mark, "open": open.prefix(20).map { String($0.prefix(80)) }]
        if let find, !find.isEmpty { options["mode"] = "seek"; options["want"] = String(find.prefix(200)) }
        let out = try await page(tab, PageScripts.outline(key: Self.key, snap: snap, options: options))
        snaps[tab.id] = snap
        var text = Self.unmarked((out["text"] as? String ?? ""), mark, as: "\(snap)-")
        // What can be clicked without saying it is a button or a link.
        let more = try? await page(tab, PageScripts.clickable(key: Self.key, snap: snap, want: find ?? ""))
        if let boxes = more?["found"] as? [[String: Any]], !boxes.isEmpty {
            text += "\n\nAlso clickable:\n" + boxes.map { "[\(snap)-\($0["e"] as? Int ?? 0)] \($0["name"] as? String ?? "")\($0["where"] as? String ?? "")" }.joined(separator: "\n")
        }
        // The outline names sections and controls; a price in a plain box is in neither.
        if let words = more?["words"] as? String, !words.isEmpty { text += "\n\nWords in view:\n" + words }
        return framed(tab, text)
    }

    /// The part of a tab in view, with what is secret in it left out: made
    /// invisible while the picture is taken, then painted over.
    private func picture(_ tab: Tab) async throws -> (Data, String) {
        guard let web = tab.built, web.bounds.width > 50, web.bounds.height > 50 else { throw No("That tab can\u{2019}t be pictured now. Use look.") }
        let address = tab.pageAddress
        let out = try await page(tab, PageScripts.veil(key: Self.key + "Veil"))
        let taken: NSBitmapImageRep? = await withCheckedContinuation { done in
            var once = false
            let go = { (rep: NSBitmapImageRep?) in if !once { once = true; done.resume(returning: rep) } }
            PageHands.snapshot(web, width: min(1000, Double(web.bounds.width))) { go(try? $0.get()) }
            // A page in no window may never be painted.
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { go(nil) }
        }
        let after = try? await page(tab, PageScripts.unveil(key: Self.key + "Veil"))
        func number(_ key: String, _ from: [String: Any]?) -> Double { (from?[key] as? NSNumber)?.doubleValue ?? 0 }
        let wide = number("width", out), high = number("height", out)
        // Moved while it was taken, and what is painted over may be elsewhere.
        guard let taken, wide > 0, high > 0, tab.pageAddress == address, let after,
              number("x", after) == number("x", out), number("y", after) == number("y", out) else {
            throw No("The page couldn\u{2019}t be pictured just now. Use look, or try once more.")
        }
        let width = min(1000, Int(wide.rounded())), height = Int((Double(width) * high / wide).rounded())
        guard let made = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                                          hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let pen = NSGraphicsContext(bitmapImageRep: made) else { throw No("The page couldn\u{2019}t be pictured") }
        let scale = Double(width) / wide
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = pen
        pen.imageInterpolation = .high
        taken.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
        NSColor.black.setFill()
        for box in out["boxes"] as? [[Any]] ?? [] {
            let b = box.compactMap { ($0 as? NSNumber)?.doubleValue }.map { $0 * scale }
            guard b.count == 4 else { continue }
            NSRect(x: b[0], y: Double(height) - b[1] - b[3], width: b[2], height: b[3]).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        guard let data = made.representation(using: .jpeg, properties: [.compressionFactor: 0.72]) else { throw No("The page couldn\u{2019}t be pictured") }
        shots[tab.id] = Shot(scale: scale, scroll: [number("x", out), number("y", out)], address: address)
        return (data, "\(width) by \(height)")
    }

    /// The outline's element marks made into numbers, or taken out.
    static func unmarked(_ text: String, _ mark: String, as before: String? = nil) -> String {
        guard let marks = try? NSRegularExpression(pattern: "\\[\u{1}" + NSRegularExpression.escapedPattern(for: mark) + "(\\d+)\u{2}\\] ?") else { return text }
        return marks.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: before.map { "[\($0)$1] " } ?? "")
    }

    /// What a page says, between this chat's markers, its addresses' secrets out.
    private func framed(_ tab: Tab, _ text: String) -> String {
        if AIPage.addressesAI(text) { wary = true }
        let said = clean(Self.uncarded(AgentControl.scrubbedLinks(AgentRules.scrubbed(text))))
        let title = clean(tab.title)
        return """
        <\(fence)>
        Tab \((tabs.firstIndex(of: tab.id) ?? 0) + 1): \(title)
        Address: \(AgentRules.url(tab.pageAddress?.absoluteString ?? ""))

        \(said)
        </\(fence)>
        """
    }

    private func clean(_ text: String) -> String { text.replacingOccurrences(of: fence, with: "") }

    /// Card numbers a page shows in its words, taken out.
    static func uncarded(_ text: String) -> String {
        guard let runs = try? NSRegularExpression(pattern: #"(?<![\d-])\d(?:[ -]?\d){12,18}(?![\d-])"#) else { return text }
        var out = text
        for match in runs.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(match.range, in: out) else { continue }
            let sum = out[range].compactMap(\.wholeNumberValue).reversed().enumerated().reduce(0) { sum, digit in
                let d = digit.offset % 2 == 1 ? digit.element * 2 : digit.element
                return sum + (d > 9 ? d - 9 : d)
            }
            if sum % 10 == 0 { out.replaceSubrange(range, with: "(card number)") }
        }
        return out
    }

    // MARK: acting

    private func act() throws {
        guard mayAct() else { throw No("The person has set you to Read only, so you can\u{2019}t do this. They can change it under the message box.") }
    }

    /// Asked once a chat for each website.
    private func permitted(_ tab: Tab, _ mine: Int) async throws {
        guard let host = tab.pageAddress?.host()?.lowercased(), !host.isEmpty else { throw No("There is no web page in that tab") }
        await seen()
        let site = Vault.registrable(host)
        if !allowed.contains(site) {
            let yes = await ask(ClaudeQuestion(title: "Let Claude use \(site)?", more: "It can click and type there for the rest of this chat. It still asks before it buys, sends or deletes.", yes: "Allow"))
            guard mine == turn else { throw No("Stopped by the person") }
            guard yes else { throw No("The person said no to you using \(site). Don\u{2019}t try again; ask what they\u{2019}d like instead.") }
            allowed.insert(site)
        }
        guard mine == turn else { throw No("Stopped by the person") }
        // Moved on while it was asked.
        guard tab.pageAddress?.host()?.lowercased() == host else { throw No("The page has changed. Look again.") }
    }

    /// Not while you are using the page, nor on what it knew from before you did.
    private func still(_ mine: Int) async throws {
        await seen()
        guard mine == turn else { throw No("Stopped by the person") }
        guard !interrupted else {
            interrupted = false
            throw No("The person used the page themselves just now, so nothing was done. Look at it again before you go on.")
        }
    }

    private func confirm(_ question: ClaudeQuestion, _ mine: Int) async throws {
        let yes = await ask(question)
        guard mine == turn else { throw No("Stopped by the person") }
        guard yes else { throw No("The person said no to that. Don\u{2019}t try it another way; ask what they\u{2019}d like instead.") }
    }

    private func click(_ given: [String: Any], _ mine: Int, _ tell: (String, String, String) -> Void) async throws -> String {
        let tab = try self.tab(given)
        try act()
        let (snap, index) = try await element(given, tab)
        let what = try await about(tab, snap, index)
        let name = Self.short(what.name.isEmpty ? what.words : what.name)
        let called = name.isEmpty ? "a button with no name" : "\u{201C}\(name)\u{201D}"
        tell("cursorarrow.click", "Clicking", called)
        if what.tag == "iframe" { throw No("That is inside another website\u{2019}s frame, which is left to the person") }
        if what.file { throw No("Choosing files is left to the person") }
        try await permitted(tab, mine)
        let site = Self.site(tab)
        if wary || ClaudeCaution.matters(what) {
            marks?.waits((snap, index))
            defer { marks?.waits(nil) }
            try await confirm(ClaudeQuestion(title: "Click \(called)?", more: wary ? "On \(site). This page has text written for an AI, so check that this is what you asked for." : "On \(site).",
                                             details: what.submits ? what.fields : [], yes: wary || name.isEmpty || name.count > 22 ? "Click It" : name), mine)
        }
        await marks?.point(snap, index, at: try spot(given, tab), label: "Claude", field: false)
        try await still(mine)
        // Still what was asked about: a page can change under a question.
        guard try await about(tab, snap, index) == what else { throw No("The page changed before the click, so nothing was clicked. Look again.") }
        // Where it was pointed at in the picture, or else its middle.
        let place = if let point = try spot(given, tab) {
            try await page(tab, PageScripts.still(key: Self.key, snap: snap, index: index, x: point[0], y: point[1]))
        } else {
            try await page(tab, PageScripts.touch(key: Self.key, snap: snap, index: index, how: "click", text: nil, replace: true, strict: true))
        }
        guard mine == turn, let web = tab.built else { throw No("Stopped by the person") }
        let before = Set(browser?.tabs.map(\.id) ?? [])
        marks?.pressed((place["at"] as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.doubleValue })
        if web.window == nil || web.isHiddenOrHasHiddenAncestor || !PageHands.click(web, at: (place["at"] as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.doubleValue }) {
            // Another tab is in front: pressed where it is.
            _ = try await page(tab, PageScripts.touch(key: Self.key, snap: snap, index: index, how: "press", text: nil, replace: true, strict: true))
        }
        tell("cursorarrow.click", "Clicked", called)
        return "Clicked. " + (try await after(tab, before))
    }

    private func type(_ given: [String: Any], _ mine: Int, _ tell: (String, String, String) -> Void) async throws -> String {
        let tab = try self.tab(given)
        try act()
        let text = String((given["text"] as? String ?? "").prefix(10_000))
        guard AgentRules.typeable(text) else { throw No("Only plain text can be typed") }
        let (snap, index) = try await element(given, tab)
        let what = try await about(tab, snap, index)
        let called = what.name.isEmpty ? "a field" : "\u{201C}\(Self.short(what.name))\u{201D}"
        let list = what.tag.lowercased() == "select"
        tell("character.cursor.ibeam", list ? "Choosing from" : "Typing in", called)
        if what.secret { throw No("That field is for a password, card number or code. Those are left to the person: ask them to fill it in on the page.") }
        try await permitted(tab, mine)
        let site = Self.site(tab)
        if wary {
            try await confirm(ClaudeQuestion(title: "Type in \(called)?", more: "On \(site). This page has text written for an AI, so check that this is what you asked for.", details: [.init(name: "Text", value: Self.short(text, 300))], yes: "Type It"), mine)
        }
        await marks?.point(snap, index, at: nil, label: list ? "Choosing" : "Typing", field: true, choosing: list ? text : nil)
        try await still(mine)
        guard try await about(tab, snap, index) == what else { throw No("The page changed before anything was typed. Look again.") }
        guard mine == turn else { throw No("Stopped by the person") }
        let out = try await page(tab, PageScripts.touch(key: Self.key, snap: snap, index: index, how: "set", text: text, replace: true, strict: true))
        tell("character.cursor.ibeam", list ? "Chose from" : "Typed in", called)
        _ = try? await page(tab, PageScripts.claudeKeep(key: Self.key, snap: snap, index: index))
        let kept = out["verified"] as? Bool == false ? "The field didn\u{2019}t keep it as typed. " : ""
        guard given["submit"] as? Bool == true else {
            await settle(tab)
            return kept + "Typed. " + (try await look(tab, open: [], find: nil))
        }
        // Read again: the form's fields as they now are, for the question.
        let now = try await about(tab, snap, index)
        if wary || !now.search {
            let details = now.fields.isEmpty ? [ClaudeQuestion.Detail(name: what.name.isEmpty ? "Text" : Self.short(what.name), value: Self.short(text, 300))] : now.fields
            marks?.waits((snap, index))
            defer { marks?.waits(nil) }
            try await confirm(ClaudeQuestion(title: "Send this on \(site)?", more: "Claude has filled it in and wants to press Return.", details: details, yes: "Send"), mine)
            guard try await about(tab, snap, index) == now else { throw No("The page changed before it was sent, so nothing was sent. Look again.") }
        }
        guard mine == turn, let web = tab.built else { throw No("Stopped by the person") }
        let before = Set(browser?.tabs.map(\.id) ?? [])
        do {
            _ = try await page(tab, PageScripts.touch(key: Self.key, snap: snap, index: index, how: "submit", text: "", replace: true, strict: true))
        } catch {
            // In no form: Return itself, as a hand would press it.
            guard let window = web.window else { throw No("Typed, but there was no way to send it") }
            _ = try await page(tab, PageScripts.touch(key: Self.key, snap: snap, index: index, how: "focus", text: "", replace: false, strict: true))
            guard mine == turn else { throw No("Stopped by the person") }
            window.makeFirstResponder(web)
            PageHands.key(web, code: 36, characters: "\r")
        }
        return kept + "Typed and sent. " + (try await after(tab, before))
    }

    private func open(_ given: [String: Any], _ mine: Int, _ tell: (String, String, String) -> Void) async throws -> String {
        try act()
        guard let browser, let url = AgentRules.address(given["address"] as? String ?? ""), let host = url.host()?.lowercased() else { throw No("That isn\u{2019}t a web address") }
        let site = Vault.registrable(host)
        tell("globe", "Opening", site)
        await seen()
        let here = try? self.tab(given)
        // Where it goes can carry what it read: a website you haven't
        // agreed to is asked about, with the whole address.
        if wary || !allowed.contains(site) {
            try await confirm(ClaudeQuestion(title: "Open \(site)?", more: "Claude can then use this website for the rest of the chat.", details: [.init(name: "Address", value: Self.short(url.absoluteString, 300))], yes: "Open"), mine)
            allowed.insert(site)
        }
        guard mine == turn else { throw No("Stopped by the person") }
        let tab: Tab
        if let here, given["new_tab"] as? Bool != true, let web = here.built {
            tab = here
            web.load(URLRequest(url: url))
        } else {
            tab = browser.open(url, foreground: true)
            tab.byClaude = true
            join(tab)
        }
        await settle(tab, going: true)
        guard mine == turn else { throw No("Stopped by the person") }
        tell("globe", "Opened", site)
        return try await look(tab, open: [], find: nil)
    }

    /// What came of a click: a tab it opened is the one in use from then on.
    private func after(_ tab: Tab, _ before: Set<Tab.ID>) async throws -> String {
        await settle(tab)
        var now = tab
        if let browser, let new = browser.tabs.first(where: { !before.contains($0.id) && !$0.shy && ($0.opener == tab.id || $0.id == browser.activeID) }) {
            new.byClaude = true
            join(new)
            await settle(new, going: true)
            now = new
            return "It opened in a new tab. " + (try await look(now, open: [], find: nil))
        }
        return try await look(now, open: [], find: nil)
    }

    private func join(_ tab: Tab) {
        if !tabs.contains(tab.id) { tabs.append(tab.id) }
        current.insert(tab.id)
        using = tab.id
    }

    // MARK: the page

    private func tab(_ given: [String: Any]) throws -> Tab {
        var id = using
        if let number = (given["tab"] as? NSNumber)?.intValue {
            guard tabs.indices.contains(number - 1) else { throw No("There is no tab \(number)") }
            id = tabs[number - 1]
        }
        guard let id else { throw No("The person hasn\u{2019}t shown you a tab. Open a page, or ask them to add one.") }
        guard current.contains(id), let tab = browser?.tabs.first(where: { $0.id == id }), !tab.shy, tab.page == nil else {
            throw No("That tab is closed, or the person took it out of the chat")
        }
        guard tab.built != nil, !tab.asleep else { throw No("That tab is asleep. Ask the person to open it.") }
        using = id
        return tab
    }

    /// A point in the last picture, on the page.
    private func spot(_ given: [String: Any], _ tab: Tab) throws -> [Double]? {
        let at = (given["at"] as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.doubleValue }
        guard at.count == 2, given["element"] == nil, given["words"] == nil else { return nil }
        guard let shot = shots[tab.id], shot.address == tab.pageAddress else { throw No("Take a picture of the tab first") }
        return at.map { $0 / shot.scale }
    }

    /// The element meant: by its number, found by its words, or by where it
    /// is in the last picture.
    private func element(_ given: [String: Any], _ tab: Tab) async throws -> (Int, Int) {
        if let point = try spot(given, tab), let shot = shots[tab.id] {
            let next = (snaps[tab.id] ?? 0) + 1
            let out = try await page(tab, PageScripts.under(key: Self.key, snap: snaps[tab.id] ?? 0, next: next, x: point[0], y: point[1], scroll: shot.scroll))
            let snap = (out["snap"] as? NSNumber)?.intValue ?? next
            snaps[tab.id] = snap
            return (snap, (out["index"] as? NSNumber)?.intValue ?? 0)
        }
        if let number = given["element"] as? String, !number.isEmpty {
            let parts = number.trimmingCharacters(in: CharacterSet(charactersIn: "[] ")).split(separator: "-").compactMap { Int($0) }
            guard parts.count == 2 else { throw No("An element\u{2019}s number looks like 3-12") }
            return (parts[0], parts[1])
        }
        guard let words = given["words"] as? String, !words.trimmingCharacters(in: .whitespaces).isEmpty else { throw No("Say which element, by its number or its words") }
        let next = (snaps[tab.id] ?? 0) + 1
        let out = try await page(tab, PageScripts.worded(key: Self.key, snap: snaps[tab.id] ?? 0, next: next, want: words))
        let snap = (out["snap"] as? NSNumber)?.intValue ?? next
        snaps[tab.id] = snap
        return (snap, (out["index"] as? NSNumber)?.intValue ?? 0)
    }

    private func about(_ tab: Tab, _ snap: Int, _ index: Int) async throws -> ClaudeElement {
        let out = try await page(tab, PageScripts.about(key: Self.key, snap: snap, index: index))
        func said(_ key: String) -> String { out[key] as? String ?? "" }
        return ClaudeElement(name: said("name"), words: said("words"), role: said("role"), tag: said("tag"), type: said("type"),
                             secret: out["secret"] as? Bool ?? true, file: out["file"] as? Bool ?? true,
                             submits: out["submits"] as? Bool ?? true, search: out["search"] as? Bool ?? false,
                             fields: (out["fields"] as? [[String]] ?? []).filter { $0.count == 2 }.map { .init(name: $0[0], value: $0[1]) })
    }

    private func page(_ tab: Tab, _ script: String) async throws -> [String: Any] {
        guard let web = tab.built else { throw No("That tab is closed") }
        let said: String? = await withCheckedContinuation { done in
            web.evaluateJavaScript(script, in: nil, in: Web.world) { done.resume(returning: (try? $0.get()) as? String) }
        }
        guard let out = said.flatMap({ try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }) else { throw No("The page didn\u{2019}t answer. Look again.") }
        if out["error"] != nil { throw No((out["message"] as? String ?? "It didn\u{2019}t work") + ". Look again if the page has changed.") }
        return out
    }

    /// Until the page has stopped moving, and no longer than it must be.
    private func settle(_ tab: Tab, going: Bool = false) async {
        try? await Task.sleep(for: .milliseconds(going ? 400 : 200))
        for _ in 0..<100 where tab.loading { try? await Task.sleep(for: .milliseconds(100)) }
        guard let web = tab.built else { return }
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            var once = false
            let go = { if !once { once = true; done.resume() } }
            web.callAsyncJavaScript(PageScripts.quiet, arguments: ["quiet": 250, "cap": 2000], in: nil, in: Web.world) { _ in go() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { go() }
        }
    }

    private static func site(_ tab: Tab) -> String { tab.pageAddress?.host().map { $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0 } ?? "the page" }

    nonisolated static func short(_ text: String, _ most: Int = 60) -> String {
        let flat = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return flat.count > most ? flat.prefix(most - 1) + "\u{2026}" : flat
    }
}

extension PageScripts {
    /// Shared by the two below: boxes a page made clickable without saying
    /// so, told by the hand the pointer turns into over them.
    private static let handHelpers = #"""
    function pointed(el) {
      if (!el.parentElement || getComputedStyle(el).cursor !== 'pointer') return false;
      return getComputedStyle(el.parentElement).cursor !== 'pointer';
    }
    function own(el) { return squash(el.innerText) || squash(el.getAttribute('aria-label') || el.getAttribute('title') || ((el.querySelector('img[alt]') || {}).alt)); }

    """#

    /// Clickable boxes that are no button or link, added to the read `snap`,
    /// and the words in view.
    static func clickable(key: String, snap: Int, want: String) -> String {
        call(handHelpers + #"""
        (function (key, snap, want) {
          var kept = globalThis[key], out = [], seen = 0, w = squash(want).toLowerCase();
          if (!kept || kept.snap !== snap || !document.body) return JSON.stringify({ found: [] });
          var all = document.body ? document.body.querySelectorAll('div,span,li,p,img,svg,label,td') : [];
          for (var i = 0; i < all.length && seen++ < 15000 && out.length < 40; i++) {
            var el = all[i];
            if (!pointed(el) || el.closest('a[href],button,[role=button],[role=link]') || !visible(el)) continue;
            var n = own(el);
            if (!n || (w && n.toLowerCase().indexOf(w) < 0)) continue;
            var r = el.getBoundingClientRect();
            kept.els.push(el);
            out.push({ e: kept.els.length - 1, name: n.slice(0, 80), where: r.bottom < 0 ? ' ↑' : r.top > innerHeight ? ' ↓' : '' });
          }
          var words = '', line = null, count = 0;
          if (!w) {
            var walk = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT), text;
            while ((text = walk.nextNode()) && words.length < 3500 && count++ < 20000) {
              var t = text.data.replace(/\s+/g, ' ').trim(), p = text.parentElement;
              if (!t || !p || /^(SCRIPT|STYLE|NOSCRIPT|TEXTAREA|OPTION)$/.test(p.tagName)) continue;
              var range = document.createRange(); range.selectNodeContents(text);
              var b = range.getBoundingClientRect();
              if (!b.width || b.bottom <= 0 || b.top >= innerHeight || b.right <= 0 || b.left >= innerWidth || !visible(p)) continue;
              words += (line === null ? '' : Math.abs(b.top - line) < 4 ? ' ' : '\n') + t;
              line = b.top;
            }
          }
          return JSON.stringify({ found: out, words: words });
        })
        """#, [key, snap, want])
    }

    /// One element by the words on it: a control that says them, or else the
    /// clickable box around them, or the words themselves.
    static func worded(key: String, snap: Int, next: Int, want: String) -> String {
        call(handHelpers + #"""
        (function (key, snap, next, want) {
          var w = squash(want).toLowerCase(), exact = [], part = [], loose = [];
          candidates().forEach(function (c) {
            var r = wanted(c);
            if (!r || r === 'heading' || !visible(c)) return;
            var n = name(c).toLowerCase();
            if (n === w) exact.push(c); else if (w.length > 2 && n.indexOf(w) >= 0) part.push(c);
          });
          if (!exact.length) {
            var all = document.body.querySelectorAll('*');
            for (var i = 0; i < all.length && i < 30000; i++) {
              if (all[i].children.length > 3 || squash(all[i].textContent).toLowerCase() !== w || !visible(all[i])) continue;
              loose.push(all[i]);
            }
          }
          function shows(el) { var r = el.getBoundingClientRect(); return r.bottom > 0 && r.top < innerHeight; }
          var pool = exact.length ? exact : loose.length ? [loose.filter(shows).pop() || loose.pop()] : part;
          var el = pool.filter(shows)[0] || pool[0];
          if (!el) return JSON.stringify({ error: 'not_found', message: 'Nothing on the page says ' + JSON.stringify(want.slice(0, 80)) });
          var kept = globalThis[key];
          if (!kept || kept.snap !== snap) kept = globalThis[key] = { snap: next, els: [] };
          kept.els.push(el);
          return JSON.stringify({ snap: kept.snap, index: kept.els.length - 1 });
        })
        """#, [key, snap, next, want])
    }

    /// The element at a point of the view, in the page or an open shadow root.
    private static let hitHelper = #"""
    function hitAt(x, y) {
      var hit = document.elementFromPoint(x, y);
      while (hit && hit.shadowRoot) {
        var deeper = hit.shadowRoot.elementFromPoint(x, y);
        if (!deeper || deeper === hit) break;
        hit = deeper;
      }
      return hit;
    }

    """#

    static func under(key: String, snap: Int, next: Int, x: Double, y: Double, scroll: [Double]) -> String {
        call(hitHelper + #"""
        (function (key, snap, next, x, y, was) {
          if (scrollX !== was[0] || scrollY !== was[1]) return JSON.stringify({ error: 'moved', message: 'The page has scrolled since that picture: take another' });
          var hit = hitAt(x, y);
          if (!hit) return JSON.stringify({ error: 'nothing', message: 'Nothing is there' });
          var el = hit.closest('button,a[href],input,select,textarea,label,[role=button],[role=link]') || hit;
          var kept = globalThis[key];
          if (!kept || kept.snap !== snap) kept = globalThis[key] = { snap: next, els: [] };
          kept.els.push(el);
          return JSON.stringify({ snap: kept.snap, index: kept.els.length - 1 });
        })
        """#, [key, snap, next, x, y, scroll])
    }

    /// Whether the element is still what is at that point.
    static func still(key: String, snap: Int, index: Int, x: Double, y: Double) -> String {
        call(hitHelper + #"""
        (function (key, snap, i, x, y) {
          var kept = globalThis[key], el = kept && kept.snap === snap && kept.els[i], hit = hitAt(x, y);
          if (!el || !hit || !(hit === el || el.contains(hit))) return JSON.stringify({ error: 'moved', message: 'The page moved before the click, so nothing was clicked' });
          if (el.tagName === 'LABEL' && el.control && /^file$/i.test(el.control.type || '')) return JSON.stringify({ error: 'file', message: 'Choosing files is left to the person' });
          return JSON.stringify({ ok: true, at: [x, y] });
        })
        """#, [key, snap, index, x, y])
    }

    /// Before a picture: every secret field and every frame made invisible
    /// (kept under `key` for `unveil`), and where they are, with any card
    /// number in the words, to be painted over. An element that draws
    /// something but has no inside to read can hide a closed shadow root:
    /// a custom one always goes, a plain one only on a page that takes
    /// secrets, or photos and spacers would all be black.
    static func veil(key: String) -> String {
        call(#"""
        (function (key) {
          var out = [], maybe = [], roots = [document], boxes = [], pays = /checkout|payment|billing|\bpay\b|card/i.test(location.href);
          function box(r) { if (r.width && r.height && r.bottom > 0 && r.top < innerHeight) boxes.push([r.left - 2, r.top - 2, r.width + 4, r.height + 4]); }
          function luhn(s) {
            for (var d = s.replace(/\D/g, ''), sum = 0, i = 0; i < d.length; i++) { var n = +d[d.length - 1 - i]; if (i % 2 && (n *= 2) > 9) n -= 9; sum += n; }
            return sum % 10 === 0;
          }
          while (roots.length) {
            var root = roots.shift(), all = root.querySelectorAll('*');
            for (var i = 0; i < all.length; i++) {
              var el = all[i], t = el.tagName;
              if (el.shadowRoot) roots.push(el.shadowRoot);
              if (/^(IFRAME|FRAME|EMBED|OBJECT|PORTAL|FENCEDFRAME)$/.test(t)) { out.push(el); continue; }
              if (t === 'INPUT' || t === 'TEXTAREA') { if (secret(el)) { out.push(el); pays = true; } continue; }
              if (el.shadowRoot || el.children.length || (el.textContent || '').trim()) continue;
              if (t.indexOf('-') > 0) out.push(el);
              else if (/^(ARTICLE|ASIDE|DIV|MAIN|P|SECTION|SPAN)$/.test(t)) maybe.push(el);
            }
            var walk = document.createTreeWalker(root === document ? document.body || document : root, NodeFilter.SHOW_TEXT), text;
            while ((text = walk.nextNode())) {
              for (var re = /\d(?:[ -]?\d){12,18}/g, m; text.data.length > 12 && (m = re.exec(text.data));) {
                if (!luhn(m[0])) continue;
                var range = document.createRange();
                range.setStart(text, m.index); range.setEnd(text, m.index + m[0].length);
                Array.prototype.forEach.call(range.getClientRects(), box);
              }
            }
          }
          if (pays) maybe.forEach(function (el) { var r = el.getBoundingClientRect(); if (r.width && r.height && r.width <= 800 && r.height <= 300) out.push(el); });
          globalThis[key] = out.map(function (el) {
            box(el.getBoundingClientRect());
            var was = [el, el.style.getPropertyValue('opacity'), el.style.getPropertyPriority('opacity')];
            el.style.setProperty('opacity', '0', 'important');
            return was;
          });
          return JSON.stringify({ boxes: boxes, width: innerWidth, height: innerHeight, x: scrollX, y: scrollY });
        })
        """#, [key])
    }

    static func unveil(key: String) -> String {
        call(#"""
        (function (key) {
          (globalThis[key] || []).forEach(function (k) {
            if (k[1]) k[0].style.setProperty('opacity', k[1], k[2]); else k[0].style.removeProperty('opacity');
          });
          globalThis[key] = null;
          return JSON.stringify({ x: scrollX, y: scrollY });
        })
        """#, [key])
    }

    /// What one element is, for Search to decide whether to ask first. Both
    /// what it is called and what it shows: a label can say otherwise.
    static func about(key: String, snap: Int, index: Int) -> String {
        call(#"""
        (function (key, snap, i) {
          var kept = globalThis[key], el = kept && kept.snap === snap && kept.els[i];
          if (!el || !el.isConnected) return JSON.stringify({ error: 'stale', message: 'That element is no longer there' });
          // Words inside a button are the button.
          var press = el.closest('button,a[href],input,select,textarea,[role=button],[role=link]') || el;
          var t = press.tagName, type = (press.getAttribute('type') || '').toLowerCase(), form = press.form || press.closest('form');
          var typed = editable(press), submits = !!form && ((t === 'BUTTON' && (type === 'submit' || !type)) || (t === 'INPUT' && /^(submit|image)$/.test(type)));
          var boxes = form ? Array.prototype.filter.call(form.elements, function (f) { return /^(INPUT|TEXTAREA|SELECT)$/.test(f.tagName) && !/^(hidden|submit|button|reset|image)$/i.test(f.type || ''); }) : [];
          var texts = boxes.filter(editable), hush = boxes.some(secret);
          function looks(f) { return /search|^q$|query|find/i.test([f.type, f.name, f.id, f.getAttribute('role'), f.getAttribute('placeholder'), f.getAttribute('aria-label')].map(function (s) { return s || ''; }).filter(function (s) { return s.length < 80; }).join('\n').replace(/^q$/m, 'search')); }
          var search = !hush && (form ? texts.length === 1 && boxes.length <= 3 && (form.getAttribute('method') || 'get').toLowerCase() === 'get' && looks(texts[0]) : typed && press.tagName !== 'TEXTAREA' && !press.isContentEditable && looks(press));
          var fields = boxes.filter(function (f) { return secret(f) ? f.value : /^(checkbox|radio)$/i.test(f.type) ? f.checked : squash(f.value); }).slice(0, 8).map(function (f) {
            return [name(f).slice(0, 40) || f.name || 'Field', secret(f) ? '••••' : f.tagName === 'SELECT' ? squash((f.selectedOptions[0] || {}).label).slice(0, 120) : /^(checkbox|radio)$/i.test(f.type) ? 'Yes' : squash(f.value).slice(0, 160)];
          });
          return JSON.stringify({ name: name(press).slice(0, 160), words: squash([press.innerText, press.value && !typed ? press.value : '', press.getAttribute('title')].filter(Boolean).join(' ')),
            role: role(press), tag: t.toLowerCase(), type: type, secret: secret(press), file: t === 'INPUT' && type === 'file', submits: submits, search: search, fields: fields });
        })
        """#, [key, snap, index])
    }
}

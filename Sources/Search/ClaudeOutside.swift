import AppKit
import SwiftUI
import WebKit

// Claude outside its panel: its icon at the foot of the column, the marks on
// the tabs, what it does on a page as you watch, the notices in the window's
// corner while the panel is closed, and the bar beside words you select.
//
// What is drawn over a page is drawn by Search, above it: the page can't see
// it, change it or draw one of its own into the pictures Claude takes. None
// of it takes a click but the buttons that say so.

/// What a tab's row says of Claude.
enum ClaudeTabState { case reading, working, asks, opened }

@MainActor
final class ClaudeOutside: ObservableObject {
    enum Mood { case resting, working, asks, finished, trouble }
    @Published var mood = Mood.resting
    @Published var connected = Store.settings.bool(forKey: ClaudeConnecting.settled)
    /// What it is at, for its icon's name.
    @Published var doing = ""

    /// The name above its icon, and where the icon is in the window.
    @Published var tip: CGRect?
    var door = CGRect.zero

    struct Notice: Equatable {
        enum Kind { case done, trouble, asks }
        let kind: Kind, title: String, more: String
    }
    @Published private(set) var notice: Notice?
    /// The pointer is on it: it stays.
    var held = false
    private var going: Task<Void, Never>?

    private static let all = NSMapTable<Browser, ClaudeOutside>.weakToStrongObjects()
    static func of(_ browser: Browser) -> ClaudeOutside {
        if let one = all.object(forKey: browser) { return one }
        let one = ClaudeOutside()
        all.setObject(one, forKey: browser)
        return one
    }

    var name: String {
        if !connected { return "Connect Claude" }
        return switch mood {
        case .resting: "Show Claude"
        case .working: doing.isEmpty ? "Thinking" : doing
        case .asks: doing.isEmpty ? "Claude has a question" : doing
        case .finished: "Claude has finished"
        case .trouble: "Claude couldn\u{2019}t finish"
        }
    }

    /// In the window's corner; a question stays until it is answered.
    func say(_ notice: Notice?) {
        going?.cancel()
        self.notice = notice
        guard let notice, notice.kind != .asks else { return }
        going = Task { [weak self] in
            var left = 8.0
            while left > 0 {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
                if self?.held != true { left -= 0.5 }
            }
            self?.notice = nil
        }
    }

    /// An answer in a title and a line: its first sentence, when that is
    /// short enough, and what comes after.
    nonisolated static func told(_ answer: String, chat: String) -> (title: String, more: String) {
        let plain = ClaudeHands.short(answer, 300)
        guard let end = plain.range(of: #"[.!?](?=\s|$)"#, options: .regularExpression) else {
            return plain.count <= 60 && !plain.isEmpty ? (plain, "") : (chat, plain)
        }
        let first = String(plain[..<end.lowerBound]) + (plain[end] == "." ? "" : String(plain[end]))
        guard first.count <= 60 else { return (chat, plain) }
        return (first, plain[end.upperBound...].trimmingCharacters(in: .whitespaces))
    }
}

// MARK: on the page

/// What Claude does on a page, for drawing over it. Places are in the page's
/// own view, in points from its top left.
@MainActor
final class ClaudeMarks: ObservableObject {
    enum Phase { case off, reading, acting, asks, paused, done }
    struct Pointer: Equatable { var at: CGPoint, label: String }
    struct Field: Equatable { var box: CGRect, corner: CGFloat }
    /// A list as it is chosen from.
    struct Choices: Equatable { var names: [String], chosen: Int, ground: NSColor, ink: NSColor }
    struct Press: Equatable { let id = UUID(); let at: CGPoint }
    struct Selected: Equatable { let tab: Tab.ID, text: String, box: CGRect }

    @Published private(set) var tab: Tab.ID?
    @Published private(set) var phase = Phase.off
    /// Where the page's view is in the window.
    @Published private(set) var frame = CGRect.zero
    @Published private(set) var pointer: Pointer?
    @Published private(set) var field: Field?
    @Published private(set) var choices: Choices?
    @Published private(set) var ring: Field?
    @Published private(set) var press: Press?
    /// The line being read, as it goes down the page.
    @Published private(set) var line: CGRect?
    @Published private(set) var ticks: [CGPoint] = []
    @Published private(set) var selected: Selected?
    /// Where the bar beside the selected words is, in the window.
    var bar = CGRect.zero

    private weak var browser: Browser?
    private var follows: Task<Void, Never>?
    private var reads: Task<Void, Never>?
    private var asked: (snap: Int, index: Int)?
    private static let key = "__searchClaude"

    private static let all = NSMapTable<Browser, ClaudeMarks>.weakToStrongObjects()
    static func of(_ browser: Browser) -> ClaudeMarks {
        if let one = all.object(forKey: browser) { return one }
        let one = ClaudeMarks()
        one.browser = browser
        all.setObject(one, forKey: browser)
        ClaudeWatch.start()
        return one
    }

    private var page: Tab? { browser?.tabs.first { $0.id == tab } }
    private var web: WKWebView? { page?.built }
    var resting: Bool { phase == .off || phase == .done }
    /// Whether there is anyone to show it to.
    var inFront: Bool { tab != nil && tab == browser?.activeID && web?.window != nil }

    /// Looking at a tab, or, once it has done something in this answer, at work.
    func at(_ id: Tab.ID?, acting: Bool) {
        guard let id else { return }
        if tab != id { clear(); tab = id }
        if acting { phase = .acting } else if phase != .acting { phase = .reading }
        ticks = []
        select(nil)
        follow()
    }

    func waits(_ on: (snap: Int, index: Int)?) {
        asked = on
        if on == nil { ring = nil }
    }

    func asking(_ on: Bool, acted: Bool) {
        guard tab != nil, phase != .paused else { return }
        phase = on ? .asks : acted ? .acting : .reading
        if on { withAnimation(Motion.quick) { pointer = nil; field = nil; choices = nil } } else { waits(nil) }
    }

    func pause(_ on: Bool) {
        guard tab != nil else { return }
        withAnimation(Motion.timed(.easeInOut(duration: 0.25))) {
            phase = on ? .paused : .acting
            pointer = nil; field = nil; choices = nil; line = nil
        }
    }

    /// Done: what it filled in is ticked for a moment.
    func finish(ticked: Bool) {
        guard tab != nil else { return }
        reads?.cancel()
        let acted = phase == .acting
        withAnimation(Motion.timed(.easeOut(duration: 0.4))) {
            phase = .done
            pointer = nil; field = nil; choices = nil; ring = nil; line = nil
        }
        asked = nil
        Task { [weak self] in
            guard let self, let mine = self.tab else { return }
            if acted, ticked, self.inFront, let boxes = await self.run(PageScripts.claudeFilled(key: Self.key))?["ticks"] as? [[Any]] {
                guard self.phase == .done, self.tab == mine else { return }
                withAnimation(Motion.settle) { self.ticks = boxes.compactMap(self.point) }
                try? await Task.sleep(for: .seconds(2.6))
            } else {
                try? await Task.sleep(for: .seconds(0.5))
            }
            guard self.phase == .done, self.tab == mine else { return }
            withAnimation(Motion.timed(.easeOut(duration: 0.6))) { self.clear() }
        }
    }

    private func clear() {
        follows?.cancel(); follows = nil
        reads?.cancel()
        tab = nil; phase = .off
        pointer = nil; field = nil; choices = nil; ring = nil; line = nil; ticks = []; asked = nil
    }

    // MARK: what it does

    /// The pointer to an element, and there before anything is done to it.
    /// Only for show: whatever goes wrong, what follows goes ahead.
    func point(_ snap: Int, _ index: Int, at place: [Double]?, label: String, field shows: Bool, choosing: String? = nil) async {
        readNoMore()
        guard inFront, let out = await run(PageScripts.claudeSpot(key: Self.key, snap: snap, index: index, scroll: place == nil)),
              let box = (out["box"] as? [Any]).flatMap(rect) else { return }
        measure()
        let corner = CGFloat((out["corner"] as? NSNumber)?.doubleValue ?? 0) * scale
        let at = place.flatMap { point($0) } ?? (shows ? CGPoint(x: min(box.minX + box.width * 0.55, box.maxX - 12), y: box.midY - 4) : CGPoint(x: box.midX, y: box.midY))
        await go(to: at, label: label)
        guard shows else { return withAnimation(Motion.quick) { field = nil } }
        withAnimation(Motion.quick) { field = Field(box: box, corner: corner) }
        guard let choosing, let names = out["options"] as? [String], !names.isEmpty else { return }
        let want = choosing.lowercased().trimmingCharacters(in: .whitespaces)
        guard let chosen = names.firstIndex(where: { $0.lowercased() == want }) ?? names.firstIndex(where: { $0.lowercased().contains(want) }) else { return }
        // A long list, where the one chosen is.
        let from = max(0, min(chosen - 3, names.count - 7)), shown = Array(names[from..<min(names.count, from + 7)])
        let ground = (out["ground"] as? String).flatMap(Self.colour) ?? .white, ink = (out["ink"] as? String).flatMap(Self.colour) ?? .black
        withAnimation(Motion.quick) { choices = Choices(names: shown, chosen: chosen - from, ground: ground, ink: ink) }
        await go(to: CGPoint(x: box.minX + box.width * 0.42, y: Self.row(chosen - from, under: box).midY - 4), label: label)
        try? await Task.sleep(for: .milliseconds(450))
        withAnimation(Motion.quick) { choices = nil }
    }

    /// A row of the list under its field, as it is drawn.
    static func row(_ i: Int, under box: CGRect) -> CGRect {
        CGRect(x: box.minX + 5, y: box.maxY + 8 + 5 + CGFloat(i) * 30, width: box.width - 10, height: 30)
    }

    private func go(to at: CGPoint, label: String) async {
        if pointer == nil {
            pointer = Pointer(at: CGPoint(x: at.x + 46, y: at.y + 38), label: label)
            await Task.yield()
        }
        withAnimation(Motion.timed(.easeInOut(duration: 0.34))) { pointer = Pointer(at: at, label: label) }
        try? await Task.sleep(for: .milliseconds(Motion.reduced ? 120 : 380))
    }

    func pressed(_ at: [Double]) {
        guard inFront, let at = point(at) else { return }
        press = Press(at: at)
        // What is under it is seen as it is pressed.
        withAnimation(Motion.quick) { pointer?.label = "" }
    }

    func scrolls(_ to: String) async {
        readNoMore()
        guard inFront else { return }
        measure()
        withAnimation(Motion.quick) { field = nil }
        await go(to: CGPoint(x: frame.width / 2, y: frame.height / 2), label: ["up": "Scrolling up", "top": "Scrolling to the top", "bottom": "Scrolling to the end"][to] ?? "Scrolling down")
    }

    /// What it reads lights up, a line at a time, down what is in view.
    func reading(_ find: String? = nil) {
        reads?.cancel()
        guard inFront, !Motion.reduced else { return }
        reads = Task { [weak self] in
            guard let self, let out = await self.run(PageScripts.claudeLines(find: find ?? "")), let lines = out["lines"] as? [[Any]] else { return }
            self.measure()
            for box in lines.compactMap(self.rect) {
                guard !Task.isCancelled, self.phase == .reading || self.phase == .acting else { break }
                withAnimation(Motion.timed(.easeInOut(duration: 0.16))) { self.line = box }
                try? await Task.sleep(for: .milliseconds(find == nil ? 170 : 420))
            }
            guard !Task.isCancelled else { return }
            withAnimation(Motion.timed(.easeOut(duration: 0.3))) { self.line = nil }
        }
    }

    /// On to doing something: the page may move under the line.
    private func readNoMore() {
        reads?.cancel()
        line = nil
    }

    // MARK: words selected

    func select(_ words: Selected?) {
        guard selected != words else { return }
        withAnimation(Motion.timed(.easeOut(duration: 0.12))) { selected = words }
        if words != nil { measure() }
    }

    /// After a press ended on the page in front: what it selected, if it did.
    func looksAtSelection(_ tab: Tab) {
        guard resting, let web = tab.built, tab.isWeb, !tab.shy else { return select(nil) }
        web.evaluateJavaScript(PageScripts.claudeSelected(), in: nil, in: Web.world) { [weak self, weak tab, weak web] said in
            guard let self, let tab, let web, self.browser?.activeID == tab.id, self.resting,
                  let out = ((try? said.get()) as? String).flatMap({ try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }),
                  let text = out["text"] as? String, let box = (out["box"] as? [Any])?.compactMap({ ($0 as? NSNumber)?.doubleValue }), box.count == 4 else {
                self?.select(nil)
                return
            }
            let k = Double(web.pageZoom)
            self.select(Selected(tab: tab.id, text: text, box: CGRect(x: box[0] * k, y: box[1] * k, width: box[2] * k, height: box[3] * k)))
        }
    }

    // MARK: where things are

    /// The page moved under them: what points at it goes.
    func moved() {
        select(nil)
        guard phase == .acting || phase == .asks || phase == .reading else { return }
        line = nil
        withAnimation(Motion.quick) { field = nil; pointer = nil; ring = nil }
    }

    private var scale: CGFloat { web.map { $0.pageZoom } ?? 1 }

    private func rect(_ box: [Any]) -> CGRect? {
        let b = box.compactMap { ($0 as? NSNumber)?.doubleValue }
        guard b.count == 4 else { return nil }
        return CGRect(x: b[0] * scale, y: b[1] * scale, width: b[2] * scale, height: b[3] * scale)
    }

    private func point(_ at: [Any]) -> CGPoint? {
        let p = at.compactMap { ($0 as? NSNumber)?.doubleValue }
        return p.count == 2 ? CGPoint(x: p[0] * scale, y: p[1] * scale) : nil
    }

    static func place(of web: WKWebView?) -> CGRect? {
        guard let web, let content = web.window?.contentView else { return nil }
        let at = content.convert(web.bounds, from: web)
        return content.isFlipped ? at : CGRect(x: at.minX, y: content.bounds.height - at.maxY, width: at.width, height: at.height)
    }

    private func measure() {
        let shown = selected.map { words in browser?.tabs.first { $0.id == words.tab } } ?? page
        if let now = Self.place(of: shown?.built), now != frame { frame = now }
    }

    private func follow() {
        measure()
        guard follows == nil else { return }
        follows = Task { [weak self] in
            var last: Field?
            while !Task.isCancelled {
                guard let self else { return }
                self.measure()
                if self.page?.loading == true { self.field = nil; self.line = nil }
                if let asked = self.asked, self.phase == .asks, self.inFront {
                    let out = await self.run(PageScripts.claudeSpot(key: Self.key, snap: asked.snap, index: asked.index, scroll: false))
                    let now = (out?["box"] as? [Any]).flatMap(self.rect).map { Field(box: $0, corner: CGFloat((out?["corner"] as? NSNumber)?.doubleValue ?? 0) * self.scale) }
                    // Drawn once it has stopped moving.
                    let still = now != nil && now == last && self.asked != nil ? now : nil
                    if self.ring != still { withAnimation(Motion.quick) { self.ring = still } }
                    last = now
                }
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    private func run(_ script: String) async -> [String: Any]? {
        guard let web else { return nil }
        let said: String? = await withCheckedContinuation { done in
            var once = false
            let go = { (text: String?) in if !once { once = true; done.resume(returning: text) } }
            web.evaluateJavaScript(script, in: nil, in: Web.world) { go((try? $0.get()) as? String) }
            // A busy page holds up only what is for show.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { go(nil) }
        }
        return said.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
    }

    /// A page's "rgb(1, 2, 3)"; nil for one that can be seen through.
    static func colour(_ css: String) -> NSColor? {
        let n = css.split { !"0123456789.".contains($0) }.compactMap { Double($0) }
        guard n.count == 3 || n.count == 4 && n[3] > 0.9 else { return nil }
        return NSColor(srgbRed: n[0] / 255, green: n[1] / 255, blue: n[2] / 255, alpha: 1)
    }
}

extension PageScripts {
    /// An element's place on the page, its corners, and a list's options.
    static func claudeSpot(key: String, snap: Int, index: Int, scroll: Bool) -> String {
        call(#"""
        (function (key, snap, i, move) {
          var kept = globalThis[key], el = kept && kept.snap === snap && kept.els[i];
          if (!el || !el.isConnected) return JSON.stringify({});
          el = el.closest('button,a[href],input,select,textarea,[role=button],[role=link]') || el;
          if (move) el.scrollIntoView({ block: 'center', inline: 'center' });
          var r = el.getBoundingClientRect(), s = getComputedStyle(el), out = { box: [r.left, r.top, r.width, r.height], corner: Math.min(parseFloat(s.borderTopLeftRadius) || 0, r.height / 2) };
          if (!r.width || !r.height || r.bottom < 0 || r.top > innerHeight) return JSON.stringify({});
          if (el.tagName === 'SELECT') {
            out.options = Array.prototype.slice.call(el.options, 0, 300).map(function (o) { return squash(o.label).slice(0, 80); });
            out.ground = s.backgroundColor; out.ink = s.color;
          }
          return JSON.stringify(out);
        })
        """#, [key, snap, index, scroll])
    }

    /// Kept, to be ticked when the answer is done.
    static func claudeKeep(key: String, snap: Int, index: Int) -> String {
        call(#"""
        (function (key, snap, i) {
          var kept = globalThis[key], el = kept && kept.snap === snap && kept.els[i], all = globalThis[key + 'Filled'] = globalThis[key + 'Filled'] || [];
          if (el && all.indexOf(el) < 0) all.push(el);
          return JSON.stringify({});
        })
        """#, [key, snap, index])
    }

    /// Where the ticks go, on the fields in view that still have something in them.
    static func claudeFilled(key: String) -> String {
        call(#"""
        (function (key) {
          var all = globalThis[key + 'Filled'] || [];
          globalThis[key + 'Filled'] = [];
          return JSON.stringify({ ticks: all.filter(function (el) { return el.isConnected && visible(el) && (el.value === undefined || el.value); }).map(function (el) {
            var r = el.getBoundingClientRect();
            return [r.right - (el.tagName === 'SELECT' ? 38 : 18), el.tagName === 'TEXTAREA' ? r.top + 17 : r.top + r.height / 2];
          }).filter(function (p) { return p[1] > 0 && p[1] < innerHeight; }) });
        })
        """#, [key])
    }

    /// The lines of words in view, or the places that say `find`.
    static func claudeLines(find: String) -> String {
        call(#"""
        (function (find) {
          var root = document.querySelector('main,article,[role=main]') || document.body, walk = document.createTreeWalker(root, NodeFilter.SHOW_TEXT), out = [], n, seen = 0;
          var want = squash(find).toLowerCase(), t0 = performance.now();
          while ((n = walk.nextNode()) && ++seen < 6000 && out.length < 40 && performance.now() - t0 < 60) {
            var words = n.nodeValue, at = want ? words.toLowerCase().indexOf(want) : 0;
            if (at < 0 || squash(words).length < (want ? 1 : 12) || !n.parentElement || !visible(n.parentElement) || n.parentElement.closest('button,select,textarea,[role=button]')) continue;
            var range = document.createRange();
            if (want) { range.setStart(n, at); range.setEnd(n, at + want.length); } else range.selectNodeContents(n);
            var boxes = range.getClientRects();
            for (var i = 0; i < boxes.length && i < 6; i++) {
              var r = boxes[i];
              if (r.width < (want ? 4 : 60) || r.height < 8 || r.height > 60 || r.top < 4 || r.bottom > innerHeight - 4 || r.left < 0 || r.right > innerWidth) continue;
              out.push([r.left - 4, r.top - 1, r.width + 8, r.height + 2]);
            }
          }
          out.sort(function (a, b) { return a[1] - b[1] || a[0] - b[0]; });
          var most = want ? 3 : 8, step = Math.max(1, Math.floor(out.length / most));
          return JSON.stringify({ lines: out.filter(function (_, i) { return i % step === 0; }).slice(0, most) });
        })
        """#, [find])
    }

    /// The words you selected, unless they are in a field.
    static func claudeSelected() -> String {
        call(#"""
        (function () {
          var s = getSelection(), a = document.activeElement;
          if (!s || !s.rangeCount || s.isCollapsed || (a && (/^(INPUT|TEXTAREA)$/.test(a.tagName) || a.isContentEditable))) return JSON.stringify({});
          var text = s.toString().trim();
          if (text.length < 2) return JSON.stringify({});
          var boxes = Array.prototype.filter.call(s.getRangeAt(0).getClientRects(), function (r) { return r.width > 1 && r.height > 1 && r.bottom > 0 && r.top < innerHeight; });
          if (!boxes.length) return JSON.stringify({});
          var l = Infinity, t = Infinity, b = -Infinity, r = -Infinity;
          boxes.forEach(function (x) { if (x.top < t) t = x.top; if (x.bottom > b) b = x.bottom; });
          boxes.forEach(function (x) { if (x.top < t + 8) { l = Math.min(l, x.left); r = Math.max(r, x.right); } });
          return JSON.stringify({ text: text.slice(0, 6000), box: [l, t, r - l, b - t] });
        })
        """#, [])
    }
}

/// Your own hand on a page: Claude's presses go straight to the page and
/// never come this way.
@MainActor
enum ClaudeWatch {
    private static var monitor: Any?
    static let selectsKey = "claude.selects"
    static var selects: Bool { Store.settings.object(forKey: selectsKey) as? Bool ?? true }

    static func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .keyDown, .scrollWheel]) { event in
            MainActor.assumeIsolated { heard(event) }
            return event
        }
    }

    private static func heard(_ event: NSEvent) {
        guard let window = event.window, let browser = Browsers.all.first(where: { $0.window === window }) else { return }
        let marks = ClaudeMarks.of(browser)
        guard let tab = browser.active, let web = tab.built, web.window === window else { return marks.select(nil) }
        let on: Bool
        if event.type == .keyDown {
            on = (window.firstResponder as? NSView)?.isDescendant(of: web) == true
        } else {
            let at = window.contentView?.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow
            on = window.contentView?.hitTest(at)?.isDescendant(of: web) == true
        }
        switch event.type {
        case .leftMouseDown:
            let place = CGPoint(x: event.locationInWindow.x, y: (window.contentView?.bounds.height ?? 0) - event.locationInWindow.y)
            if marks.selected != nil, !marks.bar.contains(place) { marks.select(nil) }
            if on { ClaudeTalk.of(browser).tookOver(tab.id) }
        case .leftMouseUp:
            guard on, selects, ClaudeOutside.of(browser).connected, marks.resting else { return }
            // Once the page has heard it too.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { marks.looksAtSelection(tab) }
        case .keyDown:
            guard on else { return }
            marks.select(nil)
            // Typed into the page: not a shortcut, nor Escape.
            if event.modifierFlags.intersection([.command, .control]).isEmpty, event.keyCode != 53 { ClaudeTalk.of(browser).tookOver(tab.id) }
        case .scrollWheel:
            if on { marks.moved() }
        default: break
        }
    }
}

/// All of it, over the page's card.
struct ClaudeOnPage: View {
    @ObservedObject var browser: Browser
    @ObservedObject var marks: ClaudeMarks
    let corner: CGFloat

    private static let label = Color(red: 0.659, green: 0.286, blue: 0.169)
    static let amber = Color(red: 1, green: 0.702, blue: 0.251)

    var body: some View {
        GeometryReader { geo in
            let stage = geo.frame(in: .global)
            // Beside another page, on its own half; else the whole card.
            let own = marks.frame.offsetBy(dx: -stage.minX, dy: -stage.minY)
            let card = abs(own.width - stage.width) < 6 ? CGRect(origin: .zero, size: stage.size) : own
            ZStack(alignment: .topLeading) {
                if marks.tab != nil, marks.tab == browser.activeID {
                    drawn.offset(x: own.minX, y: own.minY).allowsHitTesting(false)
                    if marks.phase == .acting {
                        RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(ClaudeMark.colour, lineWidth: 3)
                            .frame(width: card.width, height: card.height).offset(x: card.minX, y: card.minY)
                            .allowsHitTesting(false).transition(.opacity)
                    }
                    if marks.phase == .acting || marks.phase == .paused {
                        bar.frame(width: card.width, height: card.height, alignment: .bottom).offset(x: card.minX, y: card.minY)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                if let words = marks.selected, words.tab == browser.activeID, marks.resting {
                    ClaudeWordsBar(browser: browser, marks: marks, words: words)
                        .offset(x: min(max(8, own.minX + words.box.minX), max(8, stage.width - 240)), y: under(words.box, own))
                        .transition(.opacity)
                }
            }
            .frame(width: stage.width, height: stage.height, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        }
        .animation(Motion.timed(.easeInOut(duration: 0.3)), value: marks.phase)
    }

    /// Above the words; under them where there is no room.
    private func under(_ box: CGRect, _ own: CGRect) -> CGFloat {
        let above = own.minY + box.minY - 42
        return above >= 6 ? above : min(own.minY + box.maxY + 8, own.maxY - 42)
    }

    private var drawn: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 0, height: 0)
            if let line = marks.line {
                RoundedRectangle(cornerRadius: 4, style: .continuous).fill(ClaudeMark.colour.opacity(0.26))
                    .at(line).transition(.opacity)
            }
            if let field = marks.field {
                RoundedRectangle(cornerRadius: max(field.corner, 4), style: .continuous).strokeBorder(ClaudeMark.colour, lineWidth: 2)
                    .at(field.box).transition(.opacity)
                if let choices = marks.choices { list(choices, under: field.box).transition(.opacity) }
            }
            if let ring = marks.ring {
                RoundedRectangle(cornerRadius: ring.corner + 6, style: .continuous).strokeBorder(Self.amber, lineWidth: 2)
                    .at(ring.box.insetBy(dx: -6, dy: -6)).transition(.opacity)
            }
            if let press = marks.press { ClaudePress().position(press.at).id(press.id) }
            ForEach(Array(marks.ticks.enumerated()), id: \.offset) { _, at in
                Image(systemName: "checkmark.circle.fill").font(.system(size: 14, weight: .semibold))
                    .symbolRenderingMode(.palette).foregroundStyle(.white, Color(red: 0.184, green: 0.435, blue: 0.451))
                    .position(at).transition(.scale(scale: 0.6).combined(with: .opacity))
            }
            if let pointer = marks.pointer {
                HStack(alignment: .top, spacing: 7) {
                    ClaudeArrow().fill(ClaudeMark.colour)
                        .overlay(ClaudeArrow().stroke(.white, style: StrokeStyle(lineWidth: 1.6, lineJoin: .round)))
                        .overlay(ClaudeArrow().fill(ClaudeMark.colour))
                        .frame(width: 13, height: 17.5)
                    if !pointer.label.isEmpty {
                        Text(pointer.label).font(.system(size: 12, weight: .medium)).foregroundStyle(.white)
                            .padding(.horizontal, 9).frame(height: 22).background(Capsule().fill(Self.label))
                            .contentTransition(.identity).transition(.opacity)
                    }
                }
                .shadow(color: .black.opacity(0.16), radius: 3, y: 1)
                .fixedSize().offset(x: pointer.at.x, y: pointer.at.y).transition(.opacity)
            }
        }
    }

    private func list(_ choices: ClaudeMarks.Choices, under box: CGRect) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(choices.names.enumerated()), id: \.offset) { i, name in
                Text(name).font(.system(size: 13)).lineLimit(1).foregroundStyle(Color(nsColor: choices.ink))
                    .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 30, maxHeight: 30, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(ClaudeMark.colour.opacity(i == choices.chosen ? 0.28 : 0)))
            }
        }
        .padding(5)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(nsColor: choices.ground)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color(nsColor: choices.ink).opacity(0.16)))
        .shadow(color: .black.opacity(0.14), radius: 8, y: 3)
        .frame(width: box.width).offset(x: box.minX, y: box.maxY + 8)
    }

    private var bar: some View {
        let paused = marks.phase == .paused
        return HStack(spacing: 8) {
            if paused {
                Image(systemName: "pause.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.muted).frame(width: 14)
            } else {
                ClaudeTurning(size: 14)
            }
            Text(paused ? "Paused, you\u{2019}re in control" : "Claude is working here").font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.ink)
            Button { paused ? ClaudeTalk.of(browser).carryOn() : ClaudeTalk.of(browser).stop() } label: {
                Text(paused ? "Carry On" : "Stop").font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.ink)
                    .padding(.horizontal, 10).frame(height: 22).background(Capsule().fill(Palette.ink.opacity(0.16))).contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 12).padding(.trailing, 7).frame(height: 36)
        .modifier(ClaudeFloats(corner: 18))
        .fixedSize().padding(.bottom, 16)
        .accessibilityElement(children: .contain)
    }
}

private extension Shape {
    func at(_ box: CGRect) -> some View { frame(width: box.width, height: box.height).offset(x: box.minX, y: box.minY) }
}
private extension View {
    func at(_ box: CGRect) -> some View { frame(width: max(0, box.width), height: max(0, box.height)).offset(x: box.minX, y: box.minY) }
}

/// The ground of what floats over a page.
private struct ClaudeFloats: ViewModifier {
    let corner: CGFloat
    static let ground = Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(white: 0.22, alpha: 1) : .white })
    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: corner, style: .continuous).fill(Self.ground))
            .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(Palette.boxEdge))
            .shadow(color: .black.opacity(0.3), radius: 10, y: 6)
    }
}

private struct ClaudeArrow: Shape {
    func path(in box: CGRect) -> Path {
        var path = Path()
        path.addLines([(0, 0), (0, 15), (4.2, 11.3), (7, 17.5), (10, 16.2), (7.3, 10.2), (13, 10)].map { CGPoint(x: $0.0, y: $0.1) })
        path.closeSubpath()
        return path
    }
}

/// Spreads from where it pressed, once.
private struct ClaudePress: View {
    @State private var out = false
    var body: some View {
        Circle().strokeBorder(ClaudeMark.colour, lineWidth: 2).frame(width: 34, height: 34)
            .scaleEffect(out ? 1.25 : 0.25).opacity(out ? 0 : 1)
            .onAppear { withAnimation(.easeOut(duration: 0.65)) { out = true } }
    }
}

/// Beside words selected on a page.
private struct ClaudeWordsBar: View {
    let browser: Browser
    let marks: ClaudeMarks
    let words: ClaudeMarks.Selected

    var body: some View {
        HStack(spacing: 2) {
            button("Ask Claude", mark: true) { ClaudeTalk.of(browser).about(words.text, asking: nil) }
            button("Explain") { ClaudeTalk.of(browser).about(words.text, asking: "Explain this") }
            button("Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(words.text, forType: .string)
            }
        }
        .padding(5)
        .modifier(ClaudeFloats(corner: 17))
        .fixedSize()
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { marks.bar = $0 }
    }

    private func button(_ name: String, mark: Bool = false, _ act: @escaping () -> Void) -> some View {
        ClaudeBarButton(name: name, mark: mark) { act(); marks.select(nil) }
    }
}

private struct ClaudeBarButton: View {
    let name: String, mark: Bool
    let act: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: act) {
            HStack(spacing: 6) {
                if mark { ClaudeMark(size: 14) }
                Text(name).font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.ink)
            }
            .padding(.leading, 8).padding(.trailing, mark ? 10 : 8).frame(height: 24)
            .background(Capsule().fill(Palette.ink.opacity(hovering ? 0.14 : mark ? 0.07 : 0)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).onHover { hovering = $0 }
    }
}

// MARK: in the window

/// The notice in the corner, and the name above Claude's icon.
struct ClaudeCorner: View {
    @ObservedObject var browser: Browser
    @ObservedObject var outside: ClaudeOutside
    let edge: CGFloat
    @State private var wide: CGFloat = 0

    var body: some View {
        // Read here, not only inside the reader, which can miss a change.
        let notice = outside.notice, tip = outside.tip
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Color.clear.allowsHitTesting(false)
                if let notice {
                    card(notice).frame(width: geo.size.width, height: geo.size.height, alignment: .bottomTrailing)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if let icon = tip {
                    let all = geo.frame(in: .global)
                    Text(outside.name).font(.system(size: 12)).foregroundStyle(Palette.ink).lineLimit(1)
                        .padding(.horizontal, 9).frame(height: 26)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(ClaudeFloats.ground))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Palette.boxEdge))
                        .shadow(color: .black.opacity(0.18), radius: 5, y: 2)
                        .fixedSize()
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { wide = $0 }
                        .offset(x: min(max(8, icon.midX - all.minX - wide / 2), max(8, all.width - wide - 8)), y: icon.minY - all.minY - 32)
                        .allowsHitTesting(false).accessibilityHidden(true).transition(.opacity)
                }
            }
        }
        .animation(Motion.timed(.easeOut(duration: 0.22)), value: notice)
        .animation(Motion.quick, value: tip)
    }

    private func card(_ notice: ClaudeOutside.Notice) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                ClaudeMark(size: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(notice.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.ink).lineLimit(2)
                    if !notice.more.isEmpty { Text(notice.more).font(.system(size: 12)).foregroundStyle(Palette.muted).lineLimit(2) }
                }
                Spacer(minLength: 0)
                Button { outside.say(nil) } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(Palette.muted).frame(width: 16, height: 16).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("Close").accessibilityLabel("Close")
            }
            if notice.kind == .asks {
                HStack(spacing: 8) {
                    button("Not Now", Palette.ink, Palette.ink.opacity(0.16)) { ClaudeTalk.of(browser).reply(false) }
                    button("Show Me", .white, Palette.accent) { ClaudeTalk.of(browser).showMe() }
                }
            }
        }
        .padding(13).frame(width: 300)
        .modifier(ClaudeFloats(corner: 14))
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture { ClaudeTalk.of(browser).showMe() }
        .onHover { outside.held = $0 }
        .padding(edge + 14)
        .accessibilityElement(children: .contain)
    }

    private func button(_ name: String, _ ink: Color, _ ground: Color, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(name).font(.system(size: 13, weight: .medium)).foregroundStyle(ink)
                .frame(maxWidth: .infinity).frame(height: 32).background(Capsule().fill(ground)).contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Opens and closes the panel, among the column's doors, and says what
/// Claude is at while it is closed.
struct ClaudeDoor: View {
    @ObservedObject var browser: Browser
    var body: some View { Face(browser: browser, outside: .of(browser)) }

    private struct Face: View {
        @ObservedObject var browser: Browser
        @ObservedObject var outside: ClaudeOutside
        @State private var hovering = false
        private var on: Bool { browser.sidePanelShown && browser.sidePanel == .claude }
        private var turns: Bool { !on && outside.mood == .working }
        private var dot: Color? {
            guard !on else { return nil }
            return switch outside.mood {
            case .asks: ClaudeOnPage.amber
            case .finished: Color(nsColor: .systemGreen)
            case .trouble: Color(nsColor: .systemRed)
            default: nil
            }
        }

        var body: some View {
            Button {
                outside.tip = nil
                browser.toggleClaudePanel()
            } label: {
                ZStack {
                    ClaudeMark(size: turns ? 12 : 15).opacity(outside.connected ? 1 : 0.4)
                    if turns { ClaudeRing().transition(.opacity) }
                }
                .frame(width: 26, height: 26)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Palette.ink.opacity(on ? 0.12 : hovering ? 0.07 : 0)))
                .overlay(alignment: .topTrailing) {
                    if let dot {
                        Circle().fill(dot).frame(width: 6.5, height: 6.5).padding(1.5).background(Circle().fill(Palette.ground))
                            .offset(x: 0, y: 1).transition(.scale.combined(with: .opacity))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .animation(Motion.quick, value: outside.mood)
            .onHover { over in
                hovering = over
                if !over { outside.tip = nil }
            }
            .task(id: hovering) {
                guard hovering, !on else { return }
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
                outside.tip = outside.door
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { outside.door = $0 }
            .accessibilityLabel("Claude").accessibilityValue(on || outside.name == "Show Claude" ? "" : outside.name)
            .accessibilityAddTraits(on ? .isSelected : [])
        }
    }
}

/// Two thirds of a ring, going round.
private struct ClaudeRing: View {
    @State private var round = false
    var body: some View {
        Circle().trim(from: 0, to: 0.66).stroke(ClaudeMark.colour, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            .frame(width: 22, height: 22).rotationEffect(.degrees(round ? 270 : -90))
            .onAppear {
                guard !Motion.reduced, !Motion.savingPower else { return }
                withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) { round = true }
            }
    }
}

/// On a tab's row, where its cross goes.
struct ClaudeTabMark: View {
    let state: ClaudeTabState
    var size: CGFloat = 13

    var body: some View {
        switch state {
        case .reading, .working: ClaudeTurning(size: size).help("Claude is using this tab")
        case .asks: Circle().fill(ClaudeOnPage.amber).frame(width: size * 0.55, height: size * 0.55).help("Claude has a question")
        case .opened: Image(systemName: "arrow.up.right").font(.system(size: size * 0.75, weight: .semibold)).foregroundStyle(Palette.muted).help("Opened by Claude")
        }
    }
}

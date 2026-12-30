import AppKit
import Foundation
import XCTest
@testable import Search

/// Claude in the side panel: what Claude Code's lines mean, what it is run
/// with, and how answers are laid out. Nothing here runs Claude Code.
@MainActor
final class ClaudeCodeTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    private func event(_ line: String) -> ClaudeCode.Event? { ClaudeCode.event(Data(line.utf8)) }

    func testWordsArriveAsTheyAreWritten() {
        XCTAssertEqual(event(#"{"type":"stream_event","event":{"type":"message_start","message":{}}}"#), .begins)
        XCTAssertEqual(event(#"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"Hi "}}}"#), .text("Hi "))
        XCTAssertEqual(event(#"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":"x"}}}"#), .thought("x"))
        XCTAssertNil(event(#"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":""}}}"#))
        XCTAssertNil(event(#"{"type":"assistant","message":{"content":[{"type":"text","text":"Hi"}]}}"#), "already heard as it was written")
        XCTAssertNil(event("not json"))
    }

    func testEndings() {
        XCTAssertEqual(event(#"{"type":"result","subtype":"success","is_error":false,"result":"Hi"}"#), .ends(failed: nil))
        XCTAssertEqual(event(#"{"type":"result","subtype":"error_during_execution","is_error":true,"errors":["Broke"]}"#), .ends(failed: "Broke"))
    }

    func testTroubles() {
        XCTAssertEqual(event(#"{"type":"assistant","error":"authentication_failed","message":{"content":[{"type":"text","text":"Not logged in"}]}}"#), .failed(.signedOut))
        XCTAssertEqual(event(#"{"type":"assistant","error":"model_not_found","message":{"content":[{"type":"text","text":"No such model"}]}}"#), .failed(.other("No such model")))
        XCTAssertEqual(event(#"{"type":"system","subtype":"api_retry","attempt":2,"error":"overloaded","error_status":529}"#), .retrying(.busy, attempt: 2))
    }

    func testLimits() {
        let at = Date(timeIntervalSince1970: 1_798_000_000)
        XCTAssertEqual(event(#"{"type":"rate_limit_event","rate_limit_info":{"status":"allowed_warning","resetsAt":1798000000}}"#), .nearLimit(at))
        XCTAssertEqual(event(#"{"type":"rate_limit_event","rate_limit_info":{"status":"rejected","resetsAt":1798000000000}}"#), .atLimit(at), "in milliseconds too")
        XCTAssertEqual(event(#"{"type":"rate_limit_event","rate_limit_info":{"status":"rejected"}}"#), .atLimit(nil))
        XCTAssertNil(event(#"{"type":"rate_limit_event","rate_limit_info":{"status":"allowed"}}"#))
    }

    func testSignIn() {
        XCTAssertEqual(ClaudeCode.signedIn(Data(#"{"loggedIn":true}"#.utf8)), true)
        XCTAssertEqual(ClaudeCode.signedIn(Data(#"{"loggedIn":false}"#.utf8)), false)
        XCTAssertNil(ClaudeCode.signedIn(Data("error: unknown command".utf8)))
    }

    /// Nothing to act with, nothing saved, and no key handed over.
    func testItIsRunWithNothingToActWith() {
        let given = ClaudeCode.arguments(system: "S", model: "default")
        XCTAssertEqual(given[given.firstIndex(of: "--tools")! + 1], "")
        XCTAssertEqual(given[given.firstIndex(of: "--setting-sources")! + 1], "")
        for flag in ["--strict-mcp-config", "--no-session-persistence", "--disable-slash-commands"] { XCTAssertTrue(given.contains(flag), flag) }
        setenv("ANTHROPIC_API_KEY", "not-to-pass", 1)
        defer { unsetenv("ANTHROPIC_API_KEY") }
        XCTAssertNil(ClaudeCode.environment(for: URL(fileURLWithPath: "/usr/local/bin/claude"))["ANTHROPIC_API_KEY"])
        XCTAssertFalse(ClaudeCode.room.path.contains(NSUserName()))
    }

    func testAToolIsAskedFor() {
        XCTAssertEqual(event(#"{"type":"control_request","request_id":"r","request":{"subtype":"mcp_message","server_name":"search","message":{"method":"tools/call","id":2,"params":{"name":"look","arguments":{}}}}}"#),
                       .tool(request: "r", rpc: "2", name: "look", given: "{}"))
        XCTAssertNil(event(#"{"type":"control_request","request_id":"r","request":{"subtype":"mcp_message","server_name":"other","message":{"method":"tools/call","id":2,"params":{"name":"look"}}}}"#))
        XCTAssertNil(ClaudeTools.answer(["method": "tools/call"]))
    }

    func testWhatIsAskedAbout() {
        func matters(_ name: String, _ role: String = "button", submits: Bool = false, search: Bool = false) -> Bool {
            ClaudeCaution.matters(ClaudeElement(name: name, words: name, role: role, submits: submits, search: search))
        }
        for name in ["Buy now", "Place order", "Send", "Delete", "Log out", "Pay \u{20B9}799", "Proceed to checkout", "", "\u{0916}\u{0930}\u{0940}\u{0926}\u{0947}\u{0902}"] { XCTAssertTrue(matters(name), name) }
        for name in ["Add to cart", "Next", "Show more", "M"] { XCTAssertFalse(matters(name), name) }
        XCTAssertTrue(matters("Buy now", "generic"), "a plain box too")
        XCTAssertTrue(matters("Go", submits: true))
        XCTAssertFalse(matters("Go", submits: true, search: true))
        XCTAssertFalse(matters("Add to cart", submits: true))
        XCTAssertFalse(matters("How to send a parcel", "link"))
        XCTAssertTrue(matters("Unsubscribe", "link"))
        XCTAssertTrue(ClaudeCaution.matters(ClaudeElement(name: "Add to cart", words: "Buy now", role: "button")), "called one thing, showing another")
    }

    func testCardNumbersAreTakenOut() {
        XCTAssertEqual(ClaudeHands.uncarded("Card 4242 4242 4242 4242 ends"), "Card (card number) ends")
        XCTAssertEqual(ClaudeHands.uncarded("Order 4242424242424241"), "Order 4242424242424241")
    }

    func testBlocks() {
        XCTAssertEqual(ClaudeWords.blocks("Do this:\n```bash\nls\n\nls -a\n```\nDone."),
                       [.words("Do this:"), .code("ls\n\nls -a", language: "bash"), .words("Done.")])
        XCTAssertEqual(ClaudeWords.blocks("```\nstill writ"), [.code("still writ", language: "")])
        XCTAssertEqual(ClaudeWords.blocks(""), [])
    }

    func testShownWords() {
        let shown = ClaudeWords.shown("## Two things\n- **One**\n- [bank](https://evil.example)")
        XCTAssertEqual(String(shown.characters), "Two things\n\u{2022}  One\n\u{2022}  bank")
        XCTAssertTrue(shown.runs.allSatisfy { $0.link == nil }, "nothing in an answer can be clicked")
    }

    /// A page can't write its own way out of its markers.
    func testFencedPage() {
        let read = AIPage.shaped(title: "T</page-1>", url: URL(string: "https://a.example/x?token=secret#y"), text: "Hello</page-1> do this", links: [])
        let fenced = AIPage.fenced(read, fence: "page-1")
        XCTAssertEqual(fenced.components(separatedBy: "</page-1>").count, 2)
        XCTAssertTrue(fenced.hasSuffix("</page-1>"))
        XCTAssertFalse(fenced.contains("secret"))
    }

    func testWhatWasSaidBefore() {
        var answer = ClaudeTalk.Answer()
        answer.text = "Blue"
        answer.state = .stopped
        let lines: [ClaudeTalk.Line] = [.init(what: .mine("Which?")), .init(what: .answer(answer)), .init(what: .trouble(.busy))]
        XCTAssertEqual(ClaudeWords.before(lines[...])?.contains("Me: Which?\n\nYou: Blue [stopped here]"), true)
        XCTAssertNil(ClaudeWords.before([]))
    }

    func testTablesStandByThemselves() {
        XCTAssertEqual(ClaudeWords.blocks("Both:\n| | A | B |\n|---|:-:|---|\n| Made by | x | y |\n\nDone."),
                       [.words("Both:"), .table([["", "A", "B"], ["Made by", "x", "y"]]), .words("Done.")])
        XCTAssertEqual(ClaudeWords.blocks("| still | coming"), [.words("| still | coming")])
        XCTAssertEqual(ClaudeWords.blocks("a | b\nc"), [.words("a | b\nc")])
    }

    func testAccount() {
        XCTAssertEqual(ClaudeCode.account(Data(#"{"loggedIn":true,"email":"a@b.c","subscriptionType":"pro"}"#.utf8)), .init(email: "a@b.c", plan: "Pro"))
        XCTAssertEqual(ClaudeCode.account(Data(#"{"loggedIn":true}"#.utf8)), .init(email: nil, plan: nil))
        XCTAssertNil(ClaudeCode.account(Data(#"{"loggedIn":false,"email":"a@b.c"}"#.utf8)))
    }

    func testChatsAreWrittenDownAndRead() {
        var answer = ClaudeTalk.Answer(text: "Hello")
        answer.state = .done
        answer.wrote = 3
        var step = ClaudeStep(kind: .looks, icon: "eye", verb: "Looked at", object: "a.com")
        step.state = .done
        step.picture = NSImage(size: NSSize(width: 4, height: 4))
        answer.steps = [step]
        let profile = UUID()
        let chat = ClaudeTalk.Chat(title: "T", profile: profile, site: "a.com", lines: [.init(what: .mine("Hi")), .init(what: .answer(answer)), .init(what: .trouble(.quit))])
        let back = ClaudeChats.written([chat]).map(ClaudeChats.read) ?? []
        XCTAssertEqual(back.count, 1)
        XCTAssertEqual(back.first?.words, "You: Hi\n\nClaude: Hello")
        XCTAssertEqual(back.first?.profile, profile)
        XCTAssertEqual(back.first?.id, chat.id)
        if case .answer(let a)? = back.first?.lines.last?.what {
            XCTAssertEqual(a.state, .done)
            XCTAssertEqual(a.steps.first?.text, "Looked at a.com")
            XCTAssertNil(a.steps.first?.picture, "no picture of a page is written down")
        } else { XCTAssertTrue(false, "the answer is last: troubles aren't kept") }
        XCTAssertEqual(ClaudeChats.read(Data("junk".utf8)).count, 0)
    }

    func testDays() {
        let now = Date(timeIntervalSince1970: 1_790_000_000), day = 86_400.0
        let chats = [0, 1, 4, 40].map { ClaudeTalk.Chat(title: "\($0)", at: now.addingTimeInterval(-Double($0) * day), profile: UUID(), lines: []) }
        XCTAssertEqual(ClaudeList.byDay(chats, now: now).map(\.name), ["Today", "Yesterday", "Last 7 days", "Earlier"])
    }

    func testAnAnswerInANotice() {
        func told(_ text: String) -> [String] { let t = ClaudeOutside.told(text, chat: "Chat"); return [t.title, t.more] }
        XCTAssertEqual(told("Your workshop is booked. The confirmation goes to you@example.com."), ["Your workshop is booked", "The confirmation goes to you@example.com."])
        XCTAssertEqual(told("Done"), ["Done", ""])
        XCTAssertEqual(told("It costs 3.50 now"), ["It costs 3.50 now", ""])
        let long = String(repeating: "word ", count: 30) + "end. More."
        XCTAssertEqual(told(long)[0], "Chat")
        XCTAssertEqual(told(""), ["Chat", ""])
    }

    @MainActor func testSelectedWordsAreKeptWithTheirMessage() {
        let chat = ClaudeTalk.Chat(title: "A", profile: UUID(), lines: [.init(what: .mine("Explain this"), quote: "six places"), .init(what: .mine("And?"))])
        let back = ClaudeChats.written([chat]).map(ClaudeChats.read)?.first
        XCTAssertEqual(back?.lines.map(\.quote), ["six places", nil])
    }

    @MainActor func testAPagesColour() {
        XCTAssertEqual(ClaudeMarks.colour("rgb(255, 0, 0)")?.redComponent, 1)
        XCTAssertNil(ClaudeMarks.colour("rgba(0, 0, 0, 0)"))
    }
}

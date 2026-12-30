import XCTest
@testable import Search

/// Help › Kern on GitHub, the link in the About window and Send Feedback
/// open Kern's own page, over https, and never Search's.
final class SearchWebsiteTests: XCTestCase {
    func testWebsiteIsKernsOwnPageOverHTTPS() {
        XCTAssertEqual(Links.website.scheme, "https")
        XCTAssertEqual(Links.website.host(), "github.com")
        XCTAssertEqual(Links.website.path, "/romeet9/Kern")
        XCTAssertTrue(Links.feedback.absoluteString.hasPrefix(Links.website.absoluteString + "/issues/new?body="))
    }

    /// Search's update feed would put their app in this one's place.
    @MainActor
    func testNoUpdateFeed() {
        // The test world hands every run a feed of its own; people have none.
        let set = ProcessInfo.processInfo.environment["SEARCH_FEED"]
        unsetenv("SEARCH_FEED")
        defer { if let set { setenv("SEARCH_FEED", set, 1) } }
        XCTAssertFalse(Updater.hasFeed)
        var answered = false
        Updater.shared.check { XCTAssertNil($0); answered = true }
        XCTAssertTrue(answered, "nothing asked for, answered at once")
        XCTAssertFalse(Updater.shared.checking)
    }

    func testHelpMenuOffersTheWebsite() throws {
        let here = URL(fileURLWithPath: #filePath)
        let app = here.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/Search/App.swift")
        let source = try String(contentsOf: app, encoding: .utf8)
        XCTAssertTrue(source.contains("Button(\"Kern on GitHub\") { Links.openWebsite() }"))
    }
}

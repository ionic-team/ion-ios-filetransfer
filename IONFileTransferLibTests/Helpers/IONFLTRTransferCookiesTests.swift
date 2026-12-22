import XCTest
@testable import IONFileTransferLib

@MainActor
final class IONFLTRTransferCookiesTests: XCTestCase {

    @MainActor
    final class FakeCookieStore: IONFLTRCookieStore {
        var cookies: [HTTPCookie]
        var setCookies: [HTTPCookie] = []
        var deletedCookies: [HTTPCookie] = []

        var setCookieDelay: UInt64 = 0

        init(_ cookies: [HTTPCookie]) { self.cookies = cookies }

        func allCookies() async -> [HTTPCookie] { cookies }
        func setCookie(_ cookie: HTTPCookie) async {
            try? await Task.sleep(nanoseconds: setCookieDelay)
            setCookies.append(cookie)
        }
        func deleteCookie(_ cookie: HTTPCookie) async { deletedCookies.append(cookie) }
    }

    private func cookie(_ name: String, _ value: String, domain: String = "example.com") -> HTTPCookie {
        HTTPCookie(properties: [.name: name, .value: value, .domain: domain, .path: "/"])!
    }

    private func newStorage() -> HTTPCookieStorage {
        URLSessionConfiguration.ephemeral.httpCookieStorage!
    }

    func testLoad_copiesTheSharedAndTheWebViewCookies_withTheWebViewWinning() async {
        let shared = newStorage()
        shared.setCookie(cookie("native", "1"))
        shared.setCookie(cookie("session", "old"))
        let transferCookies = IONFLTRTransferCookies(
            webViewStore: FakeCookieStore([cookie("session", "abc")]),
            sharedStorage: shared
        )

        await transferCookies.load()

        let sent = transferCookies.storage.cookies(for: URL(string: "https://example.com/file")!) ?? []
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: sent.map { ($0.name, $0.value) }), ["native": "1", "session": "abc"])
    }

    func testLoad_onlySendsEachURLItsOwnCookies() async {
        let transferCookies = IONFLTRTransferCookies(
            webViewStore: FakeCookieStore([cookie("session", "abc"), cookie("other", "1", domain: "other.com")]),
            sharedStorage: newStorage()
        )

        await transferCookies.load()

        XCTAssertEqual(transferCookies.storage.cookies(for: URL(string: "https://example.com/")!)?.map(\.name), ["session"])
        XCTAssertEqual(transferCookies.storage.cookies(for: URL(string: "https://cdn.example.net/")!)?.isEmpty, true)
    }

    func testStorage_isNotTheSharedOneNorAnotherTransfers() async {
        let first = IONFLTRTransferCookies(webViewStore: FakeCookieStore([]), sharedStorage: newStorage())
        let second = IONFLTRTransferCookies(webViewStore: FakeCookieStore([]), sharedStorage: newStorage())

        first.storage.setCookie(cookie("isolated", "1", domain: "isolation.test"))

        let url = URL(string: "https://isolation.test/")!
        XCTAssertNil(HTTPCookieStorage.shared.cookies(for: url)?.first { $0.name == "isolated" })
        XCTAssertEqual(second.storage.cookies(for: url)?.isEmpty, true)
    }

    func testSaveThenOn_finishesOnTheGivenQueue_afterSaving() async {
        let webView = FakeCookieStore([])
        let transferCookies = IONFLTRTransferCookies(webViewStore: webView, sharedStorage: newStorage())
        await transferCookies.load()
        transferCookies.storage.setCookie(cookie("new", "1"))
        let queue = OperationQueue()
        let finished = expectation(description: "finished")
        finished.assertForOverFulfill = false

        transferCookies.save(thenOn: queue) {
            XCTAssertEqual(OperationQueue.current, queue)
            finished.fulfill()
        }

        await fulfillment(of: [finished], timeout: 2)
        XCTAssertEqual(webView.setCookies.map(\.name), ["new"])
    }

    func testSaveThenOn_finishesAfterTheTimeout_whenTheWebViewStoreDoesNotAnswer() async {
        let webView = FakeCookieStore([])
        webView.setCookieDelay = 30_000_000_000
        let transferCookies = IONFLTRTransferCookies(webViewStore: webView, sharedStorage: newStorage())
        await transferCookies.load()
        transferCookies.storage.setCookie(cookie("new", "1"))
        let finished = expectation(description: "finished")
        finished.assertForOverFulfill = false

        transferCookies.save(thenOn: OperationQueue(), timeout: 0.2) { finished.fulfill() }

        await fulfillment(of: [finished], timeout: 2)
        XCTAssertTrue(webView.setCookies.isEmpty)
    }

    func testSave_copiesBackOnlyWhatTheResponsesChanged() async {
        let shared = newStorage()
        let webView = FakeCookieStore([cookie("session", "abc"), cookie("kept", "1"), cookie("removed", "1")])
        let transferCookies = IONFLTRTransferCookies(webViewStore: webView, sharedStorage: shared)
        await transferCookies.load()

        // What URLSession does with the responses' Set-Cookie headers
        transferCookies.storage.setCookie(cookie("session", "refreshed"))
        transferCookies.storage.setCookie(cookie("new", "1"))
        transferCookies.storage.deleteCookie(cookie("removed", "1"))
        await transferCookies.save()

        let set = Dictionary(uniqueKeysWithValues: webView.setCookies.map { ($0.name, $0.value) })
        XCTAssertEqual(set, ["session": "refreshed", "new": "1"])
        XCTAssertEqual(webView.deletedCookies.map(\.name), ["removed"])
        XCTAssertEqual(Set(shared.cookies?.map(\.name) ?? []), ["session", "new"])
    }
}

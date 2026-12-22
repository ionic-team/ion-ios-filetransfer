import Foundation
import WebKit

/// The web view's cookie store. `WKHTTPCookieStore` already has these methods.
@MainActor
protocol IONFLTRCookieStore {
    func allCookies() async -> [HTTPCookie]
    func setCookie(_ cookie: HTTPCookie) async
    func deleteCookie(_ cookie: HTTPCookie) async
}

extension WKHTTPCookieStore: IONFLTRCookieStore {}

/// Gives a transfer its own copy of the shared and the web view's cookies, so `URLSession` sends each request
/// the cookies of its URL, also after redirects, and copies back the cookies the responses set or removed.
///
/// `HTTPCookieStorage.shared` alone doesn't have the web view's cookies: the web view keeps them in its own store.
@MainActor
final class IONFLTRTransferCookies {

    /// The cookie storage for the transfer's `URLSession`.
    let storage: HTTPCookieStorage

    private let webViewStore: IONFLTRCookieStore
    private let sharedStorage: HTTPCookieStorage
    private var initialCookies: [HTTPCookie] = []

    init(webViewStore: IONFLTRCookieStore, sharedStorage: HTTPCookieStorage = .shared) {
        // Each ephemeral configuration has its own in-memory cookie storage
        storage = URLSessionConfiguration.ephemeral.httpCookieStorage!
        storage.cookieAcceptPolicy = .always
        self.webViewStore = webViewStore
        self.sharedStorage = sharedStorage
    }

    /// Copies the shared and the web view's cookies into `storage`. The web view's win.
    func load() async {
        sharedStorage.cookies?.forEach(storage.setCookie)
        await webViewStore.allCookies().forEach(storage.setCookie)
        initialCookies = storage.cookies ?? []
    }

    /// Copies the cookies the responses set, changed or removed back to the web view and the shared storage.
    func save() async {
        let cookies = storage.cookies ?? []
        for cookie in cookies where !initialCookies.contains(where: { $0.isSame(as: cookie) && $0.hasSameValue(as: cookie) }) {
            sharedStorage.setCookie(cookie)
            await webViewStore.setCookie(cookie)
        }
        for cookie in initialCookies where !cookies.contains(where: { $0.isSame(as: cookie) }) {
            sharedStorage.deleteCookie(cookie)
            await webViewStore.deleteCookie(cookie)
        }
    }
}

extension IONFLTRTransferCookies {
    /// Saves the cookies, then runs `finish` on `queue`. Runs it anyway after `timeout`, so a web view store
    /// that never answers can't hold back the transfer's result. `finish` can then run twice.
    nonisolated func save(thenOn queue: OperationQueue, timeout: TimeInterval = 5, _ finish: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { queue.addOperation(finish) }
        Task { @MainActor in
            await save()
            queue.addOperation(finish)
        }
    }
}

private extension HTTPCookie {
    func isSame(as other: HTTPCookie) -> Bool {
        name == other.name && domain == other.domain && path == other.path
    }

    func hasSameValue(as other: HTTPCookie) -> Bool {
        value == other.value && expiresDate == other.expiresDate
    }
}

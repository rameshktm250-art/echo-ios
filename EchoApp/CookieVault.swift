import Foundation
import Security
import WebKit

/// Keeps the ECHO sign-in alive between launches.
/// WebKit drops "session" cookies when iOS closes the app, so the app copies ECHO's cookies
/// into the Keychain when it goes to the background and puts them back on the next launch.
enum CookieVault {
    private static let key = "echo.session.cookies"

    static func save() {
        WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
            let list = cookies.filter { AppConfig.isOwnDomain($0.domain) }.map(encode)
            if list.isEmpty {
                Keychain.delete(key)    // signed out on the site
                return
            }
            if let data = try? PropertyListSerialization.data(fromPropertyList: list, format: .binary, options: 0) {
                Keychain.set(data, for: key)
            }
        }
    }

    static func restore(completion: @escaping () -> Void) {
        _ = WebKitShared.warmUp

        var finished = false
        let finish = {
            guard !finished else { return }
            finished = true
            completion()
        }

        guard let data = Keychain.get(key),
              let raw = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let list = raw as? [[String: Any]] else {
            DispatchQueue.main.async(execute: finish)
            return
        }

        let store = WKWebsiteDataStore.default().httpCookieStore
        let group = DispatchGroup()
        for cookie in list.compactMap(decode) {
            group.enter()
            store.setCookie(cookie) { group.leave() }
        }
        group.notify(queue: .main, execute: finish)
        // Never keep the user on the splash screen if WebKit is slow to answer.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: finish)
    }

    static func clear() {
        Keychain.delete(key)
    }

    private static func encode(_ cookie: HTTPCookie) -> [String: Any] {
        var dict: [String: Any] = [
            "name": cookie.name,
            "value": cookie.value,
            "domain": cookie.domain,
            "path": cookie.path,
            "secure": cookie.isSecure,
            "httpOnly": cookie.isHTTPOnly,
        ]
        if let expires = cookie.expiresDate { dict["expires"] = expires }
        if let sameSite = cookie.sameSitePolicy { dict["sameSite"] = sameSite.rawValue }
        return dict
    }

    private static func decode(_ dict: [String: Any]) -> HTTPCookie? {
        guard let name = dict["name"] as? String,
              let value = dict["value"] as? String,
              let domain = dict["domain"] as? String else { return nil }
        if let expires = dict["expires"] as? Date, expires < Date() { return nil }

        var props: [HTTPCookiePropertyKey: Any] = [
            .name: name,
            .value: value,
            .domain: domain,
            .path: dict["path"] as? String ?? "/",
        ]
        if dict["secure"] as? Bool == true { props[.secure] = "TRUE" }
        if dict["httpOnly"] as? Bool == true { props[HTTPCookiePropertyKey("HttpOnly")] = "TRUE" }
        if let expires = dict["expires"] as? Date { props[.expires] = expires }
        if let sameSite = dict["sameSite"] as? String { props[.sameSitePolicy] = sameSite }
        return HTTPCookie(properties: props)
    }
}

/// Minimal Keychain wrapper (this device only, available after first unlock).
enum Keychain {
    private static let service = "com.srpitl.echo"

    private static func baseQuery(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: key]
    }

    static func set(_ data: Data, for key: String) {
        SecItemDelete(baseQuery(key) as CFDictionary)
        var query = baseQuery(key)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(query as CFDictionary, nil)
    }

    static func get(_ key: String) -> Data? {
        var query = baseQuery(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    static func delete(_ key: String) {
        SecItemDelete(baseQuery(key) as CFDictionary)
    }
}

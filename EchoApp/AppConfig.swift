import UIKit

/// Everything that ties the app to the ECHO website lives here.
enum AppConfig {
    static let baseURL = URL(string: "https://echo.srpitl.com")!

    struct Section {
        let title: String
        let path: String
        let icon: String   // SF Symbol name
    }

    /// The five modules pinned to the floating dock (a sixth "All" button opens the launcher).
    static let tabs: [Section] = [
        Section(title: "Home",      path: "/intranet",  icon: "house"),
        Section(title: "My Work",   path: "/my-work",   icon: "checklist"),
        Section(title: "CRM",       path: "/crm",       icon: "person.2"),
        Section(title: "Databases", path: "/databases", icon: "tablecells"),
        Section(title: "HR",        path: "/hr",        icon: "person.text.rectangle"),
    ]

    /// Workspace modules not pinned to the dock (shown in the launcher with the pinned ones).
    static let workspaceExtras: [Section] = [
        Section(title: "Directory", path: "/directory", icon: "person.crop.rectangle.stack"),
        Section(title: "E-Sign",    path: "/sign",      icon: "signature"),
    ]

    /// The Intranet's own sections.
    static let intranet: [Section] = [
        Section(title: "Feed",        path: "/intranet",             icon: "text.bubble"),
        Section(title: "Performance", path: "/intranet/performance", icon: "chart.bar"),
        Section(title: "Docs",        path: "/intranet/docs",        icon: "doc.text"),
        Section(title: "Helpdesk",    path: "/intranet/helpdesk",    icon: "lifepreserver"),
        Section(title: "Events",      path: "/intranet/events",      icon: "calendar"),
        Section(title: "Org Chart",   path: "/intranet/org",         icon: "person.3"),
    ]

    /// Appended to the WebKit user agent so the site (and Google sign-in) sees a normal Mobile Safari browser.
    static let userAgentSuffix = "Version/18.0 Mobile/15E148 Safari/604.1"

    static func url(for path: String) -> URL {
        if let absolute = URL(string: path), absolute.scheme != nil { return absolute }
        let clean = path.hasPrefix("/") ? path : "/" + path
        return URL(string: baseURL.absoluteString + clean) ?? baseURL
    }

    /// Which tab owns a path, if any (longest matching prefix wins).
    static func tabIndex(for path: String) -> Int? {
        let p = path.lowercased()
        var best: (index: Int, length: Int)?
        for (i, tab) in tabs.enumerated() where p == tab.path || p.hasPrefix(tab.path + "/") || p.hasPrefix(tab.path + "?") {
            if best == nil || tab.path.count > best!.length { best = (i, tab.path.count) }
        }
        return best?.index
    }

    static func isOwnDomain(_ domain: String) -> Bool {
        let d = domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return d == "srpitl.com" || d.hasSuffix(".srpitl.com")
    }

    /// Pages that stay inside the app. Google's sign-in pages must stay in the same
    /// web view, otherwise the "Continue with Google" session would never reach ECHO.
    static func isInApp(host: String?) -> Bool {
        guard let host = host?.lowercased(), !host.isEmpty else { return true }
        if isOwnDomain(host) { return true }
        if host == "accounts.google.com" || host.hasPrefix("accounts.google.") { return true }
        if host == "accounts.youtube.com" { return true }
        return false
    }
}

enum Theme {
    static let darkBackground = UIColor(red: 0.063, green: 0.071, blue: 0.086, alpha: 1)
    static let accent = UIColor(red: 0.20, green: 0.74, blue: 0.66, alpha: 1)

    private static let styleKey = "lastInterfaceStyleDark"

    /// ECHO is dark by default; the app follows whichever theme the site is showing.
    static var prefersDark: Bool {
        get { UserDefaults.standard.object(forKey: styleKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: styleKey) }
    }
}

enum DeepLink {
    /// echo://crm/42  ->  /crm/42
    static func path(from url: URL) -> String? {
        guard url.scheme?.lowercased() == "echo" else { return nil }
        var path = (url.host ?? "") + url.path
        if !path.hasPrefix("/") { path = "/" + path }
        if let q = url.query, !q.isEmpty { path += "?" + q }
        return path == "/" ? "/intranet" : path
    }
}

enum Shortcuts {
    /// Home-screen quick actions (long-press the app icon). Declared in Info.plist.
    static func path(for item: UIApplicationShortcutItem) -> String? {
        switch item.type.components(separatedBy: ".").last {
        case "mywork":    return "/my-work"
        case "crm":       return "/crm"
        case "hr":        return "/hr"
        case "directory": return "/directory"
        default:          return nil
        }
    }
}

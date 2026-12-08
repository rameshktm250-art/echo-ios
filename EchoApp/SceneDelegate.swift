import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var tabs: MainTabBarController?
    private var pendingPath: String?
    private let lock = AppLock()

    func scene(_ scene: UIScene,
               willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let window = UIWindow(windowScene: windowScene)
        window.tintColor = Theme.accent
        window.overrideUserInterfaceStyle = Theme.prefersDark ? .dark : .light
        let splash = UIViewController()
        splash.view.backgroundColor = Theme.prefersDark ? Theme.darkBackground : .white
        window.rootViewController = splash
        window.makeKeyAndVisible()
        self.window = window

        if let item = connectionOptions.shortcutItem { pendingPath = Shortcuts.path(for: item) }
        if let url = connectionOptions.urlContexts.first?.url, let path = DeepLink.path(from: url) { pendingPath = path }

        lock.attach(to: window)
        lock.lockIfNeeded()

        // Put back the saved ECHO sign-in before the first page loads, so you stay signed in.
        CookieVault.restore { [weak self] in
            guard let self else { return }
            let tabs = MainTabBarController()
            self.tabs = tabs
            window.rootViewController = tabs
            self.lock.bringToFront()
            if let path = self.pendingPath {
                tabs.open(path: path)
                self.pendingPath = nil
            }
        }
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        lock.authenticateIfNeeded()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        CookieVault.save()
        lock.lockIfNeeded()
    }

    func windowScene(_ windowScene: UIWindowScene,
                     performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        guard let path = Shortcuts.path(for: shortcutItem) else { return completionHandler(false) }
        open(path)
        completionHandler(true)
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        guard let url = URLContexts.first?.url, let path = DeepLink.path(from: url) else { return }
        open(path)
    }

    private func open(_ path: String) {
        if let tabs { tabs.open(path: path) } else { pendingPath = path }
    }
}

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
        splash.view.backgroundColor = Theme.darkBackground   // same as the iOS launch screen
        let logo = UIImageView(image: UIImage(named: "LaunchLogo"))
        logo.frame = CGRect(x: 0, y: 0, width: 120, height: 120)
        logo.center = CGPoint(x: windowScene.coordinateSpace.bounds.midX, y: windowScene.coordinateSpace.bounds.midY)
        logo.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin, .flexibleTopMargin, .flexibleBottomMargin]
        splash.view.addSubview(logo)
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
            // splash: one echo from the logo, then the logo zooms away as ECHO appears
            let cover = splash.view.snapshotView(afterScreenUpdates: false) ?? UIView()
            window.rootViewController = tabs
            cover.frame = window.bounds
            window.addSubview(cover)
            Motion.echo(in: cover.layer, at: logo.center, color: .white, radius: 60, rings: 2)
            Motion.spring(0.6, damping: 1, delay: 0.25) {
                cover.alpha = 0
                cover.transform = Motion.reduced ? .identity : CGAffineTransform(scaleX: 1.25, y: 1.25)
            } completion: { _ in cover.removeFromSuperview() }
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

import UIKit

final class MainTabBarController: UITabBarController, UITabBarControllerDelegate {
    private var webControllers: [WebViewController] = []
    private let moreController = MoreViewController()

    override func viewDidLoad() {
        super.viewDidLoad()
        delegate = self

        var controllers: [UIViewController] = []
        for (index, section) in AppConfig.tabs.enumerated() {
            let web = WebViewController(url: AppConfig.url(for: section.path), title: section.title, isRoot: true)
            webControllers.append(web)
            let nav = UINavigationController(rootViewController: web)
            nav.tabBarItem = UITabBarItem(title: section.title, image: UIImage(systemName: section.icon), tag: index)
            controllers.append(nav)
        }
        let moreNav = UINavigationController(rootViewController: moreController)
        moreNav.navigationBar.prefersLargeTitles = true
        moreNav.tabBarItem = UITabBarItem(title: "More", image: UIImage(systemName: "ellipsis.circle"), tag: 99)
        controllers.append(moreNav)
        viewControllers = controllers

        let appearance = UITabBarAppearance()
        appearance.configureWithDefaultBackground()
        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance
    }

    // Tapping the tab you're already on takes you back to that module's start page.
    func tabBarController(_ tabBarController: UITabBarController,
                          shouldSelect viewController: UIViewController) -> Bool {
        if viewController === selectedViewController,
           let nav = viewController as? UINavigationController,
           nav.viewControllers.count == 1,
           let web = nav.topViewController as? WebViewController {
            web.goHome()
        }
        UISelectionFeedbackGenerator().selectionChanged()
        return true
    }

    /// Opens an ECHO path (from a shortcut, an echo:// link, etc.) in the right place.
    func open(path: String) {
        let url = AppConfig.url(for: path)
        if let index = AppConfig.tabIndex(for: path), index < webControllers.count {
            selectedIndex = index
            (viewControllers?[index] as? UINavigationController)?.popToRootViewController(animated: false)
            webControllers[index].load(url)
        } else {
            selectedIndex = (viewControllers?.count ?? 1) - 1
            moreController.openPage(url: url, title: nil)
        }
    }

    /// After "Sign out & clear data": send every tab back to its start (the site then shows its login page).
    func resetAll() {
        for (index, controller) in (viewControllers ?? []).enumerated() {
            (controller as? UINavigationController)?.popToRootViewController(animated: false)
            if index < webControllers.count { webControllers[index].goHome() }
        }
        selectedIndex = 0
    }
}

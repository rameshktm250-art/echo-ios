import UIKit

/// Root of the app: one full-screen ECHO page at a time with the floating dock on top.
/// Slots 0…4 are the dock's modules; the last slot shows whatever was opened from the launcher.
final class MainTabBarController: UIViewController {
    private var navs: [UINavigationController] = []
    private var pages: [WebViewController] = []
    private let extraIndex = AppConfig.tabs.count
    private var extraPage: WebViewController?
    private var extraPath = ""
    private var current = -1
    private let dock: FloatingDock

    init() {
        dock = FloatingDock(items: AppConfig.tabs.map { .init(title: $0.title, icon: $0.icon) }
                            + [.init(title: "All of ECHO", icon: "square.grid.2x2")])
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.prefersDark ? Theme.darkBackground : .white

        for section in AppConfig.tabs {
            let page = makePage(url: AppConfig.url(for: section.path), title: section.title)
            pages.append(page)
            navs.append(UINavigationController(rootViewController: page))
        }

        dock.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(dock)
        NSLayoutConstraint.activate([
            dock.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            dock.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            dock.heightAnchor.constraint(equalToConstant: FloatingDock.barHeight),
            dock.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -FloatingDock.bottomGap),
        ])
        dock.onSelect = { [weak self] index in self?.dockTapped(index) }
        dock.onLauncher = { [weak self] in self?.showLauncher() }

        show(0, animated: false)
        dock.playEntrance()

        NotificationCenter.default.addObserver(self, selector: #selector(keyboard(_:)),
                                               name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboard(_:)),
                                               name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    private func makePage(url: URL, title: String) -> WebViewController {
        let page = WebViewController(url: url, title: title, isRoot: true)
        page.floatingDockSpace = FloatingDock.reservedSpace
        page.onScroll = { [weak self] dy, y in self?.dock.pageScrolled(dy: dy, y: y) }
        return page
    }

    // MARK: Switching pages

    private func show(_ index: Int, animated: Bool) {
        guard index != current, index < navs.count else { return }
        let old = current >= 0 ? navs[current] : nil
        let new = navs[index]
        let forward = index > current
        current = index

        addChild(new)
        new.view.frame = view.bounds
        new.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.insertSubview(new.view, belowSubview: dock)
        new.didMove(toParent: self)
        dock.select(index, animated: animated)

        guard let old else { return }
        old.willMove(toParent: nil)
        if animated && !Motion.reduced {
            // quick slide-and-fade in the direction of the tab
            new.view.alpha = 0
            new.view.transform = CGAffineTransform(translationX: forward ? 28 : -28, y: 0)
            Motion.spring(0.42, damping: 0.9) {
                new.view.alpha = 1
                new.view.transform = .identity
                old.view.alpha = 0
                old.view.transform = CGAffineTransform(translationX: forward ? -18 : 18, y: 0)
            } completion: { _ in
                old.view.removeFromSuperview()
                old.view.alpha = 1
                old.view.transform = .identity
                old.removeFromParent()
            }
        } else {
            old.view.removeFromSuperview()
            old.removeFromParent()
        }
    }

    private func dockTapped(_ index: Int) {
        if index == current {
            // tap the current tab again: back to that module's start page
            navs[index].popToRootViewController(animated: true)
            pages[index].goHome()
            dock.select(index, animated: false)
            return
        }
        show(index, animated: true)
    }

    private func showLauncher() {
        let path = current == extraIndex ? extraPath : (AppConfig.tabs[safe: current]?.path ?? "")
        let launcher = LauncherViewController(currentPath: path)
        launcher.onOpen = { [weak self] section in self?.open(path: section.path, title: section.title) }
        launcher.onSignedOut = { [weak self] in self?.resetAll() }
        present(launcher, animated: false)
    }

    // MARK: Public

    /// Opens an ECHO path (launcher, shortcut, echo:// link) in the right place.
    func open(path: String, title: String? = nil) {
        if let index = AppConfig.tabs.firstIndex(where: { $0.path == path }) {
            navs[index].popToRootViewController(animated: false)
            if current == index { pages[index].goHome() } else { show(index, animated: true) }
            return
        }
        let url = AppConfig.url(for: path)
        extraPath = path
        if let page = extraPage {
            page.load(url)
        } else {
            let page = makePage(url: url, title: title ?? "ECHO")
            extraPage = page
            navs.append(UINavigationController(rootViewController: page))
        }
        navs[extraIndex].popToRootViewController(animated: false)
        if current == extraIndex { dock.select(extraIndex, animated: true) } else { show(extraIndex, animated: true) }
    }

    /// After sign-out: every page back to its start (the site then shows its login page).
    func resetAll() {
        for (i, nav) in navs.enumerated() {
            nav.popToRootViewController(animated: false)
            if i < pages.count { pages[i].goHome() }
        }
        show(0, animated: true)
    }

    @objc private func keyboard(_ note: Notification) {
        dock.setHiddenForKeyboard(note.name == UIResponder.keyboardWillShowNotification)
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

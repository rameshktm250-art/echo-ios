import UIKit
import WebKit

/// The "More" tab: the rest of ECHO's modules plus the app's own settings.
final class MoreViewController: UITableViewController {
    private enum Row {
        case page(AppConfig.Section)
        case appLock
        case openSite
        case signOut
        case about
    }

    private let sections: [(title: String, rows: [Row])] = [
        ("Workspace", AppConfig.more.map { Row.page($0) }),
        ("App", [.appLock, .openSite, .signOut, .about]),
    ]

    init() {
        super.init(style: .insetGrouped)
        title = "More"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        tableView.reloadData()
    }

    func openPage(url: URL, title: String?) {
        guard let nav = navigationController else { return }
        nav.popToRootViewController(animated: false)
        let page = WebViewController(url: url, title: title, isRoot: false)
        nav.pushViewController(page, animated: nav.viewIfLoaded?.window != nil)
    }

    // MARK: Table

    override func numberOfSections(in tableView: UITableView) -> Int { sections.count }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        sections[section].title
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        section == 1 ? "Signed-in sessions are kept in the iPhone Keychain so you stay signed in between launches." : nil
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        sections[section].rows.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        var content = cell.defaultContentConfiguration()
        cell.accessoryView = nil
        cell.accessoryType = .none

        switch sections[indexPath.section].rows[indexPath.row] {
        case .page(let section):
            content.text = section.title
            content.image = UIImage(systemName: section.icon)
            cell.accessoryType = .disclosureIndicator

        case .appLock:
            content.text = "Lock with \(AppLock.biometryName)"
            content.image = UIImage(systemName: AppLock.biometryName == "Touch ID" ? "touchid" : "faceid")
            let toggle = UISwitch()
            toggle.isOn = AppLock.isEnabled
            toggle.isEnabled = AppLock.isAvailable
            toggle.onTintColor = Theme.accent
            toggle.addTarget(self, action: #selector(lockToggled(_:)), for: .valueChanged)
            cell.accessoryView = toggle
            cell.selectionStyle = .none

        case .openSite:
            content.text = "Open ECHO in Safari"
            content.image = UIImage(systemName: "safari")

        case .signOut:
            content.text = "Sign Out & Clear Data"
            content.image = UIImage(systemName: "rectangle.portrait.and.arrow.right")
            content.textProperties.color = .systemRed
            content.imageProperties.tintColor = .systemRed

        case .about:
            let info = Bundle.main.infoDictionary
            let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
            let build = info?["CFBundleVersion"] as? String ?? "1"
            content.text = "ECHO for iOS"
            content.secondaryText = "Version \(version) (\(build)) · \(AppConfig.baseURL.host ?? "")"
            content.image = UIImage(systemName: "info.circle")
            cell.selectionStyle = .none
        }

        cell.contentConfiguration = content
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch sections[indexPath.section].rows[indexPath.row] {
        case .page(let section):
            openPage(url: AppConfig.url(for: section.path), title: section.title)
        case .openSite:
            UIApplication.shared.open(AppConfig.url(for: "/intranet"))
        case .signOut:
            confirmSignOut(from: tableView.cellForRow(at: indexPath))
        case .appLock, .about:
            break
        }
    }

    // MARK: Actions

    @objc private func lockToggled(_ sender: UISwitch) {
        AppLock.isEnabled = sender.isOn
    }

    private func confirmSignOut(from cell: UITableViewCell?) {
        let sheet = UIAlertController(
            title: "Sign out of ECHO?",
            message: "This signs you out on this iPhone and clears the app's saved pages and files.",
            preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Sign Out & Clear Data", style: .destructive) { [weak self] _ in
            self?.signOutEverything()
        })
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        sheet.popoverPresentationController?.sourceView = cell ?? view
        sheet.popoverPresentationController?.sourceRect = cell?.bounds ?? view.bounds
        present(sheet, animated: true)
    }

    private func signOutEverything() {
        CookieVault.clear()
        let store = WKWebsiteDataStore.default()
        store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) { [weak self] in
            try? FileManager.default.removeItem(at: FileManager.default.temporaryDirectory.appendingPathComponent("Downloads"))
            (self?.tabBarController as? MainTabBarController)?.resetAll()
        }
    }
}

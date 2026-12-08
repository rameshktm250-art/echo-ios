import UIKit
import WebKit

/// Floating launcher opened from the dock's grid button: every ECHO module plus app settings.
/// A glass card that springs up from the dock; tiles pop in one after another. Swipe down or tap outside to close.
final class LauncherViewController: UIViewController, UIGestureRecognizerDelegate {
    var onOpen: ((AppConfig.Section) -> Void)?
    var onSignedOut: (() -> Void)?

    private let currentPath: String
    private let dim = UIView()
    private let card = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterial))
    private let scroll = UIScrollView()
    private let stack = UIStackView()
    private var tiles: [UIView] = []
    private var cardBottom: NSLayoutConstraint!

    init(currentPath: String) {
        self.currentPath = currentPath
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        dim.backgroundColor = UIColor.black.withAlphaComponent(0.42)
        dim.alpha = 0
        dim.translatesAutoresizingMaskIntoConstraints = false
        dim.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(close)))
        view.addSubview(dim)

        card.clipsToBounds = true
        card.layer.cornerRadius = 30
        card.layer.cornerCurve = .continuous
        card.layer.borderWidth = 1
        card.layer.borderColor = UIColor.white.withAlphaComponent(0.12).cgColor
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)

        let grabber = UIView()
        grabber.backgroundColor = UIColor.label.withAlphaComponent(0.25)
        grabber.layer.cornerRadius = 2.5
        grabber.translatesAutoresizingMaskIntoConstraints = false
        card.contentView.addSubview(grabber)

        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.alwaysBounceVertical = true
        scroll.showsVerticalScrollIndicator = false
        card.contentView.addSubview(scroll)

        stack.axis = .vertical
        stack.spacing = 18
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)

        let guide = view.safeAreaLayoutGuide
        cardBottom = card.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -FloatingDock.bottomGap)
        let fit = scroll.heightAnchor.constraint(equalTo: stack.heightAnchor, constant: 8)
        fit.priority = .defaultHigh
        NSLayoutConstraint.activate([
            dim.topAnchor.constraint(equalTo: view.topAnchor),
            dim.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            dim.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            dim.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            cardBottom,
            card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            card.widthAnchor.constraint(lessThanOrEqualToConstant: 460),
            card.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 12),
            card.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -12),
            card.heightAnchor.constraint(lessThanOrEqualTo: guide.heightAnchor, multiplier: 0.86),
            { let c = card.widthAnchor.constraint(equalTo: view.widthAnchor, constant: -24); c.priority = .defaultHigh; return c }(),

            grabber.topAnchor.constraint(equalTo: card.contentView.topAnchor, constant: 8),
            grabber.centerXAnchor.constraint(equalTo: card.contentView.centerXAnchor),
            grabber.widthAnchor.constraint(equalToConstant: 36),
            grabber.heightAnchor.constraint(equalToConstant: 5),

            scroll.topAnchor.constraint(equalTo: grabber.bottomAnchor, constant: 10),
            scroll.leadingAnchor.constraint(equalTo: card.contentView.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: card.contentView.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: card.contentView.bottomAnchor),
            fit,

            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -18),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -18),
        ])

        buildContent()

        let pan = UIPanGestureRecognizer(target: self, action: #selector(dragged(_:)))
        pan.delegate = self
        card.addGestureRecognizer(pan)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        Motion.spring(0.3, damping: 1) { self.dim.alpha = 1 }
        Motion.rise(card, by: 60)
        for (i, tile) in tiles.enumerated() { Motion.pop(tile, delay: 0.05 + Double(i) * 0.018) }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        card.alpha = 0
        tiles.forEach { $0.alpha = 0 }
    }

    // MARK: Content

    private func buildContent() {
        let header = UILabel()
        header.text = "ECHO"
        header.font = .systemFont(ofSize: 26, weight: .heavy)
        let sub = UILabel()
        sub.text = "Everything in your workspace"
        sub.font = .preferredFont(forTextStyle: .subheadline)
        sub.textColor = .secondaryLabel
        let titles = UIStackView(arrangedSubviews: [header, sub])
        titles.axis = .vertical
        titles.spacing = 2
        stack.addArrangedSubview(titles)

        addSection("Workspace", AppConfig.tabs + AppConfig.workspaceExtras)
        addSection("Intranet", AppConfig.intranet)
        addAppSection()
    }

    private func addSection(_ title: String, _ sections: [AppConfig.Section]) {
        stack.addArrangedSubview(sectionLabel(title))
        let grid = UIStackView()
        grid.axis = .vertical
        grid.spacing = 10
        let perRow = 4
        for start in stride(from: 0, to: sections.count, by: perRow) {
            let row = UIStackView()
            row.axis = .horizontal
            row.distribution = .fillEqually
            row.spacing = 10
            for i in start..<start + perRow {
                if i < sections.count {
                    let tile = makeTile(sections[i])
                    tiles.append(tile)
                    row.addArrangedSubview(tile)
                } else {
                    row.addArrangedSubview(UIView())
                }
            }
            grid.addArrangedSubview(row)
        }
        stack.addArrangedSubview(grid)
    }

    private func makeTile(_ section: AppConfig.Section) -> UIView {
        let isCurrent = currentPath == section.path
        let button = PressableButton(type: .custom)
        button.pressedScale = 0.9

        let bubble = UIView()
        bubble.isUserInteractionEnabled = false
        bubble.backgroundColor = isCurrent ? Theme.accent : UIColor.label.withAlphaComponent(0.08)
        bubble.layer.cornerRadius = 18
        bubble.layer.cornerCurve = .continuous
        bubble.translatesAutoresizingMaskIntoConstraints = false

        let icon = UIImageView(image: UIImage(systemName: section.icon,
                                              withConfiguration: UIImage.SymbolConfiguration(pointSize: 21, weight: .medium)))
        icon.tintColor = isCurrent ? .white : Theme.accent
        icon.contentMode = .center
        icon.translatesAutoresizingMaskIntoConstraints = false
        bubble.addSubview(icon)

        let label = UILabel()
        label.text = section.title
        label.font = .systemFont(ofSize: 11.5, weight: .semibold)
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.8
        label.isUserInteractionEnabled = false
        label.translatesAutoresizingMaskIntoConstraints = false

        button.addSubview(bubble)
        button.addSubview(label)
        NSLayoutConstraint.activate([
            bubble.topAnchor.constraint(equalTo: button.topAnchor),
            bubble.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            bubble.widthAnchor.constraint(equalToConstant: 58),
            bubble.heightAnchor.constraint(equalToConstant: 58),
            icon.centerXAnchor.constraint(equalTo: bubble.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: bubble.centerYAnchor),
            label.topAnchor.constraint(equalTo: bubble.bottomAnchor, constant: 6),
            label.leadingAnchor.constraint(equalTo: button.leadingAnchor),
            label.trailingAnchor.constraint(equalTo: button.trailingAnchor),
            label.bottomAnchor.constraint(equalTo: button.bottomAnchor),
        ])
        button.accessibilityLabel = section.title
        button.addAction(UIAction { [weak self, weak bubble] _ in
            guard let self else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if let bubble { Motion.echo(in: bubble.layer, at: CGPoint(x: 29, y: 29), color: Theme.accent, radius: 26, rings: 1) }
            self.dismissAnimated { self.onOpen?(section) }
        }, for: .touchUpInside)
        return button
    }

    private func addAppSection() {
        stack.addArrangedSubview(sectionLabel("App"))
        let box = UIStackView()
        box.axis = .vertical
        box.spacing = 0
        box.backgroundColor = UIColor.label.withAlphaComponent(0.06)
        box.layer.cornerRadius = 18
        box.layer.cornerCurve = .continuous
        box.clipsToBounds = true

        // Face ID lock
        let lockSwitch = UISwitch()
        lockSwitch.isOn = AppLock.isEnabled
        lockSwitch.isEnabled = AppLock.isAvailable
        lockSwitch.onTintColor = Theme.accent
        lockSwitch.addAction(UIAction { _ in AppLock.isEnabled = lockSwitch.isOn }, for: .valueChanged)
        box.addArrangedSubview(row(icon: AppLock.biometryName == "Touch ID" ? "touchid" : "faceid",
                                   title: "Lock with \(AppLock.biometryName)", accessory: lockSwitch, action: nil))
        box.addArrangedSubview(row(icon: "safari", title: "Open ECHO in Safari", accessory: nil) { [weak self] in
            self?.dismissAnimated { UIApplication.shared.open(AppConfig.url(for: "/intranet")) }
        })
        box.addArrangedSubview(row(icon: "rectangle.portrait.and.arrow.right", title: "Sign Out & Clear Data",
                                   accessory: nil, tint: .systemRed) { [weak self] in self?.confirmSignOut() })
        stack.addArrangedSubview(box)

        let info = Bundle.main.infoDictionary
        let footer = UILabel()
        footer.text = "ECHO for iOS · \(info?["CFBundleShortVersionString"] as? String ?? "1.0") (\(info?["CFBundleVersion"] as? String ?? "1"))"
        footer.font = .preferredFont(forTextStyle: .caption2)
        footer.textColor = .tertiaryLabel
        footer.textAlignment = .center
        stack.addArrangedSubview(footer)
    }

    private func row(icon: String, title: String, accessory: UIView?, tint: UIColor = .label,
                     action: (() -> Void)?) -> UIView {
        let button = PressableButton(type: .custom)
        button.pressedScale = 0.97
        let image = UIImageView(image: UIImage(systemName: icon))
        image.tintColor = tint == .label ? Theme.accent : tint
        image.contentMode = .center
        let label = UILabel()
        label.text = title
        label.textColor = tint
        label.font = .preferredFont(forTextStyle: .body)
        let h = UIStackView(arrangedSubviews: [image, label] + (accessory.map { [$0] } ?? []))
        h.spacing = 12
        h.alignment = .center
        h.isLayoutMarginsRelativeArrangement = true
        h.layoutMargins = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        h.translatesAutoresizingMaskIntoConstraints = false
        h.isUserInteractionEnabled = accessory != nil
        button.addSubview(h)
        NSLayoutConstraint.activate([
            image.widthAnchor.constraint(equalToConstant: 26),
            h.topAnchor.constraint(equalTo: button.topAnchor),
            h.bottomAnchor.constraint(equalTo: button.bottomAnchor),
            h.leadingAnchor.constraint(equalTo: button.leadingAnchor),
            h.trailingAnchor.constraint(equalTo: button.trailingAnchor),
            button.heightAnchor.constraint(equalToConstant: 52),
        ])
        if let action { button.addAction(UIAction { _ in action() }, for: .touchUpInside) }
        return button
    }

    private func sectionLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text.uppercased()
        label.font = .systemFont(ofSize: 12, weight: .bold)
        label.textColor = .secondaryLabel
        return label
    }

    // MARK: Actions

    private func confirmSignOut() {
        let sheet = UIAlertController(title: "Sign out of ECHO?",
                                      message: "This signs you out on this device and clears the app's saved pages and files.",
                                      preferredStyle: .alert)
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        sheet.addAction(UIAlertAction(title: "Sign Out", style: .destructive) { [weak self] _ in
            CookieVault.clear()
            WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                                                    modifiedSince: .distantPast) {
                try? FileManager.default.removeItem(at: FileManager.default.temporaryDirectory.appendingPathComponent("Downloads"))
                self?.dismissAnimated { self?.onSignedOut?() }
            }
        })
        present(sheet, animated: true)
    }

    @objc private func close() {
        dismissAnimated(nil)
    }

    private func dismissAnimated(_ then: (() -> Void)?) {
        Motion.spring(0.35, damping: 1) {
            self.dim.alpha = 0
            self.card.alpha = 0
            self.card.transform = CGAffineTransform(translationX: 0, y: 50).scaledBy(x: 0.96, y: 0.96)
        } completion: { _ in
            self.dismiss(animated: false) { then?() }
        }
    }

    /// Swipe-to-close only when the list is at the top and the drag is downward.
    func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard let pan = gesture as? UIPanGestureRecognizer else { return true }
        let v = pan.velocity(in: view)
        return v.y > abs(v.x) && scroll.contentOffset.y <= 0
    }

    @objc private func dragged(_ pan: UIPanGestureRecognizer) {
        let y = max(0, pan.translation(in: view).y)
        switch pan.state {
        case .changed:
            card.transform = CGAffineTransform(translationX: 0, y: y)
            dim.alpha = 1 - min(y / 400, 0.8)
        case .ended, .cancelled:
            if y > 120 || pan.velocity(in: view).y > 900 {
                close()
            } else {
                Motion.spring(0.45, damping: 0.75) {
                    self.card.transform = .identity
                    self.dim.alpha = 1
                }
            }
        default: break
        }
    }
}

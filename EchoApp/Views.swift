import UIKit

/// Shown when ECHO can't be reached (no internet, server down).
final class OfflineView: UIView {
    var onRetry: (() -> Void)?

    private let icon = UIImageView()
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let button = PressableButton(type: .system)

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .systemBackground

        icon.tintColor = .secondaryLabel
        icon.contentMode = .scaleAspectFit
        icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 44, weight: .regular)

        titleLabel.font = .preferredFont(forTextStyle: .title3)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textAlignment = .center

        detailLabel.font = .preferredFont(forTextStyle: .subheadline)
        detailLabel.adjustsFontForContentSizeCategory = true
        detailLabel.textColor = .secondaryLabel
        detailLabel.textAlignment = .center
        detailLabel.numberOfLines = 0

        var config = UIButton.Configuration.filled()
        config.title = "Try Again"
        config.baseBackgroundColor = Theme.accent
        config.cornerStyle = .capsule
        button.configuration = config
        button.addTarget(self, action: #selector(retryTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [icon, titleLabel, detailLabel, button])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.setCustomSpacing(24, after: detailLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -32),
        ])
        configure(isOffline: true, detail: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(isOffline: Bool, detail: String?) {
        icon.image = UIImage(systemName: isOffline ? "wifi.slash" : "exclamationmark.triangle")
        titleLabel.text = isOffline ? "You're offline" : "ECHO couldn't load"
        detailLabel.text = isOffline
            ? "Check your Wi-Fi or mobile data, then try again."
            : (detail ?? "Something went wrong while loading this page.")
    }

    @objc private func retryTapped() {
        onRetry?()
    }
}

/// Covers the app while it is locked.
final class LockOverlayView: UIView {
    var onUnlock: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterial))
        blur.frame = bounds
        blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(blur)

        let logo = UIImageView(image: UIImage(named: "LaunchLogo"))
        logo.contentMode = .scaleAspectFit
        logo.translatesAutoresizingMaskIntoConstraints = false

        let label = UILabel()
        label.text = "ECHO is locked"
        label.font = .preferredFont(forTextStyle: .headline)
        label.textColor = .secondaryLabel

        var config = UIButton.Configuration.filled()
        config.title = "Unlock"
        config.image = UIImage(systemName: AppLock.biometryName == "Touch ID" ? "touchid" : "faceid")
        config.imagePadding = 8
        config.baseBackgroundColor = Theme.accent
        config.cornerStyle = .capsule
        let button = PressableButton(configuration: config)
        button.addTarget(self, action: #selector(unlockTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [logo, label, button])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        blur.contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            logo.widthAnchor.constraint(equalToConstant: 88),
            logo.heightAnchor.constraint(equalToConstant: 88),
            stack.centerXAnchor.constraint(equalTo: blur.contentView.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: blur.contentView.centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Logo pops in, then the lock content rises (the app is already hidden behind the blur).
    func animateIn() {
        guard let content = (subviews.first as? UIVisualEffectView)?.contentView.subviews.first else { return }
        Motion.rise(content, by: 20)
    }

    @objc private func unlockTapped() {
        onUnlock?()
    }
}

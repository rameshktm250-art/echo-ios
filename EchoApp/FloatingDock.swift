import UIKit

/// ECHO's floating icon dock (Meta style, from the Gen3 Connect app).
/// • A glass pill floating above the page, icons only, with a highlight that glides between tabs.
/// • Like Apple Music, it shrinks to 3 icons (current tab in the middle) a moment after you pick a tab
///   or when you scroll down; scroll up or tap it to open all tabs again.
/// • ECHO's own touch: picking a tab sends teal "echo" rings out from the icon.
/// • The last button (grid) opens the launcher with every ECHO module; long-press the dock does the same.
final class FloatingDock: UIView {
    struct Item {
        let title: String
        let icon: String
    }

    static let barHeight: CGFloat = 60
    static let bottomGap: CGFloat = 10
    /// Space a page should leave at its bottom so nothing hides behind the dock.
    static var reservedSpace: CGFloat { barHeight + bottomGap + 14 }

    var onSelect: ((Int) -> Void)?
    var onLauncher: (() -> Void)?

    private let items: [Item]
    private let shadowView = UIView()
    private let glass = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterial))
    private let highlight = UIView()
    private var buttons: [PressableButton] = []
    private(set) var selectedIndex = 0
    private(set) var isCollapsed = false
    private var collapseTimer: Timer?
    private var hiddenForKeyboard = false

    private let cellWhenCollapsed: CGFloat = 58
    private let pad: CGFloat = 6

    init(items: [Item]) {
        self.items = items
        super.init(frame: .zero)
        backgroundColor = .clear

        shadowView.layer.shadowColor = UIColor.black.cgColor
        shadowView.layer.shadowOpacity = 0.38
        shadowView.layer.shadowRadius = 18
        shadowView.layer.shadowOffset = CGSize(width: 0, height: 10)
        addSubview(shadowView)

        glass.clipsToBounds = true
        glass.layer.cornerRadius = Self.barHeight / 2
        glass.layer.cornerCurve = .continuous
        glass.layer.borderWidth = 1
        addSubview(glass)

        highlight.backgroundColor = Theme.accent.withAlphaComponent(0.2)
        highlight.layer.cornerCurve = .continuous
        glass.contentView.addSubview(highlight)

        for (index, item) in items.enumerated() {
            let button = PressableButton(type: .custom)
            button.pressedScale = 0.84
            button.tag = index
            button.accessibilityLabel = item.title
            button.adjustsImageWhenHighlighted = false
            button.addTarget(self, action: #selector(tapped(_:)), for: .touchUpInside)
            glass.contentView.addSubview(button)
            buttons.append(button)
        }

        let hold = UILongPressGestureRecognizer(target: self, action: #selector(held(_:)))
        hold.minimumPressDuration = 0.45
        addGestureRecognizer(hold)

        refreshIcons()
        updateBorder()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: Layout

    private var barWidth: CGFloat {
        isCollapsed ? cellWhenCollapsed * 3 + pad * 2 : min(bounds.width - 28, 440)
    }

    /// The three icons kept when collapsed: the current one and its neighbours.
    private var collapsedRange: Range<Int> {
        let lo = min(max(0, selectedIndex - 1), max(0, items.count - 3))
        return lo..<min(items.count, lo + 3)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = barWidth
        let barFrame = CGRect(x: (bounds.width - width) / 2, y: 0, width: width, height: Self.barHeight)
        glass.frame = barFrame
        shadowView.frame = barFrame
        shadowView.layer.shadowPath = UIBezierPath(roundedRect: shadowView.bounds, cornerRadius: Self.barHeight / 2).cgPath

        let visibleCount = isCollapsed ? collapsedRange.count : items.count
        let cell = (width - pad * 2) / CGFloat(max(visibleCount, 1))
        var x = pad
        for (i, button) in buttons.enumerated() {
            let visible = !isCollapsed || collapsedRange.contains(i)
            let w = visible ? cell : 0
            button.bounds = CGRect(x: 0, y: 0, width: max(w, 1), height: Self.barHeight)
            button.center = CGPoint(x: x + w / 2, y: Self.barHeight / 2)
            if !button.isHighlighted {
                button.transform = visible ? .identity : CGAffineTransform(scaleX: 0.4, y: 0.4)
            }
            button.alpha = visible ? 1 : 0
            button.isUserInteractionEnabled = visible
            button.accessibilityElementsHidden = !visible
            x += w
        }

        let selected = buttons[selectedIndex]
        let hw = min(cell - 8, 56), hh: CGFloat = 44
        highlight.bounds = CGRect(x: 0, y: 0, width: hw, height: hh)
        highlight.center = selected.center
        highlight.layer.cornerRadius = hh / 2
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        !hiddenForKeyboard && glass.frame.insetBy(dx: -4, dy: -8).contains(point)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        updateBorder()
    }

    private func updateBorder() {
        let dark = traitCollection.userInterfaceStyle == .dark
        glass.layer.borderColor = (dark ? UIColor.white.withAlphaComponent(0.14) : UIColor.black.withAlphaComponent(0.08)).cgColor
    }

    private func refreshIcons() {
        for (i, button) in buttons.enumerated() {
            let on = i == selectedIndex
            let config = UIImage.SymbolConfiguration(pointSize: 21, weight: on ? .semibold : .regular)
            let name = items[i].icon
            let image = (on ? UIImage(systemName: name + ".fill", withConfiguration: config) : nil)
                ?? UIImage(systemName: name, withConfiguration: config)
            button.setImage(image, for: .normal)
            button.tintColor = on ? Theme.accent : UIColor.label.withAlphaComponent(0.6)
        }
    }

    // MARK: State

    func select(_ index: Int, animated: Bool = true) {
        guard index >= 0, index < items.count else { return }
        let changed = index != selectedIndex
        selectedIndex = index
        refreshIcons()
        if changed && animated {
            let button = buttons[index]
            if !Motion.reduced {
                button.imageView?.transform = CGAffineTransform(scaleX: 0.7, y: 0.7)
                Motion.spring(0.5, damping: 0.5) { button.imageView?.transform = .identity }
            }
        }
        isCollapsed = false
        setNeedsLayout()
        Motion.spring(0.55, damping: 0.8) { self.layoutIfNeeded() }
        if changed && animated {
            // let the highlight arrive, then ring out from it
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                guard let self else { return }
                Motion.echo(in: self.layer, at: self.convert(self.buttons[index].center, from: self.glass.contentView),
                            color: Theme.accent)
            }
        }
        scheduleCollapse(after: 2.6)
    }

    func setCollapsed(_ collapsed: Bool) {
        guard collapsed != isCollapsed else { return }
        isCollapsed = collapsed
        if collapsed { collapseTimer?.invalidate() } else { scheduleCollapse(after: 4) }
        UISelectionFeedbackGenerator().selectionChanged()
        setNeedsLayout()
        Motion.spring(0.55, damping: 0.78) { self.layoutIfNeeded() }
    }

    /// Called as the page scrolls (dy > 0 = scrolling down).
    func pageScrolled(dy: CGFloat, y: CGFloat) {
        if dy > 6 && y > 40 { setCollapsed(true) }
        else if dy < -10 { setCollapsed(false) }
    }

    func setHiddenForKeyboard(_ hidden: Bool) {
        guard hidden != hiddenForKeyboard else { return }
        hiddenForKeyboard = hidden
        Motion.spring(0.45, damping: 0.9) {
            self.alpha = hidden ? 0 : 1
            self.transform = hidden ? CGAffineTransform(translationX: 0, y: 40) : .identity
        }
    }

    /// Slides up from below when the app first opens.
    func playEntrance() {
        guard !Motion.reduced else { return }
        transform = CGAffineTransform(translationX: 0, y: 90).scaledBy(x: 0.9, y: 0.9)
        alpha = 0
        Motion.spring(0.7, damping: 0.72, delay: 0.15) {
            self.transform = .identity
            self.alpha = 1
        }
    }

    private func scheduleCollapse(after seconds: TimeInterval) {
        collapseTimer?.invalidate()
        collapseTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            self?.setCollapsed(true)
        }
    }

    // MARK: Touch

    @objc private func tapped(_ sender: UIButton) {
        let index = sender.tag
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if isCollapsed && index == selectedIndex && index != items.count - 1 {
            setCollapsed(false)   // tapping the small dock opens it
            return
        }
        if index == items.count - 1 {
            Motion.echo(in: layer, at: convert(sender.center, from: glass.contentView), color: Theme.accent, rings: 1)
            onLauncher?()
            return
        }
        onSelect?(index)
    }

    @objc private func held(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        onLauncher?()
    }
}

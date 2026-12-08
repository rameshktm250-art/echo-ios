import UIKit

/// Small, quick animations used all around the app. Everything respects "Reduce Motion".
enum Motion {
    static var reduced: Bool { UIAccessibility.isReduceMotionEnabled }

    /// Springy and short: the app's default feel.
    static func spring(_ duration: TimeInterval = 0.5,
                       damping: CGFloat = 0.78,
                       delay: TimeInterval = 0,
                       _ animations: @escaping () -> Void,
                       completion: ((Bool) -> Void)? = nil) {
        if reduced {
            UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction],
                           animations: animations, completion: completion)
            return
        }
        UIView.animate(withDuration: duration, delay: delay, usingSpringWithDamping: damping,
                       initialSpringVelocity: 0.4, options: [.beginFromCurrentState, .allowUserInteraction],
                       animations: animations, completion: completion)
    }

    /// Fade in while rising a few points (pages, sheets, empty states).
    static func rise(_ view: UIView, by distance: CGFloat = 14, delay: TimeInterval = 0) {
        view.alpha = 0
        view.transform = reduced ? .identity : CGAffineTransform(translationX: 0, y: distance)
        spring(0.55, damping: 0.85, delay: delay) {
            view.alpha = 1
            view.transform = .identity
        }
    }

    /// Pop in from slightly smaller (tiles, badges).
    static func pop(_ view: UIView, delay: TimeInterval = 0) {
        view.alpha = 0
        view.transform = reduced ? .identity : CGAffineTransform(scaleX: 0.82, y: 0.82)
        spring(0.5, damping: 0.68, delay: delay) {
            view.alpha = 1
            view.transform = .identity
        }
    }

    /// The ECHO signature: rings spreading out from a point, like a sound echo.
    static func echo(in layer: CALayer, at center: CGPoint, color: UIColor, radius: CGFloat = 22, rings: Int = 2) {
        guard !reduced else { return }
        for i in 0..<rings {
            let ring = CAShapeLayer()
            ring.path = UIBezierPath(ovalIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)).cgPath
            ring.position = center
            ring.fillColor = UIColor.clear.cgColor
            ring.strokeColor = color.cgColor
            ring.lineWidth = 2
            ring.opacity = 0
            layer.addSublayer(ring)

            let scale = CABasicAnimation(keyPath: "transform.scale")
            scale.fromValue = 0.55
            scale.toValue = 1.75
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0, 0.7, 0]
            fade.keyTimes = [0, 0.15, 1]
            let group = CAAnimationGroup()
            group.animations = [scale, fade]
            group.duration = 0.75
            group.beginTime = CACurrentMediaTime() + Double(i) * 0.14
            group.timingFunction = CAMediaTimingFunction(name: .easeOut)
            group.fillMode = .backwards
            ring.add(group, forKey: "echo")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8 + Double(i) * 0.14) { ring.removeFromSuperlayer() }
        }
    }
}

/// A button that squishes when pressed and springs back.
class PressableButton: UIButton {
    var pressedScale: CGFloat = 0.88

    override var isHighlighted: Bool {
        didSet {
            guard oldValue != isHighlighted else { return }
            let target: CGAffineTransform = isHighlighted ? CGAffineTransform(scaleX: pressedScale, y: pressedScale) : .identity
            Motion.spring(isHighlighted ? 0.25 : 0.45, damping: isHighlighted ? 1 : 0.55) { self.transform = target }
        }
    }
}

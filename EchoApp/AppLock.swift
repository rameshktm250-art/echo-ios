import UIKit
import LocalAuthentication

/// Optional Face ID / Touch ID / passcode lock (turn it on in More → App).
/// When on, ECHO is hidden in the app switcher and asks to unlock each time you come back.
final class AppLock {
    private static let enabledKey = "appLockEnabled"

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    static var isAvailable: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    static var biometryName: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .touchID: return "Touch ID"
        case .faceID: return "Face ID"
        default: return "Passcode"
        }
    }

    private weak var window: UIWindow?
    private var overlay: LockOverlayView?
    private var isAuthenticating = false
    private var autoPrompted = false

    func attach(to window: UIWindow) {
        self.window = window
    }

    func lockIfNeeded() {
        autoPrompted = false
        guard Self.isEnabled, overlay == nil, let window else { return }
        let cover = LockOverlayView(frame: window.bounds)
        cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        cover.onUnlock = { [weak self] in self?.authenticate() }
        window.addSubview(cover)
        overlay = cover
        cover.animateIn()
    }

    func bringToFront() {
        if let overlay { window?.bringSubviewToFront(overlay) }
    }

    /// Prompts once automatically per return to the app; after a cancel the Unlock button is used.
    func authenticateIfNeeded() {
        guard overlay != nil, !autoPrompted else { return }
        autoPrompted = true
        authenticate()
    }

    private func authenticate() {
        guard !isAuthenticating, overlay != nil else { return }
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            unlock()   // no passcode set on the phone: never trap the user
            return
        }
        isAuthenticating = true
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock ECHO") { success, _ in
            DispatchQueue.main.async {
                self.isAuthenticating = false
                if success { self.unlock() }
            }
        }
    }

    private func unlock() {
        guard let cover = overlay else { return }
        overlay = nil
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        Motion.spring(0.4, damping: 1, {
            cover.alpha = 0
            cover.transform = Motion.reduced ? .identity : CGAffineTransform(scaleX: 1.08, y: 1.08)
        }, completion: { _ in cover.removeFromSuperview() })
    }
}

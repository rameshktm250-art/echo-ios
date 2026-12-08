import UIKit
import WebKit
import SafariServices
import QuickLook

/// Shared WebKit setup: one process pool and the persistent data store, so every tab shares the same ECHO sign-in.
enum WebKitShared {
    static let processPool = WKProcessPool()

    /// Creating one web view up front initialises the cookie store before we restore cookies into it.
    static let warmUp: WKWebView = WKWebView(frame: .zero, configuration: makeConfiguration())

    static func makeConfiguration() -> WKWebViewConfiguration {
        let config = WKWebViewConfiguration()
        config.processPool = processPool
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.applicationNameForUserAgent = AppConfig.userAgentSuffix
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        config.defaultWebpagePreferences.preferredContentMode = .mobile
        config.dataDetectorTypes = [.phoneNumber, .link]

        // Lets the ECHO site know it is running inside the iOS app (adds class "echo-ios-app" to <html>).
        let marker = WKUserScript(
            source: "window.ECHO_IOS_APP = true; document.documentElement.classList.add('echo-ios-app');",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true)
        config.userContentController.addUserScript(marker)
        config.userContentController.addUserScript(WKUserScript(source: dockScript, injectionTime: .atDocumentStart,
                                                                forMainFrameOnly: true))
        return config
    }
}

extension WebKitShared {
    /// Runs inside every ECHO page:
    /// • reports scrolling (the page itself or any inner panel) so the dock can shrink / grow;
    /// • leaves room at the bottom of the page and of bottom-touching panels so the floating dock never covers content.
    static let dockScript = """
    (function(){
      var pending = 0, lastY = 0, raf = 0;
      document.addEventListener('scroll', function(e){
        var t = (e.target === document) ? document.scrollingElement : e.target;
        if (!t || t.scrollTop === undefined) return;
        var y = t.scrollTop, prev = t.__echoY || 0; t.__echoY = y;
        pending += (y - prev); lastY = y;
        if (!raf) raf = requestAnimationFrame(function(){
          raf = 0;
          if (Math.abs(pending) >= 2 && window.webkit && webkit.messageHandlers.echoScroll)
            webkit.messageHandlers.echoScroll.postMessage({dy: pending, y: lastY});
          pending = 0;
        });
      }, {capture: true, passive: true});

      window.__echoPad = 0;
      var busy = false;
      function pad(){
        busy = false;
        var p = window.__echoPad; if (!p || !document.body) return;
        document.documentElement.style.setProperty('--echo-dock-space', p + 'px');
        document.body.style.setProperty('padding-bottom', p + 'px', 'important');
        var h = window.innerHeight, all = document.body.querySelectorAll('*');
        for (var i = 0; i < all.length && i < 4000; i++) {
          var el = all[i]; if (el.__echoPadded) continue;
          var cs = getComputedStyle(el);
          if (!/(auto|scroll)/.test(cs.overflowY) || el.scrollHeight <= el.clientHeight + 4) continue;
          var r = el.getBoundingClientRect();
          if (r.height < 120 || r.bottom < h - 8) continue;
          el.__echoPadded = true;
          el.style.setProperty('padding-bottom', (parseFloat(cs.paddingBottom) || 0) + p + 'px', 'important');
        }
      }
      window.__echoSetDockSpace = function(px){ window.__echoPad = px; pad(); };
      function soon(){ if (!busy) { busy = true; setTimeout(pad, 350); } }
      new MutationObserver(soon).observe(document, {childList: true, subtree: true});
      window.addEventListener('resize', soon);
    })();
    """
}

/// Forwards page messages without WebKit keeping the page controller alive.
private final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}

final class WebViewController: UIViewController {
    /// Height of the floating dock area to keep clear at the bottom (0 = no dock on this page).
    var floatingDockSpace: CGFloat = 0
    /// Page scrolled: (dy, y). Used by the dock.
    var onScroll: ((CGFloat, CGFloat) -> Void)?

    let webView: WKWebView
    private var homeURL: URL?
    private var pendingURL: URL?
    private let isRoot: Bool
    private let isPopup: Bool
    private let fixedTitle: String?

    private let progressBar = UIProgressView(progressViewStyle: .bar)
    private let refresher = UIRefreshControl()
    private let offlineView = OfflineView()
    private var observations: [NSKeyValueObservation] = []
    private var hasLoadedOnce = false
    private var failedURL: URL?
    private var previewURL: URL?
    private var downloadDestinations: [ObjectIdentifier: URL] = [:]

    /// A normal page (a tab, or a page opened from "More").
    init(url: URL, title: String?, isRoot: Bool) {
        webView = WKWebView(frame: .zero, configuration: WebKitShared.makeConfiguration())
        homeURL = url
        self.isRoot = isRoot
        isPopup = false
        fixedTitle = title
        super.init(nibName: nil, bundle: nil)
        commonInit()
        webView.configuration.userContentController.add(WeakScriptHandler(self), name: "echoScroll")
    }

    deinit {
        if !isPopup { webView.configuration.userContentController.removeScriptMessageHandler(forName: "echoScroll") }
    }

    /// A popup window the site opened (window.open / target=_blank). WebKit gives us the web view to use.
    init(popupWebView: WKWebView) {
        webView = popupWebView
        homeURL = nil
        isRoot = false
        isPopup = true
        fixedTitle = nil
        super.init(nibName: nil, bundle: nil)
        commonInit()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func commonInit() {
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsLinkPreview = true
        webView.isOpaque = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.keyboardDismissMode = .interactive
        navigationItem.title = fixedTitle
    }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        applyBackground(Theme.prefersDark ? Theme.darkBackground : .white)

        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)

        progressBar.translatesAutoresizingMaskIntoConstraints = false
        progressBar.progressTintColor = Theme.accent
        progressBar.trackTintColor = .clear
        view.addSubview(progressBar)

        offlineView.translatesAutoresizingMaskIntoConstraints = false
        offlineView.isHidden = true
        offlineView.onRetry = { [weak self] in self?.retry() }
        view.addSubview(offlineView)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: guide.topAnchor),
            webView.bottomAnchor.constraint(equalTo: floatingDockSpace > 0 ? view.bottomAnchor : guide.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: guide.trailingAnchor),

            progressBar.topAnchor.constraint(equalTo: guide.topAnchor),
            progressBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            progressBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            progressBar.heightAnchor.constraint(equalToConstant: 2),

            offlineView.topAnchor.constraint(equalTo: guide.topAnchor),
            offlineView.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
            offlineView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            offlineView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])

        refresher.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        webView.scrollView.refreshControl = refresher

        observations = [
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] webView, _ in
                self?.updateProgress(webView.estimatedProgress)
            },
            webView.observe(\.title, options: [.new]) { [weak self] webView, _ in
                guard let self, !self.isRoot, let title = webView.title, !title.isEmpty else { return }
                self.navigationItem.title = title
            },
        ]

        if isPopup {
            navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(closePopup))
        }
        if !isRoot {
            navigationItem.rightBarButtonItem = UIBarButtonItem(title: nil,
                                                                image: UIImage(systemName: "ellipsis.circle"),
                                                                primaryAction: nil,
                                                                menu: pageMenu())
        }

        if !isPopup && !Motion.reduced {
            webView.alpha = 0
            // never leave a blank screen if the site is slow
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in self?.revealPage() }
        }

        if let url = pendingURL ?? homeURL, !isPopup {
            pendingURL = nil
            webView.load(URLRequest(url: url))
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // Tab pages use ECHO's own header, so the native bar is hidden there.
        if !isPopup { navigationController?.setNavigationBarHidden(isRoot, animated: animated) }
    }

    // MARK: Public

    func load(_ url: URL) {
        if isViewLoaded {
            offlineView.isHidden = true
            webView.load(URLRequest(url: url))
        } else {
            pendingURL = url   // opened before the tab was ever shown
        }
    }

    func goHome() {
        guard let homeURL else { return }
        if isViewLoaded { load(homeURL) }
    }

    // MARK: Actions

    @objc private func pullToRefresh() {
        if webView.url == nil, let url = failedURL ?? homeURL {
            webView.load(URLRequest(url: url))
        } else {
            webView.reload()
        }
    }

    private func retry() {
        offlineView.isHidden = true
        if let url = failedURL ?? webView.url ?? homeURL { webView.load(URLRequest(url: url)) }
    }

    @objc private func closePopup() {
        dismiss(animated: true)
    }

    private func pageMenu() -> UIMenu {
        UIMenu(children: [
            UIAction(title: "Reload", image: UIImage(systemName: "arrow.clockwise")) { [weak self] _ in
                self?.webView.reload()
            },
            UIAction(title: "Share Link", image: UIImage(systemName: "square.and.arrow.up")) { [weak self] _ in
                guard let self, let url = self.webView.url else { return }
                let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                sheet.popoverPresentationController?.barButtonItem = self.navigationItem.rightBarButtonItem
                self.topPresenter().present(sheet, animated: true)
            },
            UIAction(title: "Open in Safari", image: UIImage(systemName: "safari")) { [weak self] _ in
                guard let url = self?.webView.url else { return }
                UIApplication.shared.open(url)
            },
        ])
    }

    // MARK: Helpers

    private var revealed = false
    private func revealPage() {
        guard !revealed, isViewLoaded else { return }
        revealed = true
        guard webView.alpha < 1 else { return }
        Motion.rise(webView, by: 18)
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        sendDockSpace()
    }

    /// Tells the page how much room to leave for the dock (dock + home-indicator area).
    private func sendDockSpace() {
        guard floatingDockSpace > 0, isViewLoaded else { return }
        let px = Int(floatingDockSpace + view.safeAreaInsets.bottom)
        webView.evaluateJavaScript("window.__echoSetDockSpace && window.__echoSetDockSpace(\(px))", completionHandler: nil)
    }

    private func updateProgress(_ value: Double) {
        progressBar.setProgress(Float(value), animated: value > Double(progressBar.progress))
        let done = value >= 1.0
        UIView.animate(withDuration: 0.25, delay: done ? 0.2 : 0, options: [.beginFromCurrentState]) {
            self.progressBar.alpha = done ? 0 : 1
        } completion: { _ in
            if done { self.progressBar.setProgress(0, animated: false) }
        }
    }

    private func applyBackground(_ color: UIColor) {
        view.backgroundColor = color
        webView.backgroundColor = color
        webView.scrollView.backgroundColor = color
        webView.underPageBackgroundColor = color
    }

    /// Match the app's status bar, tab bar and background to the theme ECHO is showing (light or dark).
    private func syncThemeWithPage() {
        let js = """
        (function(){var b=getComputedStyle(document.body).backgroundColor;
        if(!b||b==='rgba(0, 0, 0, 0)'||b==='transparent'){b=getComputedStyle(document.documentElement).backgroundColor}
        return b||''})()
        """
        webView.evaluateJavaScript(js) { [weak self] result, _ in
            guard let self, let css = result as? String, let color = Self.parseCSSColor(css) else { return }
            self.applyBackground(color.color)
            guard !self.isPopup else { return }
            let dark = color.luminance < 0.5
            Theme.prefersDark = dark
            self.view.window?.overrideUserInterfaceStyle = dark ? .dark : .light
        }
    }

    private static func parseCSSColor(_ css: String) -> (color: UIColor, luminance: CGFloat)? {
        guard css.lowercased().hasPrefix("rgb") else { return nil }
        let numbers = css
            .components(separatedBy: CharacterSet(charactersIn: "0123456789.").inverted)
            .compactMap { Double($0) }
        guard numbers.count >= 3 else { return nil }
        if numbers.count >= 4, numbers[3] == 0 { return nil }
        let r = CGFloat(numbers[0] / 255), g = CGFloat(numbers[1] / 255), b = CGFloat(numbers[2] / 255)
        return (UIColor(red: r, green: g, blue: b, alpha: 1), 0.299 * r + 0.587 * g + 0.114 * b)
    }

    private func topPresenter() -> UIViewController {
        var top: UIViewController = self
        while let presented = top.presentedViewController, !presented.isBeingDismissed { top = presented }
        return top
    }

    /// Presents an alert if possible; if the page isn't on screen, calls `fallback` instead (WebKit requires an answer).
    private func presentAlert(_ alert: UIAlertController, fallback: () -> Void) {
        guard viewIfLoaded?.window != nil else { return fallback() }
        let presenter = topPresenter()
        alert.popoverPresentationController?.sourceView = presenter.view
        presenter.present(alert, animated: true)
    }

    private func openExternally(_ url: URL) {
        // Google Meet, Calendar, Drive etc. open in their own apps when installed, otherwise in an in-app Safari sheet.
        UIApplication.shared.open(url, options: [.universalLinksOnly: true]) { [weak self] opened in
            guard !opened, let self else { return }
            let scheme = url.scheme?.lowercased()
            guard scheme == "http" || scheme == "https" else { return }
            let safari = SFSafariViewController(url: url)
            safari.preferredControlTintColor = Theme.accent
            safari.dismissButtonStyle = .done
            self.topPresenter().present(safari, animated: true)
        }
    }

    private func showError(_ error: Error, for url: URL?) {
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return }
        if ns.domain == "WebKitErrorDomain" && (ns.code == 102 || ns.code == 204) { return } // handled by a download / plug-in
        failedURL = url ?? failedURL
        let offline: Set<Int> = [NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost,
                                 NSURLErrorTimedOut, NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost,
                                 NSURLErrorDNSLookupFailed, NSURLErrorDataNotAllowed, NSURLErrorInternationalRoamingOff]
        if !hasLoadedOnce || (ns.domain == NSURLErrorDomain && offline.contains(ns.code)) {
            offlineView.configure(isOffline: ns.domain == NSURLErrorDomain && offline.contains(ns.code),
                                  detail: ns.localizedDescription)
            if offlineView.isHidden {
                offlineView.isHidden = false
                Motion.rise(offlineView)
            }
            revealPage()
        }
    }

    private func showPreview(of fileURL: URL) {
        previewURL = fileURL
        let preview = QLPreviewController()
        preview.dataSource = self
        topPresenter().present(preview, animated: true)
    }
}

// MARK: - Navigation

extension WebViewController: WKNavigationDelegate {
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { return decisionHandler(.cancel) }

        if navigationAction.shouldPerformDownload { return decisionHandler(.download) }

        let scheme = url.scheme?.lowercased() ?? ""
        if ["about", "blob", "data", "javascript"].contains(scheme) { return decisionHandler(.allow) }
        if scheme != "http" && scheme != "https" {
            // mailto:, tel:, sms:, maps, other apps
            UIApplication.shared.open(url)
            return decisionHandler(.cancel)
        }

        // Embedded content (iframes, previews) always loads in place.
        if let frame = navigationAction.targetFrame, !frame.isMainFrame { return decisionHandler(.allow) }

        if AppConfig.isInApp(host: url.host) { return decisionHandler(.allow) }

        openExternally(url)
        decisionHandler(.cancel)
        if isPopup && !hasLoadedOnce { dismiss(animated: true) }
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if let http = navigationResponse.response as? HTTPURLResponse,
           let disposition = http.value(forHTTPHeaderField: "Content-Disposition"),
           disposition.lowercased().contains("attachment") {
            return decisionHandler(.download)
        }
        if !navigationResponse.canShowMIMEType { return decisionHandler(.download) }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        offlineView.isHidden = true
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        revealPage()
        sendDockSpace()
        hasLoadedOnce = true
        failedURL = nil
        offlineView.isHidden = true
        refresher.endRefreshing()
        syncThemeWithPage()
        CookieVault.save()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        refresher.endRefreshing()
        let failing = (error as NSError).userInfo[NSURLErrorFailingURLErrorKey] as? URL
        showError(error, for: failing ?? webView.url)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        refresher.endRefreshing()
        showError(error, for: webView.url)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // iOS may kill a background page to save memory; just bring it back.
        if webView.url != nil { webView.reload() } else { goHome() }
    }
}

// MARK: - Popups, alerts, permissions

extension WebViewController: WKUIDelegate {
    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        let url = navigationAction.request.url
        let isBlank = url == nil || url?.absoluteString.isEmpty == true || url?.scheme == "about"

        if let url, !isBlank, !AppConfig.isInApp(host: url.host) {
            openExternally(url)
            return nil
        }

        // ECHO page or Google sign-in in a new window: show it as a sheet so window.opener keeps working.
        let popupWebView = WKWebView(frame: .zero, configuration: configuration)
        let popup = WebViewController(popupWebView: popupWebView)
        let nav = UINavigationController(rootViewController: popup)
        topPresenter().present(nav, animated: true)
        return popupWebView
    }

    func webViewDidClose(_ webView: WKWebView) {
        if isPopup { dismiss(animated: true) }
    }

    func webView(_ webView: WKWebView,
                 runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping () -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        presentAlert(alert, fallback: completionHandler)
    }

    func webView(_ webView: WKWebView,
                 runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        presentAlert(alert) { completionHandler(false) }
    }

    func webView(_ webView: WKWebView,
                 runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (String?) -> Void) {
        let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        alert.addTextField { $0.text = defaultText }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(nil) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak alert] _ in
            completionHandler(alert?.textFields?.first?.text ?? "")
        })
        presentAlert(alert) { completionHandler(nil) }
    }

    /// Camera / microphone for ECHO pages (e.g. profile photos, scanning documents) without a second web prompt.
    func webView(_ webView: WKWebView,
                 requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo,
                 type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(AppConfig.isOwnDomain(origin.host) ? .grant : .prompt)
    }
}

// MARK: - Downloads (exports, attachments, PDFs, blob downloads)

extension WebViewController: WKDownloadDelegate {
    func download(_ download: WKDownload,
                  decideDestinationUsing response: URLResponse,
                  suggestedFilename: String,
                  completionHandler: @escaping (URL?) -> Void) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = suggestedFilename.isEmpty ? "download" : suggestedFilename
        let destination = folder.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: destination)
        downloadDestinations[ObjectIdentifier(download)] = destination
        completionHandler(destination)
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let file = downloadDestinations.removeValue(forKey: ObjectIdentifier(download)) else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        showPreview(of: file)   // Preview has Share / Save to Files / Print
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        downloadDestinations.removeValue(forKey: ObjectIdentifier(download))
        let alert = UIAlertController(title: "Download failed", message: error.localizedDescription, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        presentAlert(alert) {}
    }
}

extension WebViewController: QLPreviewControllerDataSource {
    func numberOfPreviewItems(in controller: QLPreviewController) -> Int {
        previewURL == nil ? 0 : 1
    }

    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
        (previewURL ?? FileManager.default.temporaryDirectory) as NSURL
    }
}

// MARK: - Messages from the page

extension WebViewController: WKScriptMessageHandler {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "echoScroll", let body = message.body as? [String: Any] else { return }
        let dy = (body["dy"] as? NSNumber)?.doubleValue ?? 0
        let y = (body["y"] as? NSNumber)?.doubleValue ?? 0
        onScroll?(CGFloat(dy), CGFloat(y))
    }
}

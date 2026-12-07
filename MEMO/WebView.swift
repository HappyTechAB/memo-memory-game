import SwiftUI
import WebKit

#if canImport(UIKit)
import UIKit

// UIViewControllerRepresentable is used (not UIViewRepresentable) so that
// UIKit auto-layout constraints can pin the WKWebView to the view's edges
// reliably — UIViewRepresentable sizing was inconsistent with SwiftUI safe areas.
struct WebView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> WebViewController {
        WebViewController()
    }
    func updateUIViewController(_ uiViewController: WebViewController, context: Context) {}
}

class WebViewController: UIViewController {
    private let navDelegate = NavDelegate()
    var isDark: Bool = false {
        didSet { setNeedsStatusBarAppearanceUpdate() }
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return isDark ? .lightContent : .darkContent
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        let wv = buildWebView(delegate: navDelegate)
        wv.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(wv)
        NSLayoutConstraint.activate([
            wv.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            wv.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            wv.topAnchor.constraint(equalTo: view.topAnchor),
            wv.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        NotificationCenter.default.addObserver(
            self, selector: #selector(themeDidChange(_:)),
            name: .memoThemeChanged, object: nil)
    }

    @objc private func themeDidChange(_ n: Notification) {
        isDark = n.userInfo?["isDark"] as? Bool ?? false
    }
}

#else
import AppKit

struct WebView: NSViewRepresentable {
    func makeCoordinator() -> NavDelegate { NavDelegate() }
    func makeNSView(context: NSViewRepresentableContext<WebView>) -> WKWebView {
        buildWebView(delegate: context.coordinator)
    }
    func updateNSView(_ nsView: WKWebView, context: NSViewRepresentableContext<WebView>) {}
}
#endif

class NavDelegate: NSObject, WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        print("[WebView] provisional navigation failed: \(error)")
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        print("[WebView] navigation failed: \(error)")
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        print("[WebView] finished loading: \(webView.url?.absoluteString ?? "nil")")
        #if canImport(UIKit)
        // WKWebView resets zoom scales after page load — override here too
        webView.scrollView.minimumZoomScale = 1.0
        webView.scrollView.maximumZoomScale = 1.0
        webView.scrollView.zoomScale = 1.0
        #endif
    }
}

#if canImport(UIKit)
extension Notification.Name {
    static let memoThemeChanged = Notification.Name("memoThemeChanged")
}

// Receives "light" / "dark" from the HTML theme toggle and keeps
// the native WKWebView background in sync so safe-area gaps never flash.
private class ThemeHandler: NSObject, WKScriptMessageHandler {
    weak var webView: WKWebView?

    static let lightBg = UIColor(red: 0xbc/255.0, green: 0xd1/255.0, blue: 0xe3/255.0, alpha: 1)
    static let darkBg  = UIColor(red: 0x65/255.0, green: 0x1a/255.0, blue: 0x41/255.0, alpha: 1)

    func userContentController(_ userContentController: WKUserContentController,
                                didReceive message: WKScriptMessage) {
        guard let wv = webView, let theme = message.body as? String else { return }
        let isDark = theme == "dark"
        let bg = isDark ? ThemeHandler.darkBg : ThemeHandler.lightBg
        wv.scrollView.backgroundColor = bg
        wv.backgroundColor = bg
        wv.window?.backgroundColor = bg
        NotificationCenter.default.post(name: .memoThemeChanged, object: nil,
                                        userInfo: ["isDark": isDark])
    }
}
#endif

private func buildWebView(delegate: NavDelegate) -> WKWebView {
    let config = WKWebViewConfiguration()

    // Non-persistent data store: no WebKit cache between launches,
    // so the latest memory.html in the bundle is always loaded fresh.
    config.websiteDataStore = WKWebsiteDataStore.nonPersistent()

    // Must be set on config BEFORE WKWebView is created
#if canImport(UIKit)
    config.allowsInlineMediaPlayback = true
    config.mediaTypesRequiringUserActionForPlayback = []

    let themeHandler = ThemeHandler()
    config.userContentController.add(themeHandler, name: "themeChanged")
    // viewController is set below after the WKWebView is created
#endif

    let removeFrame = WKUserScript(
        source: """
            var h = document.documentElement.style;
            h.setProperty('display',    'block', 'important');
            h.setProperty('width',      '100%',  'important');
            h.setProperty('height',     '100%',  'important');
            h.setProperty('min-height', '0',     'important');
            h.setProperty('overflow',   'hidden', 'important');
            var bg = getComputedStyle(document.body).getPropertyValue('--bg').trim();
            h.setProperty('background', bg || '#bcd1e3', 'important');
            var b = document.body.style;
            b.setProperty('width',         '100%',   'important');
            b.setProperty('height',        '100%',   'important');
            b.setProperty('margin',        '0',      'important');
            b.setProperty('padding',       '0',      'important');
            b.setProperty('overflow',      'hidden', 'important');
            b.setProperty('flex-shrink',   '1',      'important');
            b.setProperty('border-radius', '0',      'important');
            b.setProperty('box-shadow',    'none',   'important');
            b.setProperty('transform',     'none',   'important');
            // Keep html background in sync when theme toggles;
            // also post "light"/"dark" so the native layer can match.
            new MutationObserver(function(){
              var isDark = document.body.classList.contains('dark');
              var bg = getComputedStyle(document.body).getPropertyValue('--bg').trim();
              document.documentElement.style.setProperty('background', bg, 'important');
              if (window.webkit && window.webkit.messageHandlers &&
                  window.webkit.messageHandlers.themeChanged) {
                window.webkit.messageHandlers.themeChanged.postMessage(isDark ? 'dark' : 'light');
              }
            }).observe(document.body, {attributes:true, attributeFilter:['class']});
            var st = document.createElement('style');
            st.textContent = [
              '::-webkit-scrollbar{display:none!important}',
              '*{scrollbar-width:none!important;-ms-overflow-style:none!important}',
              // grain position:absolute keeps it inside body stacking context so
              // mix-blend-mode:multiply blends against --bg, not the WebView GPU root layer
              'body{position:relative!important;isolation:isolate!important}',
              '.grain{position:absolute!important}',
              // Keep scrollbars hidden
              'html{overflow:hidden!important}'
            ].join('');
            document.head.appendChild(st);
            // Disable double-tap zoom
            var vp = document.querySelector('meta[name=viewport]');
            if(vp) vp.content = 'width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no, viewport-fit=cover';
            // Fire initial theme so the native background is correct on first load
            // (the MutationObserver only fires on changes, not on initial state).
            (function(){
              var isDark = document.body.classList.contains('dark');
              if (window.webkit && window.webkit.messageHandlers &&
                  window.webkit.messageHandlers.themeChanged) {
                window.webkit.messageHandlers.themeChanged.postMessage(isDark ? 'dark' : 'light');
              }
            })();
        """,
        injectionTime: .atDocumentEnd,
        forMainFrameOnly: true
    )
    config.userContentController.addUserScript(removeFrame)

    let webView = WKWebView(frame: .zero, configuration: config)
    webView.navigationDelegate = delegate

#if canImport(UIKit)
    webView.scrollView.bounces = false
    webView.scrollView.isScrollEnabled = false
    webView.scrollView.minimumZoomScale = 1.0   // prevent pinch/double-tap zoom
    webView.scrollView.maximumZoomScale = 1.0
    webView.scrollView.showsVerticalScrollIndicator = false
    webView.scrollView.showsHorizontalScrollIndicator = false
    // Match --bg light theme so no flash before HTML renders
    let bgColor = UIColor(red: 0xbc/255.0, green: 0xd1/255.0, blue: 0xe3/255.0, alpha: 1)
    webView.scrollView.backgroundColor = bgColor
    webView.backgroundColor = bgColor
    webView.isOpaque = true

    // Give the handler a weak back-reference so it can update colors
    themeHandler.webView = webView
#endif

    // Load from app bundle (folder reference: bundle/web/memory.html)
    let htmlPath = Bundle.main.bundlePath + "/web/memory.html"
    let htmlURL = URL(fileURLWithPath: htmlPath)
    if FileManager.default.fileExists(atPath: htmlPath) {
        print("[WebView] loading from bundle: \(htmlPath)")
        let webDir = htmlURL.deletingLastPathComponent()
        webView.loadFileURL(htmlURL, allowingReadAccessTo: webDir)
    } else {
        print("[WebView] bundle file not found, falling back to remote")
        if let remoteURL = URL(string: "https://happytechab.github.io/memo-site/memory.html") {
            webView.load(URLRequest(url: remoteURL))
        }
    }

    return webView
}

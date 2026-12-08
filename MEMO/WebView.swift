import SwiftUI
import WebKit

#if canImport(UIKit)
import UIKit

struct WebView: UIViewRepresentable {
    func makeCoordinator() -> NavDelegate { NavDelegate() }
    func makeUIView(context: UIViewRepresentableContext<WebView>) -> WKWebView {
        buildWebView(delegate: context.coordinator)
    }
    func updateUIView(_ uiView: WKWebView, context: UIViewRepresentableContext<WebView>) {}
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
    weak var webView: WKWebView?
    private var joinObserver: NSObjectProtocol?

    override init() {
        super.init()
        joinObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name("MemoJoinRoom"), object: nil, queue: .main
        ) { [weak self] note in
            guard let code = note.object as? String,
                  let wv = self?.webView else { return }
            // Sanitize code — alphanumerics only
            let safe = String(code.unicodeScalars.filter {
                CharacterSet.alphanumerics.contains($0)
            })
            wv.evaluateJavaScript(
                "window.handleJoinCode && window.handleJoinCode('\(safe)')"
            ) { _, _ in }
        }
    }

    deinit {
        if let o = joinObserver { NotificationCenter.default.removeObserver(o) }
    }

    func webView(_ webView: WKWebView,
                 didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        print("[WebView] provisional navigation failed: \(error)")
    }
    func webView(_ webView: WKWebView,
                 didFail navigation: WKNavigation!,
                 withError error: Error) {
        print("[WebView] navigation failed: \(error)")
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        print("[WebView] finished loading: \(webView.url?.absoluteString ?? "nil")")
        #if canImport(UIKit)
        webView.scrollView.minimumZoomScale = 1.0
        webView.scrollView.maximumZoomScale = 1.0
        webView.scrollView.zoomScale = 1.0
        webView.scrollView.showsHorizontalScrollIndicator = false
        webView.scrollView.showsVerticalScrollIndicator = false
        #endif
    }
}

#if canImport(UIKit)
private func srgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> UIColor {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    return UIColor(cgColor: CGColor(colorSpace: space, components: [r, g, b, 1.0])!)
}

private class ThemeHandler: NSObject, WKScriptMessageHandler {
    weak var webView: WKWebView?
    static let lightBg = srgb(0xbc/255, 0xd1/255, 0xe3/255)
    static let darkBg  = srgb(0x4c/255, 0x14/255, 0x31/255)

    func userContentController(_ userContentController: WKUserContentController,
                                didReceive message: WKScriptMessage) {
        guard let wv = webView, let theme = message.body as? String else { return }
        let bg = theme == "dark" ? ThemeHandler.darkBg : ThemeHandler.lightBg
        wv.scrollView.backgroundColor = bg
        wv.backgroundColor = bg
        wv.window?.backgroundColor = bg
    }
}
#endif

private func buildWebView(delegate: NavDelegate) -> WKWebView {
    let config = WKWebViewConfiguration()
    config.websiteDataStore = WKWebsiteDataStore.nonPersistent()

#if canImport(UIKit)
    config.allowsInlineMediaPlayback = true
    config.mediaTypesRequiringUserActionForPlayback = []
    let themeHandler = ThemeHandler()
    config.userContentController.add(themeHandler, name: "themeChanged")
#endif

    // Injected BEFORE the page renders (atDocumentStart) so the phone-mockup
    // CSS (body{width:390px;height:844px;border-radius:44px}) is overridden
    // from the very first paint — no flicker, no momentary phone shape.
    let earlyFill = WKUserScript(
        source: """
            var _s = document.createElement('style');
            _s.textContent = [
              'html{display:block!important;width:100vw!important;height:100vh!important;',
              'min-height:0!important;overflow:hidden!important}',
              'body{width:100%!important;height:100%!important;',
              'border-radius:0!important;box-shadow:none!important;',
              'transform:none!important;margin:0!important;padding:0!important;',
              'overflow:hidden!important;flex-shrink:1!important}'
            ].join('');
            document.documentElement.appendChild(_s);
        """,
        injectionTime: .atDocumentStart,
        forMainFrameOnly: true
    )
    config.userContentController.addUserScript(earlyFill)

    let removeFrame = WKUserScript(
        source: """
            var h = document.documentElement.style;
            h.setProperty('display',    'block', 'important');
            h.setProperty('width',      '100vw', 'important');
            h.setProperty('height',     '100vh', 'important');
            h.setProperty('min-height', '0',     'important');
            h.setProperty('overflow',   'hidden', 'important');
            var bg = getComputedStyle(document.body).getPropertyValue('--bg').trim();
            h.setProperty('background', bg || '#9ea7b2', 'important');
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
              'body{position:relative!important;isolation:isolate!important;transition:background 0s,color 0s!important}',
              '.grain{position:fixed!important;inset:0!important;pointer-events:none!important}',
              'html{overflow:hidden!important}',
              '.app.sologame{padding-top:env(safe-area-inset-top)!important;box-sizing:border-box!important}',
              '.app.sologame>.topbar,.app.sologame>.screens{transform:translateY(0)!important}',
              ':root{--bg:color(srgb 0.7373 0.8196 0.8902)!important;--ink:color(srgb 0.3961 0.1020 0.2549)!important;--btn:color(srgb 0.9333 0.9529 0.9725)!important;--btn-ink:color(srgb 0.3961 0.1020 0.2549)!important;--back:color(srgb 0.3961 0.1020 0.2549)!important;--back-ink:color(srgb 0.7373 0.8196 0.8902)!important;--sel:color(srgb 0.8392 0.6627 0.6902)!important;--cur:color(srgb 0.7529 0.3451 0.5569)!important;--note:color(srgb 0.9608 0.9686 0.9843)!important;--veil:color(srgb 0.7373 0.8196 0.8902 / 0.82)!important;--warn:color(srgb 0.6588 0.1961 0.2353)!important}',
              'body.dark{--bg:color(srgb 0.2980 0.0784 0.1922)!important;--ink:color(srgb 0.7647 0.8392 0.9059)!important;--btn:color(srgb 0.7373 0.8196 0.8902)!important;--btn-ink:color(srgb 0.3961 0.1020 0.2549)!important;--back:color(srgb 0.6627 0.7569 0.8471)!important;--back-ink:color(srgb 0.3961 0.1020 0.2549)!important;--sel:color(srgb 0.8392 0.6627 0.6902)!important;--cur:color(srgb 0.9569 0.8902 0.6275)!important;--note:color(srgb 0.4549 0.1569 0.3098)!important;--veil:color(srgb 0.3961 0.1020 0.2549 / 0.84)!important;--warn:color(srgb 0.9490 0.6431 0.5765)!important}'
            ].join('');
            document.head.appendChild(st);
            var vp = document.querySelector('meta[name=viewport]');
            if(vp) vp.content = 'width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no, viewport-fit=cover';
            var topbar = document.querySelector('.topbar');
            function updateTopbarPadding() {
              if (!topbar) return;
              var isSolo = document.querySelector('.app.sologame') !== null;
              if (isSolo) {
                topbar.style.removeProperty('padding-top');
              } else {
                topbar.style.setProperty('padding-top', 'env(safe-area-inset-top)', 'important');
              }
              topbar.style.setProperty('box-sizing', 'border-box', 'important');
            }
            updateTopbarPadding();
            new MutationObserver(updateTopbarPadding).observe(
              document.querySelector('.app') || document.body,
              {attributes: true, attributeFilter: ['class'], subtree: true}
            );
            var doodles = document.getElementById('doodles');
            if (doodles) doodles.style.setProperty('will-change', 'transform', 'important');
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
    delegate.webView = webView  // ← new line

#if canImport(UIKit)
    webView.scrollView.bounces = false
    webView.scrollView.isScrollEnabled = false
    webView.scrollView.minimumZoomScale = 1.0
    webView.scrollView.maximumZoomScale = 1.0
    webView.scrollView.showsVerticalScrollIndicator = false
    webView.scrollView.showsHorizontalScrollIndicator = false
    let bgColor = srgb(0xbc/255, 0xd1/255, 0xe3/255)
    webView.scrollView.backgroundColor = bgColor
    webView.backgroundColor = bgColor
    webView.isOpaque = true
    themeHandler.webView = webView
#endif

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

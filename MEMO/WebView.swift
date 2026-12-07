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
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        print("[WebView] provisional navigation failed: \(error)")
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        print("[WebView] navigation failed: \(error)")
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        print("[WebView] finished loading: \(webView.url?.absoluteString ?? "nil")")
        #if canImport(UIKit)
        webView.scrollView.minimumZoomScale = 1.0
        webView.scrollView.maximumZoomScale = 1.0
        webView.scrollView.zoomScale = 1.0
        #endif
    }
}

#if canImport(UIKit)
private class ThemeHandler: NSObject, WKScriptMessageHandler {
    weak var webView: WKWebView?
    static let lightBg = UIColor(red: 0xbc/255.0, green: 0xd1/255.0, blue: 0xe3/255.0, alpha: 1)
    static let darkBg  = UIColor(red: 0x65/255.0, green: 0x1a/255.0, blue: 0x41/255.0, alpha: 1)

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

    let removeFrame = WKUserScript(
        source: """
            var h = document.documentElement.style;
            h.setProperty('display',    'block', 'important');
            h.setProperty('width',      '100vw', 'important');
            h.setProperty('height',     '100vh', 'important');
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
              'body{position:relative!important;isolation:isolate!important}',
              '.grain{position:absolute!important}',
              'html{overflow:hidden!important}'
            ].join('');
            document.head.appendChild(st);
            var vp = document.querySelector('meta[name=viewport]');
            if(vp) vp.content = 'width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no, viewport-fit=cover';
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
    webView.scrollView.minimumZoomScale = 1.0
    webView.scrollView.maximumZoomScale = 1.0
    webView.scrollView.showsVerticalScrollIndicator = false
    webView.scrollView.showsHorizontalScrollIndicator = false
    let bgColor = UIColor(red: 0xbc/255.0, green: 0xd1/255.0, blue: 0xe3/255.0, alpha: 1)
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

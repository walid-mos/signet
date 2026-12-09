import SwiftUI
import WebKit

struct HTMLSource: NSViewRepresentable {
    @Binding var text: String
    let palette: SignetPalette

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        guard let editor = scroll.documentView as? NSTextView else { return scroll }
        editor.delegate = context.coordinator
        editor.setAccessibilityLabel("Signature HTML")
        editor.isRichText = false
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isAutomaticLinkDetectionEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        editor.allowsUndo = true
        editor.textContainerInset = NSSize(width: 11, height: 12)
        guard let font = NSFont(name: "JetBrainsMono-Regular", size: 12) else {
            fatalError("The app bundle has no JetBrainsMono-Regular font. Build Signet with Scripts/build-app.sh.")
        }
        editor.font = font
        editor.drawsBackground = false
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let editor = scroll.documentView as? NSTextView else { return }
        context.coordinator.text = $text
        if editor.string != text { editor.string = text }
        editor.textColor = NSColor(palette.text)
        editor.insertionPointColor = NSColor(palette.accent)
        editor.selectedTextAttributes = [.backgroundColor: NSColor(palette.accentTint), .foregroundColor: NSColor(palette.text)]
    }

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }
        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView else { return }
            text.wrappedValue = editor.string
        }
    }
}

struct HTMLPreview: NSViewRepresentable {
    let html: String
    let dark: Bool
    let remoteImages: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.allowsLinkPreview = false
        view.setAccessibilityLabel("Signature preview")
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        let scheme = dark ? "dark" : "light"
        let ground = dark ? "#161C2C" : "#ffffff"
        let ink = dark ? "#F4F6FC" : "#141A30"
        let images = remoteImages ? "data: https:" : "data:"
        let content = """
        <!doctype html>
        <meta charset="utf-8">
        <meta http-equiv="x-dns-prefetch-control" content="off">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src \(images); style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
          :root { color-scheme: \(scheme); background: \(ground); color: \(ink); }
          body { margin: 20px; font: 14px/1.5 -apple-system, Arial, sans-serif; overflow-wrap: anywhere; }
          img { max-width: 100%; }
        </style>
        \(html)
        """
        guard context.coordinator.content != content else { return }
        context.coordinator.content = content
        view.loadHTMLString(content, baseURL: nil)
    }

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate {
        var content: String?

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
            let isDocumentLoad = action.targetFrame?.isMainFrame == true && action.navigationType == .other
                && action.request.url?.absoluteString == "about:blank"
            decisionHandler(isDocumentLoad ? .allow : .cancel)
        }
    }
}

//
//  LivingBlobApp.swift
//  Living Blob
//
//  Host app. Opens the living blob full screen (the same page as the web version).
//  The interactive widget lives in the Widget folder.
//

import SwiftUI
import WebKit
import WidgetKit

@main
struct LivingBlobApp: App {
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            BlobScreen()
        }
        .onChange(of: phase) { _, now in
            // Opening the app is a good moment to give the widget a fresh plan.
            if now == .active { WidgetCenter.shared.reloadAllTimelines() }
        }
    }
}

struct BlobScreen: View {
    var body: some View {
        ZStack {
            Color(red: 0.086, green: 0.024, blue: 0.043).ignoresSafeArea()
            BlobWebView().ignoresSafeArea()
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
    }
}

/// Receives `window.webkit.messageHandlers.haptic.postMessage(kind)` from the page.
final class HapticBridge: NSObject, WKScriptMessageHandler {
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let medium = UIImpactFeedbackGenerator(style: .medium)
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        let kind = message.body as? String ?? "light"
        let gen: UIImpactFeedbackGenerator
        switch kind {
        case "medium": gen = medium
        case "soft": gen = soft
        case "rigid": gen = rigid
        default: gen = light
        }
        gen.impactOccurred()
        gen.prepare()
    }
}

struct BlobWebView: UIViewRepresentable {
    func makeCoordinator() -> HapticBridge { HapticBridge() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.add(context.coordinator, name: "haptic")
        config.allowsInlineMediaPlayback = true
        let view = WKWebView(frame: .zero, configuration: config)
        view.isOpaque = false
        view.backgroundColor = UIColor(red: 0.086, green: 0.024, blue: 0.043, alpha: 1)
        view.scrollView.backgroundColor = view.backgroundColor
        view.scrollView.isScrollEnabled = false
        view.scrollView.bounces = false
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.scrollView.pinchGestureRecognizer?.isEnabled = false
        view.allowsLinkPreview = false
        view.allowsBackForwardNavigationGestures = false
        if let url = Bundle.main.url(forResource: "pet", withExtension: "html", subdirectory: "Web"),
           let html = try? String(contentsOf: url, encoding: .utf8) {
            view.loadHTMLString(html, baseURL: nil)
        }
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: HapticBridge) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "haptic")
    }
}

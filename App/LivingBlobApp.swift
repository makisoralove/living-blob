//
//  LivingBlobApp.swift
//  Living Blob
//
//  Host app. Opens the living blob full screen (the same page as the web version).
//  The interactive widget lives in the Widget folder.
//

import SwiftUI
import WebKit

@main
struct LivingBlobApp: App {
    var body: some Scene {
        WindowGroup {
            BlobScreen()
        }
    }
}

struct BlobScreen: View {
    var body: some View {
        ZStack {
            Color(red: 0.063, green: 0.063, blue: 0.07).ignoresSafeArea()
            BlobWebView().ignoresSafeArea()
        }
    }
}

struct BlobWebView: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView {
        let view = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
        view.isOpaque = false
        view.backgroundColor = UIColor(red: 0.063, green: 0.063, blue: 0.07, alpha: 1)
        view.scrollView.isScrollEnabled = false
        view.scrollView.bounces = false
        if let url = Bundle.main.url(forResource: "pet", withExtension: "html", subdirectory: "Web"),
           let html = try? String(contentsOf: url, encoding: .utf8) {
            view.loadHTMLString(html, baseURL: nil)
        }
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

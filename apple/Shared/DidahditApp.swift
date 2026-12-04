import CoreHaptics
import SwiftUI
import WebKit

@main
struct DidahditApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingHelp = false

    var body: some Scene {
        WindowGroup {
            SiteView(isActive: scenePhase == .active, openHelp: { showingHelp = true })
                .background(Color.black.ignoresSafeArea())
                .statusBarHidden()
                .sheet(isPresented: $showingHelp) {
                    VStack(spacing: 0) {
                        HStack {
                            Spacer()
                            Button {
                                showingHelp = false
                            } label: {
                                Text("Done")
                                    .font(.headline)
                                    .foregroundStyle(.blue)
                                    .padding(.horizontal, 20)
                                    .frame(minHeight: 48)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .background(.white)
                        Divider()
                        SiteView(page: .help)
                    }
                    .presentationDragIndicator(.visible)
                }
        }
    }
}

private struct SiteView: UIViewRepresentable {
    enum Page {
        case practice, help
    }

    var page: Page = .practice
    var isActive = true
    var openHelp: (() -> Void)?

    func makeCoordinator() -> Bridge { Bridge(openHelp: openHelp) }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        configuration.allowsInlineMediaPlayback = true
        if page == .practice {
            configuration.userContentController.add(context.coordinator, name: "didahditHaptics")
            configuration.userContentController.add(context.coordinator, name: "didahditHelp")
        }
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.uiDelegate = context.coordinator
        view.navigationDelegate = context.coordinator
        view.allowsBackForwardNavigationGestures = true
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.scrollView.bounces = false
        if page == .practice {
            view.isOpaque = false
            view.backgroundColor = .black
        }
        guard let practiceURL = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Website") else {
            preconditionFailure("Missing packaged Didahdit website")
        }
        let root = practiceURL.deletingLastPathComponent()
        context.coordinator.root = root
        let url = page == .practice ? practiceURL : root.appendingPathComponent("docs/index.html")
        view.loadFileURL(url, allowingReadAccessTo: root)
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        guard page == .practice else { return }
        context.coordinator.updateActivity(isActive, in: view)
    }

    static func dismantleUIView(_ view: WKWebView, coordinator: Bridge) {
        view.configuration.userContentController.removeScriptMessageHandler(forName: "didahditHaptics")
        view.configuration.userContentController.removeScriptMessageHandler(forName: "didahditHelp")
        coordinator.stopHaptics()
    }
}

private final class Bridge: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
    var root: URL?
    private let openHelp: (() -> Void)?
    private var engine: CHHapticEngine?
    private var keyPlayer: CHHapticPatternPlayer?
    private var scheduledPulses: [(player: CHHapticPatternPlayer, end: TimeInterval)] = []
    private var isActive = true

    init(openHelp: (() -> Void)?) {
        self.openHelp = openHelp
    }

    func updateActivity(_ active: Bool, in webView: WKWebView) {
        guard active != isActive else { return }
        isActive = active
        if !active {
            stopHaptics()
            webView.evaluateJavaScript("globalThis.cancelAppInput?.()")
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }
        if isBundled(url) {
            decisionHandler(.allow)
        } else {
            decisionHandler(.cancel)
            if navigationAction.navigationType == .linkActivated { openExternally(url) }
        }
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let url = navigationAction.request.url else { return nil }
        openExternally(url)
        return nil
    }

    private func isBundled(_ url: URL) -> Bool {
        guard url.isFileURL, let root else { return false }
        return url.resolvingSymlinksInPath().path.hasPrefix(root.resolvingSymlinksInPath().path + "/")
    }

    private func openExternally(_ url: URL) {
        if url.scheme == "https" || url.scheme == "http" { UIApplication.shared.open(url) }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let supported = CHHapticEngine.capabilitiesForHardware().supportsHaptics
        webView.evaluateJavaScript("globalThis.appHaptics?.setAvailable(\(supported))")
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let url = message.frameInfo.request.url, isBundled(url) else { return }
        if message.name == "didahditHelp" {
            openHelp?()
            return
        }
        guard isActive, let payload = message.body as? [String: Any],
              let action = payload["action"] as? String else { return }
        switch action {
        case "stop":
            stopHaptics()
        case "keyUp":
            try? keyPlayer?.stop(atTime: CHHapticTimeImmediate)
            keyPlayer = nil
        case "keyDown":
            keyPlayer = try? pulse(duration: 30, delay: 0)
        case "pulse":
            guard let duration = payload["duration"] as? Double, duration > 0, duration <= 1,
                  let delay = payload["delay"] as? Double, delay >= 0, delay <= 5 else { return }
            _ = try? pulse(duration: duration, delay: delay)
        default:
            break
        }
    }

    func stopHaptics() {
        try? keyPlayer?.stop(atTime: CHHapticTimeImmediate)
        keyPlayer = nil
        engine?.stop()
        engine = nil
        scheduledPulses.removeAll()
    }

    private func pulse(duration: Double, delay: Double) throws -> CHHapticPatternPlayer? {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return nil }
        let haptics: CHHapticEngine
        if let engine {
            haptics = engine
        } else {
            haptics = try CHHapticEngine()
            haptics.playsHapticsOnly = true
            engine = haptics
        }
        try haptics.start()
        let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.5)
        ], relativeTime: 0, duration: duration)
        let player = try haptics.makePlayer(with: CHHapticPattern(events: [event], parameters: []))
        let now = haptics.currentTime
        try player.start(atTime: delay > 0 ? now + delay : CHHapticTimeImmediate)
        scheduledPulses.removeAll { $0.end <= now }
        scheduledPulses.append((player, now + delay + duration))
        return player
    }
}

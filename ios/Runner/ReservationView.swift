import Flutter
import WebKit

final class ReservationViewFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?
  ) -> FlutterPlatformView {
    ReservationView(frame: frame, messenger: messenger, arguments: args as? [String: String])
  }
}

final class ReservationView: NSObject, FlutterPlatformView, WKNavigationDelegate {
  private let webView: WKWebView
  private let channel: FlutterMethodChannel

  @MainActor
  static func makeConfiguration() -> WKWebViewConfiguration {
    let configuration = WKWebViewConfiguration()
    // 每次进入页面独享临时存储，避免读写其他页面和账号的认证数据。
    configuration.websiteDataStore = .nonPersistent()
    let zoom = WKUserScript(
      source: """
        if (location.origin === 'https://libspace.xauat.edu.cn') {
          const viewport = document.querySelector('meta[name="viewport"]');
          if (viewport) viewport.content = 'width=device-width, initial-scale=1, maximum-scale=5, user-scalable=yes';
        }
        """, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient)
    configuration.userContentController.addUserScript(zoom)
    return configuration
  }

  init(frame: CGRect, messenger: FlutterBinaryMessenger, arguments: [String: String]?) {
    webView = WKWebView(frame: frame, configuration: Self.makeConfiguration())
    channel = FlutterMethodChannel(
      name: "ios_club_app/reservation/\(arguments?["id"] ?? "")", binaryMessenger: messenger)
    super.init()
    webView.navigationDelegate = self
    webView.allowsBackForwardNavigationGestures = true
    guard let address = arguments?["url"], let url = URL(string: address),
      Self.allowed(url), url.host?.lowercased() == "libspace.xauat.edu.cn"
    else {
      failed()
      return
    }
    webView.load(URLRequest(url: url))
  }

  func view() -> UIView { webView }

  static func allowed(_ url: URL) -> Bool {
    guard url.scheme?.lowercased() == "https", url.user == nil, url.password == nil,
      (url.port ?? 443) == 443, let host = url.host?.lowercased()
    else { return false }
    return host == "xauat.edu.cn" || host.hasSuffix(".xauat.edu.cn")
  }

  func webView(
    _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
    decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
  ) {
    guard let url = action.request.url, Self.allowed(url) else {
      decisionHandler(.cancel)
      if action.targetFrame?.isMainFrame == true { failed() }
      return
    }
    if action.targetFrame == nil {
      decisionHandler(.cancel)
      webView.load(action.request)
      return
    }
    decisionHandler(.allow)
  }

  private func failed(_ error: Error? = nil) {
    if let error = error as? URLError, error.code == .cancelled { return }
    channel.invokeMethod("failed", arguments: nil)
  }

  func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
    failed(error)
  }

  func webView(
    _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
    withError error: Error
  ) {
    failed(error)
  }

  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    failed()
  }
}

import UIKit
import WebKit
import ClassClockCore

@MainActor
final class ClassClockWebViewController: UIViewController, WKNavigationDelegate, WKScriptMessageHandler {
    private let messageHandlerName = "ClassClockNative"
    private var webView: WKWebView?
    private var configuredURL: URL?
    private var trustedOAuthHosts = Set<String>()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        guard
            let rawURL = Bundle.main.object(forInfoDictionaryKey: "CLASS_CLOCK_WEB_URL") as? String,
            let url = URL(string: rawURL),
            url.scheme?.lowercased() == "https",
            let host = url.host,
            url.user == nil,
            url.password == nil
        else {
            showMessage("Class Clock needs its verified HTTPS Student app URL configured in the iOS build settings.")
            return
        }

        configuredURL = url
        trustedOAuthHosts.insert(host.lowercased())
        if let rawSupabaseURL = Bundle.main.object(forInfoDictionaryKey: "CLASS_CLOCK_SUPABASE_URL") as? String,
           let supabaseHost = URL(string: rawSupabaseURL)?.host {
            trustedOAuthHosts.insert(supabaseHost.lowercased())
        }
        trustedOAuthHosts.insert("accounts.google.com")

        let contentController = WKUserContentController()
        contentController.add(self, name: messageHandlerName)
        contentController.addUserScript(WKUserScript(
            source: Self.bridgeBootstrap,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))

        let configuration = WKWebViewConfiguration()
        configuration.userContentController = contentController
        configuration.websiteDataStore = .default()

        let browser = WKWebView(frame: .zero, configuration: configuration)
        browser.navigationDelegate = self
        browser.allowsBackForwardNavigationGestures = true
        browser.scrollView.contentInsetAdjustmentBehavior = .never
        browser.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(browser)
        NSLayoutConstraint.activate([
            browser.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            browser.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            browser.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            browser.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        ])
        webView = browser
        browser.load(URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 30))
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard message.name == messageHandlerName,
              message.frameInfo.isMainFrame,
              isTrustedAppOrigin(message.frameInfo.securityOrigin),
              let raw = message.body as? String,
              raw.utf8.count <= 100_000,
              let data = raw.data(using: .utf8),
              let command = try? JSONDecoder().decode(NativeAlarmCommand.self, from: data),
              !command.requestId.isEmpty,
              command.requestId.count <= 80 else {
            return
        }

        Task {
            do {
                let reply: NativeAlarmReply
                switch command.action {
                case "schedule":
                    let count = try await NativeReminderScheduler.shared.replaceSchedule(command.plans)
                    reply = NativeAlarmReply(
                        requestId: command.requestId,
                        ok: true,
                        message: "iPhone class reminders updated.",
                        scheduled: count,
                        platform: "ios"
                    )
                case "disable":
                    NativeReminderScheduler.shared.disable()
                    reply = NativeAlarmReply(
                        requestId: command.requestId,
                        ok: true,
                        message: "All iPhone class reminders were cancelled.",
                        scheduled: 0,
                        platform: "ios"
                    )
                case "request_exact_alarm":
                    reply = NativeAlarmReply(
                        requestId: command.requestId,
                        ok: false,
                        message: "iOS does not provide Android-style exact-alarm access. Check iPhone notification settings instead.",
                        platform: "ios"
                    )
                default:
                    reply = NativeAlarmReply(
                        requestId: command.requestId,
                        ok: false,
                        message: "Unsupported native reminder action.",
                        platform: "ios"
                    )
                }
                send(reply)
            } catch {
                send(NativeAlarmReply(
                    requestId: command.requestId,
                    ok: false,
                    message: error.localizedDescription,
                    platform: "ios"
                ))
            }
        }
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }
        if isTrustedAppURL(url) || isTrustedOAuthURL(url) {
            decisionHandler(.allow)
        } else {
            decisionHandler(.cancel)
        }
    }

    private func isTrustedAppOrigin(_ origin: WKSecurityOrigin) -> Bool {
        guard let configuredURL else { return false }
        return origin.protocol.lowercased() == "https"
            && origin.host.lowercased() == configuredURL.host?.lowercased()
            && origin.port == (configuredURL.port ?? 443)
    }

    private func isTrustedAppURL(_ url: URL) -> Bool {
        guard let configuredURL, let host = url.host else { return false }
        return url.scheme?.lowercased() == "https"
            && host.lowercased() == configuredURL.host?.lowercased()
            && (url.port ?? 443) == (configuredURL.port ?? 443)
            && url.user == nil
            && url.password == nil
    }

    private func isTrustedOAuthURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased() else { return false }
        return trustedOAuthHosts.contains(host)
    }

    private func send(_ reply: NativeAlarmReply) {
        guard let data = try? JSONEncoder().encode(reply),
              let json = String(data: data, encoding: .utf8),
              let jsonString = try? JSONEncoder().encode(json),
              let safeJSONString = String(data: jsonString, encoding: .utf8) else {
            return
        }
        let script = "window.ClassClockNative && window.ClassClockNative._receive(JSON.parse(\(safeJSONString)));"
        webView?.evaluateJavaScript(script, completionHandler: nil)
    }

    private func showMessage(_ message: String) {
        let label = UILabel()
        label.text = message
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: .body)
        label.textColor = .label
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 24),
            label.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -24),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    private static let bridgeBootstrap = """
    (function () {
      if (window.ClassClockNative) return;
      const bridge = {
        onmessage: null,
        postMessage: function (message) {
          window.webkit.messageHandlers.ClassClockNative.postMessage(message);
        },
        _receive: function (value) {
          if (typeof bridge.onmessage === "function") {
            bridge.onmessage({ data: JSON.stringify(value) });
          }
        }
      };
      Object.defineProperty(window, "ClassClockNative", {
        value: bridge,
        configurable: false,
        writable: false
      });
    })();
    """
}

private struct NativeAlarmCommand: Decodable {
    let requestId: String
    let action: String
    let plans: [ReminderPlan]

    enum CodingKeys: String, CodingKey {
        case requestId
        case action
        case plans
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        requestId = try values.decode(String.self, forKey: .requestId)
        action = try values.decode(String.self, forKey: .action)
        plans = try values.decodeIfPresent([ReminderPlan].self, forKey: .plans) ?? []
    }
}

private struct NativeAlarmReply: Encodable {
    let requestId: String
    let ok: Bool
    let message: String
    let scheduled: Int?
    let exactAlarmAccess: Bool?
    let platform: String

    init(
        requestId: String,
        ok: Bool,
        message: String,
        scheduled: Int? = nil,
        exactAlarmAccess: Bool? = nil,
        platform: String
    ) {
        self.requestId = requestId
        self.ok = ok
        self.message = message
        self.scheduled = scheduled
        self.exactAlarmAccess = exactAlarmAccess
        self.platform = platform
    }
}

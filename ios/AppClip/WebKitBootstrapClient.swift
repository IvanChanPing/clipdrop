import Foundation
import WebKit

/// WebKitBootstrapClient — performs one bounded, nonpersistent bootstrap POST to Android.
/// The visible connecting shell may embed `webView` through `onWebViewChanged`; redirects, popups,
/// authentication challenges, downloads, and every origin outside the exact candidate list are denied.
/// The request body is already encrypted/authenticated by the shared session contract before arrival.
/// Status: source/static checked only; signed App Clip behavior remains device-UNVERIFIED.
@MainActor
final class WebKitBootstrapClient: NSObject, WKNavigationDelegate {
    enum BootstrapError: Error, LocalizedError {
        case busy
        case exhausted
        case cancelled

        var errorDescription: String? {
            switch self {
            case .busy: return "A bootstrap request is already active"
            case .exhausted: return "Android did not accept the direct-connection bootstrap"
            case .cancelled: return "Bootstrap was cancelled"
            }
        }
    }

    var onWebViewChanged: ((WKWebView?) -> Void)?

    private var candidates: [URL] = []
    private var expectedStatusCode = 202
    private var body = Data()
    private var index = 0
    private var continuation: CheckedContinuation<Void, Error>?
    private var webView: WKWebView?

    func perform(request: ReverseBootstrapRequest, body: Data) async throws {
        guard continuation == nil else { throw BootstrapError.busy }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                self.candidates = request.candidates
                self.expectedStatusCode = request.expectedStatusCode
                self.body = body
                self.index = 0
                self.continuation = continuation
                self.loadCurrentCandidate()
            }
        } onCancel: {
            Task { @MainActor in self.cancel() }
        }
    }

    func cancel() {
        finish(.failure(BootstrapError.cancelled))
    }

    private func loadCurrentCandidate() {
        guard continuation != nil else { return }
        guard index < candidates.count else {
            finish(.failure(BootstrapError.exhausted))
            return
        }

        webView?.stopLoading()
        webView?.navigationDelegate = nil

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let nextWebView = WKWebView(frame: .zero, configuration: configuration)
        nextWebView.navigationDelegate = self
        webView = nextWebView
        onWebViewChanged?(nextWebView)

        var urlRequest = URLRequest(url: candidates[index],
                                    cachePolicy: .reloadIgnoringLocalAndRemoteCacheData,
                                    timeoutInterval: 8)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = body
        nextWebView.load(urlRequest)
    }

    private func advance(_ currentWebView: WKWebView) {
        guard webView === currentWebView, continuation != nil else { return }
        currentWebView.stopLoading()
        currentWebView.navigationDelegate = nil
        index += 1
        loadCurrentCandidate()
    }

    private func finish(_ result: Result<Void, Error>) {
        guard let continuation else { return }
        self.continuation = nil
        webView?.stopLoading()
        webView?.navigationDelegate = nil
        webView = nil
        onWebViewChanged?(nil)
        candidates = []
        body = Data()
        result.fold(onSuccess: { continuation.resume() },
                    onFailure: { continuation.resume(throwing: $0) })
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard self.webView === webView,
              navigationAction.targetFrame?.isMainFrame == true,
              navigationAction.request.url == candidates[safe: index] else {
            decisionHandler(.cancel)
            if self.webView === webView { advance(webView) }
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        guard self.webView === webView,
              navigationResponse.isForMainFrame,
              navigationResponse.response.url == candidates[safe: index],
              let response = navigationResponse.response as? HTTPURLResponse,
              response.statusCode == expectedStatusCode else {
            decisionHandler(.cancel)
            if self.webView === webView { advance(webView) }
            return
        }
        decisionHandler(.cancel)
        finish(.success(()))
    }

    func webView(_ webView: WKWebView,
                 didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        advance(webView)
    }

    func webView(_ webView: WKWebView,
                 didFail navigation: WKNavigation!,
                 withError error: Error) {
        advance(webView)
    }

    func webView(_ webView: WKWebView,
                 didReceive challenge: URLAuthenticationChallenge,
                 completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        completionHandler(.cancelAuthenticationChallenge, nil)
        advance(webView)
    }
}

private extension Result where Success == Void {
    func fold(onSuccess: () -> Void, onFailure: (Failure) -> Void) {
        switch self {
        case .success: onSuccess()
        case .failure(let error): onFailure(error)
        }
    }
}

private extension Collection {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

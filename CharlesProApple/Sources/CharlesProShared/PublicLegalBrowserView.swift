import SwiftUI
#if canImport(WebKit)
import WebKit
#endif

#if (os(iOS) || os(macOS)) && canImport(WebKit)

public struct PublicLegalBookmark: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let urlString: String

    public static let defaults: [PublicLegalBookmark] = [
        PublicLegalBookmark(id: "cl", title: "CourtListener", urlString: "https://www.courtlistener.com/"),
        PublicLegalBookmark(id: "loc", title: "U.S. Reports (LOC)", urlString: "https://www.loc.gov/collections/united-states-reports/"),
        PublicLegalBookmark(id: "lii", title: "Cornell LII", urlString: "https://www.law.cornell.edu/"),
        PublicLegalBookmark(id: "cap", title: "Harvard Case.law", urlString: "https://case.law/"),
        PublicLegalBookmark(id: "justia", title: "Justia Law", urlString: "https://law.justia.com/"),
    ]

    public static let courtFormDefaults: [PublicLegalBookmark] = [
        PublicLegalBookmark(id: "il-approved", title: "IL Approved Forms", urlString: "https://www.illinoiscourts.gov/documents-and-forms/approved-forms/"),
        PublicLegalBookmark(id: "il-motions", title: "IL Circuit Motions", urlString: "https://www.illinoiscourts.gov/circuit-forms-motion/"),
        PublicLegalBookmark(id: "il-all", title: "IL All Forms", urlString: "https://www.illinoiscourts.gov/documents-and-forms/"),
        PublicLegalBookmark(id: "us-forms", title: "Federal Forms", urlString: "https://www.uscourts.gov/forms-rules/forms"),
    ]
}

@MainActor
public final class PublicLegalBrowserModel: NSObject, ObservableObject, WKNavigationDelegate {
    @Published public var urlText: String
    @Published public var currentURL: URL?
    @Published public var pageTitle: String
    @Published public var canGoBack: Bool = false
    @Published public var canGoForward: Bool = false
    @Published public var isLoading: Bool = false
    @Published public var isCapturing: Bool = false
    @Published public var lastMIMEType: String?
    @Published public var statusMessage: String?

    weak var webView: WKWebView?

    public init(
        initialURLString: String = "https://www.courtlistener.com/",
        initialTitle: String = "CourtListener"
    ) {
        self.urlText = initialURLString
        self.currentURL = URL(string: initialURLString)
        self.pageTitle = initialTitle
        super.init()
    }

    public func navigate(to raw: String) {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !trimmed.lowercased().hasPrefix("http://") && !trimmed.lowercased().hasPrefix("https://") {
            if trimmed.contains(".") && !trimmed.contains(" ") {
                trimmed = "https://\(trimmed)"
            } else {
                let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
                trimmed = "https://www.courtlistener.com/?q=\(encoded)"
            }
        }
        guard let target = URL(string: trimmed) else { return }
        urlText = target.absoluteString
        webView?.load(URLRequest(url: target))
    }

    public func goBack() { webView?.goBack() }
    public func goForward() { webView?.goForward() }
    public func reload() { webView?.reload() }

    public func captureCurrentPage(
        onImportPDFData: @escaping (Data, String, String) -> Void,
        onError: @escaping (String) -> Void
    ) {
        guard let webView else { return }
        isCapturing = true
        statusMessage = "Capturing opinion for Case Desk..."

        let activeURL = webView.url ?? currentURL
        let activeURLString = activeURL?.absoluteString ?? urlText
        let fallbackTitle = pageTitle.isEmpty ? (activeURL?.host ?? "Public Opinion") : pageTitle

        let looksLikePDF = (lastMIMEType?.lowercased().contains("pdf") == true)
            || activeURL?.pathExtension.lowercased() == "pdf"

        if looksLikePDF, let pdfURL = activeURL {
            Task {
                defer { self.isCapturing = false }
                do {
                    let (data, response) = try await URLSession.shared.data(from: pdfURL)
                    guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode), !data.isEmpty else {
                        onError("Could not download the PDF from this page.")
                        return
                    }
                    onImportPDFData(data, fallbackTitle, activeURLString)
                } catch {
                    onError("Could not download PDF: \(error.localizedDescription)")
                }
            }
            return
        }

        let script = """
        (() => {
            const title = (document.title || '').trim();
            const root = document.querySelector('article, main, #opinion-content, .opinion, #case-body, .case-body') || document.body;
            const clone = root ? root.cloneNode(true) : null;
            if (clone) {
                clone.querySelectorAll('nav, header, footer, script, style, noscript, aside, button, input').forEach(el => el.remove());
            }
            const text = clone ? (clone.innerText || clone.textContent || '') : '';
            return JSON.stringify({ title: title, text: text.trim() });
        })()
        """

        webView.evaluateJavaScript(script) { [weak self] result, error in
            guard let self else { return }
            Task { @MainActor in
                defer { self.isCapturing = false }
                if let error {
                    onError("Could not read page text: \(error.localizedDescription)")
                    return
                }
                guard let jsonString = result as? String,
                      let data = jsonString.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    onError("This page did not expose readable text. Try opening a specific case opinion or PDF.")
                    return
                }
                let rawTitle = (obj["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let title = (rawTitle?.isEmpty == false ? rawTitle! : fallbackTitle)
                let bodyText = (obj["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard bodyText.count >= 120 else {
                    onError("Too little readable text on this page. Navigate into the full opinion text (or PDF) before importing.")
                    return
                }

                let doc = PublicOpinionDocument(
                    caseName: title,
                    citation: "",
                    court: activeURL?.host ?? "Public Legal Website",
                    decisionDate: "",
                    sourceURL: activeURLString,
                    sections: [PublicOpinionSection(roleLabel: "Captured Opinion", text: bodyText)],
                    attributionNotice: "Captured from public legal webpage (\(activeURLString)). Verify official reporter citation and subsequent treatment directly."
                )

                do {
                    let pdfData = try OpinionPDFRenderer.renderPDF(from: doc)
                    onImportPDFData(pdfData, title, activeURLString)
                } catch {
                    onError("Could not render opinion PDF: \(error.localizedDescription)")
                }
            }
        }
    }

    // MARK: - WKNavigationDelegate

    public func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        isLoading = true
        statusMessage = nil
    }

    public func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        lastMIMEType = navigationResponse.response.mimeType
        decisionHandler(.allow)
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        currentURL = webView.url
        if let url = webView.url {
            urlText = url.absoluteString
        }
        if let t = webView.title, !t.isEmpty {
            pageTitle = t
        }
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
    }

    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        isLoading = false
        statusMessage = error.localizedDescription
    }
}

#if os(iOS)
struct ChambersWebViewRepresentable: UIViewRepresentable {
    @ObservedObject var model: PublicLegalBrowserModel

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = UIDevice.current.userInterfaceIdiom == .pad
            ? "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
            : "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        webView.navigationDelegate = model
        webView.allowsBackForwardNavigationGestures = true
        model.webView = webView
        if let url = model.currentURL {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        model.webView = uiView
    }
}
#elseif os(macOS)
struct ChambersWebViewRepresentable: NSViewRepresentable {
    @ObservedObject var model: PublicLegalBrowserModel

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
        webView.navigationDelegate = model
        model.webView = webView
        if let url = model.currentURL {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        model.webView = nsView
    }
}
#endif

public struct PublicLegalBrowserContainerView: View {
    @ObservedObject var model: PublicLegalBrowserModel
    public let bookmarks: [PublicLegalBookmark]
    public let searchPlaceholder: String
    public let onImportPDFData: (Data, String, String) -> Void
    public let onError: (String) -> Void

    public init(
        model: PublicLegalBrowserModel,
        bookmarks: [PublicLegalBookmark] = PublicLegalBookmark.defaults,
        searchPlaceholder: String = "URL or search CourtListener...",
        onImportPDFData: @escaping (Data, String, String) -> Void,
        onError: @escaping (String) -> Void
    ) {
        self.model = model
        self.bookmarks = bookmarks
        self.searchPlaceholder = searchPlaceholder
        self.onImportPDFData = onImportPDFData
        self.onError = onError
    }

    public var body: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(bookmarks) { bookmark in
                        Button {
                            model.navigate(to: bookmark.urlString)
                        } label: {
                            Text(bookmark.title)
                                .font(ScholarType.caption.weight(.medium))
                                .foregroundStyle(
                                    model.urlText.contains(bookmark.urlString.replacingOccurrences(of: "https://www.", with: "").replacingOccurrences(of: "https://", with: ""))
                                        ? ChambersEditorialTheme.accent
                                        : ChambersEditorialTheme.inkSecondary
                                )
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .chambersGlassAction()
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
            }

            HStack(spacing: 8) {
                Button { model.goBack() } label: {
                    Image(systemName: "chevron.left")
                }
                .disabled(!model.canGoBack)

                Button { model.goForward() } label: {
                    Image(systemName: "chevron.right")
                }
                .disabled(!model.canGoForward)

                TextField(searchPlaceholder, text: $model.urlText)
                    .font(ScholarType.subhead)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    #endif
                    .onSubmit { model.navigate(to: model.urlText) }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .chambersGlassWell(cornerRadius: 10)

                Button {
                    model.isLoading ? model.reload() : model.navigate(to: model.urlText)
                } label: {
                    Image(systemName: model.isLoading ? "arrow.clockwise" : "arrow.right.circle.fill")
                        .foregroundStyle(ChambersEditorialTheme.accent)
                }

                if let activeURL = model.currentURL {
                    Link(destination: activeURL) {
                        Image(systemName: "safari")
                            .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                    }
                    .help("Open in Safari")
                }

                Button {
                    model.captureCurrentPage(onImportPDFData: onImportPDFData, onError: onError)
                } label: {
                    HStack(spacing: 4) {
                        if model.isCapturing {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "doc.badge.plus")
                        }
                        Text("Import")
                            .lineLimit(1)
                    }
                    .font(ScholarType.caption.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .chambersGlassAction(prominent: true)
                }
                .buttonStyle(.plain)
                .disabled(model.isCapturing)
            }
            .padding(.horizontal, 12)

            if let msg = model.statusMessage, !msg.isEmpty {
                Text(msg)
                    .font(ScholarType.caption)
                    .foregroundStyle(ChambersEditorialTheme.caution)
                    .padding(.horizontal, 12)
            }

            ChambersWebViewRepresentable(model: model)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 1)
                )
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
        }
    }
}
#endif

import Foundation
import WebKit

// MARK: - Human-in-the-Loop Crawl Service
//
// Fetches a public page normally; when a bot wall is detected it opens the
// page in a VISIBLE SwiftBrowser tab, suspends the tool, and waits for the
// user to solve the challenge and press "Solved — resume". No automated
// CAPTCHA solving is attempted. After the human acts, the same tab supplies
// the rendered HTML (or its cookies supply a PDF download).

struct HILFetchResult: Sendable {
    let url: String
    let status: Int?
    let html: String?
    let pdfPath: String?
    let pdfText: String?
    let signals: [String]
    let humanIntervention: Bool
    let outcome: String
    let error: String?
}

@MainActor
final class HILCrawlService {

    static let shared = HILCrawlService()

    private let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
        + "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0 Safari/537.36"

    private init() {}

    // MARK: - Entry point

    func fetch(_ rawURL: String, wantPDF: Bool = false) async -> HILFetchResult {
        let cleaned = WebBrowserStore.cleanURLLike(rawURL)
        guard let url = URL(string: cleaned),
              ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
            return failure(url: cleaned, error: "Invalid URL")
        }

        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let text = String(data: data, encoding: .utf8) ?? ""

            if wantPDF, isPDF(data: data, url: url, response: response) {
                return await savePDF(data, url: url, status: status,
                                     signals: [], humanIntervention: false)
            }
            let detection = AntiBotDetector.detect(html: text, status: status)
            if !detection.isProtected, (200..<300).contains(status) {
                return HILFetchResult(
                    url: cleaned, status: status, html: text, pdfPath: nil,
                    pdfText: nil, signals: [], humanIntervention: false,
                    outcome: "static", error: nil)
            }
            return await humanHandoff(
                url, status: status, signals: detection.signals,
                reason: detection.isProtected
                    ? "A bot challenge was detected on this page. Solve it in the SwiftBrowser tab, then resume."
                    : "The site returned HTTP \(status). If a challenge is shown, solve it in the SwiftBrowser tab, then resume.",
                wantPDF: wantPDF)
        } catch {
            return await humanHandoff(
                url, status: nil, signals: [error.localizedDescription],
                reason: "This page could not be fetched directly. It is open in SwiftBrowser — solve any challenge there, then resume.",
                wantPDF: wantPDF)
        }
    }

    // MARK: - Human handoff

    private func humanHandoff(
        _ url: URL, status: Int?, signals: [String],
        reason: String, wantPDF: Bool
    ) async -> HILFetchResult {
        let store = WebBrowserStore.shared
        guard let tab = store.openURLInNewTab(
            url.absoluteString, background: false, reuseExisting: false
        ) else {
            return failure(url: url.absoluteString, status: status,
                           signals: signals, error: "Could not open the page in SwiftBrowser")
        }

        // Make sure the browser panel is actually visible — a hidden tab is
        // useless when a human has to solve something.
        let layout = WorkspaceLayoutState.shared
        if !layout.allOpenPanels.contains(.webBrowser) {
            let result = layout.open(.webBrowser, zone: .right)
            if result == .floated {
                NotificationCenter.default.post(
                    name: .openWorkspacePanel, object: WorkspacePanelKind.webBrowser)
            }
        }

        await tab.waitUntilLoaded(timeout: 20)
        let outcome = await HumanChallengeStore.shared.request(
            url: url.absoluteString, reason: reason,
            signals: signals, tabID: tab.id)
        guard outcome == .solved else {
            return HILFetchResult(
                url: url.absoluteString, status: status, html: nil,
                pdfPath: nil, pdfText: nil, signals: signals,
                humanIntervention: true, outcome: outcome.rawValue,
                error: outcome == .timedOut ? "Challenge timed out after 10 minutes" : nil)
        }

        if wantPDF {
            // Cookies set by the human's WKWebView session live in its website
            // data store, not URLSession's shared storage — carry them over.
            let cookieHeader = await cookieHeader(for: url, webView: tab.webKitEngine?.webView)
            var request = URLRequest(url: url, timeoutInterval: 60)
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            if !cookieHeader.isEmpty {
                request.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
            }
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                return await savePDF(
                    data, url: url,
                    status: (response as? HTTPURLResponse)?.statusCode ?? 0,
                    signals: signals, humanIntervention: true)
            } catch {
                return failure(url: url.absoluteString, status: status,
                               signals: signals, error: error.localizedDescription)
            }
        }

        let html = try? await tab.capturePageHTML()
        return HILFetchResult(
            url: url.absoluteString,
            status: tab.lastHTTPStatus ?? status,
            html: html, pdfPath: nil, pdfText: nil,
            signals: signals, humanIntervention: true,
            outcome: "solved", error: html == nil ? "Could not capture page HTML" : nil)
    }

    // MARK: - PDF

    private func isPDF(data: Data, url: URL, response: URLResponse?) -> Bool {
        if url.pathExtension.lowercased() == "pdf" { return true }
        if let type = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type"),
           type.lowercased().contains("pdf") { return true }
        return data.prefix(4) == Data("%PDF".utf8)
    }

    private func savePDF(
        _ data: Data, url: URL, status: Int,
        signals: [String], humanIntervention: Bool
    ) async -> HILFetchResult {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiftmaestro-hil-\(UUID().uuidString).pdf")
        do {
            try data.write(to: file)
            let doc = try DocEngine.read(file)
            return HILFetchResult(
                url: url.absoluteString, status: status, html: nil,
                pdfPath: file.path, pdfText: doc.text, signals: signals,
                humanIntervention: humanIntervention, outcome: "pdf", error: nil)
        } catch {
            return failure(url: url.absoluteString, status: status,
                           signals: signals, error: error.localizedDescription)
        }
    }

    private func cookieHeader(for url: URL, webView: WKWebView?) async -> String {
        guard let webView else { return "" }
        let cookies = await withCheckedContinuation { continuation in
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
                continuation.resume(returning: cookies)
            }
        }
        let host = url.host ?? ""
        return cookies.filter { cookie in
            host.hasSuffix(cookie.domain) || cookie.domain.hasSuffix(host)
        }.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
    }

    // MARK: - Failure helper

    private func failure(
        url: String, status: Int? = nil, signals: [String] = [], error: String
    ) -> HILFetchResult {
        HILFetchResult(
            url: url, status: status, html: nil, pdfPath: nil, pdfText: nil,
            signals: signals, humanIntervention: false,
            outcome: "failed", error: error)
    }
}

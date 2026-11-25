import Foundation

// MARK: - Anti-Bot Detector
//
// Ported from the abandoned HumanInLoopCrawler prototype (its only reusable
// piece). Detects challenge pages from HTTP status and raw HTML/text. Used to
// decide whether to hand the page to a human instead of treating a challenge
// wall as content. Deliberately conservative: confidence gates escalation.

enum AntiBotDetector {

    struct Detection: Sendable {
        let isProtected: Bool
        let confidence: Double
        let signals: [String]
        let category: String
    }

    private static let captchaMarkers = [
        "recaptcha", "hcaptcha", "turnstile", "verify you are human",
        "i am not a robot", "g-recaptcha", "h-captcha", "captcha"
    ]
    private static let cloudflareMarkers = [
        "cf-browser-verification", "challenge.js", "please allow 2 minutes",
        "just a moment", "cf_chl", "checking your browser", "ray id:"
    ]
    private static let ddosGuardMarkers = ["ddos-guard", "ddosguard"]
    private static let jsChallengeMarkers = ["_cf_chl_opt", "__cf_chl_rtba", "challenge-platform"]
    private static let suspiciousMarkers = [
        "unusual traffic", "access denied", "attention required",
        "your request has been blocked", "are you a robot"
    ]

    static func detect(html: String, status: Int? = nil) -> Detection {
        let lowered = html.lowercased()
        let prefix = String(lowered.prefix(20_000))
        var signals: [String] = []
        var category = "none"
        var score = 0.0

        func check(_ markers: [String], _ name: String, _ label: String) {
            let hits = markers.filter { prefix.contains($0) }
            guard !hits.isEmpty else { return }
            signals.append(contentsOf: hits.prefix(3))
            category = name
            score += 0.35
        }

        check(captchaMarkers, "captcha", "CAPTCHA")
        check(cloudflareMarkers, "cloudflare", "Cloudflare challenge")
        check(ddosGuardMarkers, "ddos_guard", "DDoS-GUARD")
        check(jsChallengeMarkers, "js_challenge", "JavaScript challenge")
        check(suspiciousMarkers, "suspicious", "Suspicious activity")

        if status == 429 {
            signals.append("HTTP 429 rate limit")
            category = "rate_limit"
            score += 0.4
        } else if status == 403 {
            signals.append("HTTP 403 forbidden")
            if category == "none" { category = "ip_ban" }
            score += 0.3
        }

        return Detection(
            isProtected: score >= 0.6,
            confidence: min(score, 1.0),
            signals: Array(Set(signals)),
            category: category)
    }
}

import Foundation
import SwiftUI

// MARK: - Human Challenge Store
//
// Suspends a crawler tool while the user solves a bot challenge in the visible
// SwiftBrowser tab, then resumes it. Mirrors PermissionRequestStore / 
// ShellApprovalStore: one request at a time, explicit user resolution, timeout.
// There is deliberately NO automated CAPTCHA solving — a human must act.

extension Notification.Name {
    /// Posted when a challenge needs the user's attention.
    static let humanChallengePending = Notification.Name(
        "com.woodseedigi.swiftmaestro.humanChallengePending")
}

struct HumanChallenge: Identifiable, Sendable {
    let id: UUID
    let url: String
    let reason: String
    let signals: [String]
    let tabID: UUID?
    let createdAt: Date
}

enum HumanChallengeOutcome: String, Sendable {
    case solved, cancelled, timedOut
}

@MainActor
@Observable
final class HumanChallengeStore {

    static let shared = HumanChallengeStore()

    private(set) var current: HumanChallenge?
    private(set) var lastOutcome: HumanChallengeOutcome?

    private var results: [UUID: HumanChallengeOutcome] = [:]
    private let timeout: TimeInterval = 10 * 60

    private init() {}

    /// Show the dock and suspend until the user resolves, cancels, or we time out.
    func request(
        url: String, reason: String, signals: [String], tabID: UUID?
    ) async -> HumanChallengeOutcome {
        let challenge = HumanChallenge(
            id: UUID(), url: url, reason: reason,
            signals: signals, tabID: tabID, createdAt: Date())
        current = challenge
        NotificationCenter.default.post(
            name: .humanChallengePending, object: challenge.id)

        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let outcome = results.removeValue(forKey: challenge.id) {
                current = nil
                lastOutcome = outcome
                return outcome
            }
            if current?.id != challenge.id { return .cancelled }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        current = nil
        lastOutcome = .timedOut
        return .timedOut
    }

    /// The user solved the challenge in the browser and wants the crawl to continue.
    func resolve(_ id: UUID? = nil) {
        guard let id = id ?? current?.id else { return }
        results[id] = .solved
        if current?.id == id { current = nil }
    }

    func cancel(_ id: UUID? = nil) {
        guard let id = id ?? current?.id else { return }
        results[id] = .cancelled
        if current?.id == id { current = nil }
    }

    /// Cancel every waiting caller — used when an agent run is cancelled.
    func cancelAll() {
        guard let current else { return }
        results[current.id] = .cancelled
        self.current = nil
    }
}

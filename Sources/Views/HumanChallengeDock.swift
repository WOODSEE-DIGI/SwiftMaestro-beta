import SwiftUI

// MARK: - Human Challenge Dock
//
// The user-facing half of the human-in-the-loop crawler. Mounted in ChatView
// beside the permission and shell-approval docks. The page itself is open in a
// visible SwiftBrowser tab; this dock explains what to do and resumes the crawl.

public struct HumanChallengeDock: View {
    @State private var store = HumanChallengeStore.shared

    public init() {}

    public var body: some View {
        Group {
            if let challenge = store.current {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "hand.raised.fingers.spread")
                            .foregroundStyle(.orange)
                        Text("Human action needed")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                        Spacer()
                    }
                    Text(challenge.reason)
                        .font(.callout)
                    Text(challenge.url)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    if !challenge.signals.isEmpty {
                        Text(challenge.signals.prefix(3).joined(separator: " · "))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    HStack(spacing: 8) {
                        Button {
                            store.resolve(challenge.id)
                        } label: {
                            Label("Solved — resume", systemImage: "play.circle.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        Button("Cancel crawl") {
                            store.cancel(challenge.id)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(12)
                .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(.orange.opacity(0.45), lineWidth: 1)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
        }
    }
}

#Preview {
    HumanChallengeDock()
}

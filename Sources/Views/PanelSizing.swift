import SwiftUI

/// Single source of truth for floating-panel geometry.
///
/// Two rules drive every value here:
///
/// 1. A panel's **default** size is always greater than or equal to its
///    **minimum** size, so a panel never opens already clipped. `resolvedDefault`
///    enforces that invariant even if a value is edited later.
/// 2. The minimum is the smallest size at which the panel's *contents* remain
///    usable — not an arbitrary round number. Where a view declares a
///    `.frame(minWidth:minHeight:)` of its own, that floor is mirrored here.
///
/// These constants are consumed by `WorkspacePanelKind.floatingMinSize` /
/// `floatingDefaultSize`, by the `WindowGroup` defaults in `SwiftMaestroApp`,
/// and by `FloatingWindowFrameStore` when it snaps or restores a frame. Changing
/// a size should only ever require editing this file.
enum PanelSizing {

    // MARK: - Generic workspace panel

    /// A single-content panel (Calendar, Contacts, Reminders, Kanban, …): a
    /// 420pt floor leaves room for a 160–220pt sidebar plus a usable content
    /// area, and 360pt of height is enough for a header plus a few rows.
    static let workspaceMin = CGSize(width: 420, height: 360)
    static let workspaceDefault = CGSize(width: 720, height: 560)

    // MARK: - Launch / special windows

    static let agentsMin = CGSize(width: 240, height: 420)
    static let agentsDefault = CGSize(width: 300, height: 720)

    static let agentChatMin = CGSize(width: 720, height: 520)
    static let agentChatDefault = CGSize(width: 960, height: 720)

    /// Legacy per-agent pop-out (Tasks, Plans, Macros, OSINT Profile).
    static let floatingSubPanelDefault = CGSize(width: 380, height: 520)

    static let settingsMin = CGSize(width: 760, height: 780)
    static let settingsDefault = CGSize(width: 900, height: 1100)

    // MARK: - Content-specific panels

    /// MaestroDAM's persisted tree + preview + metadata columns need
    /// 240 + 300 + 320 = 860pt before the preview collapses.
    static let damBrowserMin = CGSize(width: 900, height: 620)
    static let damBrowserDefault = CGSize(width: 1280, height: 820)

    /// The Apps launcher is the one panel that intentionally opens narrow.
    /// Its header switches to compact icon-only controls below 430pt so the
    /// full control cluster cannot overflow this floor.
    static let appLauncherMin = CGSize(width: 220, height: 160)
    static let appLauncherDefault = CGSize(width: 1100, height: 520)

    /// 200pt base sidebar (MaestroDBView) + 400pt grid/record area.
    static let maestroDBMin = CGSize(width: 600, height: 480)
    static let maestroDBDefault = CGSize(width: 900, height: 700)

    /// 180pt tree minimum + a readable note editor.
    static let notesMDMin = CGSize(width: 480, height: 420)
    static let notesMDDefault = CGSize(width: 800, height: 640)

    /// The URL field alone asks for 200pt; 560 leaves room for back/forward
    /// and the action cluster without forcing the field below its minimum.
    static let webBrowserMin = CGSize(width: 560, height: 420)
    static let webBrowserDefault = CGSize(width: 1000, height: 700)

    // MARK: - Lookup

    static func minSize(for kind: WorkspacePanelKind) -> CGSize {
        switch kind {
        case .agentChat: return agentChatMin
        case .damBrowser: return damBrowserMin
        case .agents: return agentsMin
        case .appLauncher: return appLauncherMin
        case .maestroDB: return maestroDBMin
        case .notesMD: return notesMDMin
        case .webBrowser: return webBrowserMin
        default: return workspaceMin
        }
    }

    static func defaultSize(for kind: WorkspacePanelKind) -> CGSize {
        switch kind {
        case .agentChat: return agentChatDefault
        case .damBrowser: return damBrowserDefault
        case .agents: return agentsDefault
        case .appLauncher: return appLauncherDefault
        case .maestroDB: return maestroDBDefault
        case .notesMD: return notesMDDefault
        case .webBrowser: return webBrowserDefault
        default: return workspaceDefault
        }
    }

    /// The default actually handed to window code. Guarantees the invariant
    /// that a default is never smaller than its own minimum.
    static func resolvedDefault(for kind: WorkspacePanelKind) -> CGSize {
        let floor = minSize(for: kind)
        let preferred = defaultSize(for: kind)
        return CGSize(
            width: max(preferred.width, floor.width),
            height: max(preferred.height, floor.height))
    }

    /// Width below which the shared floating header drops its labelled buttons
    /// and 210pt segmented picker in favour of compact icon-only controls.
    ///
    /// The Apps picker plus a labelled pin button needs ~390pt including the
    /// leading icon/title and padding — 430 leaves headroom while the title
    /// still truncates gracefully. Other panels only carry the pin button and
    /// switch at 260pt.
    static func compactHeaderThreshold(for kind: WorkspacePanelKind) -> CGFloat {
        switch kind {
        case .appLauncher: return 430
        default: return 260
        }
    }
}

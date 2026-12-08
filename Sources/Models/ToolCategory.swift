import Foundation

/// Broad tool categories for per-agent tool-set configuration.
///
/// Instead of a sweeping "lite mode" reduction, each agent can have its own
/// enabled categories shown as a compact row of toggles in the chat title bar.
enum ToolCategory: String, CaseIterable, Identifiable, Codable, Hashable {
    case file
    case documents
    case books
    case shell
    case server
    case index
    case memory
    case messaging
    case bus
    case system
    case mcp
    case sqlite
    case workspace
    case rules
    case calendar
    case reminders
    case contacts
    case time
    case notes
    case kanban
    /// The Excalidraw drawing/whiteboard feature. rawValue is "excalidraw";
    /// legacy rawValues "canvas" and "whiteboard" still decode to this case
    /// via the custom init below, so per-agent enabled-category sets persisted
    /// by older builds keep working.
    case excalidraw
    case numbers
    case maps
    case photos
    case stocks
    case news
    case mail
    case whatsapp
    case discord
    case web
    case browser
    case scraping
    case osint
    case bluesky
    case mastodon
    case patreon
    case facebook
    case instagram
    case threads
    case twitter
    case linkedin
    case tumblr
    case youtube
    case vimeo
    case dailymotion
    case peertube
    case tiktok
    case vk
    case vault
    case database
    case dam
    /// Blocky — blockchain wallet lookup and transaction tracing (BTC/ETH).
    case blockchain
    /// Media Player panel — playback control, volume, seek, and queue tools.
    case mediaPlayer
    /// Overlay Builder / HTML Builder panel — overlay types, fields, and the
    /// live HTML/CSS editor (website templates included).
    case overlayBuilder
    /// Game Studio — DOS-style text adventure authoring and player.
    case storyGame

    var id: String { rawValue }

    /// Legacy-alias decode: older builds persisted `"canvas"` (Canvas→Whiteboard
    /// rename) or `"whiteboard"` (Whiteboard→Excalidraw rename). Map both onto
    /// `.excalidraw` so those agents keep their drawing tools after upgrade.
    init?(rawValue: String) {
        if rawValue == "canvas" || rawValue == "whiteboard" {
            self = .excalidraw
            return
        }
        guard let match = Self.allCases.first(where: { $0.rawValue == rawValue }) else {
            return nil
        }
        self = match
    }

    /// Whether this category's tools can be deferred behind the
    /// `search_tools`/`call_tool` meta-tool pair in "Compact Tool Mode"
    /// instead of always advertising full schemas. Small, frequently-needed
    /// control categories (workspace/memory/rules/time) stay always-on since
    /// deferring them would just add a search hop to things every turn
    /// already needs; the larger, less-constantly-used domain/app categories
    /// are the ones actually worth deferring to save prompt tokens.
    ///
    /// `.mcp` is excluded even though it's a "large/less-constant" category:
    /// MCP tool schemas come from a live `MCPClientService` instance passed
    /// in per-call at each call site, not from `MaestroTools.schemas()`'s own
    /// static tool tables, so `search_tools`/`call_tool` (which only know
    /// about the static native registry) can't see or dispatch them yet.
    /// Deferring MCP would need call_tool to hold a reference to the live MCP
    /// service too — a reasonable follow-up, not done here.
    var isDeferrable: Bool {
        switch self {
        // Core control and coordination categories are always advertised.
        case .workspace, .memory, .messaging, .bus, .rules, .time, .mcp:
            return false
        // File and shell tools are essential for almost every agent (read_file,
        // execute_command, etc.), so they are never hidden behind compact mode.
        case .file, .shell:
            return false
        // Everything else can be deferred to search_tools/call_tool in compact mode.
        case .documents, .books, .server, .index, .system, .sqlite,
             .notes, .kanban, .excalidraw, .numbers, .maps, .photos, .stocks, .news,
             .mail, .whatsapp, .discord, .web, .browser, .scraping, .osint,
             .bluesky, .mastodon, .patreon, .facebook, .instagram, .threads, .twitter, .linkedin, .tumblr,
             .youtube, .vimeo, .dailymotion, .peertube, .tiktok, .vk,
             .vault, .database, .dam, .blockchain, .overlayBuilder, .storyGame, .calendar, .reminders, .contacts, .mediaPlayer:
            return true
        }
    }

    var displayName: String {
        switch self {
        case .file: return "Files"
        case .documents: return "Documents"
        case .books: return "Books"
        case .shell: return "Shell"
        case .server: return "Server"
        case .index: return "Index"
        case .memory: return "Memory"
        case .messaging: return "Messaging"
        case .bus: return "Bus"
        case .system: return "System"
        case .mcp: return "MCP"
        case .sqlite: return "SQLite"
        case .workspace: return "Workspace"
        case .rules: return "Rules"
        case .time: return "Time"
        case .notes: return "Notes"
        case .kanban: return "Kanban"
        case .excalidraw: return "Excalidraw"
        case .numbers: return "Numbers"
        case .maps: return "Maps"
        case .photos: return "Photos"
        case .stocks: return "Stocky"
        case .news: return "News"
        case .mail: return "Apple Mail"
        case .whatsapp: return "WhatsApp"
        case .discord: return "Discord"
        case .web: return "Web"
        case .browser: return "Browser"
        case .scraping: return "Scraping"
        case .osint: return "OSINT"
        case .bluesky: return "Bluesky"
        case .mastodon: return "Mastodon"
        case .patreon: return "Patreon"
        case .facebook: return "Facebook"
        case .instagram: return "Instagram"
        case .threads: return "Threads"
        case .twitter: return "Twitter / X"
        case .linkedin: return "LinkedIn"
        case .tumblr: return "Tumblr"
        case .youtube: return "YouTube"
        case .vimeo: return "Vimeo"
        case .dailymotion: return "Dailymotion"
        case .peertube: return "PeerTube"
        case .tiktok: return "TikTok"
        case .vk: return "VK Video"
        case .vault: return "Vault"
        case .database: return "Database"
        case .dam: return "DAM"
        case .blockchain: return "Blocky"
        case .overlayBuilder: return "SwiftWeaver"
        case .storyGame: return "Game Studio"
        case .mediaPlayer: return "Media Player"
        case .calendar: return "Calendar"
        case .reminders: return "Reminders"
        case .contacts: return "Contacts"
        }
    }

    var icon: String {
        switch self {
        case .file: return "doc.text"
        case .documents: return "doc.richtext"
        case .books: return "dollarsign.circle"
        case .shell: return "terminal"
        case .server: return "network"
        case .index: return "magnifyingglass.circle"
        case .memory: return "brain"
        case .messaging: return "bubble.left.and.bubble.right"
        case .bus: return "arrow.left.arrow.right.circle"
        case .system: return "gearshape.2"
        case .mcp: return "server.rack"
        case .sqlite: return "cylinder.split.1x2"
        case .workspace: return "person.3"
        case .rules: return "list.bullet.rectangle"
        case .time: return "clock"
        case .notes: return "note.text"
        case .kanban: return "rectangle.split.3x1"
        case .excalidraw: return "rectangle.3.group"
        case .numbers: return "tablecells"
        case .maps: return "map"
        case .photos: return "photo.stack"
        case .stocks: return "chart.line.uptrend.xyaxis"
        case .news: return "newspaper"
        case .mail: return "envelope"
        case .whatsapp: return "message"
        case .discord: return "bubble.left.and.text.bubble.right"
        case .web: return "globe"
        case .browser: return "safari"
        case .scraping: return "tray.and.arrow.down"
        case .osint: return "binoculars"
        case .bluesky: return "at"
        case .mastodon: return "bubble.left.and.text.bubble.right"
        case .patreon: return "heart.circle"
        case .facebook: return "f.circle"
        case .instagram: return "camera.circle"
        case .threads: return "text.bubble"
        case .twitter: return "x.circle"
        case .linkedin: return "person.line.dotted.person"
        case .tumblr: return "t.circle"
        case .youtube: return "play.rectangle"
        case .vimeo: return "play.circle"
        case .dailymotion: return "play.square"
        case .peertube: return "network"
        case .tiktok: return "music.note"
        case .vk: return "film"
        case .vault: return "lock.square"
        case .database: return "cylinder"
        case .dam: return "photo.on.rectangle.angled"
        case .blockchain: return "link.circle"
        case .overlayBuilder: return "chevron.left.forwardslash.chevron.right"
        case .storyGame: return "gamecontroller"
        case .mediaPlayer: return "play.rectangle.on.rectangle"
        case .calendar: return "calendar"
        case .reminders: return "checklist"
        case .contacts: return "person.2"
        }
    }

    /// Native tool names belonging to this category. MCP tools are handled
    /// separately because their names are not known at compile time.
    var toolNames: [String] {
        switch self {
        case .file:
            return [
                "read_file", "write_file", "list_dir", "ocr_image", "glob_files",
                "grep_code", "edit_file", "multi_file_edit",
                "list_xattr", "read_xattr", "write_xattr", "remove_xattr",
                "read_finder_comment", "write_finder_comment",
            ]
        case .documents:
            return ["document_read", "document_create", "document_info"]
        case .books:
            return [
                "client_create", "client_list", "client_import", "invoice_create",
                "invoice_list", "invoice_read", "invoice_status", "invoice_payment",
                "invoice_publish", "product_create", "product_list",
                "xero_status", "xero_sync", "xero_disconnect",
                "expense_create", "expense_list",
            ]
        case .shell:
            return ["execute_command", "list_background_processes", "stop_background_process", "upload_release", "git_status", "git_diff", "git_log", "git_branch"]
        case .server:
            return ["start_server", "stop_server", "list_servers"]
        case .index:
            return [
                "index_directory", "save_index", "spotlight_search",
                "index_document", "search_chunks", "read_chunk",
            ]
        case .memory:
            return [
                "memory_write", "memory_read", "memory_search", "memory_list",
                "create_todo_list", "add_todos", "update_todo_status", "read_todos",
                "create_plan", "edit_plan", "read_plans", "read_plan",
            ]
        case .messaging:
            return ["send_agent_message", "read_agent_messages"]
        case .bus:
            return [
                "bus_publish", "bus_subscribe", "bus_read", "bus_request",
                "bus_context_snapshot",
            ]
        case .system:
            return [
                "open_url", "list_shortcuts", "run_shortcut", "create_shortcut",
            ]
        case .sqlite:
            return ["execute_sqlite"]
        case .workspace:
            return [
                "create_project_agent", "list_workspace", "archive_project_agent",
                "ask_project_agent", "ask_project_agents", "set_agent_model",
                "list_models", "open_panel", "close_panel", "task",
            ]
        case .rules:
            return ["list_rules", "set_rule", "read_project_rules"]
        case .time:
            return ["get_current_time"]
        case .notes:
            return [
                "create_note", "list_notes", "read_note", "write_note", "search_notes",
                "list_apple_note_folders", "list_apple_notes", "read_apple_note",
            ]
        case .kanban:
            return [
                "list_kanban_boards", "create_kanban_board", "list_kanban_cards",
                "create_kanban_card", "move_kanban_card", "update_kanban_card", "delete_kanban_card",
            ]
        case .excalidraw:
            return [
                "excalidraw_list_boards", "excalidraw_create_board", "excalidraw_delete_board",
                "excalidraw_list_elements", "excalidraw_add_shape", "excalidraw_add_text",
                "excalidraw_connect", "excalidraw_clear",
            ]
        case .numbers:
            return [
                "list_numbers_documents", "create_numbers_document", "open_numbers_document",
                "list_numbers_sheets", "list_numbers_tables", "read_numbers_table",
                "write_numbers_cell", "export_numbers_document",
            ]
        case .maps:
            return [
                "geocode_address", "reverse_geocode", "search_poi", "open_apple_maps",
            ]
        case .photos:
            return [
                "list_photos_albums", "list_photos_assets", "open_photos_app",
            ]
        case .stocks:
            return [
                "open_stocks", "list_stocks", "add_stock", "remove_stock", "stock_quote",
                "stock_report", "stock_alert",
            ]
        case .news:
            return [
                "open_apple_news",
            ]
        case .mail:
            return [
                "open_apple_mail", "open_apple_mail_panel", "compose_apple_mail",
                "apple_mail_selected_message",
            ]
        case .whatsapp:
            return [
                "whatsapp_status", "start_whatsapp_bridge", "stop_whatsapp_bridge",
                "list_whatsapp_chats", "read_whatsapp_messages", "send_whatsapp_message",
            ]
        case .discord:
            return [
                "list_discord_servers", "list_discord_channels", "read_discord_messages",
                "archive_discord_channel", "send_discord_message",
            ]
        case .web:
            return ["web_search", "fetch_url", "deep_fetch", "web_crawl", "site_map", "hil_fetch"]
        case .scraping:
            // MCP-only category (like .mcp): heavy web-scraping MCP servers
            // (firecrawl, webclaw, read-website-fast) map here via
            // MCPClientService.serverCategoryMap so coding agents can drop
            // ~39 scraping tool schemas without losing the lightweight native
            // web tools above (web_search/fetch_url for documentation lookups).
            return []
        case .osint:
            return [
                "blackbird_lookup", "subfinder_lookup", "theharvester_lookup",
                "gitfive_lookup", "ghunt_email",
                "social_analyzer_lookup", "dnsrecon_lookup", "spiderfoot_lookup",
                "nexfil_lookup", "marple_lookup", "prot1ntelligence_lookup",
                "slash_lookup", "torbot_lookup", "crosslinked_lookup", "sublist3r_lookup",
                "sherlock_lookup", "holehe_lookup", "pymeta_lookup",
                "entity_harvest",
                "ckan_search", "ckan_records", "ckan_import_maestrodb",
                "au_members", "au_divisions", "aec_elected",
                "tvfy_division_votes", "au_import_members",
                "lobbyist_search", "lobbyist_import_maestrodb", "au_state_members",
                "lobbyist_hil_scan", "state_votes_hil",
                "au_lobby_seed_import_maestrodb", "au_lobby_seed_build_clean_view",
            ]
        case .browser:
            return [
                "browser_open", "browser_list", "browser_focus", "browser_close",
                "browser_navigate", "browser_read", "browser_current", "browser_clip",
                "browser_eval", "browser_screenshot", "browser_links",
            ]
        case .bluesky:
            return [
                "search_bluesky_posts", "get_bluesky_profile", "get_bluesky_author_feed",
                "get_bluesky_thread", "search_bluesky_actors",
                "get_bluesky_timeline", "post_bluesky",
                "like_bluesky_post", "unlike_bluesky_post",
                "repost_bluesky_post", "unrepost_bluesky_post",
            ]
        case .mastodon:
            return ["post_mastodon"]
        case .patreon:
            return [
                "get_patreon_campaign", "list_patreon_members",
                "list_patreon_posts", "get_patreon_memberships",
            ]
        case .facebook:
            return ["post_facebook_page"]
        case .instagram:
            return ["post_instagram"]
        case .threads:
            return ["post_threads"]
        case .twitter:
            return ["post_twitter"]
        case .linkedin:
            return ["post_linkedin"]
        case .tumblr:
            return []
        case .youtube:
            return ["upload_youtube_video"]
        case .vimeo:
            return ["upload_vimeo_video"]
        case .dailymotion:
            return ["upload_dailymotion_video"]
        case .peertube:
            return ["upload_peertube_video"]
        case .tiktok:
            return ["upload_tiktok_video"]
        case .vk:
            return ["upload_vk_video"]
        case .vault:
            return ["obsidian_search_vault", "obsidian_read_note", "obsidian_write_note", "obsidian_list_vault"]
        case .database:
            return [
                "db_list_bases", "db_create_base", "db_list_tables", "db_create_table",
                "db_table_schema", "db_add_field", "db_list_rows", "db_add_row",
                "db_update_row", "db_delete_row", "db_import_csv", "db_export_csv",
                "db_delete_table", "db_delete_base", "db_add_rows",
            ]
        case .dam:
            return [
                "dam_search", "dam_import", "dam_list_folders", "dam_list_assets",
                "dam_asset_info", "dam_set_rating", "dam_set_keywords",
            ]
        case .mediaPlayer:
            return [
                "play_media", "pause_media", "resume_media", "seek_media",
                "set_volume", "list_media_queue", "add_to_queue", "media_diagnose",
            ]
        case .blockchain:
            return [
                "wallet_lookup", "trace_wallet", "wallet_tags", "blockchain_report",
                "blockchain_investigation_create", "blockchain_investigation_list",
                "blockchain_watch_add", "blockchain_watch_list", "blockchain_watch_remove",
                "blockchain_correlate", "blockchain_flag", "blockchain_export",
            ]
        case .overlayBuilder:
            return [
                "weaver_html_get", "weaver_html_set", "weaver_html_template",
                "weaver_list_templates",
            ]
        case .storyGame:
            return [
                "game_studio_open", "game_studio_import", "game_studio_export_web",
            ]
        case .calendar:
            return ["create_calendar_event", "list_calendar_events"]
        case .reminders:
            return ["create_reminder", "list_reminders", "list_reminder_lists"]
        case .contacts:
            return ["search_contacts", "create_contact", "update_contact", "delete_contact"]
        case .mcp:
            return []
        }
    }

    /// The workspace panel(s) this category's tools operate on, if any.
    /// Used by panel-driven tool categories (AgentRecord.autoToolCategories):
    /// a linked category is advertised to the model only while one of these
    /// panels is open. Categories NOT listed here (file, shell, memory,
    /// workspace, system, sqlite, index, web, vault, …) are core/agent tools
    /// with no single app surface — they always pass through at the user's
    /// saved setting.
    var linkedPanelKinds: [WorkspacePanelKind] {
        switch self {
        case .notes: return [.notesMD, .appleNotes]
        case .kanban: return [.kanban]
        case .excalidraw: return [.canvas]
        case .numbers: return [.numbers]
        case .maps: return [.maps]
        case .photos: return [.photos]
        case .stocks: return [.stocks]
        case .mail: return [.mail]
        case .whatsapp: return [.whatsapp]
        case .discord: return [.discord]
        case .browser: return [.webBrowser]
        case .books: return [.maestroBooks]
        case .database: return [.maestroDB]
        case .dam: return [.damBrowser]
        case .blockchain: return [.blocky]
        case .mediaPlayer: return [.mediaPlayer]
        case .overlayBuilder: return [.htmlBuilder]
        case .storyGame: return [.storyGame]
        case .documents: return [.maestroDocs]
        case .shell: return [.terminalApp]
        case .calendar: return [.calendar]
        case .reminders: return [.reminders]
        case .contacts: return [.contacts]
        case .bus: return [.busMonitor]
        case .osint: return []
        case .file, .server, .index, .memory, .messaging,
             .system, .mcp, .sqlite, .workspace, .rules, .time,
             .news, .web, .scraping,
             .bluesky, .mastodon, .patreon, .facebook, .instagram, .threads, .twitter, .linkedin, .tumblr,
             .youtube, .vimeo, .dailymotion, .peertube, .tiktok, .vk,
             .vault:
            return []
        }
    }

    /// Whether this category is gated behind an app panel under Auto mode.
    var isPanelLinked: Bool { !linkedPanelKinds.isEmpty }

    /// Categories visible in the tool picker for a given agent kind.
    static func visible(for kind: AgentKind) -> [ToolCategory] {
        switch kind {
        case .navigator:
            return [
                .workspace, .memory, .bus, .system, .rules, .time, .web, .browser, .scraping, .osint, .vault, .documents, .books,
                .notes, .kanban, .excalidraw, .numbers, .maps, .photos, .stocks, .news, .mail, .whatsapp, .discord, .bluesky, .mastodon, .patreon, .facebook, .instagram, .threads, .twitter, .linkedin, .tumblr,
                .youtube, .vimeo, .dailymotion, .peertube, .tiktok, .vk,
                .database, .dam, .blockchain,
                .overlayBuilder, .storyGame, .calendar, .reminders, .contacts,
                .file, .shell,
            ]
        case .project:
            return [
                .file, .documents, .books, .shell, .server, .index, .memory, .messaging, .bus, .system, .mcp, .sqlite, .web, .browser, .scraping, .osint, .vault,
                .notes, .kanban, .excalidraw, .numbers, .maps, .photos, .stocks, .news, .mail, .whatsapp, .discord, .bluesky, .mastodon, .patreon, .facebook, .instagram, .threads, .twitter, .linkedin, .tumblr,
                .youtube, .vimeo, .dailymotion, .peertube, .tiktok, .vk,
                .database, .dam, .blockchain,
                .overlayBuilder, .storyGame, .calendar, .reminders, .contacts,
            ]
        case .swiftHelper:
            // The support engineer's surface: diagnostics + repair. No
            // delegation (navigator-only), no messaging, no Apple-app panels.
            // Deliberately EXCLUDES .mcp (the full MCP server menu — playwright,
            // firecrawl, etc. — is 130+ tools that flood a 4B model's context;
            // a 252-tool/40K-token prompt crashed Qwen3-4B in MLX), and the
            // content-library/web-scraping categories the support role never
            // uses. Context memory lives in ~/.ai-context — reachable via the
            // file tools.
            return [
                .file, .shell, .memory, .bus, .system, .sqlite,
                .web, .time,
            ]
        case .coder:
            // The local coding agent's surface: edit files, run builds/tests, search
            // the codebase, recall prior decisions. Deliberately lean — the
            // bundled DeepSeek Coder V2 Lite has only 2.4B active params, and
            // oversized tool menus both flood its prompt and confuse it. No
            // delegation, no messaging, no Apple-app/social panels, no MCP
            // flood.
            return [
                .file, .shell, .index, .memory, .sqlite,
                .web, .time,
            ]
        case .onlineCoder:
            // The online coding agent gets the full OpenCode-style surface:
            // files, shell, indexing, memory/plans, web, browser, scraping,
            // workspace delegation, MCP, SQLite, rules, and time. Apple-app
            // and social panels are available as toggles but off by default.
            var base: [ToolCategory] = [
                .file, .documents, .books, .shell, .server, .index, .memory,
                .messaging, .bus, .system, .mcp, .sqlite, .web, .browser,
                .scraping, .vault, .workspace, .rules, .time,
            ]
            // Apple-app / social panels: visible so the user can opt in,
            // but not enabled by default for the coding role.
            base += [
                .notes, .kanban, .excalidraw, .numbers, .maps, .photos, .stocks,
                .news, .mail, .whatsapp, .discord, .bluesky, .patreon, .database,
                .dam, .blockchain, .overlayBuilder, .calendar, .reminders, .contacts,
                .youtube, .vimeo, .dailymotion, .peertube, .tiktok, .vk,
            ]
            return base
        case .search:
            // The search agent's surface: web search, local file search,
            // network drive search, Maps, clipping. Deliberately focused —
            // this agent answers questions fast by finding information
            // anywhere (local, network, web). No delegation, no messaging,
            // no social panels, no MCP flood.
            return [
                .file, .index, .memory, .maps,
                .web, .browser, .scraping, .vault,
            ]
        }
    }

    /// Default enabled categories for an agent kind.
    static func defaultEnabled(for kind: AgentKind) -> Set<ToolCategory> {
        if kind == .onlineCoder {
            // Curated OpenCode-style surface for the online coding agent.
            // Apple-app/social/scraping panels remain visible toggles but are off
            // by default. MCP servers are routed to real categories (.shell,
            // .memory, .browser, .web) so the prompt stays lean and tool-calling
            // stays fast.
            return [
                .file, .shell, .server, .index, .memory, .system,
                .sqlite, .web, .browser, .workspace, .rules, .time,
            ]
        }
        return Set(visible(for: kind))
    }

    /// What an agent kind gets when `MaestroTools.schemas(enabledCategories:)`
    /// is called with NO explicit set at all — NOT the same as `visible(for:)`/
    /// `defaultEnabled(for:)`, which are a narrower UI-curation concept (which
    /// toggles show by default in the picker row). This instead matches the
    /// historical hard-coded behavior from before the tool registry existed,
    /// where each agent kind's schema-building code unconditionally
    /// concatenated a specific set of spec arrays regardless of category:
    /// navigator got everything except `.sqlite` and `.messaging`
    /// (it delegates instead of messaging directly); project agents got
    /// everything except `.workspace` (delegation is navigator-only).
    /// Real call sites always pass a concrete `enabledCategories` (from
    /// `WorkspaceStore.enabledToolCategories`), so this only matters for
    /// tests and edge startup timing before that store is wired up.
    static func unfilteredCategories(for kind: AgentKind) -> Set<ToolCategory> {
        switch kind {
        case .navigator:
            return Set(allCases).subtracting([.sqlite, .messaging])
        case .project:
            return Set(allCases).subtracting([.workspace])
        case .swiftHelper:
            // Self-repair support: no delegation, no inter-agent messaging.
            return Set(allCases).subtracting([.workspace, .messaging])
        case .coder:
            // Local coding agent: no delegation (navigator-only), no inter-agent messaging.
            return Set(allCases).subtracting([.workspace, .messaging])
        case .onlineCoder:
            // Online coding agent: full surface including delegation and messaging.
            return Set(allCases)
        case .search:
            // Search agent: no delegation (navigator-only), no inter-agent messaging.
            return Set(allCases).subtracting([.workspace, .messaging])
        }
    }

    /// Determine the category for a native tool name.
    static func category(for toolName: String) -> ToolCategory? {
        for category in allCases where category.toolNames.contains(toolName) {
            return category
        }
        return nil
    }
}

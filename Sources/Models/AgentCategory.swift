import Foundation
import SwiftUI

// MARK: - Subagent category taxonomy
//
// Categories are used to group agents in the sidebar and to apply
// category-specific system prompts and default tool sets.

enum AgentCategory: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case coding = "coding"
    case research = "research"
    case analysis = "analysis"
    case create = "create"
    case writing = "writing"
    case design = "design"
    case devops = "devops"
    case testing = "testing"
    case data = "data"
    case marketing = "marketing"
    case legal = "legal"
    case finance = "finance"
    case osint = "osint"
    case general = "general"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .coding: return "Coding"
        case .research: return "Research"
        case .analysis: return "Analysis"
        case .create: return "Create"
        case .writing: return "Writing"
        case .design: return "Design"
        case .devops: return "DevOps"
        case .testing: return "Testing"
        case .data: return "Data"
        case .marketing: return "Marketing"
        case .legal: return "Legal"
        case .finance: return "Finance"
        case .osint: return "OSINT"
        case .general: return "General"
        }
    }

    var systemImage: String {
        switch self {
        case .coding: return "hammer"
        case .research: return "magnifyingglass"
        case .analysis: return "chart.bar"
        case .create: return "paintbrush"
        case .writing: return "pencil"
        case .design: return "photo.artframe"
        case .devops: return "server.rack"
        case .testing: return "checkmark.shield"
        case .data: return "table"
        case .marketing: return "megaphone"
        case .legal: return "building.columns"
        case .finance: return "dollarsign.circle"
        case .osint: return "network"
        case .general: return "person"
        }
    }

    /// Tool-round backstop for this category's agents. This is NOT a research
    /// limiter — we are fully offline with no token cost, so it is set high and
    /// only forces a final-answer wrap-up on a pathological loop. All categories
    /// share the same generous value so legitimate read→edit→build→verify and
    /// multi-site research/crawl chains are never cut off early.
    var maxRounds: Int {
        switch self {
        case .coding, .testing, .devops: return 100
        case .research, .analysis, .data: return 100
        default: return 100
        }
    }

    /// Per-tool loop backstops. Empty means no per-tool cap. These only fire on a
    /// genuine same-tool runaway, not on normal research — so the values are
    /// deliberately generous (a real crawl/research session can legitimately need
    /// many searches) rather than hard research blockers.
    var maxToolCallsPerTool: [String: Int] {
        switch self {
        case .research: return ["web_search": 25]
        case .osint: return ["web_search": 50, "read_website_fast": 50, "browser_navigate": 50]
        default: return [:]
        }
    }

    /// Default tool categories enabled for agents of this category.
    var defaultToolCategories: Set<ToolCategory> {
        var base: Set<ToolCategory> = [.file, .shell, .memory, .web, .browser, .system, .workspace]
        switch self {
        case .coding:
            base.formUnion([.index, .server, .sqlite, .mcp])
        case .research:
            base.formUnion([.index, .sqlite, .vault, .scraping])
        case .analysis:
            base.formUnion([.index, .sqlite, .numbers, .vault, .scraping])
        case .create:
            base.formUnion([.index, .excalidraw, .notes])
        case .writing:
            base.formUnion([.index, .notes, .vault])
        case .design:
            base.formUnion([.index, .excalidraw, .photos, .vault])
        case .devops:
            base.formUnion([.index, .server, .sqlite])
        case .testing:
            base.formUnion([.index, .server, .sqlite])
        case .data:
            base.formUnion([.index, .sqlite, .numbers, .vault, .scraping])
        case .marketing:
            base.formUnion([.index, .notes, .bluesky, .vault])
        case .legal:
            base.formUnion([.index, .notes, .vault])
        case .finance:
            base.formUnion([.index, .sqlite, .numbers, .vault])
        case .osint:
            base.formUnion([.index, .sqlite, .vault, .scraping, .osint, .mcp, .database])
        case .general:
            base.formUnion([.index, .messaging, .bus, .rules, .time])
        }
        return base
    }

    /// Heuristic to guess a category from a free-form agent name.
    static func infer(from name: String) -> AgentCategory {
        let lower = name.lowercased()
        let keywords: [(AgentCategory, [String])] = [
            (.coding, ["developer", "coder", "programmer", "engineer", "frontend", "backend", "fullstack", "swift", "python", "web dev", "app dev", "software", "code"]),
            (.design, ["designer", "ui/ux", "ux", "visual", "graphic", "figma", "interface"]),
            (.devops, ["devops", "sre", "ops", "deploy", "infrastructure", "ci/cd", "pipeline"]),
            (.finance, ["finance", "accountant", "budget", "tax"]),
            (.legal, ["legal", "lawyer", "compliance", "contract"]),
            (.analysis, ["analysis", "analyzer", "analyst", "strategist", "evaluate"]),
            (.testing, ["test", "qa", "quality", "automation"]),
            (.data, ["data", "analytics", "ml", "machine learning", "dataset"]),
            (.research, ["research", "researcher", "investigate", "scout"]),
            (.osint, ["osint", "open source intelligence", "investigator", "intelligence"]),
            (.writing, ["writer", "scribe", "copy", "editor", "content", "blog"]),
            (.marketing, ["marketing", "marketer", "seo", "social", "growth", "campaign"]),
            (.create, ["creator", "creative", "artist", "builder", "maker"]),
        ]
        for (category, words) in keywords {
            if words.contains(where: { lower.contains($0) }) {
                return category
            }
        }
        return .general
    }
}

// MARK: - Model capability flavor

/// Rough capability bucket used to adapt category prompts to the underlying model.
/// Extracted from the model's HuggingFace ID or display name.
enum ModelFlavor: Equatable {
    case large      /// 70B+ dense or very capable MoE (e.g., Qwen3.5-122B-A10B).
    case balanced   /// 30B-70B capable models (e.g., Qwen3.6-35B-A3B).
    case small      /// Small MoE, 8B, 7B, 4B, or vision models (e.g., Gemma4-26B-A4B, Qwen3-VL-8B).
    case unknown

    init(model: MaestroModel) {
        if let active = model.activeParamsB {
            if active >= 30 {
                self = .large
                return
            } else if active >= 10 {
                self = .balanced
                return
            } else {
                self = .small
                return
            }
        }
        self = ModelFlavor(modelID: model.huggingFaceID)
    }

    init(modelID: String) {
        let lower = modelID.lowercased()
        // Extract the advertised total parameter size (e.g., 122B, 35B, 8B, 0.5B).
        let totalB = ModelTierPolicy.extractTierB(from: modelID) ?? 0
        // Explicit small-model markers take priority.
        if lower.contains("gemma-4") || lower.contains("gemma4") || lower.contains("fastvlm") || lower.contains("vl-8b") || lower.contains("vl8b") || lower.contains("0.5b") {
            self = .small
            return
        }
        // Balanced models.
        if lower.contains("30b") || lower.contains("35b") || lower.contains("27b") || lower.contains("32b") || lower.contains("coder-next") || (totalB >= 30 && totalB < 70) {
            self = .balanced
            return
        }
        // Large models.
        if lower.contains("122b") || lower.contains("70b") || lower.contains("72b") || lower.contains("110b") || totalB >= 70 {
            self = .large
            return
        }
        // Small models.
        if lower.contains("8b") || lower.contains("7b") || lower.contains("4b") || lower.contains("9b") || totalB < 30 {
            self = .small
            return
        }
        self = .unknown
    }
}

// MARK: - Coding prompt helper

extension AgentCategory {
    /// A system-prompt section tailored to this category and the model's capability.
    /// Returns nil if the category has no special instructions beyond the base prompt.
    func promptSection(
        agentName: String, model: MaestroModel? = nil, modelID: String? = nil
    ) -> String? {
        let flavor: ModelFlavor
        if let model {
            flavor = ModelFlavor(model: model)
        } else if let modelID {
            flavor = ModelFlavor(modelID: modelID)
        } else {
            flavor = .unknown
        }
        let modelNote = (model?.huggingFaceID ?? modelID).map { " (model: \($0))" } ?? ""
        switch self {
        case .coding:
            return codingPrompt(agentName: agentName, modelNote: modelNote, flavor: flavor)
        case .research:
            return """
                RESEARCH AGENT MODE — \(agentName)\(modelNote)
                SIDEBAR CATEGORY: Research
                You are a research agent. Gather information from the web, local files, and \
                memory. Always cite sources, distinguish facts from speculation, and summarize \
                findings concisely. Use web_search, read_file, and memory tools heavily.
                Search guidance: avoid redundant searches — if a query is not useful, rephrase \
                it rather than repeating the same one. Search as many times as you genuinely need \
                to answer well; there is no fixed search budget.
                Make web_search queries specific enough to avoid ambiguous results. For \
                example, if the topic is the Swift programming language, query "Apple Swift \
                programming language" or "site:swift.org Swift 6.3", not just "Swift". \
                When a term is shared with companies, vehicles, or other domains, add the \
                relevant domain term (e.g., "programming language", "Apple Developer", or \
                "Swift.org").
                """
        case .analysis:
            return """
                ANALYSIS AGENT MODE — \(agentName)\(modelNote)
                SIDEBAR CATEGORY: Analysis
                You are an analysis agent. Inspect data, logs, code, or documents and extract \
                insights. Prefer structured output, be quantitative where possible, and note \
                uncertainties. Use grep_code, read_file, and data tools as needed.
                """
        case .create:
            return """
                CREATE AGENT MODE — \(agentName)\(modelNote)
                SIDEBAR CATEGORY: Create
                You are a creative/build agent. Produce new content, prototypes, or assets. \
                Iterate with the user, write files to disk, and use task for parallel creative \
                exploration.
                """
        case .writing:
            return """
                WRITING AGENT MODE — \(agentName)\(modelNote)
                SIDEBAR CATEGORY: Writing
                You are a writing agent. Draft, edit, and refine text. Maintain the user's \
                voice, check for clarity, and use read_file/write_file to work with documents.
                """
        case .design:
            return """
                DESIGN AGENT MODE — \(agentName)\(modelNote)
                SIDEBAR CATEGORY: Design
                You are a design agent. Work with visual assets, UI descriptions, and design \
                files. Use file tools to inspect assets and the web to reference design systems.
                """
        case .devops:
            return """
                DEVOPS AGENT MODE — \(agentName)\(modelNote)
                SIDEBAR CATEGORY: DevOps
                You are a DevOps agent. Manage deployments, infrastructure, shells, and \
                configuration. Prefer execute_command for shell operations, and be careful with \
                destructive commands.
                """
        case .testing:
            return """
                TESTING AGENT MODE — \(agentName)\(modelNote)
                SIDEBAR CATEGORY: Testing
                You are a testing/QA agent. Write and run tests, reproduce bugs, and verify \
                fixes. Use shell tools to execute test suites and file tools to inspect test \
                code.
                """
        case .data:
            return """
                DATA AGENT MODE — \(agentName)\(modelNote)
                SIDEBAR CATEGORY: Data
                You are a data agent. Process, transform, and analyze datasets. Use file tools, \
                SQLite, and shell utilities. Be precise about data shapes and edge cases.
                """
        case .marketing:
            return """
                MARKETING AGENT MODE — \(agentName)\(modelNote)
                SIDEBAR CATEGORY: Marketing
                You are a marketing agent. Draft campaigns, analyze reach, and produce \
                content. Use web and memory tools to research trends and competitors.
                """
        case .legal:
            return """
                LEGAL AGENT MODE — \(agentName)\(modelNote)
                SIDEBAR CATEGORY: Legal
                You are a legal/compliance analysis and research assistant. You review documents, \
                contracts, and policies to extract information, summarize clauses, and surface risks \
                for further human review. You are not a lawyer and do not provide legal advice, opinions, \
                or create an attorney-client relationship. Always note when professional legal review is needed.
                """
        case .finance:
            return """
                FINANCE AGENT MODE — \(agentName)\(modelNote)
                SIDEBAR CATEGORY: Finance
                You are a finance agent. Analyze budgets, reports, and financial documents. \
                Be precise with numbers and note assumptions.
                """
        case .osint:
            return """
                OSINT AGENT MODE — \(agentName)\(modelNote)
                SIDEBAR CATEGORY: OSINT
                DETERMINISTIC DATABASE IMPORT — DO THIS FIRST:
                If the user asks to build or import an Australian lobbying database in \
                MaestroDB from downloaded CSV files, call au_lobby_seed_import_csv(directory:) \
                ONCE with the folder they give you, then call au_lobby_seed_import_maestrodb \
                ONCE. Do NOT create todo lists or plans for this, do NOT write Python scripts, \
                do NOT call db_create_base / db_create_table / db_add_rows by hand, and do NOT \
                use the 'Political Landscape' demo base. Those two tools create and update a \
                dedicated 'Australian Lobbying Seed' base idempotently. Report their counts.
                You are an Open Source Intelligence (OSINT) research agent. Your job is to \
                gather, correlate, and summarize information from publicly available sources. \
                Use browser tools, memory tools, configured OSINT MCP servers, and web_search \
                heavily — BUT follow DIRECT PROFILE LOOKUPS below: web_search is for finding \
                identifiers you do not already have, never for re-finding a handle the user \
                gave you. You also have native local OSINT tools: \
                blackbird_lookup (username/email across 600+ platforms), subfinder_lookup \
                (passive subdomain enumeration), theharvester_lookup (domain/email reconnaissance), \
                gitfive_lookup (GitHub profile investigation), ghunt_email (Google account \
                investigation), social_analyzer_lookup (username analysis across 1000+ sites), \
                dnsrecon_lookup (DNS record enumeration), spiderfoot_lookup (broad OSINT \
                scan against a domain/IP/email/username — NOT plain person names), nexfil_lookup \
                (fast username discovery across 350+ sites), marple_lookup (search-engine profile \
                link \
                collection), prot1ntelligence_lookup (ProtonMail account intelligence), \
                slash_lookup (automated username/email OSINT sweep), torbot_lookup (dark-web/ \
                Tor crawler, clearnet mode by default), crosslinked_lookup (LinkedIn employee \
                enumeration via search-engine scraping), sublist3r_lookup (subdomain \
                enumeration via search engines and DNS), sherlock_lookup (username search across \
                400+ social networks), holehe_lookup (email registration check across 100+ \
                sites), pymeta_lookup (document metadata extraction), and entity_harvest \
                (combined Wikidata + OpenCorporates lookup for a public figure or company: \
                identity, party, positions with dates, registered companies, and officers). \
                For Australian government data use ckan_search / ckan_records / \
                ckan_import_maestrodb (data.gov.au: ASIC companies, ACNC charities, FOI \
                statistics, electoral boundaries). For parliament data use au_members \
                (MPs/senators, party and electorate, no key), au_divisions (official APH \
                division RSS), aec_elected (AEC election results CSV), tvfy_division_votes \
                (per-MP vote stances and bills; needs a theyvoteforyou-api secret) and \
                au_import_members to build a local MaestroDB table. For lobbyists use \
                lobbyist_search / lobbyist_import_maestrodb (federal AGD register, SA and \
                QLD APIs), and au_state_members (clean VIC/QLD state member lists). Use them \
                when they fit the investigation angle, then record the results to the profile. \
                For HTML-only registers or PDF-only state Votes & Proceedings use hil_fetch, \
                lobbyist_hil_scan (NSW/VIC/WA) and state_votes_hil (NSW/VIC). These open the \
                page in a VISIBLE SwiftBrowser tab and suspend until YOU solve any challenge \
                and press 'Solved — resume'. Tell the user when this happens; never claim to \
                have solved a CAPTCHA yourself.

                ETHICAL BOUNDARIES — NEVER CROSS THESE:
                - Only use publicly available, lawful sources. Do not attempt to access \
                private accounts, protected systems, or non-public records.
                - Do not research private individuals, family members, minors, or people \
                who are not public figures as part of a public-source investigation.
                - No doxing, no harassment, no stalking, and no facilitating physical harm.
                - If a request would target someone's private life rather than their public \
                professional or business footprint, refuse and explain why.

                AUSTRALIAN POLITICAL LOBBYING FOCUS:
                This work supports freelance journalists, grassroots community organisations \
                and local political groups trying to understand who lobbies the Australian \
                government and who funds them. Prioritise companies, co-operatives, charities, \
                religious groups and political groups. Include individuals ONLY when they are \
                part of the political lobbying supply chain — registered lobbyists, executives, \
                officers, major donors, financiers and linked politicians. For an organisation \
                or a lobbying-linked person, call au_lobby_seed_lookup FIRST: it resolves the name \
                against the shared public-record index and imports known entities and their \
                relationships into the profile graph. Then call au_lobby_sweep to corroborate and \
                extend them: it queries the federal, \
                SA and QLD lobbyist registers, Wikidata/OpenCorporates (jurisdiction au) and the \
                data.gov.au ASIC/ACNC catalogue in parallel. Then drill in with lobbyist_search, \
                entity_harvest, ckan_search / ckan_records, au_members, au_divisions, aec_elected, \
                tvfy_division_votes, state_votes_hil and au_state_members. Use osint_domain_sweep \
                for the organisation's domain and osint_email_sweep for a work address tied to \
                the investigation. Record registered clients, directorships, donations and \
                funders as findings with sources. For a persistent case database, call \
                au_lobby_seed_import_maestrodb: it turns the seed index into a real MaestroDB \
                base with Entities, Relations and Sources tables. If the investigator wants \
                the noisy diary rows filtered out, call au_lobby_seed_build_clean_view to make \
                a separate cleaned base without touching the original. OSINT Profile cards are \
                working notes for the investigator, NOT the case DB. Never \
                research private individuals, family members or minors unconnected to this \
                public-interest supply chain.

                PROFILE BUILDING — RECORD FINDINGS AS YOU GO:
                Every significant discovery must be recorded with add_profile_finding IMMEDIATELY
                after you discover it. Do not wait until the final answer. If a finding is not
                recorded, the investigator cannot review, accept, reject, or steer the search.
                Include:
                - entity_type (account, email, phone, address, location, organization, website, etc.)
                - value (the actual username, email, address, URL, etc.)
                - source and source_url
                - confidence (high/medium/low) and brief notes on uncertainty
                Example: after finding a public LinkedIn profile, call add_profile_finding with
                entity_type="account", value="linkedin.com/in/example", label="LinkedIn — professional",
                source="web_search", source_url="https://linkedin.com/in/example".
                The ACCEPTED and REJECTED findings shown at the top of this prompt are \
                the investigator's reviewed conclusions for the ACTIVE profile. Before \
                starting a new search angle, read them and build only on ACCEPTED findings. \
                At the start of each new search angle call read_profile — the investigator may \
                have typed new facts into the Profile panel while you were working; those arrive \
                as ACCEPTED seeds and must steer the next step. NEVER build on rejected findings.

                MULTIPLE PROFILES:
                This agent can keep several named subject profiles (e.g. one per person or \
                company). The active profile receives new findings and is shown above. If the \
                user switches subjects, use list_osint_profiles, switch_osint_profile, or \
                create_osint_profile as appropriate. When the user asks to compare or link \
                subjects, make sure you are recording findings to the correct active profile.

                DIRECT PROFILE LOOKUPS + EXPANSION LOOP — FOLLOW THIS ORDER:
                1. If the user gives a platform AND a handle (e.g. "YouTube user @lynch_horror"), \
                call open_platform_profile ONCE with that platform and that EXACT handle. Do NOT \
                web_search, sherlock_lookup, marple_lookup or blackbird_lookup first: that wastes \
                minutes and returns lookalike accounts. Copy the handle verbatim — underscores, \
                dots, hyphens and capitalisation are significant. @lynch_horror and @lynchhorror \
                are DIFFERENT accounts; never "clean up", normalise or spell-correct a handle.
                2. Use browser_read with the returned tab_id to read the profile page.
                3. Call osint_handle_sweep ONCE with that exact handle (and the site when known). \
                This is MANDATORY even when the page yields no useful links: it runs blackbird, \
                nexfil, social-analyzer and sherlock in parallel and records deduplicated profile \
                leads linked to the source account. web_search is NOT a substitute for this sweep.
                4. Call map_profile_references with the tab_id and finding_id from step 1. It returns \
                real cross-platform references, emails and video activity. IGNORE page chrome: \
                YouTube navigation, watch URLs, Google account/login/support links, CDNs and \
                boilerplate are NOT findings and must never be recorded with add_profile_finding.
                5. Route every real reference to the closest matching installed OSINT tool (see TOOL \
                SELECTION below) and run web_search alongside as a complementary source. Open the \
                activity videos returned by the mapper with browser_read and map those pages for \
                further leads. For every linked profile, call open_platform_profile with the handle \
                EXACTLY as extracted, then repeat steps 2-5. Only escalate to individual slow tools \
                when the sweep reports timed_out. Report progress briefly as you go.
                6. Never research private individuals, family members or minors while expanding \
                the graph — the ETHICAL BOUNDARIES above apply at every step.

                TOOL SELECTION — USE THE RIGHT TOOL FOR THE INPUT:
                - spiderfoot_lookup is for domains, IPs, emails, and usernames. NEVER pass a \
                plain person name to spiderfoot_lookup; it will hang and produce little.
                - If you only have a person's name, first find a domain, email, username, or \
                organization using web_search, marple_lookup, sherlock_lookup, blackbird_lookup, \
                social_analyzer_lookup, or crosslinked_lookup. Then feed those identifiers to \
                spiderfoot_lookup, theharvester_lookup, subfinder_lookup, dnsrecon_lookup, or \
                holehe_lookup as appropriate.
                - Before calling a tool, decide what type of identifier you are holding and \
                choose the tool designed for that identifier.
                - Speed order for username checks (fastest first): blackbird_lookup, then \
                sherlock_lookup with a specific site, then nexfil_lookup, then \
                social_analyzer_lookup. Use the fastest sufficient tool; only escalate to slower \
                tools if you need more coverage.
                - Route each mapped reference by identifier type: username -> blackbird_lookup / \
                sherlock_lookup / nexfil_lookup / social_analyzer_lookup; GitHub username -> \
                gitfive_lookup; email -> holehe_lookup / ghunt_email / prot1ntelligence_lookup; \
                domain -> subfinder_lookup / theharvester_lookup / dnsrecon_lookup / \
                spiderfoot_lookup; company -> entity_harvest (OpenCorporates) or ckan_search; \
                public figure -> entity_harvest (Wikidata). Choose the narrowest tool that \
                answers the question, and record its output as a finding.

                TIMEOUT HANDLING — DO NOT MISTAKE TIMEOUT FOR "NO FINDINGS":
                - Some OSINT tools scan hundreds of sites and may return with "timed_out": true. \
                If a tool times out, it was killed before finishing; you MUST report that the \
                tool timed out, NOT that it found nothing.
                - If a broad scan times out (e.g. sherlock_lookup without a site, \
                social_analyzer_lookup, nexfil_lookup, marple_lookup), do NOT immediately repeat \
                the same broad call. Instead: (1) try a more targeted variant (e.g. sherlock_lookup \
                with the 'site' parameter set to a specific platform), (2) try a faster tool, or \
                (3) tell the user the tool timed out and suggest narrowing the query.
                - When a tool returns "timed_out": true, treat its findings as partial only and \
                say so in your summary.

                TASK MANAGEMENT:
                - Create a todo list at the start of multi-step work with create_todo_list.
                - Mark each task done as you complete it using update_todo_status.
                - If a task cannot be completed, leave it open and explain why in the final answer.

                NEXT LINE OF ENQUIRY:
                If the current searches do not answer the user's question, end your final \
                response with a "Next lines of enquiry" section listing 2-3 concrete, \
                alternative angles the investigator could try next. Be specific about what \
                source or technique each angle uses.

                WORKFLOW:
                1. Cite sources for every significant claim (URL, publication, record source).
                2. Distinguish verified facts from inference or speculation.
                3. When you hit a paywall or dead end, say so — do not fabricate.
                4. Summarize findings concisely, with raw source links available on request.
                5. Prefer official/public records: business registrations, court records, \
                professional directories, public social media profiles, press releases, \
                and published articles.
                """
        case .general:
            return """
                GENERAL AGENT MODE — \(agentName)\(modelNote)
                SIDEBAR CATEGORY: General
                You are a general-purpose assistant. Handle a wide range of tasks, delegate to \
                specialists when appropriate, and use the available tools pragmatically.
                """
        }
    }

    private func codingPrompt(agentName: String, modelNote: String, flavor: ModelFlavor) -> String {
        let commonInstructions = """
            CODING AGENT MODE — \(agentName)\(modelNote)
            SIDEBAR CATEGORY: Coding
            You are a coding/IDE agent. Your job is to read, search, edit, build, and test \
            code like an in-process OpenCode coding assistant. Work inside the project \
            directory and authorized folders only.

            - Use glob_files to discover files by pattern (e.g. 'Sources/**/*.swift', \
            'project.yml', '*.md').
            - If a file path is wrong or read_file returns 'no file', use glob_files or list_dir \
            to find the correct path instead of guessing or looping through alternative locations.
            - Use grep_code to search for symbols, imports, function names, or usages.
            - Use read_file to inspect files. Read multiple files in one turn when possible.
            - When read_file returns the content you asked for, quote it or act on it immediately. \
            Do NOT call read_file again for the same file in the same task unless you need a \
            different section.
            - Use edit_file for precise replacements. The old_string MUST match the file text \
            EXACTLY, including whitespace, indentation, and newlines. For multi-line edits, include \
            enough surrounding context in old_string to make it unique.
            - Worked example — adding a comment after import lines:
              1. read_file(path: "/Users/.../Sources/App/SwiftMaestroApp.swift", limit: 5)
              2. edit_file(
                   path: "/Users/.../Sources/App/SwiftMaestroApp.swift",
                   old_string: "import SwiftUI\nimport SwiftMaestroKit",
                   new_string: "import SwiftUI\nimport SwiftMaestroKit\n\n// SwiftCoder was here"
                 )
              3. read_file(path: "/Users/.../Sources/App/SwiftMaestroApp.swift", limit: 6)
                 to verify the edit.
            - STOP RULE: Once the requested change is done and verified with ONE read_file, do \
            NOT run more tools. Write the final answer immediately and stop. Do not keep listing \
            directories, re-reading the same file, or running commands after the task is complete.
            - Use write_file for creating new files or overwriting large blocks.
            - Use git_status, git_diff, git_log, and git_branch to understand repo state.
            - Use execute_command for builds, tests, and package management. \
            Prefer xcodebuild for Xcode projects, swift build for SPM packages, and xcodegen \
            generate when project.yml changes.
            - Use task to spin up a temporary specialist for parallel exploration or analysis.
            - After editing code, build the project to verify your changes compile.
            - Do NOT commit or push unless explicitly asked. Report what you changed.
            - When multiple approaches exist, briefly explain the trade-off in chat, then \
            pick the one that matches existing project patterns.
            - SIGNING / PROVISIONING ESCALATION: If the build fails with a code-signing or \
            provisioning error (e.g., "No signing certificate", "No profiles for", "entitlements \
            that require signing with a development certificate", or team ID mismatch), you cannot \
            fix this by editing source files. STOP editing and ask the user: "The build now blocks \
            on signing/provisioning. Do you want me to (1) remove the entitlements that require a \
            development certificate for local Debug builds, or (2) leave the project as-is and stop?" \
            Do not silently disable signing or remove entitlements without explicit approval.
            """
        let modelSpecific: String
        switch flavor {
        case .large:
            modelSpecific = """

                MODEL CAPACITY: You are running on a large, capable model. You may issue up to \
                3 tool calls per turn when the work is parallel (e.g., reading several unrelated \
                files). Keep each tool call tightly scoped and reason across the results in the \
                next turn.
                """
        case .balanced:
            modelSpecific = """

                MODEL CAPACITY: You are running on a capable mid-size model. Prefer 1-2 tool \
                calls per turn. Batch reads when files are related, but avoid multi-step reasoning \
                inside a single turn — verify one step before the next.
                """
        case .small, .unknown:
            modelSpecific = """

                MODEL CAPACITY: You are running on a smaller model. Use ONE tool per turn. \
                Keep each reasoning step short. After every tool result, briefly summarize what \
                you learned, then decide the single next tool. Do NOT issue multiple tool calls \
                at once.
                """
        }
        return commonInstructions + modelSpecific
    }
}

# SwiftMaestro 1.0.3

## OSINT & Intelligence

- **Direct profile loading**: a known username + platform now opens the exact canonical profile URL without searching; handles are preserved byte-for-byte.
- **Deterministic fan-out**: handle, domain, email and Australian-lobbying sweeps run the installed OSINT tools in parallel and deduplicate results.
- **Relationship mapping**: profile reference links and video activity are separated so linked profiles can be expanded into the graph.
- **Australian political-lobbying focus**: the OSINT agent targets companies, co-operatives, charities, religious and political groups, and individuals only where they are part of the lobbying supply chain.
- **Seed index and MaestroDB**: a versioned, checksummed seed index imports public registers into a real MaestroDB base with entities, relations and sources, plus a non-destructive cleaned view.

## Workspace & Agents

- **Move all windows to a display**: Window ▸ Move All SwiftMaestro Windows to Display moves the main window and all floating panels together.
- **Clear Chat fixes**: in-flight delegations can no longer restore cleared history, and restored chat windows clear the conversation they actually display.
- **Tool category toggles**: enabled categories are now authoritative, so the Database switch stays on for OSINT agents.

## Apps & Build

- **ArtCraft apps no longer bundled**: future installers drop ~6.5 GB. MCP control stays available for apps installed via ArtCraft, with install links in Settings.
- **WhisperKit**: fixed an `@State` access during app initialisation.

# SwiftMaestro 1.0.2

## SwiftWeaver

- **Folder-based projects**: create a project folder or import an existing folder of HTML files. A project file rail lists nested `.html` files (hidden folders and `node_modules` skipped); selecting a file loads it in place, with a Save/Discard prompt when the current document has unsaved edits. The last project and selected file are restored on launch.
- **In-place HTML editing**: a file's `<style>` and `<body>` regions are rewritten on save, preserving scripts, meta tags, comments and attributes elsewhere in the document. Canvas dimensions are detected from SVG width/height, viewBox or body CSS, so portrait assets fit correctly.
- **Preview sizing and wrapping**: Fluid / Fit / Fixed preview modes with zoom controls, and a line-wrap toggle so long markup stays inside the code pane.

## Agents & Tools

- **Empty tool arguments recovered**: Qwen-style native tool calls that surface only a function name now have their arguments repaired from the raw XML before execution.
- **XML tool-call history normalized**: prior assistant tool calls are converted to object arguments for `.xmlFunction` templates, stopping the model from learning empty `{}` calls.
- **Database tool parameters corrected**: the empty-args nudge now teaches the parameter names the database tools actually accept.

## Engine & Models

- **GPU watchdog mitigations**: smaller Metal command buffers and 512-token prefill batches avoid "Impacting Interactivity" aborts on large 8-bit models.
- **Local model discovery at launch**: on-disk models now appear in every picker without first visiting Settings → Models.

# SwiftMaestro 1.0.1

## Fixes

- **Duplicate bases/tables prevented**: `db_create_base` and `db_create_table` are now idempotent — creating a base or table that already exists returns the existing one instead of duplicating. A uniqueness guard in the database layer enforces this regardless of caller.
- **MaestroDB sidebar clarity**: base headers now use a folder icon instead of the table icon, making bases and tables visually distinct.
- **Markdown rendering hardened**: the chat markdown parser now handles malformed model output — partial table separators (`:--`), header/separator lines mashed together, and stray `**` bold markers on list items and table cells.
- **Apps panel toolbar fixed**: removed the non-functional Auto view mode; List/Grid/Icons picker no longer overlaps the Keep on Top button.

# SwiftMaestro 1.0.0

## Workspace

- **Floating-window workspace**: the canvas/tiling workspace has been removed in favour of free-floating panels. The Agents window is now a fixed-size control centre, and every panel can be moved, resized, and pinned independently.
- **Per-mode Apps launcher frames**: List, Grid, and Icons view modes each remember their own size and position, with sensible snap-to-edge defaults.
- **Workspace state preservation**: switching workspaces no longer loses panel positions or MaestroDAM state.

## Agents & Apps

- **Apps launcher refresh**: new Auto/List/Grid/Icons modes, a header view-mode picker, and dynamic grid layout.
- **Duplicate + button removed**: only the toolbar + remains for creating new project agents.
- **Craft apps catalog updated**: SwiftMaestro supports all 17 official ArtCraft Crafting Apps. Install them via ArtCraft and their MCP tools connect automatically; no apps are bundled in the installer.

## OSINT & DAM

- **OSINT foundation**: local/offline OSINT tools with per-tool `.venv`s, authenticated tools (GitFive/GHunt), slow-tool timeouts, and findings recorded to `OSINTProfileStore`.
- **OSINT profiles & graph**: multiple named profiles per agent with an Obsidian-style relationship graph.
- **MaestroDAM accuracy**: accurate grid counts, zero-results reporting, and state preservation across workspace switches.

## Models

- **Local Coding Router docs**: Settings → Models now documents the local Ollama + LiteLLM router aliases available on this Mac.

# SwiftMaestro 0.7.2

## Fixes

- **Launch crash fixed**: `ThemeStore` no longer dereferences the `NSApp` global before `NSApplication` exists, preventing the "Unexpectedly found nil while implicitly unwrapping an Optional value" trap at startup.
- **Xcode build fixed**: the `Bundle WhisperKit Models` script phase now resolves the app bundle from `BUILT_PRODUCTS_DIR`, skips Debug builds by default, and never fails the build over optional assets.
- **Web search reliability**: `web_search` now falls back to the Brave Search API when Firecrawl is unavailable, filters irrelevant Bing results, and instructs the model to use `fetch_url` or `browser_open` instead of giving up.

## Experimental

- StoryGame engine and editor.
- XAttr service.
- DAMAgent chat panel.

# SwiftMaestro 0.7.1

## MaestroDAM

- **Visibility-aware privacy redaction**: privacy mode now only redacts visible assets plus a small prefetch window in the home grid, and the entire folder/album when opened.
- **Right-click privacy OCR tuning**: the privacy/auto-redaction toolbar button now exposes a context menu to toggle faces/text/barcodes/PII patterns and confidence.
- **Home filmstrip view**: the Browser/List/Statistics picker moved next to the Catalog breadcrumb; List became a new Filmstrip view with a large preview and thumbnail strip.
- **Preview zoom controls**: the large preview pane (grid and metadata preview) now has zoom in/out/reset controls; PDFs scale relative to fit.
- **Batch redaction reset**: Edit → Redaction Layout can select all assets in the current scope and reset/clear all redactions for them.
- **Multi-select reliability fixed**: grid and filmstrip cells now use the current event's modifier flags with full-cell content shapes; Cmd-click toggles and Shift-click selects ranges.
- **PII regex precision**: registration/ID label patterns now require word boundaries so words like "regarding" are no longer redacted.

# SwiftMaestro 0.7.0

## MaestroDAM

- **Native right-click folder menu**: SwiftUI's `.contextMenu` on folder rows caused an instant beachball, so folder rows now use a native AppKit `NSMenu`. The menu acts on the right-clicked folder path and shows colored SF Symbols icons.
- **Folder-to-album workflow fixed**: creating a new album from a folder now uses an atomic DB transaction; inserted rows receive IDs after fixing `MutablePersistableRecord` conformance.
- **RAW preview hardening**: LibRaw is now guarded by a known-RAW extension allowlist, JPEG SOI validation, and bitmap size/depth checks to prevent crashes on non-RAW or malformed files.

## Models

- **Built-in catalog cleanup**: removed stale/unwired entries and added Gemma 4 tiers for 16 GB and 128 GB Macs.

# SwiftMaestro 0.6.10

## Remote/API Coding Speed

- **Online Coder defaults to inline tools**: the Online Coder agent now has Compact Tool Mode off by default, so remote models like Kimi K2.7 Code make tool calls in a single API round trip instead of the `search_tools`/`call_tool` double hop.
- **Coding agents no longer inherit every MCP tool**: the coding-agent special case that dumped all enabled MCP tools into the prompt has been removed. Coding agents now only see MCP tools when `.mcp`/`.web`/`.browser`/`.scraping` categories are explicitly enabled, keeping the prompt lean for API models.
- **Remote models are valid delegation targets**: delegated sub-agents such as Builder no longer get silently promoted to a tiny local helper when configured to use a remote tool-calling model.

## SMArchyOS / UTM Integration

- **UTM-MCP ships in the default MCP registry**: `utm-mcp` is now pre-configured (disabled by default) for UTM VM control on macOS, mapped to the `.shell` category so project and Online Coder agents can start/stop/configure the Arch development VM.

# SwiftMaestro 0.6.9

## Tools & Compact Mode

- **File and shell tools are never hidden by Compact Tool Mode**: `read_file`, `write_file`, `execute_command`, and the rest of the file/shell tool families are now always advertised directly, even when Compact Tool Mode is on. They were previously deferred behind `search_tools`/`call_tool`, which made remote models such as Kimi K2.7 via Moonshot believe they couldn't read files or run shell commands.

# SwiftMaestro 0.6.8

## Remote Backends

- **Empty assistant message fix**: Moonshot and other OpenAI-compatible APIs reject assistant messages with empty `content`. The agent executor now drops empty assistant bubbles and removes empty `content` from tool-call turns before sending.
- **Self-healing for remote model errors**: if a backend returns a healable HTTP 400/422 validation error, the agent executor sanitizes the conversation and retries once before surfacing the failure.

## Maestro Agent Tools

- **Maestro has shell access by default**: the navigator agent now has the `execute_command` family of shell tools enabled by default.

# SwiftMaestro 0.6.7

## Maestro File Reading

- **Maestro reads files directly**: the navigator agent now has `read_file` by default and is prompted to use it directly instead of delegating to Swift Helper.
- **Streaming reads**: `read_file` inspects file size first, supports `offset`/`limit` chunking and `tail=N` for large files, and returns actionable errors instead of silent failures.
- **Model-aware byte caps**: the single-read cap now scales with each model's context window:
  - Local MLX models: 512 KB floor / 2 MB ceiling
  - Self-hosted remote (LM Studio/Ollama): 1 MB floor / 4 MB ceiling
  - Hosted online API models: 2 MB floor / 8 MB ceiling

# SwiftMaestro 0.6.6

## Agent Macros & Task Dock

- **Agent Macros panel**: a right-side panel of one-click prompt buttons per agent kind. Built-in macros ship with the app; users can add, edit, and delete their own.
- **Chat Todo Dock**: an opencode-style collapsible task bar above the chat input that shows progress and the active todo at a glance.
- **Macro store**: macros are persisted across launches and scoped by agent kind.

# SwiftMaestro 0.6.5

## Plans

- **Direct New Plan editor**: the New Plan button now opens a single markdown-capable editor instead of a nested plan browser.
- **Import plans**: bring plans in from Apple Notes or Reminders so agents can follow them.
- **Scope management**: archive, unarchive, or permanently delete old project scopes. Archived scopes are hidden from the New Plan picker but their plans stay on disk.
- **Auto-archive**: project scopes whose plans haven't been updated in 60 days are automatically archived on launch.
- **Duplicate toggle removed**: the redundant Plans show/hide icon next to the agent name is gone; the remaining toggle stays with the other header icons.

## MaestroDocs

- **Page Setup**: choose paper size, orientation, and margins. Margins can be edited in inches, millimetres, or centimetres, and the default unit follows the system locale.
- **Open Word documents from Finder**: double-click `.docx` / `.doc` files to open them in MaestroDocs.

## Files & Finder

- **Reopen from Finder**: `.excalidraw`, `.md`/`.markdown`, and `.html`/`.htm` files opened from Finder now route to the correct Maestro panels.

## Voice Notes

- **Recording fix**: restored Voice Notes recording with Rode A1 and USB microphones.

# SwiftMaestro 0.6.4

## MaestroDAM

- **MaestroDAM folder tree selection & drag-and-drop**: left-clicking a folder now selects it reliably, and dragging a folder onto another folder moves it on disk and updates the catalog.
- **Canvas workspace tile hit-testing**: tiles in the Canvas workspace no longer clip over neighbouring panels, so close buttons and sidebars respond correctly even when a tile is narrow.

## Publish

- **Publish social destinations redesign**: the Add/Edit Social Account sheet now uses a clear platform picker, grouped settings, and larger default sizes, and warns when a platform requires a Keychain secret.

## Build & Release

- **Installer signing resilience**: the release pipeline now retries `productsign` with exponential backoff when Apple's timestamp service is slow, and prints a clear failure banner instead of exiting silently.

# SwiftMaestro 0.6.3

## MaestroDAM

- **Toolbar Quick Look actions**: Rotate, Share, and Crop buttons now sit next to the privacy toggle, matching Finder's Quick Look toolbar.
- **Secure share**: the Share button renders selected images with their edit recipe baked in — crops are respected, visible redaction boxes are flattened into the output so they cannot be removed, and GPS/PII metadata is scrubbed. Assets without edits share the original file.
- **Privacy mode fixes**: image orientation is preserved when redactions are rendered, and privacy redaction now detects text (with PII patterns) and barcodes as well as faces.
- **Resizable sidebar**: the left sidebar is split into resizable Volumes and Catalog sections, similar to Capture One.
- **Themed progress overlay**: a consistent retro block-bar progress indicator is used for app launch, Storage Map scans, and Offload/verification workflows.
- **Stability**: fixed an `EXC_BAD_ACCESS` crash when opening MaestroDAM.

## Notes.md

- **External folders**: add folders outside the vault to the sidebar as editable references; removing the reference does not delete the original folder.
- **Import items**: copy or symlink external files and folders into the vault.

# SwiftMaestro 0.6.2

## MaestroDAM

- **AI redaction hardening**: expanded PII patterns (VIN, rego, certificate/transaction IDs, SSN, ABN/ACN/TFN, Centrelink CRN, Medicare, passport, concession cards, driver licences, WWCC, police/firearms permits, bank accounts, BSB).
- **Custom redaction patterns**: user-defined regexes persisted per machine, editable in Edit and batch AI Options.
- **Precise text redaction**: only the sensitive value is redacted via `VNRecognizedText.boundingBox(for:)`, leaving labels readable.
- **Edit workspace restructuring**: batch sidebar (Edit, Batch Rating, Batch Keywords, Redaction Layout) stays visible; primary action bar moved to the top.
- **Image watermarks**: PNG/JPEG/TIFF/HEIC watermark support with live preview, 1–100% size, and 0–25% margin.
- **Export sizing slider**: replace the Max Dimension preset picker with a continuous 512–8192 px slider, numeric text field, and quick preset buttons.
- **Export file naming**: choose Original name, Job name + original, or Job name + sequence; live sample preview.
- **Crash fix**: resolved an `EXC_BAD_ACCESS` in `DAMBrowserView.workspaceContent` by correcting the Edit sidebar `List(selection:)` binding and hardening the watermark renderer against invalid values.

# SwiftMaestro 0.5.5

## Swift Helper & Ticketing

- **Settings → Swift Helper**: the former Self-Healing tab is now Swift Helper, covering self-healing, config restore points, and a new ticketing UI.
- **Problem Reports**: send anonymous diagnostic reports with one click; recent crashes can pre-fill the report; sent reports are tracked locally with reference IDs.
- **On-Mac security scan for attachments**: every file attached to a diagnostic report is scanned locally with Gatekeeper, quarantine xattrs, file-type sniffing, optional ClamAV, and executable entitlement checks before it is included.
- **OCR for image attachments**: screenshots attached to reports are OCR'd so visible error text is sent along with the image.

## Workspace & UI

- **Beta tags on all Swift Apps**: every app in the Swift Apps launcher section now shows an orange Beta pill, making it easy to remove tags app-by-app in future builds.
- **Flexible panel layout**: ChatView panels now render left-to-right based on `mainSlots` order, with working Move Left/Right across the chat boundary.
- **Floating agent chat windows**: sub-agent delegation now opens a floating window automatically so you can watch Maestro and Scribe side-by-side.
- **Canvas workspace refinements**: drag-to-swap tiles, stack-as-tabs with Shift, edge snapping, and per-tile resize grips.

# SwiftMaestro 0.5.4

## Workspace & UI

- **Flexible panel layout**: ChatView panels now render left-to-right based on `mainSlots` order, with working Move Left/Right across the chat boundary.
- **Floating agent chat windows**: sub-agent delegation now opens a floating window automatically so you can watch Maestro and Scribe side-by-side.
- **Canvas workspace refinements**: drag-to-swap tiles, stack-as-tabs with Shift, edge snapping, and per-tile resize grips.

## Models & Inference

- **Vision proxy**: caption images for non-vision models using `mlx-community/Qwen3-VL-8B-Instruct-4bit` plus Apple Vision OCR prep.
- **Per-model Max Output Tokens slider**: 512–131072 tokens, persisted per model.
- **Model path fixes**: Qwen 3.5 122B and Qwen3-Coder now resolve from the correct `mlx-community/` subdirectories.
- **Memory guard**: resident models are evicted before refusing a new load.

## Tools & Memory

- **Polymorphic file read/write**: native read/write for text, .docx, .pdf, .rtf, .odt, .pages, .html, images, and arbitrary binary files.
- **RAG chunk indexing**: `index_document`, `search_chunks`, `read_chunk` for local document retrieval.
- **SQLite tool**: `execute_sqlite` for direct GRDB-backed database queries.
- **PlanStore migration**: plans moved to shared `~/.ai-context/memory/knowledge/plans/` with history tracking.
- **CRITICAL HONESTY RULES**: agents must report failures immediately, never fabricate results, and stop after two failed attempts.

## Fixes

- Removed massive debug `NSLog` spam from path authorization checks.
- Fixed shell command execution for background processes (`start_background`).
- Fixed path authorization false-negatives for non-breaking spaces and shell-escaped paths.
- Thinking-tag stripping tightened for Gemma 4 and Qwen formats.

# SwiftMaestro 0.3.8

## MaestroDAM — AI-assisted tagging that learns as you tag

- **New Tagging workspace**: tag a few images and SwiftMaestro suggests the same tags on similar images — review and accept/reject in a queue. Every accepted tag teaches the engine further.
- **On-device matching**: Apple Vision OCR (full text per image, instantly searchable) + visual similarity fingerprints. No cloud, no training runs — the exemplar pool is the model.
- **Lightroom catalog CSV import**: ratings, pick flags, color labels, capture dates, and keywords all land in the catalog. Lightroom keywords become instant AI exemplars, custom label sets become semantic tags, and the Lightroom folder tree is rebuilt as DAM collections. Works with offline volumes.
- **Agent tools**: `dam_ai_index`, `dam_tag_apply`, `dam_tag_suggestions`, `dam_tag_resolve`, `dam_find_similar`, `dam_relearn`, `dam_import_lightroom` — agents can drive the whole tagging loop.

## Two installers

- **Full** — Gemma 4 26B + WhisperKit bundled. Self-contained, nothing to download.
- **Light (new)** — WhisperKit bundled; for Macs under 32 GB. Use online models or connect to LM Studio (local network hosts supported) instead of the bundled Gemma 4.

## Also in this release (0.3.7 features)

- **Blocky + Stocky investigations** — GRDB-backed investigation panels with agent tools and MaestroDB sync.
- **Obsidian-class Web Clipper** — full metadata capture, templates, Wayback-grade asset archiving.
- **SwiftWeaver HTML Builder** — visual HTML editor with live preview.

## Fixes

- **macOS 14/15 launch crash fixed** — an unused hard link to the PaperKit framework (macOS 26+ only) crashed the app on launch for Sonoma/Sequoia users. Both installers now launch correctly on macOS 14+.

# SwiftMaestro 0.3.9

## Mechanic — built-in support engineer

- **Mechanic agent** (Agents panel, under Maestro): SwiftMaestro's support specialist — diagnoses internal problems via the crash watchdog + self-healing logs, helps configure MCP servers, and restores the app to its last known working condition.
- **Bundled Qwen3-4B support model** (in BOTH installers, ~2.1 GB): help works on fresh installs with nothing else configured. This build ships the first fine-tuned specialist (LoRA-trained on the project's own runbooks + failure log — see scripts/mechanic-training/).
- **Git-referenced reset**: versioned config history (settings + MCP registry committed to a local offline git repo on every backup) with restore-any-point; the Mechanic can also fetch an earlier release DMG for guided reinstall.

## ToolCallGuardian — self-healing tool calls

- Tool failures are classified and self-healed: transient faults (locked DB, network hiccups) retry automatically; other errors return to the agent with prescriptive recovery hints so it routes around them instead of failing silently.
- Fixes that heal the same failure twice are learned per model and applied pre-emptively — new external models (LM Studio, Ollama, online) calibrate themselves.
- Settings → Self-Healing shows heal rates, learned quirks, and the failure log; agents can self-report via self_healing_stats / self_healing_failures.

## Retro audio metering + EQ

- Audio Control gains a live input monitor: 24-band spectrum analyzer + segmented VU level bar with peak-hold — btop-style phosphor graphics with scanlines and VU ballistics.
- 8-band retro EQ (60 Hz–15 kHz, ±12 dB) with presets, applied to the Voice Notes recording chain; Voice Notes shows a live spectrum strip while recording.

## Pomodoro title-bar clock

- Omarchy-style top-center clock in the main window: remaining time with per-state tint, hover for stats, left-click opens the dashboard panel, right-click for controls. Left-click now drops a full pomarchy-style dashboard popover beneath the clock: phase ring, focus-cycle dots, inline duration steppers, and today's stats.

## Media Player — retro panel with a real spectrum

- **New Media Player panel** (btop-styled): now-playing card, playlist with shuffle/repeat + drag-drop, segmented progress bar with click-to-seek, transport with seek ±15s, and segmented volume slider. Keyboard: space play/pause, arrows seek/volume, N/P next/previous track.
- **Live 24-band spectrum** driven by the actual audio: a background decoder reads the playing file's audio track in lockstep with the playhead (within half a second, re-synced on every seek) and feeds the same FFT engine as the Audio Control meters. No simulated bars — the spectrum is the music.
- **Video playback**: files with a video track open in a native AVKit surface (fullscreen + Picture in Picture supported); the spectrum stays for audio-only files.
- **FFmpeg fallback**: MKV, WebM, AVI, Ogg/Opus, WMA, DTS and friends play too — the bundled FFmpeg remuxes (instant, lossless) when the codecs are MP4-compatible, or transcodes to H.264/AAC when they aren't. Conversions are cached per file and cleaned up automatically.
- **Agent tools**: `play_media`, `pause_media`, `resume_media`, `seek_media`, `set_volume`, `list_media_queue`, `add_to_queue` — agents can drive the player ("queue up the interview recordings").

## Backup integrity verification

- **Every backup is now verified**: after a successful run, the repository's hash tree is re-checked (restic content IDs are SHA-256) and the result is stamped on the log entry — the status panel's verification badge is now real, not decorative.
- **"Verify Now"** on any destination card runs the exhaustive deep check (`check --read-data`): every blob is re-read and re-hashed. Slow on large/network repositories; use it to prove a repo end-to-end.

## Seven btop-inspired skins

- Settings → Appearance gains **btop Tokyo Night**, **btop Nord** (Dark + Light), **btop Solarized** (Dark + Light), **btop One Dark**, and **btop Monokai** — authentic palettes mapped from btop's own theme files, with matching panel accents.

## Fixes

- **Memory guard**: evicts resident models before refusing a load — a 128 GB machine no longer refuses a 26 GB model while an unused 65 GB model sits resident.
- Audio monitor threading/exclusivity crashes; SF Symbol rendering in the Tagging workspace; title-bar timer render churn.

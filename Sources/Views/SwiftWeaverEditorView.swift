import SwiftUI
import WebKit
import Darwin

// MARK: - HTML/CSS Editor (WYSIWYG)

/// A split-pane WYSIWYG editor for HTML/CSS. The left pane is a
/// code editor (tabbed HTML / CSS), the right pane is a live WKWebView
/// preview that re-renders on every keystroke. Exports to transparent PNG
/// via WKWebView snapshot.
struct SwiftWeaverEditorView: View {
    @State private var store = SwiftWeaverStore.shared
    @State private var selectedTab: CodeTab = .html
    @State private var fontSize: Double = 13
    @State private var viewMode: ViewMode = .split
    @State private var splitVertical = false   // split mode: side-by-side vs top/bottom
    @State private var cursorLocation: Int = 0
    @State private var exportAlertMessage: String?
    @State private var pendingInsert: String?
    @State private var selectedPublishTag: PublishTag? = nil
    @State private var selectedNeocitiesConfigID: UUID?
    @State private var isUploadingToNeocities = false
    @State private var neocitiesUploadMessage: String?

    /// Dreamweaver's signature Code / Split / Design modes.
    enum ViewMode: String, CaseIterable {
        case code = "Code"
        case split = "Split"
        case design = "Design"
    }

    enum CodeTab: String, CaseIterable {
        case html = "HTML"
        case css = "CSS"
    }

    /// Publish system tags that can be stamped onto the exported PNG as a
    /// Finder tag, so Publish (or MaestroDAM) can pick it up later.
    private var systemPublishTags: [PublishTag] {
        PublishStore.shared.tags
            .filter { $0.isSystem }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private var selectedNeocitiesConfigName: String? {
        guard let id = selectedNeocitiesConfigID else { return nil }
        return PublishStore.shared.neocitiesConfigs.first { $0.id == id }?.sitename
    }

    // MARK: - Default Templates

    static let defaultHTML = SwiftWeaverDefaults.html
    static let defaultCSS = SwiftWeaverDefaults.css

    // MARK: - Template Gallery

    struct Template {
        let name: String
        let icon: String
        let html: String
        let css: String
    }

    static let templates: [Template] = [
        Template(
            name: "Title Card",
            icon: "rectangle.split.2x2",
            html: """
            <div class="title-card">
              <div class="tagline">PRESENTED BY</div>
              <div class="title">Your Title Here</div>
              <div class="subtitle">Subtitle goes here</div>
              <div class="accent-line"></div>
            </div>
            """,
            css: """
            * { margin: 0; padding: 0; box-sizing: border-box; }
            body { font-family: -apple-system, "SF Pro Display", sans-serif; background: transparent; width: 1920px; height: 1080px; overflow: hidden; }
            .title-card { position: absolute; top: 50%; left: 50%; transform: translate(-50%, -50%); text-align: center; }
            .tagline { color: rgba(255,255,255,0.5); font-size: 14px; letter-spacing: 6px; text-transform: uppercase; margin-bottom: 16px; }
            .title { color: #fff; font-size: 80px; font-weight: 800; letter-spacing: -2px; line-height: 1.05; }
            .subtitle { color: rgba(255,255,255,0.7); font-size: 24px; font-weight: 400; margin-top: 12px; }
            .accent-line { width: 60px; height: 4px; background: #7c3aed; border-radius: 2px; margin: 24px auto 0; }
            """
        ),
        Template(
            name: "Lower Third",
            icon: "rectangle.bottomthird.inset.filled",
            html: """
            <div class="lower-third">
              <div class="accent-bar"></div>
              <div class="content">
                <div class="name">John Doe</div>
                <div class="role">Creative Director</div>
              </div>
            </div>
            """,
            css: """
            * { margin: 0; padding: 0; box-sizing: border-box; }
            body { font-family: -apple-system, "SF Pro Display", sans-serif; background: transparent; width: 1920px; height: 1080px; overflow: hidden; }
            .lower-third { position: absolute; left: 60px; bottom: 80px; display: flex; flex-direction: row; align-items: stretch; }
            .accent-bar { width: 5px; background: #3b82f6; border-radius: 3px 0 0 3px; }
            .content { background: rgba(12,12,18,0.92); border: 1px solid rgba(59,130,246,0.3); border-left: none; border-radius: 0 10px 10px 0; padding: 18px 28px; display: flex; flex-direction: column; gap: 4px; }
            .name { color: #fff; font-size: 34px; font-weight: 600; }
            .role { color: rgba(255,255,255,0.7); font-size: 16px; }
            """
        ),
        Template(
            name: "Info Grid",
            icon: "square.grid.2x2",
            html: """
            <div class="grid">
              <div class="card"><div class="icon">🚀</div><div class="card-title">Speed</div><div class="card-text">Lightning fast performance</div></div>
              <div class="card"><div class="icon">🔒</div><div class="card-title">Secure</div><div class="card-text">End-to-end encryption</div></div>
              <div class="card"><div class="icon">🎨</div><div class="card-title">Design</div><div class="card-text">Beautiful interfaces</div></div>
              <div class="card"><div class="icon">⚡</div><div class="card-title">Power</div><div class="card-text">Enterprise grade</div></div>
            </div>
            """,
            css: """
            * { margin: 0; padding: 0; box-sizing: border-box; }
            body { font-family: -apple-system, "SF Pro Display", sans-serif; background: transparent; width: 1920px; height: 1080px; overflow: hidden; }
            .grid { position: absolute; top: 50%; left: 50%; transform: translate(-50%, -50%); display: grid; grid-template-columns: repeat(2, 1fr); gap: 20px; }
            .card { background: rgba(12,12,18,0.88); border: 1px solid rgba(255,255,255,0.1); border-radius: 16px; padding: 32px; width: 380px; }
            .icon { font-size: 40px; margin-bottom: 12px; }
            .card-title { color: #fff; font-size: 24px; font-weight: 600; margin-bottom: 8px; }
            .card-text { color: rgba(255,255,255,0.6); font-size: 16px; line-height: 1.4; }
            """
        ),
        Template(
            name: "Alert Banner",
            icon: "exclamationmark.triangle.fill",
            html: """
            <div class="alert">
              <div class="alert-icon">⚠️</div>
              <div class="alert-content">
                <div class="alert-title">Breaking News</div>
                <div class="alert-subtitle">This is an important announcement</div>
              </div>
            </div>
            """,
            css: """
            * { margin: 0; padding: 0; box-sizing: border-box; }
            body { font-family: -apple-system, "SF Pro Display", sans-serif; background: transparent; width: 1920px; height: 1080px; overflow: hidden; }
            .alert { position: absolute; top: 0; left: 0; right: 0; display: flex; align-items: center; gap: 16px; background: rgba(220,38,38,0.95); padding: 20px 40px; }
            .alert-icon { font-size: 28px; }
            .alert-title { color: #fff; font-size: 22px; font-weight: 700; }
            .alert-subtitle { color: rgba(255,255,255,0.8); font-size: 15px; margin-top: 2px; }
            """
        ),
        Template(
            name: "Social Card",
            icon: "person.crop.rectangle.stack",
            html: """
            <div class="social-card">
              <div class="avatar">👤</div>
              <div class="info">
                <div class="handle">@username</div>
                <div class="followers">12.4K followers</div>
              </div>
              <div class="follow-btn">Follow</div>
            </div>
            """,
            css: """
            * { margin: 0; padding: 0; box-sizing: border-box; }
            body { font-family: -apple-system, "SF Pro Display", sans-serif; background: transparent; width: 1920px; height: 1080px; overflow: hidden; }
            .social-card { position: absolute; top: 50%; left: 50%; transform: translate(-50%, -50%); display: flex; align-items: center; gap: 20px; background: rgba(12,12,18,0.92); border: 1px solid rgba(255,255,255,0.1); border-radius: 16px; padding: 24px 32px; }
            .avatar { width: 64px; height: 64px; border-radius: 50%; background: rgba(255,255,255,0.1); display: flex; align-items: center; justify-content: center; font-size: 32px; }
            .info { margin-right: 24px; }
            .handle { color: #fff; font-size: 20px; font-weight: 600; }
            .followers { color: rgba(255,255,255,0.6); font-size: 14px; margin-top: 4px; }
            .follow-btn { background: #3b82f6; color: #fff; font-size: 16px; font-weight: 600; padding: 10px 28px; border-radius: 24px; }
            """
        ),
    ]

    // MARK: - HTML Snippets

    static let htmlSnippets: [(name: String, icon: String, snippet: String)] = [
        ("Div Container", "rectangle", "<div class=\"container\">\n  \n</div>"),
        ("Section", "rectangle.split.3x1", "<section>\n  \n</section>"),
        ("Header", "text.justify.leading", "<header>\n  \n</header>"),
        ("Footer", "text.justify.trailing", "<footer>\n  \n</footer>"),
        ("Nav", "line.3.horizontal", "<nav>\n  \n</nav>"),
        ("Heading 1", "textformat.size.larger", "<h1>Title</h1>"),
        ("Heading 2", "textformat.size", "<h2>Subtitle</h2>"),
        ("Heading 3", "textformat.size.smaller", "<h3>Section</h3>"),
        ("Paragraph", "doc.text", "<p>Text goes here</p>"),
        ("Span", "textformat.abc", "<span class=\"highlight\">text</span>"),
        ("Image", "photo", "<img src=\"\" alt=\"Description\" />"),
        ("Video", "film", "<video src=\"\" controls></video>"),
        ("Figure", "photo.on.rectangle", "<figure>\n  <img src=\"\" alt=\"\" />\n  <figcaption>Caption</figcaption>\n</figure>"),
        ("Table", "tablecells", "<table>\n  <tr>\n    <td></td>\n  </tr>\n</table>"),
        ("Unordered List", "list.bullet", "<ul>\n  <li>Item</li>\n</ul>"),
        ("Ordered List", "list.number", "<ol>\n  <li>Item</li>\n</ol>"),
        ("Form", "text.cursor", "<form>\n  <input type=\"text\" placeholder=\"Name\" />\n  <button type=\"submit\">Submit</button>\n</form>"),
        ("Input", "character.cursor.ibeam", "<input type=\"text\" placeholder=\"Enter text\" />"),
        ("Button", "rectangle.and.hand.point.up.left", "<button>Click me</button>"),
        ("Iframe", "globe", "<iframe src=\"\" width=\"100%\" height=\"400\"></iframe>"),
        ("SVG", "scribble", "<svg viewBox=\"0 0 100 100\" width=\"100\" height=\"100\">\n  <circle cx=\"50\" cy=\"50\" r=\"40\" fill=\"#7c3aed\" />\n</svg>"),
        ("Canvas", "rectangle.dashed", "<canvas id=\"myCanvas\" width=\"800\" height=\"600\"></canvas>"),
        ("Line Break", "return", "<br />"),
        ("Horizontal Rule", "minus", "<hr />"),
        ("Div with Class", "rectangle.on.rectangle", "<div class=\"custom\">\n  \n</div>"),
        ("Link", "link", "<a href=\"https://example.com\">Link text</a>"),
    ]

    // MARK: - CSS Snippets

    static let cssSnippets: [(name: String, icon: String, snippet: String)] = [
        ("Flex Center", "rectangle.center.inset.filled", "display: flex;\njustify-content: center;\nalign-items: center;"),
        ("Flex Row", "rectangle.split.3x1", "display: flex;\nflex-direction: row;\ngap: 16px;"),
        ("Grid 2 Col", "square.grid.2x2", "display: grid;\ngrid-template-columns: repeat(2, 1fr);\ngap: 16px;"),
        ("Grid 3 Col", "square.grid.3x2", "display: grid;\ngrid-template-columns: repeat(3, 1fr);\ngap: 16px;"),
        ("Absolute Center", "scope", "position: absolute;\ntop: 50%;\nleft: 50%;\ntransform: translate(-50%, -50%);"),
        ("Glass Morphism", "circle.hexagongrid", "backdrop-filter: blur(10px);\nbackground: rgba(255, 255, 255, 0.1);\nborder: 1px solid rgba(255, 255, 255, 0.2);"),
        ("Box Shadow", "square.and.line.vertical.and.square", "box-shadow: 0 4px 6px rgba(0, 0, 0, 0.3);"),
        ("Text Gradient", "character.textbox", "background: linear-gradient(135deg, #7c3aed, #3b82f6);\n-webkit-background-clip: text;\n-webkit-text-fill-color: transparent;"),
        ("Transition", "arrow.triangle.2.circlepath", "transition: all 0.3s ease;"),
        ("Rounded", "rectangle.roundedtop", "border-radius: 12px;"),
        ("Pill Shape", "capsule", "border-radius: 9999px;"),
        ("Text Overflow", "text.append", "overflow: hidden;\nwhite-space: nowrap;\ntext-overflow: ellipsis;"),
        ("Border", "rectangle.dashed", "border: 1px solid rgba(255, 255, 255, 0.15);"),
        ("Gradient BG", "paintbrush", "background: linear-gradient(135deg, #1a1a2e, #16213e);"),
        ("Fixed Size", "arrow.up.left.and.arrow.down.right", "width: 300px;\nheight: 200px;"),
        ("Z-Index", "rectangle.stack", "z-index: 10;"),
        ("Font Size", "textformat.size", "font-size: 16px;"),
        ("Letter Spacing", "textformat.abc", "letter-spacing: 2px;"),
        ("Line Height", "text.justify", "line-height: 1.6;"),
        ("Padding", "rectangle.and.hand.point.up.left", "padding: 16px 24px;"),
        ("Margin Auto", "rectangle.center.inset.filled", "margin: 0 auto;"),
    ]

    // MARK: - Body

    var body: some View {
        VStack(spacing: 0) {
            // ── Inline toolbar (replaces SwiftUI .toolbar which needs NavigationView) ──
            HStack(spacing: 8) {
                // Dreamweaver's signature view-mode switch
                Picker(selection: $viewMode) {
                    ForEach(ViewMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                } label: {
                    EmptyView()
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 200)

                // Split orientation (only meaningful in Split mode)
                Button {
                    splitVertical.toggle()
                } label: {
                    Image(systemName: splitVertical ? "rectangle.split.1x2" : "rectangle.split.2x1")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .disabled(viewMode != .split)
                .opacity(viewMode == .split ? 1 : 0.4)
                .help(splitVertical ? "Switch to side-by-side split" : "Switch to top/bottom split")

                // Preview sizing: unscaled browser, fit-to-window, framed canvas
                Picker(selection: $store.previewMode) {
                    ForEach(SwiftWeaverStore.PreviewMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                } label: {
                    EmptyView()
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 150)
                .help("Preview sizing: Fluid, Fit to window, or Fixed canvas")
                .onChange(of: store.previewMode) { store.previewZoom = 1.0 }

                Divider().frame(height: 16)

                // HTML Snippets
                Menu {
                    ForEach(Self.htmlSnippets, id: \.name) { item in
                        Button {
                            pendingInsert = item.snippet
                            if selectedTab != .html { selectedTab = .html }
                        } label: {
                            Label(item.name, systemImage: item.icon)
                        }
                    }
                } label: {
                    Label("Snippets", systemImage: "text.badge.plus")
                        .font(.caption)
                }
                .menuStyle(.borderlessButton)

                // CSS Helpers
                Menu {
                    ForEach(Self.cssSnippets, id: \.name) { item in
                        Button {
                            pendingInsert = item.snippet
                            if selectedTab != .css { selectedTab = .css }
                        } label: {
                            Label(item.name, systemImage: item.icon)
                        }
                    }
                } label: {
                    Label("CSS", systemImage: "paintbrush")
                        .font(.caption)
                }
                .menuStyle(.borderlessButton)

                // Template Gallery — full website templates
                Menu {
                    Section("Websites") {
                        ForEach(WebsiteTemplates.all) { tpl in
                            Button {
                                store.applyWebsiteTemplate(tpl)
                            } label: {
                                Label(tpl.name, systemImage: tpl.icon)
                            }
                        }
                    }
                } label: {
                    Label("Template", systemImage: "doc.text")
                        .font(.caption)
                }
                .menuStyle(.borderlessButton)

                Divider().frame(height: 16)

                // New document
                Button {
                    store.newDocument()
                } label: {
                    Label("New", systemImage: "doc")
                        .font(.caption)
                }
                .help("New blank document")

                // Open .html file (splits into HTML + CSS panes)
                Button {
                    openDocument()
                } label: {
                    Label("Open", systemImage: "folder")
                        .font(.caption)
                }
                .help("Open a single .html file")

                // Open a folder as a project (file rail lists its HTML files)
                Button {
                    store.chooseProjectFolder()
                } label: {
                    Label("Folder", systemImage: "folder.badge.plus")
                        .font(.caption)
                }
                .help("Open a folder of HTML files as a project")

                // Save / Save As
                Button {
                    saveDocument()
                } label: {
                    Label("Save", systemImage: "square.and.arrow.down")
                        .font(.caption)
                }
                .help("Save (Save As if untitled)")

                Button {
                    saveDocumentAs()
                } label: {
                    Label("Save As", systemImage: "square.and.arrow.down.on.square")
                        .font(.caption)
                }
                .help("Save As...")

                Divider().frame(height: 16)

                // Copy HTML
                Button {
                    let combined = """
                    <!DOCTYPE html>
                    <html><head><style>
                    \(store.cssSource)
                    </style></head><body>
                    \(store.htmlSource)
                    </body></html>
                    """
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(combined, forType: .string)
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                        .font(.caption)
                }
                .help("Copy HTML + CSS to clipboard")

                // Format
                Button {
                    store.htmlSource = Self.beautifyHTML(store.htmlSource)
                    store.cssSource = Self.beautifyCSS(store.cssSource)
                } label: {
                    Label("Format", systemImage: "text.justify.left")
                        .font(.caption)
                }
                .help("Auto-format code")

                Spacer()

                // Publish tag picker
                Menu {
                    Button {
                        selectedPublishTag = nil
                    } label: {
                        HStack {
                            Text("No publish tag")
                            if selectedPublishTag == nil {
                                Spacer()
                                Image(systemName: "checkmark")
                            }
                        }
                    }

                    ForEach(systemPublishTags) { tag in
                        Button {
                            selectedPublishTag = tag
                        } label: {
                            HStack {
                                Text("#\(tag.name)")
                                if selectedPublishTag?.id == tag.id {
                                    Spacer()
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Label(
                        selectedPublishTag.map { "#\($0.name)" } ?? "Publish tag",
                        systemImage: "tag"
                    )
                    .font(.caption)
                }
                .menuStyle(.borderlessButton)
                .help("Stamp a Publish system tag onto the exported PNG")

                // Export
                Button("Export PNG") { exportPNG() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)

                // Neocities publishing
                if !PublishStore.shared.neocitiesConfigs.isEmpty {
                    Menu {
                        Button {
                            selectedNeocitiesConfigID = nil
                        } label: {
                            HStack {
                                Text("Choose a site…")
                                if selectedNeocitiesConfigID == nil {
                                    Spacer()
                                    Image(systemName: "checkmark")
                                }
                            }
                        }

                        ForEach(PublishStore.shared.neocitiesConfigs) { config in
                            Button {
                                selectedNeocitiesConfigID = config.id
                            } label: {
                                HStack {
                                    Text(config.sitename)
                                    if selectedNeocitiesConfigID == config.id {
                                        Spacer()
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        Label(
                            selectedNeocitiesConfigName ?? "Neocities site",
                            systemImage: "network"
                        )
                        .font(.caption)
                    }
                    .menuStyle(.borderlessButton)
                    .help("Choose a Neocities destination")

                    Button {
                        Task { await publishToNeocities() }
                    } label: {
                        if isUploadingToNeocities {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Label("Publish to Neocities", systemImage: "arrow.up.circle")
                                .font(.caption)
                        }
                    }
                    .disabled(selectedNeocitiesConfigID == nil || isUploadingToNeocities)
                    .help("Upload the current HTML page to Neocities")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial)

            // ── Insert bar (Dreamweaver-style quick elements) ──
            insertBar

            // ── Content: Code / Split / Design ──
            switch viewMode {
            case .code:
                codeEditorPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .design:
                previewPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .split:
                if splitVertical {
                    VSplitView {
                        codeEditorPane
                            .frame(minHeight: 160, idealHeight: 320)
                        previewPane
                            .frame(minHeight: 200)
                    }
                } else {
                    HSplitView {
                        codeEditorPane
                            .frame(minWidth: 280, idealWidth: 420, maxWidth: 600)
                        previewPane
                            .frame(minWidth: 300)
                    }
                }
            }

            // ── Font editor (right-click in preview) ──
            if store.fontEditSelector != nil {
                fontEditPanel
            }

            // ── CSS variables panel (Dreamweaver Properties inspector) ──
            if !cssVariables.isEmpty || !ruleColors.isEmpty {
                cssVariablesPanel
            }

            // ── Status bar: tag breadcrumb + document stats ──
            statusBar
        }
        .alert("Export", isPresented: Binding(
            get: { exportAlertMessage != nil },
            set: { if !$0 { exportAlertMessage = nil } }
        )) {
            Button("OK") { exportAlertMessage = nil }
        } message: {
            Text(exportAlertMessage ?? "")
        }
    }

    // MARK: - Code Editor Pane

    private var codeEditorPane: some View {
        VStack(spacing: 0) {
            // Tab bar
            HStack(spacing: 0) {
                ForEach(CodeTab.allCases, id: \.self) { tab in
                    Button {
                        selectedTab = tab
                    } label: {
                        Text(tab.rawValue)
                            .font(.caption)
                            .fontWeight(selectedTab == tab ? .semibold : .regular)
                            .foregroundStyle(selectedTab == tab ? .primary : .secondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(
                                selectedTab == tab
                                    ? RoundedRectangle(cornerRadius: 5).fill(Color.accentColor.opacity(0.15))
                                    : nil
                            )
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                // Line wrapping (long SVG/CSS lines stay inside the code pane)
                Button {
                    store.wrapCodeLines.toggle()
                } label: {
                    Image(systemName: "text.wrap")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(store.wrapCodeLines ? Color.accentColor : Color.secondary)
                .help(store.wrapCodeLines
                      ? "Long lines wrap in the code pane"
                      : "Long lines scroll horizontally")

                // Font size control
                HStack(spacing: 4) {
                    Button { fontSize = max(10, fontSize - 1) } label: {
                        Image(systemName: "minus")
                            .font(.caption2)
                    }
                    .buttonStyle(.plain)

                    Text("\(Int(fontSize))")
                        .font(.caption2)
                        .monospacedDigit()
                        .frame(width: 20)

                    Button { fontSize = min(24, fontSize + 1) } label: {
                        Image(systemName: "plus")
                            .font(.caption2)
                    }
                    .buttonStyle(.plain)
                }
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.ultraThinMaterial)

            Divider()

            // Code editor
            CodeTextView(
                text: selectedTab == .html ? $store.htmlSource : $store.cssSource,
                fontSize: fontSize,
                language: selectedTab == .html ? "html" : "css",
                wrapsLines: store.wrapCodeLines,
                pendingInsert: $pendingInsert,
                cursorLocation: $cursorLocation
            )
        }
    }

    // MARK: - Preview Pane

    private var previewPane: some View {
        GeometryReader { geo in
            ZStack {
                switch store.previewMode {
                case .fluid:
                    // Browser-style: page fills the pane at native CSS pixels.
                    HTMLPreviewWebView(
                        htmlSource: store.htmlSource,
                        cssSource: store.cssSource,
                        canvasWidth: Int(geo.size.width),
                        canvasHeight: Int(geo.size.height)
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onAppear { store.previewScale = 1.0 }
                case .fit:
                    fitCanvasPreview(geo: geo)
                case .fixed:
                    fixedCanvasPreview(geo: geo)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .overlay(alignment: .bottom) {
                if store.previewMode != .fluid {
                    zoomControls
                        .padding(.bottom, 10)
                }
            }
        }
    }

    /// Scales the whole native canvas into the pane — no frame, no label.
    /// This is the mode to use when a 1920×1080 design must fit a smaller window.
    private func fitCanvasPreview(geo: GeometryProxy) -> some View {
        let width = CGFloat(max(1, store.canvasWidth))
        let height = CGFloat(max(1, store.canvasHeight))
        let fitScale = min(geo.size.width / width, geo.size.height / height)
        let scale = max(0.02, fitScale * store.previewZoom)
        let dispW = width * scale
        let dispH = height * scale

        return ZStack {
            Color(white: 0.07).ignoresSafeArea()

            HTMLPreviewWebView(
                htmlSource: store.htmlSource,
                cssSource: store.cssSource,
                canvasWidth: store.canvasWidth,
                canvasHeight: store.canvasHeight
            )
            .frame(width: width, height: height)
            .scaleEffect(scale, anchor: .center)
            .clipShape(Rectangle())
            .frame(width: dispW, height: dispH)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .onAppear { store.previewScale = Double(scale) }
        .onChange(of: scale) { store.previewScale = Double(scale) }
    }

    /// Framed canvas at native dimensions, scaled down to fit the pane.
    private func fixedCanvasPreview(geo: GeometryProxy) -> some View {
        let margin: CGFloat = 24
        let width = CGFloat(max(1, store.canvasWidth))
        let height = CGFloat(max(1, store.canvasHeight))
        let maxW = max(1, geo.size.width - margin * 2)
        let maxH = max(1, geo.size.height - margin * 2 - 26)  // room for dim label
        let fitScale = min(maxW / width, maxH / height)
        let scale = max(0.02, fitScale * store.previewZoom)
        let dispW = width * scale
        let dispH = height * scale

        return ZStack {
            Color(white: 0.10).ignoresSafeArea()

            VStack(spacing: 8) {
                ZStack {
                    Rectangle()
                        .fill(Color.black.opacity(0.35))
                        .offset(x: 2, y: 2)

                    Rectangle()
                        .fill(Color(white: 0.04))

                    // Render at NATIVE canvas pixels (so px-based CSS like the
                    // Banner's 1500px body never clips), scaled down to fit.
                    HTMLPreviewWebView(
                        htmlSource: store.htmlSource,
                        cssSource: store.cssSource,
                        canvasWidth: store.canvasWidth,
                        canvasHeight: store.canvasHeight
                    )
                    .frame(width: width, height: height)
                    .scaleEffect(scale, anchor: .center)
                    .clipShape(Rectangle())

                    Rectangle()
                        .strokeBorder(Color.white.opacity(0.3), lineWidth: 1.5)
                }
                .frame(width: dispW, height: dispH)

                Text("\(store.canvasWidth) × \(store.canvasHeight)")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.3))
            }
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .onAppear { store.previewScale = Double(scale) }
        .onChange(of: scale) { store.previewScale = Double(scale) }
    }

    private func stepZoom(_ delta: Double) {
        let next = ((store.previewZoom + delta) * 10).rounded() / 10
        store.previewZoom = min(4, max(0.1, next))
    }

    private var zoomControls: some View {
        HStack(spacing: 4) {
            Button { stepZoom(-0.1) } label: {
                Image(systemName: "minus.magnifyingglass").font(.caption)
            }
            Text("\(Int((store.previewScale * 100).rounded()))%")
                .font(.system(size: 10, design: .monospaced))
                .monospacedDigit()
                .frame(minWidth: 36)
            Button { stepZoom(0.1) } label: {
                Image(systemName: "plus.magnifyingglass").font(.caption)
            }
            Divider().frame(height: 12)
            Button { store.previewZoom = 1.0 } label: {
                Text("Fit").font(.caption)
            }
            .help("Fit the whole canvas in the pane")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.12)))
    }

    // MARK: - Insert Bar (Dreamweaver quick elements)

    /// Common elements, one click inserts at cursor. Grouped like
    /// Dreamweaver's Insert bar: structure, text, media, forms.
    static let insertBarItems: [(name: String, icon: String, snippet: String)] = [
        ("div", "square.dashed", "<div class=\"\">\n  \n</div>"),
        ("p", "text.alignleft", "<p></p>"),
        ("a", "link", "<a href=\"#\"></a>"),
        ("img", "photo", "<img src=\"\" alt=\"\">"),
        ("h1", "textformat.size.larger", "<h1></h1>"),
        ("ul", "list.bullet", "<ul>\n  <li></li>\n</ul>"),
        ("table", "tablecells", "<table>\n  <tr><th></th></tr>\n  <tr><td></td></tr>\n</table>"),
        ("form", "rectangle.and.pencil.and.ellipsis", "<form>\n  <input type=\"text\" name=\"\">\n  <button type=\"submit\">Send</button>\n</form>"),
        ("video", "play.rectangle", "<video controls width=\"100%\">\n  <source src=\"\" type=\"video/mp4\">\n</video>"),
        ("br", "return", "<br>"),
        ("hr", "minus", "<hr>"),
        ("!--", "text.bubble", "<!--  -->"),
    ]

    private var insertBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Text("INSERT")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(.tertiary)
                ForEach(Self.insertBarItems, id: \.name) { item in
                    Button {
                        pendingInsert = item.snippet
                        if selectedTab != .html { selectedTab = .html }
                        if viewMode == .design { viewMode = .split }
                    } label: {
                        Label(item.name, systemImage: item.icon)
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(Color.primary.opacity(0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain)
                    .help("Insert <\(item.name)> at cursor")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
        }
        .background(.bar)
    }

    // MARK: - Status Bar (tag breadcrumb + stats)

    /// Dreamweaver's tag selector: walks the HTML up to the cursor and
    /// reports the open-tag stack, e.g. body > div.container > p.
    private var tagBreadcrumb: String {
        guard selectedTab == .html else { return "css" }
        let source = store.htmlSource
        let upto = min(cursorLocation, source.count)
        let prefix = String(source.prefix(upto))
        var stack: [String] = []
        var i = prefix.startIndex
        while i < prefix.endIndex {
            if prefix[i] == "<", let close = prefix[i...].firstIndex(of: ">") {
                let tag = prefix[prefix.index(after: i)..<close]
                let t = tag.trimmingCharacters(in: .whitespaces)
                if t.hasPrefix("/") {
                    let name = String(t.dropFirst()).split(separator: " ").first.map(String.init) ?? ""
                    if let idx = stack.lastIndex(where: { $0.hasPrefix(name) }) {
                        stack.removeSubrange(idx...)
                    }
                } else if !t.hasPrefix("!") && !t.hasSuffix("/") {
                    let name = t.split(separator: " ").first.map(String.init) ?? t
                    let cls = t.range(of: "class=\"([^\"]*)\"", options: .regularExpression)
                        .map { String(t[$0]).replacingOccurrences(of: "class=\"", with: "").replacingOccurrences(of: "\"", with: "").split(separator: " ").first.map(String.init) ?? "" } ?? ""
                    if !["br", "hr", "img", "input", "meta", "link", "source"].contains(name) {
                        stack.append(cls.isEmpty ? name : "\(name).\(cls)")
                    }
                }
                i = prefix.index(after: close)
            } else {
                i = prefix.index(after: i)
            }
        }
        return stack.isEmpty ? "body" : stack.joined(separator: " › ")
    }

    /// Project-relative path for project files, plain filename otherwise.
    private var currentFileLabel: String {
        guard let url = store.fileURL else { return "untitled" }
        if let root = store.project?.rootURL.path {
            let path = url.standardizedFileURL.path
            if path.hasPrefix(root + "/") {
                return String(path.dropFirst(root.count + 1))
                    + (store.hasUnsavedChanges ? " •" : "")
            }
        }
        return url.lastPathComponent + (store.hasUnsavedChanges ? " •" : "")
    }

    private var statusBar: some View {
        HStack(spacing: 12) {
            // Tag breadcrumb (Dreamweaver tag selector)
            Text(tagBreadcrumb)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer()

            // Current file (path relative to the project root)
            Text(currentFileLabel)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.tertiary)
                .help(store.fileURL?.path ?? "Unsaved document")

            // Doc stats
            let src = selectedTab == .html ? store.htmlSource : store.cssSource
            Text("\(src.split(separator: "\n", omittingEmptySubsequences: false).count) lines")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.tertiary)
            Text("\(src.utf8.count) bytes")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.tertiary)
            Text(store.previewMode == .fluid
                 ? "fluid (browser)"
                 : "\(store.canvasWidth)×\(store.canvasHeight) @ \(Int((store.previewScale * 100).rounded()))%")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(.bar)
    }

    // MARK: - Font Editor Panel (right-click in preview)

    @State private var fontSizeValue: Double = 16
    @State private var fontBold = false
    @State private var fontItalic = false
    @State private var fontColorHex = "#ffffff"
    @State private var fontAlign = 0  // 0=left 1=center 2=right

    private var fontEditPanel: some View {
        VStack(spacing: 0) {
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Text", systemImage: "textformat")
                        .font(.caption)
                        .fontWeight(.semibold)
                    Text(store.fontEditInfo)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                    Spacer()
                    Button {
                        store.fontEditSelector = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 14) {
                    // Size
                    HStack(spacing: 6) {
                        Text("Size").font(.caption2).foregroundStyle(.secondary)
                        Slider(value: $fontSizeValue, in: 8...120) { editing in
                            if !editing {
                                store.applyFontEdit(property: "font-size", value: "\(Int(fontSizeValue))px")
                            }
                        }
                        .frame(width: 110)
                        Text("\(Int(fontSizeValue))px")
                            .font(.system(size: 10, design: .monospaced))
                            .frame(width: 34)
                    }

                    // Bold / Italic
                    Toggle("B", isOn: $fontBold)
                        .toggleStyle(.button)
                        .font(.system(size: 12, weight: .bold))
                        .controlSize(.small)
                        .onChange(of: fontBold) {
                            store.applyFontEdit(property: "font-weight", value: fontBold ? "700" : "400")
                        }
                    Toggle("I", isOn: $fontItalic)
                        .toggleStyle(.button)
                        .font(.system(size: 12))
                        .italic()
                        .controlSize(.small)
                        .onChange(of: fontItalic) {
                            store.applyFontEdit(property: "font-style", value: fontItalic ? "italic" : "normal")
                        }

                    // Color
                    ColorPicker("", selection: Binding(
                        get: { Color(hex6: fontColorHex) },
                        set: {
                            fontColorHex = $0.hexString
                            store.applyFontEdit(property: "color", value: fontColorHex)
                        }
                    ))
                    .labelsHidden()
                    .frame(width: 24, height: 24)

                    // Alignment
                    Picker("", selection: $fontAlign) {
                        Image(systemName: "text.alignleft").tag(0)
                        Image(systemName: "text.aligncenter").tag(1)
                        Image(systemName: "text.alignright").tag(2)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 110)
                    .onChange(of: fontAlign) {
                        let align = ["left", "center", "right"][fontAlign]
                        store.applyFontEdit(property: "text-align", value: align)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(.bar)
        }
    }

    // MARK: - CSS Variables Panel (Properties inspector)

    /// A CSS custom property found in the current document.
    /// A color found in the current document — custom property or
    /// `var(--name, fallback)`. Carries the Color plus enough source
    /// context to write a change back.
    private struct CSSVariable: Identifiable {
        let name: String        // e.g. "--sprite"
        let color: Color
        let rawValue: String    // original declaration text ("#d63c6e" / "rgba(...)")
        var id: String { name }
    }

    @State private var colorsPanelExpanded = true

    private var cssVariablesPanel: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 8) {
                Image(systemName: colorsPanelExpanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.tertiary)
                Text("COLORS")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(.tertiary)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
            .onTapGesture { colorsPanelExpanded.toggle() }

            if colorsPanelExpanded {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(cssVariables) { v in
                            colorChip(v)
                        }
                        if !cssVariables.isEmpty && !ruleColors.isEmpty {
                            Rectangle()
                                .fill(Color.primary.opacity(0.15))
                                .frame(width: 1, height: 34)
                                .padding(.horizontal, 4)
                        }
                        ForEach(ruleColors) { rc in
                            ruleColorChip(rc)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
                }
            }
        }
        .background(.bar)
        .animation(.easeInOut(duration: 0.15), value: colorsPanelExpanded)
    }

    private func colorChip(_ v: CSSVariable) -> some View {
        VStack(spacing: 3) {
            ColorPicker("", selection: Binding(
                get: { v.color },
                set: { setCSSVariable(v.name, rawValue: v.rawValue, hex: $0.hexString) }
            ))
            .labelsHidden()
            .frame(width: 26, height: 26)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.15)))
            Text(v.name.replacingOccurrences(of: "--", with: ""))
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(width: 64)
        .padding(.vertical, 5)
        .background(Color.primary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .help("\(v.name): \(v.rawValue)")
    }

    /// A direct color inside a CSS rule: selector + property + value.
    private struct CSSRuleColor: Identifiable {
        let selector: String    // e.g. ".ms-header"
        let property: String    // e.g. "background", "color", "border-color"
        let rawValue: String    // the color token as written
        let color: Color
        var id: String { selector + property + rawValue }
    }

    /// Scans CSS (then HTML) for custom-property colors: declarations
    /// `--name: value` and `var(--name, fallback)` usages. Supports #hex,
    /// rgb(), and rgba() values. First occurrence wins.
    private var cssVariables: [CSSVariable] {
        var found: [CSSVariable] = []
        var seen = Set<String>()
        let colorValue = #"(#[0-9a-fA-F]{3,8}|rgba?\([^)]+\))"#

        // 1. Declarations: --name: <color>;
        let decl = try! NSRegularExpression(pattern: "(--[a-zA-Z0-9-]+)\\s*:\\s*" + colorValue)
        for m in decl.matches(in: store.cssSource, range: NSRange(store.cssSource.startIndex..., in: store.cssSource)) {
            guard let nr = Range(m.range(at: 1), in: store.cssSource),
                  let vr = Range(m.range(at: 2), in: store.cssSource) else { continue }
            let name = String(store.cssSource[nr])
            let raw = String(store.cssSource[vr])
            if !seen.contains(name), let c = Self.parseCSSColor(raw) {
                seen.insert(name)
                found.append(CSSVariable(name: name, color: c, rawValue: raw))
            }
        }
        // 2. Fallbacks: var(--name, <color>)
        let fb = try! NSRegularExpression(pattern: "var\\((--[a-zA-Z0-9-]+)\\s*,\\s*" + colorValue + "\\)")
        for source in [store.cssSource, store.htmlSource] {
            for m in fb.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
                guard let nr = Range(m.range(at: 1), in: source),
                      let vr = Range(m.range(at: 2), in: source) else { continue }
                let name = String(source[nr])
                let raw = String(source[vr])
                if !seen.contains(name), let c = Self.parseCSSColor(raw) {
                    seen.insert(name)
                    found.append(CSSVariable(name: name, color: c, rawValue: raw))
                }
            }
        }
        return found
    }

    /// Scans every CSS rule for direct color properties (color, background,
    /// background-color, border-color, outline-color, fill, stroke) with hex
    /// or rgb()/rgba() values. This is what templates like Blog/MySpot use
    /// instead of custom properties. Dedupes by selector+property (first win).
    private var ruleColors: [CSSRuleColor] {
        var found: [CSSRuleColor] = []
        var seen = Set<String>()
        let props = "color|background-color|background|border-color|outline-color|fill|stroke"
        let colorTok = "#[0-9a-fA-F]{3,8}|rgba?\\([^)]+\\)"
        let ruleRx = try! NSRegularExpression(
            pattern: "([.#][a-zA-Z0-9_-]+)[^{]*\\{([^}]*)\\}")
        let css = store.cssSource
        for m in ruleRx.matches(in: css, range: NSRange(css.startIndex..., in: css)) {
            guard let selR = Range(m.range(at: 1), in: css),
                  let bodyR = Range(m.range(at: 2), in: css) else { continue }
            let selector = String(css[selR])
            let body = String(css[bodyR])
            let propRx = try! NSRegularExpression(
                pattern: "(" + props + ")\\s*:\\s*([^;]*?\\b(" + colorTok + ")[^;]*);")
            for pm in propRx.matches(in: body, range: NSRange(body.startIndex..., in: body)) {
                guard let propR = Range(pm.range(at: 1), in: body),
                      let tokR = Range(pm.range(at: 3), in: body) else { continue }
                let prop = String(body[propR])
                let tok = String(body[tokR])
                let key = selector + "|" + prop
                guard !seen.contains(key), let c = Self.parseCSSColor(tok) else { continue }
                seen.insert(key)
                found.append(CSSRuleColor(selector: selector, property: prop, rawValue: tok, color: c))
            }
        }
        return found
    }

    /// Parses #rgb/#rrggbb/#rrggbbaa, rgb(...), rgba(...) into a Color.
    private static func parseCSSColor(_ raw: String) -> Color? {
        let s = raw.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { return Color(hex6: s) }
        if s.hasPrefix("rgb") {
            guard let open = s.firstIndex(of: "("), let close = s.lastIndex(of: ")") else { return nil }
            let parts = s[s.index(after: open)..<close].split(separator: ",").map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            guard parts.count >= 3,
                  let r = Double(parts[0]), let g = Double(parts[1]), let b = Double(parts[2]) else { return nil }
            let a = parts.count > 3 ? (Double(parts[3]) ?? 1.0) : 1.0
            let norm: (Double) -> Double = { $0 > 1 ? $0 / 255 : $0 }
            return Color(.sRGB, red: norm(r), green: norm(g), blue: norm(b), opacity: a)
        }
        return nil
    }

    private func ruleColorChip(_ rc: CSSRuleColor) -> some View {
        VStack(spacing: 3) {
            ColorPicker("", selection: Binding(
                get: { rc.color },
                set: { setRuleColor(rc, hex: $0.hexString) }
            ))
            .labelsHidden()
            .frame(width: 26, height: 26)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.15)))
            Text(rc.selector.replacingOccurrences(of: ".", with: ""))
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(rc.property)
                .font(.system(size: 7, design: .monospaced))
                .foregroundStyle(.quaternary)
                .lineLimit(1)
        }
        .frame(width: 72)
        .padding(.vertical, 5)
        .background(Color.primary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .help("\(rc.selector) { \(rc.property): \(rc.rawValue) }")
    }

    /// Rewrites a rule color: finds the selector's rule block, then replaces
    /// the color token inside that property's declaration. Only touches the
    /// targeted rule, so other rules using the same hex are unaffected.
    private func setRuleColor(_ rc: CSSRuleColor, hex: String) {
        let css = store.cssSource
        guard let selRange = css.range(of: rc.selector),
              let braceRange = css.range(of: "{", range: selRange.upperBound..<css.endIndex),
              let closeRange = css.range(of: "}", range: braceRange.upperBound..<css.endIndex)
        else { return }
        var body = String(css[braceRange.upperBound..<closeRange.lowerBound])
        let propPattern = NSRegularExpression.escapedPattern(for: rc.property)
            + #"\s*:[^;]*"# + NSRegularExpression.escapedPattern(for: rc.rawValue) + #"[^;]*;"#
        guard let declRange = body.range(of: propPattern, options: .regularExpression),
              let tokRange = body[declRange].range(of: rc.rawValue) else { return }
        // Absolute offsets in the original source
        let bodyOffset = css.distance(from: css.startIndex, to: braceRange.upperBound)
        let declOffset = body.distance(from: body.startIndex, to: declRange.lowerBound)
        let tokOffset = body.distance(from: declRange.lowerBound, to: tokRange.lowerBound)
        let absStart = css.index(css.startIndex, offsetBy: bodyOffset + declOffset + tokOffset)
        let absEnd = css.index(absStart, offsetBy: rc.rawValue.count)
        var out = css
        out.replaceSubrange(absStart..<absEnd, with: hex)
        store.cssSource = out
    }

    /// Rewrites the variable's color in the source. The scanner hands us the
    /// original declaration text (hex or rgba); we replace every occurrence
    /// of `--name: <raw>` and `var(--name, <raw>)` in CSS and HTML with the
    /// new hex value so the preview always reflects the pick.
    private func setCSSVariable(_ name: String, rawValue: String, hex: String) {
        let escapedName = NSRegularExpression.escapedPattern(for: name)
        let escapedRaw = NSRegularExpression.escapedPattern(for: rawValue)

        let patterns = [
            escapedName + #"\s*:\s*"# + escapedRaw,          // declaration
            #"var\("# + escapedName + #",\s*"# + escapedRaw,  // fallback
        ]
        for pattern in patterns {
            var css = store.cssSource
            while let r = css.range(of: pattern, options: .regularExpression) {
                // Replace only the color token: find rawValue inside the match
                if let rawRange = css[r].range(of: rawValue) {
                    css.replaceSubrange(rawRange, with: hex)
                } else {
                    break
                }
            }
            store.cssSource = css
            var html = store.htmlSource
            while let r = html.range(of: pattern, options: .regularExpression) {
                if let rawRange = html[r].range(of: rawValue) {
                    html.replaceSubrange(rawRange, with: hex)
                } else {
                    break
                }
            }
            store.htmlSource = html
        }
    }

    // MARK: - File Operations

    private func openDocument() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.html]
        panel.allowsMultipleSelection = false
        panel.message = "Open an HTML file into the editor"
        panel.begin { result in
            guard result == .OK, let url = panel.url else { return }
            do {
                try store.openDocument(from: url)
            } catch {
                exportAlertMessage = "Could not open \(url.lastPathComponent): \(error.localizedDescription)"
            }
        }
    }

    private func saveDocument() {
        // The store saves in place or presents a Save panel for untitled files.
        // Failures are surfaced through store.alertMessage by SwiftWeaverView.
        store.saveCurrentDocument { _ in }
    }

    private func saveDocumentAs() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.html]
        panel.nameFieldStringValue = store.fileURL?.lastPathComponent ?? "index.html"
        panel.begin { result in
            guard result == .OK, let url = panel.url else { return }
            do {
                try store.saveDocument(to: url)
            } catch {
                exportAlertMessage = "Could not save: \(error.localizedDescription)"
            }
        }
    }

    // MARK: - Export

    private func exportPNG() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        let baseName = store.fileURL?.deletingPathExtension().lastPathComponent ?? "html-overlay"
        panel.nameFieldStringValue = "\(baseName)-\(store.canvasWidth)x\(store.canvasHeight).png"
        panel.begin { result in
            guard result == .OK, let url = panel.url else { return }
            // Snapshot the WKWebView via JavaScript
            Task { @MainActor in
                guard let data = await HTMLSnapshotService.snapshot(
                    html: store.htmlSource, css: store.cssSource,
                    width: store.canvasWidth, height: store.canvasHeight
                ) else {
                    exportAlertMessage = "Could not render the HTML overlay as a PNG."
                    return
                }
                do {
                    try data.write(to: url)
                    if let tag = selectedPublishTag {
                        try applyPublishTag(tag, to: url)
                    }
                } catch {
                    exportAlertMessage = "Couldn't save the PNG: \(error.localizedDescription)"
                }
            }
        }
    }

    /// Upload the current SwiftWeaver document as a static HTML page to Neocities.
    private func publishToNeocities() async {
        guard let configID = selectedNeocitiesConfigID else { return }
        isUploadingToNeocities = true
        neocitiesUploadMessage = nil
        defer { isUploadingToNeocities = false }

        let baseName = store.fileURL?.deletingPathExtension().lastPathComponent ?? "page"
        let filename = "\(baseName).html"
        let html = store.documentHTML

        if let path = await PublishStore.shared.uploadHTMLToNeocities(
            configID: configID,
            filename: filename,
            html: html
        ) {
            neocitiesUploadMessage = "Published to /\(path)"
            exportAlertMessage = neocitiesUploadMessage
        } else {
            let error = PublishStore.shared.lastError ?? "Unknown upload error"
            neocitiesUploadMessage = error
            exportAlertMessage = "Neocities upload failed: \(error)"
        }
    }

    /// Stamp a Publish tag onto a file as a Finder tag so Publish/MaestroDAM
    /// can discover it from the filesystem.
    private func applyPublishTag(_ tag: PublishTag, to url: URL) throws {
        try applyFinderTag(tag.name, to: url)
    }

    /// Writes a Finder tag to the file's extended attributes using the
    /// `com.apple.metadata:_kMDItemUserTags` binary-plist format.
    private func applyFinderTag(_ tag: String, to url: URL) throws {
        let tagged = ["\(tag)\n0"]
        let plist = try PropertyListSerialization.data(
            fromPropertyList: tagged,
            format: .binary,
            options: 0
        )
        let path = url.path
        let attribute = "com.apple.metadata:_kMDItemUserTags"
        let result = plist.withUnsafeBytes { buffer -> Int32 in
            guard let baseAddress = buffer.baseAddress else { return -1 }
            return setxattr(path, attribute, baseAddress, buffer.count, 0, 0)
        }
        if result != 0 {
            throw POSIXError(POSIXErrorCode(rawValue: Int32(errno)) ?? .EIO)
        }
    }

    // MARK: - Code Formatting

    /// Basic HTML beautifier: ensures proper newline indentation.
    static func beautifyHTML(_ input: String) -> String {
        var result = ""
        var indent = 0
        // Simple tag-level reindent
        for line in input.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            // Closing tag → decrease indent before printing
            if trimmed.hasPrefix("</") || trimmed.hasPrefix("<!--") {
                indent = max(0, indent - 1)
            }
            result += String(repeating: "  ", count: indent) + trimmed + "\n"
            // Opening tag (not self-closing, not closing, not comment)
            if trimmed.hasPrefix("<") && !trimmed.hasPrefix("</") && !trimmed.hasPrefix("<!") && !trimmed.hasSuffix("/>") {
                indent += 1
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Basic CSS beautifier: one property per line, normalize spacing.
    static func beautifyCSS(_ input: String) -> String {
        var result = ""
        var indent = 0
        for line in input.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            if trimmed.hasPrefix("}") {
                indent = max(0, indent - 1)
            }
            result += String(repeating: "  ", count: indent) + trimmed + "\n"
            if trimmed.hasSuffix("{") {
                indent += 1
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - WKWebView Preview

/// Wraps a WKWebView that renders the combined HTML+CSS and re-renders
/// on every source change (debounced 300ms to avoid hammering the web view).
struct HTMLPreviewWebView: NSViewRepresentable {
    let htmlSource: String
    let cssSource: String
    let canvasWidth: Int
    let canvasHeight: Int

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.suppressesIncrementalRendering = true

        // Direct-manipulation bridge: shift+drag to move, right-click for fonts
        let script = WKUserScript(source: WebEditBridgeJS.source,
                                  injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        config.userContentController.addUserScript(script)
        config.userContentController.add(context.coordinator, name: "webEdit")

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.setValue(false, forKey: "drawsBackground")  // transparent background
        webView.navigationDelegate = context.coordinator
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        // Debounce rapid updates
        context.coordinator.pendingHTML = htmlSource
        context.coordinator.pendingCSS = cssSource
        context.coordinator.scheduleUpdate(webView: webView)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var pendingHTML = ""
        var pendingCSS = ""
        private var updateTask: Task<Void, Never>?

        // MARK: Edit bridge messages (shift+drag move, right-click font edit)

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard message.name == "webEdit",
                  let body = message.body as? [String: Any],
                  let type = body["type"] as? String else { return }
            Task { @MainActor in
                let store = SwiftWeaverStore.shared
                switch type {
                case "move":
                    guard let selector = body["selector"] as? String else { return }
                    let dx = (body["dx"] as? Double) ?? 0
                    let dy = (body["dy"] as? Double) ?? 0
                    let position = (body["position"] as? String) ?? "static"
                    store.applyWebMove(selector: selector, dx: dx, dy: dy, position: position)
                case "font":
                    guard let selector = body["selector"] as? String else { return }
                    store.fontEditSelector = selector
                    let text = (body["text"] as? String) ?? ""
                    let size = (body["fontSize"] as? String) ?? ""
                    store.fontEditInfo = "\(selector)  \"\(text)\"  \(size)"
                default:
                    break
                }
            }
        }

        func scheduleUpdate(webView: WKWebView) {
            updateTask?.cancel()
            updateTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled, let self else { return }
                let html = Self.wrapHTML(html: pendingHTML, css: pendingCSS)
                webView.loadHTMLString(html, baseURL: nil)
            }
        }

        static func wrapHTML(html: String, css: String) -> String {
            """
            <!DOCTYPE html>
            <html>
            <head>
            <meta charset="utf-8">
            <style>
            \(css)
            </style>
            </head>
            <body>
            \(html)
            </body>
            </html>
            """
        }
    }
}

// MARK: - HTML Snapshot Service

/// Renders HTML+CSS to PNG via a headless WKWebView at exact canvas pixel size.
enum HTMLSnapshotService {
    static func snapshot(html: String, css: String, width: Int, height: Int) async -> Data? {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                let config = WKWebViewConfiguration()
                let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: width, height: height), configuration: config)
                webView.setValue(false, forKey: "drawsBackground")

                let wrappedHTML = HTMLPreviewWebView.Coordinator.wrapHTML(html: html, css: css)

                // Load and wait for finish, then snapshot
                let delegate = SnapshotDelegate(webView: webView, continuation: continuation)
                webView.navigationDelegate = delegate
                objc_setAssociatedObject(webView, "delegate", delegate, .OBJC_ASSOCIATION_RETAIN)
                webView.loadHTMLString(wrappedHTML, baseURL: nil)
            }
        }
    }

    private class SnapshotDelegate: NSObject, WKNavigationDelegate {
        let webView: WKWebView
        let continuation: CheckedContinuation<Data?, Never>

        init(webView: WKWebView, continuation: CheckedContinuation<Data?, Never>) {
            self.webView = webView
            self.continuation = continuation
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            // Take a bitmap snapshot at native resolution
            let config = WKSnapshotConfiguration()
            config.rect = CGRect(x: 0, y: 0, width: webView.bounds.width, height: webView.bounds.height)
            config.snapshotWidth = NSNumber(value: Int(webView.bounds.width))

            webView.takeSnapshot(with: config) { image, error in
                guard let image, let tiff = image.tiffRepresentation,
                      let rep = NSBitmapImageRep(data: tiff),
                      let png = rep.representation(using: .png, properties: [:]) else {
                    self.continuation.resume(returning: nil)
                    return
                }
                self.continuation.resume(returning: png)
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            continuation.resume(returning: nil)
        }
    }
}

// MARK: - Code Text Editor (AppKit NSTextView wrapper)

/// A syntax-highlighted code editor wrapping NSTextView with monospaced font.
struct CodeTextView: NSViewRepresentable {
    @Binding var text: String
    let fontSize: Double
    let language: String
    let wrapsLines: Bool
    @Binding var pendingInsert: String?
    @Binding var cursorLocation: Int

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        let textView = scrollView.documentView as! NSTextView

        textView.font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        textView.textColor = NSColor.labelColor
        textView.backgroundColor = NSColor.controlBackgroundColor
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isEditable = true
        textView.isSelectable = true
        configureWrapping(textView, in: scrollView)
        context.coordinator.lastWrapsLines = wrapsLines

        // Line numbers via line gutters (basic: just set up the text view)
        textView.textContainerInset = NSSize(width: 8, height: 8)

        // Coordinator handles text changes
        textView.delegate = context.coordinator

        // Set initial text
        textView.string = text
        context.coordinator.lastSyncedText = text

        // Syntax highlighting
        highlightSyntax(textView, language: language)

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let textView = scrollView.documentView as! NSTextView
        // External change (template load, agent write, tab switch, Format):
        // coordinator.lastSyncedText only advances on user typing, so any
        // mismatch here means the binding changed outside the text view.
        if text != context.coordinator.lastSyncedText {
            let sel = textView.selectedRange
            textView.string = text
            context.coordinator.lastSyncedText = text
            highlightSyntax(textView, language: language)
            // Keep cursor where the user had it (clamped to new length)
            let maxLoc = (text as NSString).length
            textView.selectedRange = NSRange(
                location: min(sel.location, maxLoc),
                length: min(sel.length, maxLoc - min(sel.location, maxLoc)))
        }
        textView.font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        if wrapsLines != context.coordinator.lastWrapsLines {
            configureWrapping(textView, in: scrollView)
            context.coordinator.lastWrapsLines = wrapsLines
        }

        // Handle pending snippet insertion at cursor
        if let snippet = pendingInsert {
            let cursor = textView.selectedRange
            textView.insertText(snippet, replacementRange: cursor)
            context.coordinator.lastSyncedText = textView.string
            highlightSyntax(textView, language: language)
            pendingInsert = nil
        }
    }

    /// Wrapping keeps long SVG/CSS declarations inside the code pane instead
    /// of forcing a horizontal scrollbar. NSTextView needs all of these set
    /// together so the text container follows the scroll view's width.
    private func configureWrapping(_ textView: NSTextView, in scrollView: NSScrollView) {
        guard let container = textView.textContainer else { return }
        container.widthTracksTextView = wrapsLines
        textView.isHorizontallyResizable = !wrapsLines
        scrollView.hasHorizontalScroller = !wrapsLines
        textView.autoresizingMask = wrapsLines ? [.width] : [.width, .height]
        container.size = wrapsLines
            ? NSSize(width: max(1, scrollView.contentSize.width - 16),
                     height: CGFloat.greatestFiniteMagnitude)
            : NSSize(width: CGFloat.greatestFiniteMagnitude,
                     height: CGFloat.greatestFiniteMagnitude)
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    class Coordinator: NSObject, NSTextViewDelegate {
        let parent: CodeTextView
        /// Last text the text view is known to hold. Advances on user edits
        /// and on external applications — used by updateNSView to distinguish
        /// user typing (skip) from template/agent writes (apply).
        var lastSyncedText = ""
        var lastWrapsLines: Bool?

        init(_ parent: CodeTextView) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            lastSyncedText = textView.string
            parent.text = textView.string
            parent.highlightSyntax(textView, language: parent.language)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.cursorLocation = textView.selectedRange.location
        }
    }

    /// Lightweight syntax highlighting via NSAttributedString.
    private func highlightSyntax(_ textView: NSTextView, language: String) {
        let text = textView.string
        let fullRange = NSRange(location: 0, length: (text as NSString).length)

        // Start with base attributes
        let baseColor = NSColor.labelColor
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular),
            .foregroundColor: baseColor
        ]
        let attrStr = NSMutableAttributedString(string: text, attributes: attrs)

        // Keywords / tags (simple regex-based)
        let tagPattern = "</?[a-zA-Z][a-zA-Z0-9]*"
        let attributePattern = #"[a-zA-Z-]+="#
        let stringPattern = #""[^"]*""#
        let commentPattern = #"<!--[\s\S]*?-->"#
        let cssPropertyPattern = #"^[\s]*[a-zA-Z-]+(?=\s*:)"#
        let cssValuePattern = #":\s*[^;]+"#
        let numberPattern = #"\b\d+(\.\d+)?(px|em|rem|%|vh|vw|s|ms)?\b"#
        let colorPattern = #"#[0-9a-fA-F]{3,8}"#

        func applyPattern(_ pattern: String, color: NSColor) {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return }
            let matches = regex.matches(in: text, range: fullRange)
            for match in matches {
                attrStr.addAttribute(.foregroundColor, value: color, range: match.range)
            }
        }

        if language == "html" {
            applyPattern(tagPattern, color: NSColor.systemPink)
            applyPattern(attributePattern, color: NSColor.systemCyan)
            applyPattern(stringPattern, color: NSColor.systemGreen)
            applyPattern(commentPattern, color: NSColor.secondaryLabelColor)
        } else {
            applyPattern(cssPropertyPattern, color: NSColor.systemCyan)
            applyPattern(stringPattern, color: NSColor.systemGreen)
            applyPattern(numberPattern, color: NSColor.systemOrange)
            applyPattern(colorPattern, color: NSColor.systemYellow)
        }

        // Preserve the cursor position
        let cursor = textView.selectedRange
        textView.textStorage?.setAttributedString(attrStr)
        textView.selectedRange = cursor
    }
}

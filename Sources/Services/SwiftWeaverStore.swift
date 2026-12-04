import Foundation
import SwiftUI

// MARK: - SwiftWeaver Store
//
// State for SwiftWeaver, the Dreamweaver-style HTML editor panel.
// Clean-room replacement for OverlayBuilderStore: editor concerns only.

/// Starter document for a new SwiftWeaver file.
enum SwiftWeaverDefaults {
    static let html = """
    <div class="overlay">
      <div class="accent-bar"></div>
      <div class="content">
        <div class="title">Your Title Here</div>
        <div class="subtitle">Subtitle text goes here</div>
      </div>
    </div>
    """

    static let css = """
    * { margin: 0; padding: 0; box-sizing: border-box; }

    body {
      font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "Helvetica Neue", sans-serif;
      background: transparent;
      width: 1920px;
      height: 1080px;
      overflow: hidden;
    }

    .overlay {
      position: absolute;
      left: 60px;
      bottom: 80px;
      display: flex;
      flex-direction: row;
      align-items: stretch;
      gap: 0;
    }

    .accent-bar {
      width: 5px;
      background: #7c3aed;
      border-radius: 3px 0 0 3px;
    }

    .content {
      background: rgba(12, 12, 18, 0.92);
      border: 1px solid rgba(124, 58, 237, 0.3);
      border-left: none;
      border-radius: 0 10px 10px 0;
      padding: 18px 28px;
      display: flex;
      flex-direction: column;
      gap: 4px;
    }

    .title {
      color: #ffffff;
      font-size: 34px;
      font-weight: 600;
      letter-spacing: -0.3px;
    }

    .subtitle {
      color: rgba(255, 255, 255, 0.7);
      font-size: 16px;
      font-weight: 400;
    }
    """
}

// MARK: - Project model

/// A folder opened as a SwiftWeaver project. The folder *is* the project —
/// there is no sidecar manifest, so the files in the editor are always the
/// files on disk. Subfolders are included, which lets one project cover an
/// exported site's whole `src` tree.
struct SwiftWeaverProject: Identifiable {
    let rootURL: URL
    var files: [SwiftWeaverProjectFile]

    var id: String { rootURL.standardizedFileURL.path }
    var name: String { rootURL.lastPathComponent }
}

/// One HTML document inside a project.
struct SwiftWeaverProjectFile: Identifiable, Hashable {
    let url: URL
    /// Path relative to the project root, e.g. `components/cam-1x1.html`.
    let relativePath: String

    var id: String { url.standardizedFileURL.path }
    var name: String { url.lastPathComponent }

    /// Subfolder portion of `relativePath` (empty for root-level files).
    var folder: String {
        let directory = (relativePath as NSString).deletingLastPathComponent
        return directory.isEmpty || directory == "." ? "" : directory
    }
}

enum SwiftWeaverError: LocalizedError {
    case noProject

    var errorDescription: String? {
        switch self {
        case .noProject: return "No SwiftWeaver project is open."
        }
    }
}

/// The parts of an original file that the two editor panes map onto. Keeping
/// these ranges lets a save rewrite only `<style>` and `<body>` contents, so
/// scripts, meta tags, comments and attributes elsewhere in the file survive.
struct SwiftWeaverDocumentTemplate {
    let original: String
    let cssRange: Range<String.Index>?
    let bodyRange: Range<String.Index>?
}

struct SwiftWeaverParsedDocument {
    let html: String
    let css: String
    let template: SwiftWeaverDocumentTemplate
}

@Observable
@MainActor
final class SwiftWeaverStore {
    static let shared = SwiftWeaverStore()

    // MARK: Document

    var htmlSource: String = SwiftWeaverDefaults.html
    var cssSource: String = SwiftWeaverDefaults.css
    var fileURL: URL? = nil

    /// Set by AppDelegate when an .html file is opened from Finder. The
    /// SwiftWeaver panel consumes this and loads the document.
    var pendingOpenFileURL: URL?

    // MARK: Project

    var project: SwiftWeaverProject?
    var selectedFileURL: URL?
    /// Surfaced as an alert by SwiftWeaverView (folder panels, save failures).
    var alertMessage: String?

    private static let projectRootDefaultsKey = "SwiftWeaver.projectRoot"
    private static let projectFileDefaultsKey = "SwiftWeaver.projectFile"

    /// Last saved contents. Comparing against these is more reliable than an
    /// onChange flag: programmatic loads never look dirty, edits always do.
    private var savedHTML = SwiftWeaverDefaults.html
    private var savedCSS = SwiftWeaverDefaults.css

    private var documentTemplate: SwiftWeaverDocumentTemplate?

    var hasUnsavedChanges: Bool {
        htmlSource != savedHTML || cssSource != savedCSS
    }

    /// Restores the last project on launch (the app is not sandboxed, so a
    /// plain path is enough — no security-scoped bookmark required).
    init() {
        let defaults = UserDefaults.standard
        guard let path = defaults.string(forKey: Self.projectRootDefaultsKey),
              !path.isEmpty else { return }
        let root = URL(fileURLWithPath: path)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isDirectory),
              isDirectory.boolValue else { return }
        try? openProject(
            at: root,
            restoringFile: defaults.string(forKey: Self.projectFileDefaultsKey)
        )
    }

    // MARK: Preview

    enum PreviewMode: String, CaseIterable, Identifiable {
        case fluid = "Fluid"
        case fit = "Fit"
        case fixed = "Fixed"

        var id: String { rawValue }
    }

    /// Fluid = browser-sized page, Fit = whole canvas scaled into the pane,
    /// Fixed = framed canvas at native dimensions, scaled to fit.
    var previewMode: PreviewMode = .fit
    /// User zoom multiplier. 1.0 means "fit the whole canvas in the pane".
    var previewZoom: Double = 1.0
    var wrapCodeLines: Bool = true

    /// Compatibility accessor: templates still describe themselves as fluid
    /// or framed. Only the browser-style mode renders without a canvas scale.
    var fluidPreview: Bool {
        get { previewMode == .fluid }
        set { previewMode = newValue ? .fluid : .fixed }
    }

    var canvasWidth: Int = 1920
    var canvasHeight: Int = 1080
    var previewScale: Double = 1.0

    // MARK: Direct-manipulation edit state

    var fontEditSelector: String? = nil
    var fontEditInfo: String = ""

    // MARK: Templates

    func applyWebsiteTemplate(_ template: WebsiteTemplate) {
        htmlSource = template.html
        cssSource = template.css
        if let w = template.canvasWidth, let h = template.canvasHeight {
            canvasWidth = w
            canvasHeight = h
        }
        fluidPreview = template.fluid
        fileURL = nil
        documentTemplate = nil
        clearSelectedFile()
        savedHTML = htmlSource
        savedCSS = cssSource
    }

    // MARK: File Operations

    func newDocument() {
        htmlSource = SwiftWeaverDefaults.html
        cssSource = SwiftWeaverDefaults.css
        fileURL = nil
        documentTemplate = nil
        canvasWidth = 1920
        canvasHeight = 1080
        previewMode = .fit
        previewZoom = 1.0
        clearSelectedFile()
        savedHTML = htmlSource
        savedCSS = cssSource
    }

    func openDocument(from url: URL) throws {
        let raw = try String(contentsOf: url, encoding: .utf8)
        let parsed = Self.parseDocument(raw)
        htmlSource = parsed.html
        cssSource = parsed.css
        documentTemplate = parsed.template
        fileURL = url
        savedHTML = htmlSource
        savedCSS = cssSource
        // Keep the user's Fluid/Fit/Fixed choice when switching files; only
        // reset the manual zoom so the new document starts fitted.
        previewZoom = 1.0
        // A portrait SVG (1080×1920) must not be fitted as 1920×1080.
        if let size = Self.detectCanvasSize(html: htmlSource, css: cssSource) {
            canvasWidth = size.width
            canvasHeight = size.height
        }
        rememberSelectedFile()
    }

    /// Infers the design canvas from the document itself: an SVG's explicit
    /// width/height (or viewBox) first, then a `body { width: Npx; height:
    /// Npx }` rule. This keeps Fit/Export correct for portrait assets whose
    /// CSS never sets a body size.
    nonisolated static func detectCanvasSize(
        html: String, css: String
    ) -> (width: Int, height: Int)? {
        func captures(_ pattern: String, in text: String, count: Int) -> [String]? {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                  let match = regex.firstMatch(
                      in: text, range: NSRange(text.startIndex..., in: text)
                  ) else { return nil }
            var values: [String] = []
            for index in 1...count {
                guard let range = Range(match.range(at: index), in: text) else { return nil }
                values.append(String(text[range]))
            }
            return values
        }

        func dimension(_ raw: String) -> Int? {
            guard let value = Double(raw) else { return nil }
            let pixels = Int(value.rounded())
            return (64...8192).contains(pixels) ? pixels : nil
        }

        func bodySize(in source: String) -> (Int, Int)? {
            guard let block = captures(#"body[^{]*\{([^}]*)\}"#, in: source, count: 1)?.first,
                  let width = captures(#"width\s*:\s*([\d.]+)\s*px"#, in: block, count: 1)?.first,
                  let height = captures(#"height\s*:\s*([\d.]+)\s*px"#, in: block, count: 1)?.first,
                  let w = dimension(width), let h = dimension(height) else { return nil }
            return (w, h)
        }

        // 1. Explicit SVG dimensions.
        if let tagRange = html.range(of: #"<svg\b[^>]*>"#,
                                     options: [.regularExpression, .caseInsensitive]),
           let width = captures(#"width\s*=\s*["']([0-9.]+)["']"#, in: String(html[tagRange]), count: 1)?.first,
           let height = captures(#"height\s*=\s*["']([0-9.]+)["']"#, in: String(html[tagRange]), count: 1)?.first,
           let w = dimension(width), let h = dimension(height) {
            return (w, h)
        }

        // 2. SVG viewBox="minX minY width height".
        if let tagRange = html.range(of: #"<svg\b[^>]*>"#,
                                     options: [.regularExpression, .caseInsensitive]),
           let values = captures(
               #"viewBox\s*=\s*["']\s*[-\d.]+\s+[-\d.]+\s+([\d.]+)\s+([\d.]+)["']"#,
               in: String(html[tagRange]), count: 2
           ),
           let w = dimension(values[0]), let h = dimension(values[1]) {
            return (w, h)
        }

        // 3. A body rule in CSS, then an inline body style.
        for source in [css, html] {
            if let size = bodySize(in: source) { return size }
        }
        if let style = captures(#"<body[^>]*style\s*=\s*["']([^"']*)["']"#,
                                in: html, count: 1)?.first,
           let width = captures(#"width\s*:\s*([\d.]+)\s*px"#, in: style, count: 1)?.first,
           let height = captures(#"height\s*:\s*([\d.]+)\s*px"#, in: style, count: 1)?.first,
           let w = dimension(width), let h = dimension(height) {
            return (w, h)
        }
        return nil
    }

    /// A full HTML document assembled from the two panes. Used for new files,
    /// fragments and templates (files with a real `<body>` use the template
    /// ranges instead, so nothing outside the panes is lost).
    nonisolated static func assembleHTML(body: String, css: String) -> String {
        """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
        \(css)
        </style>
        </head>
        <body>
        \(body)
        </body>
        </html>
        """
    }

    /// Splits a whole file into the CSS pane (`<style>` contents) and the HTML
    /// pane (`<body>` contents), retaining the inner ranges for saving.
    nonisolated static func parseDocument(_ raw: String) -> SwiftWeaverParsedDocument {
        func firstMatch(_ pattern: String, in text: String) -> Range<String.Index>? {
            guard let regex = try? NSRegularExpression(
                pattern: pattern,
                options: [.caseInsensitive, .dotMatchesLineSeparators]
            ) else { return nil }
            guard let match = regex.firstMatch(
                in: text, range: NSRange(text.startIndex..., in: text)
            ) else { return nil }
            return Range(match.range, in: text)
        }

        let stylePattern = #"<style[^>]*>(.*?)</style>"#
        let bodyPattern = #"<body[^>]*>(.*?)</body>"#

        var css = ""
        var cssRange: Range<String.Index>?
        if let match = firstMatch(stylePattern, in: raw),
           let inner = innerRange(of: match, in: raw) {
            css = String(raw[inner]).trimmingCharacters(in: .whitespacesAndNewlines)
            cssRange = inner
        }

        var html: String
        var bodyRange: Range<String.Index>?
        if let match = firstMatch(bodyPattern, in: raw),
           let inner = innerRange(of: match, in: raw) {
            html = String(raw[inner]).trimmingCharacters(in: .whitespacesAndNewlines)
            bodyRange = inner
        } else {
            // Fragment without <body>: remove any <style> so it is not shown
            // twice (once in each pane). Saving a fragment emits a full doc.
            var fragment = raw
            if let match = firstMatch(stylePattern, in: fragment) {
                fragment.removeSubrange(match)
            }
            html = fragment.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        return SwiftWeaverParsedDocument(
            html: html,
            css: css,
            template: SwiftWeaverDocumentTemplate(
                original: raw,
                cssRange: cssRange,
                bodyRange: bodyRange
            )
        )
    }

    /// Range of the text between an opening tag's `>` and its closing tag's
    /// `<`. Substring indices are shared with the parent string, so the result
    /// is directly usable on `text`.
    nonisolated private static func innerRange(
        of match: Range<String.Index>, in text: String
    ) -> Range<String.Index>? {
        let matched = text[match]
        guard let openEnd = matched.firstIndex(of: ">") else { return nil }
        let start = matched.index(after: openEnd)
        guard let end = matched.lastIndex(of: "<"), end > start else { return nil }
        return start..<end
    }

    /// The exact bytes written to disk. For a file that was opened with a real
    /// `<body>`, only the two edited regions are replaced; everything else is
    /// copied from the original verbatim.
    var documentHTML: String {
        guard let template = documentTemplate, template.bodyRange != nil else {
            return Self.assembleHTML(body: htmlSource, css: cssSource)
        }
        var out = template.original

        guard let bodyRange = template.bodyRange else {
            return Self.assembleHTML(body: htmlSource, css: cssSource)
        }
        if let cssRange = template.cssRange {
            // Always edit the later range first so the earlier index stays valid.
            if cssRange.lowerBound >= bodyRange.upperBound {
                out.replaceSubrange(cssRange, with: cssSource)
                out.replaceSubrange(bodyRange, with: htmlSource)
            } else if cssRange.upperBound <= bodyRange.lowerBound {
                out.replaceSubrange(bodyRange, with: htmlSource)
                out.replaceSubrange(cssRange, with: cssSource)
            } else {
                // A <style> inside <body> is already covered by the body
                // replacement; its markup stays as the HTML pane shows it.
                out.replaceSubrange(bodyRange, with: htmlSource)
            }
        } else {
            out.replaceSubrange(bodyRange, with: htmlSource)
            if !cssSource.isEmpty {
                out = Self.insertStyle(cssSource, into: out)
            }
        }
        return out
    }

    nonisolated private static func insertStyle(_ css: String, into html: String) -> String {
        let block = "<style>\n\(css)\n</style>"
        let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
        if let head = html.range(of: #"<head[^>]*>"#, options: options),
           let end = html[head].firstIndex(of: ">") {
            var out = html
            out.insert(contentsOf: "\n\(block)\n", at: html.index(after: end))
            return out
        }
        if let root = html.range(of: #"<html[^>]*>"#, options: options),
           let end = html[root].firstIndex(of: ">") {
            var out = html
            out.insert(contentsOf: "\n<head>\n\(block)\n</head>\n", at: html.index(after: end))
            return out
        }
        return "\(block)\n\(html)"
    }

    func saveDocument(to url: URL) throws {
        let rendered = documentHTML
        try rendered.write(to: url, atomically: true, encoding: .utf8)
        fileURL = url
        // Re-parse so the ranges describe the bytes we just wrote, keeping the
        // next save faithful too.
        documentTemplate = Self.parseDocument(rendered).template
        savedHTML = htmlSource
        savedCSS = cssSource
        rememberSelectedFile()
    }

    /// Saves in place, or presents a Save panel for an untitled document.
    func saveCurrentDocument(then completion: @escaping @MainActor (Bool) -> Void) {
        if let url = fileURL {
            do {
                try saveDocument(to: url)
                completion(true)
            } catch {
                alertMessage = "Could not save: \(error.localizedDescription)"
                completion(false)
            }
            return
        }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.html]
        panel.nameFieldStringValue = "untitled.html"
        panel.message = "Save the HTML document"
        panel.begin { [weak self] result in
            guard result == .OK, let url = panel.url else {
                completion(false)
                return
            }
            guard let self else {
                completion(false)
                return
            }
            do {
                try self.saveDocument(to: url)
                if self.project != nil { self.refreshProject() }
                completion(true)
            } catch {
                self.alertMessage = "Could not save: \(error.localizedDescription)"
                completion(false)
            }
        }
    }

    // MARK: Project Operations

    /// All HTML files below a folder, ordered by relative path. Hidden folders
    /// (including `.git`) and `node_modules` are skipped.
    nonisolated static func htmlFiles(in root: URL) -> [SwiftWeaverProjectFile] {
        let fileManager = FileManager.default
        var result: [SwiftWeaverProjectFile] = []
        guard let enumerator = fileManager.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return result }

        let rootPath = root.standardizedFileURL.path
        for case let url as URL in enumerator {
            let name = url.lastPathComponent
            if url.hasDirectoryPath && (name == "node_modules" || name == ".build") {
                enumerator.skipDescendants()
                continue
            }
            let ext = (name as NSString).pathExtension.lowercased()
            guard ext == "html" || ext == "htm" else { continue }
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory),
                  !isDirectory.boolValue else { continue }

            let path = url.standardizedFileURL.path
            let relative = path.hasPrefix(rootPath + "/")
                ? String(path.dropFirst(rootPath.count + 1))
                : name
            result.append(SwiftWeaverProjectFile(url: url, relativePath: relative))
        }
        result.sort { $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending }
        return result
    }

    /// Opens (or imports) a folder as the current project and loads a file.
    /// `restoringFile` is a relative path from a previous session.
    func openProject(at rootURL: URL, restoringFile: String? = nil) throws {
        let root = rootURL.standardizedFileURL
        let files = Self.htmlFiles(in: root)
        project = SwiftWeaverProject(rootURL: root, files: files)
        UserDefaults.standard.set(root.path, forKey: Self.projectRootDefaultsKey)

        let target = files.first { $0.relativePath == restoringFile }
            ?? files.first { $0.name.lowercased() == "index.html" }
            ?? files.first
        if let target {
            try openDocument(from: target.url)
        } else {
            newDocument()
        }
    }

    /// Creates a new project folder (if needed) with a starter `index.html`,
    /// then opens it. An existing folder with HTML files is imported as-is.
    func createProject(at location: URL) throws {
        let root = location.standardizedFileURL
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let indexURL = root.appendingPathComponent("index.html")
        if !FileManager.default.fileExists(atPath: indexURL.path) {
            try Self.assembleHTML(
                body: SwiftWeaverDefaults.html,
                css: SwiftWeaverDefaults.css
            ).write(to: indexURL, atomically: true, encoding: .utf8)
        }
        try openProject(at: root)
    }

    func closeProject() {
        project = nil
        clearSelectedFile()
        UserDefaults.standard.removeObject(forKey: Self.projectRootDefaultsKey)
    }

    func refreshProject() {
        guard let project else { return }
        let files = Self.htmlFiles(in: project.rootURL)
        self.project = SwiftWeaverProject(rootURL: project.rootURL, files: files)
        if let selectedFileURL,
           !files.contains(where: { $0.url.path == selectedFileURL.path }) {
            clearSelectedFile()
        }
    }

    /// Creates a blank `untitled.html` in the project root and returns its URL.
    /// The caller decides when to open it (so unsaved edits can be handled).
    @discardableResult
    func createFileInProject() throws -> URL {
        guard let project else { throw SwiftWeaverError.noProject }
        let fileManager = FileManager.default
        var candidate = project.rootURL.appendingPathComponent("untitled.html")
        var counter = 2
        while fileManager.fileExists(atPath: candidate.path) {
            candidate = project.rootURL.appendingPathComponent("untitled-\(counter).html")
            counter += 1
        }
        try Self.assembleHTML(
            body: SwiftWeaverDefaults.html,
            css: SwiftWeaverDefaults.css
        ).write(to: candidate, atomically: true, encoding: .utf8)
        refreshProject()
        return candidate
    }

    // MARK: Folder panels

    func chooseProjectFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Open Project"
        panel.message = "Choose a folder of HTML files to open as a project"
        panel.begin { [weak self] result in
            guard result == .OK, let url = panel.url else { return }
            do {
                try self?.openProject(at: url)
            } catch {
                self?.alertMessage = "Could not open folder: \(error.localizedDescription)"
            }
        }
    }

    func createNewProject() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Create Project"
        panel.message = "Choose or create a folder for the new project"
        panel.begin { [weak self] result in
            guard result == .OK, let url = panel.url else { return }
            do {
                try self?.createProject(at: url)
            } catch {
                self?.alertMessage = "Could not create project: \(error.localizedDescription)"
            }
        }
    }

    // MARK: Selection persistence

    private func rememberSelectedFile() {
        guard let fileURL, let project else { return }
        let root = project.rootURL.path
        let path = fileURL.standardizedFileURL.path
        // A Finder-opened file outside the project should not be remembered as
        // one of its files (its bare filename could collide on restore).
        guard path.hasPrefix(root + "/") else {
            clearSelectedFile()
            return
        }
        selectedFileURL = fileURL
        let relative = String(path.dropFirst(root.count + 1))
        UserDefaults.standard.set(relative, forKey: Self.projectFileDefaultsKey)
    }

    private func clearSelectedFile() {
        selectedFileURL = nil
        UserDefaults.standard.removeObject(forKey: Self.projectFileDefaultsKey)
    }
}

extension Notification.Name {
    /// Posted by AppDelegate when the user opens an .html file from Finder with
    /// SwiftMaestro, so the SwiftWeaver panel loads the file.
    static let swiftWeaverOpenFileRequested = Notification.Name("swiftWeaverOpenFileRequested")
}

// MARK: - Color hex helpers (used by the font panel + CSS variables panel)

extension Color {
    /// Parse a 6-digit `#RRGGBB` hex string.
    init(hex6: String) {
        var hex = hex6.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        if hex.count == 6 { hex = hex + "ff" }
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r, g, b, a: UInt64
        (r, g, b, a) = (int >> 24 & 0xFF, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        self.init(.sRGB, red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, opacity: Double(a) / 255)
    }

    var hexString: String {
        guard let components = NSColor(self).usingColorSpace(.sRGB)?.cgColor.components else { return "#000000" }
        let r = Int(components[0] * 255)
        let g = Int(components[1] * 255)
        let b = Int(components[2] * 255)
        return String(format: "#%02x%02x%02x", r, g, b)
    }
}

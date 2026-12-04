import Foundation
import Testing
@testable import SwiftMaestro

@MainActor
struct SwiftWeaverProjectTests {

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftWeaverTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func openingAndSavingPreservesTheRestOfTheDocument() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let original = """
        <!DOCTYPE html>
        <html><head>
        <meta name='keep' content='yes'>
        <script>console.log('keep me')</script>
        <style>
        .a { color: red; }
        </style>
        </head><body class='page'>
        <div id='main'>old</div>
        </body></html>
        """
        let fileURL = directory.appendingPathComponent("page.html")
        try original.write(to: fileURL, atomically: true, encoding: .utf8)

        let store = SwiftWeaverStore()
        try store.openDocument(from: fileURL)
        #expect(store.htmlSource.contains("old"))
        #expect(store.cssSource.contains("red"))
        #expect(!store.hasUnsavedChanges)

        store.htmlSource = "<div id='main'>new</div>"
        store.cssSource = ".a { color: blue; }"
        #expect(store.hasUnsavedChanges)

        let rendered = store.documentHTML
        #expect(rendered.contains("console.log"))
        #expect(rendered.contains("name='keep'"))
        #expect(rendered.contains("<body class='page'>"))
        #expect(rendered.contains("new"))
        #expect(!rendered.contains("old"))
        #expect(rendered.contains("blue"))
        #expect(!rendered.contains("red"))

        try store.saveDocument(to: fileURL)
        #expect(!store.hasUnsavedChanges)
        let saved = try String(contentsOf: fileURL, encoding: .utf8)
        #expect(saved == rendered)
    }

    @Test func folderScanFindsNestedHTMLAndSkipsNoise() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let fileManager = FileManager.default
        let sub = directory.appendingPathComponent("components", isDirectory: true)
        let modules = directory.appendingPathComponent("node_modules", isDirectory: true)
        let hidden = directory.appendingPathComponent(".cache", isDirectory: true)
        for folder in [sub, modules, hidden] {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let writes: [(name: String, folder: URL)] = [
            ("index.html", directory),
            ("UPPER.HTML", directory),
            ("notes.txt", directory),
            ("cam-1x1.html", sub),
            ("ignored.html", modules),
            ("ignored.html", hidden),
        ]
        for item in writes {
            try "test".write(
                to: item.folder.appendingPathComponent(item.name),
                atomically: true,
                encoding: .utf8
            )
        }

        let files = SwiftWeaverStore.htmlFiles(in: directory)
        let relativePaths = Set(files.map(\.relativePath))
        #expect(relativePaths.contains("index.html"))
        #expect(relativePaths.contains("UPPER.HTML"))
        #expect(relativePaths.contains("components/cam-1x1.html"))
        #expect(!relativePaths.contains("notes.txt"))
        #expect(!relativePaths.contains { $0.contains("node_modules") })
        #expect(!relativePaths.contains { $0.contains(".cache") })
    }

    @Test func openingPortraitSVGDetectsItsCanvasSize() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = SwiftWeaverStore()

        let portrait = """
        <!doctype html><html><head><style>html,body{margin:0}</style></head><body><svg \
        xmlns='http://www.w3.org/2000/svg' width='1080' height='1920' viewBox='0 0 1080 1920'></svg></body></html>
        """
        let portraitURL = directory.appendingPathComponent("portrait.html")
        try portrait.write(to: portraitURL, atomically: true, encoding: .utf8)
        try store.openDocument(from: portraitURL)
        #expect(store.canvasWidth == 1080)
        #expect(store.canvasHeight == 1920)

        let viewBoxOnly = """
        <html><body><svg viewBox="0 0 640 960"></svg></body></html>
        """
        let viewBoxURL = directory.appendingPathComponent("viewbox.html")
        try viewBoxOnly.write(to: viewBoxURL, atomically: true, encoding: .utf8)
        try store.openDocument(from: viewBoxURL)
        #expect(store.canvasWidth == 640)
        #expect(store.canvasHeight == 960)
    }

    @Test func createProjectAddsStarterFileAndSelectsIt() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let root = directory.appendingPathComponent("MyProject", isDirectory: true)
        let store = SwiftWeaverStore()
        try store.createProject(at: root)

        #expect(store.project?.name == "MyProject")
        #expect(store.project?.files.count == 1)
        #expect(store.selectedFileURL?.lastPathComponent == "index.html")

        store.htmlSource = "<p>edited</p>"
        try store.saveDocument(to: root.appendingPathComponent("index.html"))
        #expect(!store.hasUnsavedChanges)

        let saved = try String(contentsOf: root.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(saved.contains("<p>edited</p>"))
    }
}

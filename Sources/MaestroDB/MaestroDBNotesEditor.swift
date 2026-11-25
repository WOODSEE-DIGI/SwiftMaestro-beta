import SwiftUI
import UniformTypeIdentifiers

// MARK: - Block Notes Editor
//
// A compact Notion-style block editor for long-text fields. Notes remain plain
// Markdown in the database (so existing data and the agent tools still work),
// but editing is block based: slash palette, "Turn into", checkbox toggles and
// drag reordering.

enum MaestroDBNoteBlockType: String, Codable, CaseIterable, Sendable {
    case paragraph, heading1, heading2, heading3, bullet, numbered
    case todo, quote, code, divider

    var label: String {
        switch self {
        case .paragraph: return "Text"
        case .heading1: return "Heading 1"
        case .heading2: return "Heading 2"
        case .heading3: return "Heading 3"
        case .bullet: return "Bulleted list"
        case .numbered: return "Numbered list"
        case .todo: return "To-do"
        case .quote: return "Quote"
        case .code: return "Code"
        case .divider: return "Divider"
        }
    }

    var icon: String {
        switch self {
        case .paragraph: return "textformat"
        case .heading1, .heading2, .heading3: return "textformat.size"
        case .bullet: return "list.bullet"
        case .numbered: return "list.number"
        case .todo: return "checkmark.square"
        case .quote: return "quote.bubble"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .divider: return "minus"
        }
    }

    var placeholder: String {
        switch self {
        case .divider: return ""
        case .code: return "Code…"
        default: return "Type '/' for commands…"
        }
    }
}

struct MaestroDBNoteBlock: Identifiable, Codable, Sendable {
    var id: UUID = UUID()
    var type: MaestroDBNoteBlockType = .paragraph
    var text: String = ""
    var checked: Bool = false
}

enum MaestroDBMarkdownBlocks {

    static func parse(_ markdown: String) -> [MaestroDBNoteBlock] {
        let lines = markdown.components(separatedBy: .newlines)
        var blocks: [MaestroDBNoteBlock] = []
        var inCode = false

        for rawLine in lines {
            let line = String(rawLine)
            if line.hasPrefix("```") {
                inCode.toggle()
                if !inCode { continue }
                blocks.append(MaestroDBNoteBlock(type: .code))
                continue
            }
            if inCode {
                if var current = blocks.last, current.type == .code {
                    if !current.text.isEmpty { current.text += "\n" }
                    current.text += line
                    blocks[blocks.count - 1] = current
                }
                continue
            }
            if line.trimmingCharacters(in: .whitespaces).isEmpty { continue }

            var block = MaestroDBNoteBlock()
            switch line {
            case let value where value.hasPrefix("### "):
                block.type = .heading3; block.text = String(value.dropFirst(4))
            case let value where value.hasPrefix("## "):
                block.type = .heading2; block.text = String(value.dropFirst(3))
            case let value where value.hasPrefix("# "):
                block.type = .heading1; block.text = String(value.dropFirst(2))
            case let value where value.hasPrefix("- [ ] "):
                block.type = .todo; block.text = String(value.dropFirst(6))
            case let value where value.hasPrefix("- [x ") || value.hasPrefix("- [X "):
                block.type = .todo; block.checked = true
                block.text = String(value.dropFirst(6)).replacingOccurrences(of: "]", with: "")
            case let value where value.hasPrefix("- "):
                block.type = .bullet; block.text = String(value.dropFirst(2))
            case let value where value.hasPrefix("1. "):
                block.type = .numbered; block.text = String(value.dropFirst(3))
            case let value where value.hasPrefix("> "):
                block.type = .quote; block.text = String(value.dropFirst(2))
            case let value where value.trimmingCharacters(in: .whitespaces) == "---":
                block.type = .divider
            default:
                block.text = line
            }
            blocks.append(block)
        }
        return blocks.isEmpty ? [MaestroDBNoteBlock()] : blocks
    }

    static func markdown(_ blocks: [MaestroDBNoteBlock]) -> String {
        var lines: [String] = []
        for block in blocks {
            switch block.type {
            case .heading1: lines.append("# \(block.text)")
            case .heading2: lines.append("## \(block.text)")
            case .heading3: lines.append("### \(block.text)")
            case .bullet: lines.append("- \(block.text)")
            case .numbered: lines.append("1. \(block.text)")
            case .todo: lines.append(block.checked ? "- [x] \(block.text)" : "- [ ] \(block.text)")
            case .quote: lines.append("> \(block.text)")
            case .code:
                lines.append("```")
                lines.append(block.text)
                lines.append("```")
            case .divider: lines.append("---")
            case .paragraph: lines.append(block.text)
            }
        }
        return lines.joined(separator: "\n")
    }
}

struct MaestroDBNotesEditor: View {
    @Binding var markdown: String
    @Environment(ThemeStore.self) private var theme

    @State private var blocks: [MaestroDBNoteBlock] = []
    @State private var slashBlockID: UUID?
    @State private var mentionBlockID: UUID?
    @State private var draggedID: UUID?

    private static let mentionableAgents = Agent.defaultAgentNames + [
        "Maestro", "OSINT", "Searcher", "DAM Assistant", "Local Coder", "Online Coder"
    ]

    private var isDirty: Bool { MaestroDBMarkdownBlocks.markdown(blocks) != markdown }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(blocks.enumerated()), id: \.element.id) { index, block in
                blockRow(index: index, block: block)
            }

            Button {
                blocks.append(MaestroDBNoteBlock())
            } label: {
                Label("Add block", systemImage: "plus")
                    .font(.caption)
            }
            .buttonStyle(.plain)
            .foregroundStyle(theme.accent)

            if isDirty {
                HStack {
                    Button("Discard") { blocks = MaestroDBMarkdownBlocks.parse(markdown) }
                    Spacer()
                    Button("Save notes") {
                        markdown = MaestroDBMarkdownBlocks.markdown(blocks)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
        }
        .onAppear { blocks = MaestroDBMarkdownBlocks.parse(markdown) }
        .onChange(of: markdown) { _, newValue in
            if !isDirty { blocks = MaestroDBMarkdownBlocks.parse(newValue) }
        }
    }

    @ViewBuilder
    private func blockRow(index: Int, block: MaestroDBNoteBlock) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "line.3.horizontal")
                .font(.caption)
                .foregroundStyle(theme.chatText.opacity(0.4))
                .frame(width: 16)
                .padding(.top, 6)
                .onDrag { draggedID = block.id; return NSItemProvider(object: block.id.uuidString as NSString) }
                .onDrop(of: [.text], delegate: BlockDropDelegate(
                    targetID: block.id, draggedID: $draggedID, blocks: $blocks))

            if block.type == .todo {
                Button {
                    toggleTodo(block.id)
                } label: {
                    Image(systemName: block.checked ? "checkmark.square.fill" : "square")
                        .foregroundStyle(block.checked ? theme.accent : theme.chatText.opacity(0.5))
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }

            VStack(alignment: .leading, spacing: 4) {
                if block.type == .divider {
                    Divider().padding(.vertical, 8)
                } else {
                    TextField(block.type.placeholder, text: textBinding(for: block.id),
                              axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(font(for: block.type))
                        .lineLimit(1...20)
                        .foregroundStyle(theme.chatText)
                        .strikethrough(block.type == .todo && block.checked)
                    if slashBlockID == block.id {
                        slashPalette(for: block.id)
                    } else if mentionBlockID == block.id {
                        mentionPalette(for: block.id)
                    }
                }
            }

            Menu {
                ForEach(MaestroDBNoteBlockType.allCases, id: \.self) { type in
                    Button {
                        turnInto(block.id, type: type)
                    } label: {
                        Label(type.label, systemImage: type.icon)
                    }
                }
                Divider()
                Button("Delete block", role: .destructive) {
                    blocks.removeAll { $0.id == block.id }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.caption)
                    .foregroundStyle(theme.chatText.opacity(0.45))
            }
            .menuStyle(.borderlessButton)
            .frame(width: 20)
        }
    }

    private func slashPalette(for id: UUID) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Turn into").font(.caption2).foregroundStyle(theme.chatText.opacity(0.5))
            ForEach(MaestroDBNoteBlockType.allCases.prefix(8), id: \.self) { type in
                Button {
                    turnInto(id, type: type)
                } label: {
                    Label(type.label, systemImage: type.icon).font(.caption)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .background(theme.secondaryBackground, in: RoundedRectangle(cornerRadius: 8))
    }

    private func mentionPalette(for id: UUID) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Mention an agent").font(.caption2).foregroundStyle(theme.chatText.opacity(0.5))
            ForEach(Self.mentionableAgents, id: \.self) { name in
                Button {
                    insertMention(name, in: id)
                } label: {
                    Label(name, systemImage: "at").font(.caption)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .background(theme.secondaryBackground, in: RoundedRectangle(cornerRadius: 8))
    }

    private func insertMention(_ name: String, in id: UUID) {
        guard let index = blocks.firstIndex(where: { $0.id == id }) else { return }
        var text = blocks[index].text
        if text.hasSuffix("@") { text.removeLast() }
        blocks[index].text = text + "@\(name) "
        mentionBlockID = nil
    }

    private func textBinding(for id: UUID) -> Binding<String> {
        Binding(
            get: { blocks.first { $0.id == id }?.text ?? "" },
            set: { newValue in
                guard let index = blocks.firstIndex(where: { $0.id == id }) else { return }
                blocks[index].text = newValue
                if newValue.hasSuffix("/") {
                    slashBlockID = id
                    mentionBlockID = nil
                } else if newValue.hasSuffix("@") {
                    mentionBlockID = id
                    slashBlockID = nil
                }
            })
    }

    private func turnInto(_ id: UUID, type: MaestroDBNoteBlockType) {
        guard let index = blocks.firstIndex(where: { $0.id == id }) else { return }
        blocks[index].type = type
        if blocks[index].text.hasSuffix("/") { blocks[index].text.removeLast() }
        slashBlockID = nil
    }

    private func toggleTodo(_ id: UUID) {
        guard let index = blocks.firstIndex(where: { $0.id == id }) else { return }
        blocks[index].checked.toggle()
    }

    private func font(for type: MaestroDBNoteBlockType) -> Font {
        switch type {
        case .heading1: return .title2.weight(.semibold)
        case .heading2: return .title3.weight(.semibold)
        case .heading3: return .headline
        case .code: return .system(.body, design: .monospaced)
        default: return .body
        }
    }
}

private struct BlockDropDelegate: DropDelegate {
    let targetID: UUID
    @Binding var draggedID: UUID?
    @Binding var blocks: [MaestroDBNoteBlock]

    func performDrop(info: DropInfo) -> Bool {
        guard let source = draggedID, source != targetID,
              let from = blocks.firstIndex(where: { $0.id == source }),
              let to = blocks.firstIndex(where: { $0.id == targetID }) else { return false }
        let moved = blocks.remove(at: from)
        blocks.insert(moved, at: to)
        draggedID = nil
        return true
    }
}

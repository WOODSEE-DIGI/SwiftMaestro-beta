import SwiftUI

// MARK: - MaestroDB Add Field Sheet
//
// Name + type picker (+ select options editor, + relation target picker) for
// new fields.

struct MaestroDBAddFieldSheet: View {
    /// Tables offered as relation link targets (the current base's tables;
    /// self-linking is allowed).
    let tables: [DBTable]
    let currentFields: [DBField]
    let onAdd: (String, DBFieldType, [String], [String: String]) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeStore.self) private var theme
    @State private var name = ""
    @State private var type: DBFieldType = .text
    @State private var optionsText = ""
    @State private var linkTableID: String?

    // Rollup config
    @State private var rollupTableID: String?
    @State private var rollupRelationFieldID: String?
    @State private var rollupAggregation = "count"
    @State private var rollupValueFieldID: String?

    // Formula config
    @State private var formulaLHS: String?
    @State private var formulaOp = "+"
    @State private var formulaRHS: String?

    private var rollupFields: [DBField] {
        guard let rollupTableID else { return [] }
        return (try? MaestroDBDatabase.shared.fields(tableID: rollupTableID)) ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("New Field")
                .font(.headline)

            TextField("Field name", text: $name)
                .textFieldStyle(.roundedBorder)

            Picker("Type", selection: $type) {
                ForEach(DBFieldType.uiSupported) { fieldType in
                    Label(fieldType.displayName, systemImage: fieldType.icon).tag(fieldType)
                }
            }
            .pickerStyle(.menu)

            if type == .select || type == .multiSelect {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Options (one per line)")
                        .font(.caption)
                        .foregroundStyle(theme.chatText.opacity(0.6))
                    TextEditor(text: $optionsText)
                        .font(.callout)
                        .frame(height: 90)
                        .border(.quaternary)
                }
            }

            if type == .relation {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Link to table")
                        .font(.caption)
                        .foregroundStyle(theme.chatText.opacity(0.6))
                    Picker("Link to table", selection: $linkTableID) {
                        Text("Choose…").tag(String?.none)
                        ForEach(tables) { table in
                            Label(table.name, systemImage: "tablecells").tag(String?.some(table.id))
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                }
            }

            if type == .rollup {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Count linked records from another table").font(.caption)
                        .foregroundStyle(theme.chatText.opacity(0.6))
                    Picker("Source table", selection: $rollupTableID) {
                        Text("Choose…").tag(String?.none)
                        ForEach(tables) { Text($0.name).tag(String?.some($0.id)) }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    Picker("Relation field", selection: $rollupRelationFieldID) {
                        Text("Choose…").tag(String?.none)
                        ForEach(rollupFields.filter { $0.type == .relation }) {
                            Text($0.name).tag(String?.some($0.id))
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    Picker("Aggregation", selection: $rollupAggregation) {
                        Text("Count").tag("count")
                        Text("Sum").tag("sum")
                        Text("Latest date").tag("latest")
                        Text("Earliest date").tag("earliest")
                    }
                    .pickerStyle(.segmented)
                    if rollupAggregation != "count" {
                        Picker("Value field", selection: $rollupValueFieldID) {
                            Text("Choose…").tag(String?.none)
                            ForEach(rollupFields.filter {
                                rollupAggregation == "sum" ? $0.type == .number : $0.type == .date
                            }) { Text($0.name).tag(String?.some($0.id)) }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                    }
                }
            }

            if type == .formula {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Simple arithmetic between two number fields").font(.caption)
                        .foregroundStyle(theme.chatText.opacity(0.6))
                    HStack {
                        Picker("First", selection: $formulaLHS) {
                            Text("Choose…").tag(String?.none)
                            ForEach(currentFields.filter { $0.type == .number }) {
                                Text($0.name).tag(String?.some($0.id))
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        Picker("Operator", selection: $formulaOp) {
                            ForEach(["+", "-", "*", "/"], id: \.self) { Text($0).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 160)
                        Picker("Second", selection: $formulaRHS) {
                            Text("Choose…").tag(String?.none)
                            ForEach(currentFields.filter { $0.type == .number }) {
                                Text($0.name).tag(String?.some($0.id))
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                    }
                }
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                Button("Add Field") {
                    let options = optionsText
                        .components(separatedBy: .newlines)
                        .map { $0.trimmingCharacters(in: .whitespaces) }
                        .filter { !$0.isEmpty }
                    var config: [String: String] = [:]
                    if type == .relation, let linkTableID {
                        config["table"] = linkTableID
                    }
                    if type == .rollup {
                        if let rollupTableID { config["table"] = rollupTableID }
                        if let rollupRelationFieldID {
                            config["relationField"] = rollupRelationFieldID
                        }
                        config["aggregation"] = rollupAggregation
                        if rollupAggregation != "count", let rollupValueFieldID {
                            config["valueField"] = rollupValueFieldID
                        }
                    }
                    if type == .formula {
                        if let formulaLHS { config["lhs"] = formulaLHS }
                        config["op"] = formulaOp
                        if let formulaRHS { config["rhs"] = formulaRHS }
                    }
                    onAdd(name.trimmingCharacters(in: .whitespaces), type, options, config)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(
                    name.trimmingCharacters(in: .whitespaces).isEmpty
                        || (type == .relation && linkTableID == nil)
                        || (type == .rollup
                            && (rollupTableID == nil || rollupRelationFieldID == nil))
                        || (type == .formula
                            && (formulaLHS == nil || formulaRHS == nil)))
            }
        }
        .padding(20)
        .frame(width: 340)
    }
}

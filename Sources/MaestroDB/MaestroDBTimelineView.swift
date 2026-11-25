import SwiftUI

// MARK: - Timeline View
//
// A lightweight Gantt over two Date fields. Each row is a track; bars show the
// span between Start and End (or a single marker for one date).

struct MaestroDBTimelineView: View {
    @Bindable var viewModel: MaestroDBViewModel
    @Environment(ThemeStore.self) private var theme

    private let trackWidth: CGFloat = 1100
    private let labelWidth: CGFloat = 190
    private let calendar = Calendar.current

    private var dateFields: [DBField] {
        viewModel.fields.filter { $0.type == .date }
    }

    private var startField: DBField? {
        dateFields.first { $0.id == viewModel.activeView?.timelineStartFieldID }
            ?? dateFields.first
    }

    private var endField: DBField? {
        dateFields.first { $0.id == viewModel.activeView?.timelineEndFieldID }
            ?? (dateFields.count > 1 ? dateFields[1] : nil)
    }

    private var bounds: (start: Date, end: Date) {
        var dates: [Date] = []
        for row in viewModel.rows {
            if let field = startField, let date = row.date(for: field.id) { dates.append(date) }
            if let field = endField, let date = row.date(for: field.id) { dates.append(date) }
        }
        let now = Date()
        let start = dates.min() ?? now.addingTimeInterval(-7 * 86_400)
        let end = dates.max() ?? now.addingTimeInterval(30 * 86_400)
        let safeEnd = max(end, start.addingTimeInterval(86_400))
        return (calendar.startOfDay(for: start), safeEnd)
    }

    private var totalInterval: TimeInterval {
        max(bounds.end.timeIntervalSince(bounds.start), 1)
    }

    private func fraction(_ date: Date) -> CGFloat {
        CGFloat(max(0, min(1, date.timeIntervalSince(bounds.start) / totalInterval)))
    }

    private func ticks() -> [(CGFloat, String)] {
        guard let first = calendar.date(
            from: DateComponents(
                year: calendar.component(.year, from: bounds.start),
                month: calendar.component(.month, from: bounds.start), day: 1))
        else { return [] }
        var result: [(CGFloat, String)] = []
        var date = first
        while date < bounds.end {
            if date >= bounds.start {
                result.append((fraction(date), date.formatted(.dateTime.month(.abbreviated).year(.twoDigits))))
            }
            guard let next = calendar.date(byAdding: .month, value: 1, to: date) else { break }
            date = next
        }
        return result
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if startField == nil {
                ContentUnavailableView(
                    "No Date Field",
                    systemImage: "calendar.day.timeline.left",
                    description: Text("Add a Date field to use the Timeline view.")
                )
            } else {
                ScrollView([.horizontal, .vertical]) {
                    VStack(alignment: .leading, spacing: 0) {
                        ruler
                        ForEach(viewModel.rows) { row in track(row) }
                        if viewModel.rows.isEmpty {
                            Text("No rows match this view")
                                .font(.caption)
                                .foregroundStyle(theme.chatText.opacity(0.6))
                                .padding()
                        }
                    }
                    .frame(width: labelWidth + trackWidth, alignment: .leading)
                }
            }
        }
        .background(theme.chatBackground)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("Timeline").font(.headline)
            Spacer()
            if !dateFields.isEmpty {
                Picker("Start", selection: Binding(
                    get: { startField?.id ?? "" },
                    set: { newID in
                        guard var view = viewModel.activeView else { return }
                        view.timelineStartFieldID = newID
                        MaestroDBViewStore.shared.updateView(
                            view, for: viewModel.selectedTableID ?? "")
                        viewModel.applySavedView(view)
                    }
                )) {
                    ForEach(dateFields) { Text($0.name).tag($0.id) }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: 130)
                Picker("End", selection: Binding(
                    get: { endField?.id ?? "" },
                    set: { newID in
                        guard var view = viewModel.activeView else { return }
                        view.timelineEndFieldID = newID
                        MaestroDBViewStore.shared.updateView(
                            view, for: viewModel.selectedTableID ?? "")
                        viewModel.applySavedView(view)
                    }
                )) {
                    Text("None").tag("")
                    ForEach(dateFields) { Text($0.name).tag($0.id) }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: 130)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(theme.secondaryBackground)
    }

    private var ruler: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: labelWidth)
            ZStack(alignment: .leading) {
                ForEach(ticks(), id: \.0) { position, label in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(label).font(.caption2).foregroundStyle(theme.chatText.opacity(0.6))
                        Rectangle().fill(theme.chatText.opacity(0.12)).frame(width: 1, height: 28)
                    }
                    .offset(x: position * trackWidth)
                }
            }
            .frame(width: trackWidth, height: 32, alignment: .leading)
        }
    }

    private func track(_ row: DBRow) -> some View {
        let summary = MaestroDBProfileBuilder.summary(for: row, fields: viewModel.fields)
        let start = startField.flatMap { row.date(for: $0.id) }
        let end = endField.flatMap { row.date(for: $0.id) } ?? start
        let leading = start.map(fraction) ?? 0
        let trailing = end.map(fraction) ?? leading
        let width = max(CGFloat(14), (trailing - leading) * trackWidth)

        return HStack(spacing: 0) {
            Button {
                viewModel.editingRowID = row.id
            } label: {
                Text(summary.title.isEmpty ? "Untitled" : summary.title)
                    .font(.caption)
                    .lineLimit(1)
                    .frame(width: labelWidth - 12, alignment: .leading)
            }
            .buttonStyle(.plain)
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(theme.chatText.opacity(0.08))
                    .frame(width: trackWidth, height: 28)
                if start != nil {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(theme.accent.opacity(0.65))
                        .frame(width: width, height: 20)
                        .offset(x: leading * trackWidth)
                }
            }
            .frame(width: trackWidth, height: 28)
            .contentShape(Rectangle())
            .onTapGesture { viewModel.editingRowID = row.id }
        }
        .frame(height: 34)
    }
}

import SwiftUI

// MARK: - Calendar View
//
// Month grid over a chosen date field. Rows whose date falls on a day appear
// as chips; clicking one opens the editable record side panel.

struct MaestroDBCalendarView: View {
    @Bindable var viewModel: MaestroDBViewModel
    @Environment(ThemeStore.self) private var theme
    @State private var monthAnchor = Date()

    private let calendar = Calendar.current
    private let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    private var dateFields: [DBField] {
        viewModel.fields.filter { $0.type == .date }
    }

    private var selectedField: DBField? {
        dateFields.first { $0.id == viewModel.activeView?.dateFieldID } ?? dateFields.first
    }

    private var monthTitle: String {
        monthAnchor.formatted(.dateTime.month(.wide).year())
    }

    private var days: [Date] {
        guard let start = calendar.date(
            from: DateComponents(
                year: calendar.component(.year, from: monthAnchor),
                month: calendar.component(.month, from: monthAnchor), day: 1))
        else { return [] }
        let weekday = calendar.component(.weekday, from: start) - 1
        let beginning = calendar.date(byAdding: .day, value: -weekday, to: start) ?? start
        return (0..<42).compactMap { calendar.date(byAdding: .day, value: $0, to: beginning) }
    }

    private func rows(for day: Date) -> [DBRow] {
        guard let field = selectedField else { return [] }
        return viewModel.rows.filter { row in
            guard let date = row.date(for: field.id) else { return false }
            return calendar.isDate(date, inSameDayAs: day)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if selectedField == nil {
                ContentUnavailableView(
                    "No Date Field",
                    systemImage: "calendar.badge.exclamationmark",
                    description: Text("Add a Date field to use the Calendar view.")
                )
            } else {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 7),
                    spacing: 1
                ) {
                    ForEach(weekdays, id: \.self) { day in
                        Text(day)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(theme.chatText.opacity(0.55))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                    }
                    ForEach(days, id: \.self) { day in
                        dayCell(day)
                    }
                }
                .padding(1)
                .background(theme.chatText.opacity(0.12))
            }
        }
        .background(theme.chatBackground)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text(monthTitle).font(.headline)
            Button {
                shiftMonth(-1)
            } label: {
                Image(systemName: "chevron.left")
            }
            .buttonStyle(.borderless)
            Button {
                shiftMonth(1)
            } label: {
                Image(systemName: "chevron.right")
            }
            .buttonStyle(.borderless)
            Button("Today") { monthAnchor = Date() }
                .buttonStyle(.borderless)

            Spacer()

            if !dateFields.isEmpty {
                Picker("Date field", selection: Binding(
                    get: { selectedField?.id ?? "" },
                    set: { fieldID in
                        guard var view = viewModel.activeView else { return }
                        view.dateFieldID = fieldID
                        MaestroDBViewStore.shared.updateView(
                            view, for: viewModel.selectedTableID ?? "")
                        viewModel.applySavedView(view)
                    }
                )) {
                    ForEach(dateFields) { Text($0.name).tag($0.id) }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: 180)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(theme.secondaryBackground)
    }

    private func shiftMonth(_ amount: Int) {
        guard let date = calendar.date(
            byAdding: .month, value: amount, to: monthAnchor) else { return }
        monthAnchor = date
    }

    private func dayCell(_ day: Date) -> some View {
        let items = rows(for: day)
        let inMonth = calendar.isDate(day, equalTo: monthAnchor, toGranularity: .month)
        let isToday = calendar.isDateInToday(day)
        return VStack(alignment: .leading, spacing: 3) {
            Text("\(calendar.component(.day, from: day))")
                .font(.caption2.weight(isToday ? .bold : .regular))
                .foregroundStyle(isToday ? theme.accent : theme.chatText.opacity(inMonth ? 0.8 : 0.3))
            ForEach(items.prefix(3)) { row in
                let summary = MaestroDBProfileBuilder.summary(
                    for: row, fields: viewModel.fields)
                Button {
                    viewModel.editingRowID = row.id
                } label: {
                    Text(summary.title.isEmpty ? "Untitled" : summary.title)
                        .font(.caption2)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(theme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 3))
                }
                .buttonStyle(.plain)
            }
            if items.count > 3 {
                Text("+\(items.count - 3) more")
                    .font(.caption2)
                    .foregroundStyle(theme.chatText.opacity(0.5))
            }
            Spacer(minLength: 0)
        }
        .padding(5)
        .frame(minHeight: 92, alignment: .topLeading)
        .background(theme.chatBackground.opacity(inMonth ? 1 : 0.6))
    }
}

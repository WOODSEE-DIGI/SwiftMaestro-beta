import SwiftUI

// MARK: - Chart View
//
// A simple bar chart over the current view's rows: count records by a select
// option, or sum a number field per option. No external charting dependency.

struct MaestroDBChartView: View {
    @Bindable var viewModel: MaestroDBViewModel
    @Environment(ThemeStore.self) private var theme

    private var categoryFields: [DBField] {
        viewModel.fields.filter { $0.type == .select || $0.type == .multiSelect }
    }

    private var numberFields: [DBField] {
        viewModel.fields.filter { $0.type == .number }
    }

    private var categoryField: DBField? {
        categoryFields.first { $0.id == viewModel.activeView?.chartFieldID }
            ?? categoryFields.first
    }

    private var numberField: DBField? { numberFields.first }

    private var chartKind: MaestroDBChartKind {
        viewModel.activeView?.chartKind ?? .countBySelect
    }

    private var data: [(label: String, value: Double)] {
        guard let field = categoryField else { return [] }
        var buckets: [String: Double] = [:]
        var order: [String] = []
        for row in viewModel.rows {
            let values = field.type == .multiSelect
                ? row.multiValues(for: field.id)
                : [row.value(for: field.id)].filter { !$0.isEmpty }
            let amount = chartKind.isSum
                ? (numberField.flatMap { row.number(for: $0.id) } ?? 0)
                : 1
            for value in values where !value.isEmpty {
                if buckets[value] == nil { order.append(value) }
                buckets[value, default: 0] += amount
            }
        }
        return order.map { ($0, buckets[$0] ?? 0) }
            .sorted { $0.value > $1.value }
    }

    private var maxValue: Double {
        max(data.map(\.value).max() ?? 0, 1)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if chartKind.isLine && dateField == nil {
                ContentUnavailableView(
                    "No Date Field",
                    systemImage: "chart.xyaxis.line",
                    description: Text("Add a Date field to use the line chart.")
                )
            } else if !chartKind.isLine && categoryField == nil {
                ContentUnavailableView(
                    "No Select Field",
                    systemImage: "chart.bar",
                    description: Text("Add a Single select or Multi select field to use the Chart view.")
                )
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(chartKind.isLine
                             ? (dateField?.name ?? "")
                             : (categoryField?.name ?? ""))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.chatText.opacity(0.6))
                        if chartKind.isDonut {
                            donutChart
                        } else if chartKind.isLine {
                            lineChart
                        } else {
                            ForEach(data, id: \.label) { item in
                                bar(item)
                            }
                        }
                        if data.isEmpty {
                            Text("No values to chart")
                                .font(.caption)
                                .foregroundStyle(theme.chatText.opacity(0.6))
                        }
                    }
                    .padding(18)
                    .frame(maxWidth: 900, alignment: .leading)
                }
            }
        }
        .background(theme.chatBackground)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("Chart").font(.headline)
            Picker("Type", selection: Binding(
                get: { chartKind },
                set: { newKind in
                    guard var view = viewModel.activeView else { return }
                    view.chartKind = newKind
                    MaestroDBViewStore.shared.updateView(
                        view, for: viewModel.selectedTableID ?? "")
                    viewModel.applySavedView(view)
                }
            )) {
                ForEach(MaestroDBChartKind.allCases, id: \.self) { kind in
                    Text(kind.label).tag(kind)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(maxWidth: 160)

            Spacer()

            if chartKind.isLine {
                Picker("Date", selection: Binding(
                    get: { dateField?.id ?? "" },
                    set: { newID in
                        guard var view = viewModel.activeView else { return }
                        view.dateFieldID = newID
                        MaestroDBViewStore.shared.updateView(
                            view, for: viewModel.selectedTableID ?? "")
                        viewModel.applySavedView(view)
                    }
                )) {
                    ForEach(viewModel.fields.filter { $0.type == .date }) {
                        Text($0.name).tag($0.id)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: 150)
            } else {
                Picker("Group by", selection: Binding(
                    get: { categoryField?.id ?? "" },
                    set: { newID in
                        guard var view = viewModel.activeView else { return }
                        view.chartFieldID = newID
                        MaestroDBViewStore.shared.updateView(
                            view, for: viewModel.selectedTableID ?? "")
                        viewModel.applySavedView(view)
                    }
                )) {
                    ForEach(categoryFields) { Text($0.name).tag($0.id) }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: 160)
            }

            if chartKind.isSum, let numberField {
                Text("Sum of \(numberField.name)")
                    .font(.caption)
                    .foregroundStyle(theme.chatText.opacity(0.6))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(theme.secondaryBackground)
    }

    private var donutChart: some View {
        let total = max(data.reduce(0) { $0 + $1.value }, 1)
        return VStack(alignment: .leading, spacing: 16) {
            ZStack {
                ForEach(Array(data.enumerated()), id: \.offset) { index, item in
                    let start = data.prefix(index).reduce(0) { $0 + $1.value }
                    let end = start + item.value
                    Circle()
                        .trim(from: CGFloat(start / total), to: CGFloat(end / total))
                        .stroke(Self.palette[index % Self.palette.count],
                                style: StrokeStyle(lineWidth: 30, lineCap: .butt))
                        .rotationEffect(.degrees(-90))
                }
            }
            .frame(width: 210, height: 210)

            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(data.enumerated()), id: \.offset) { index, item in
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Self.palette[index % Self.palette.count])
                            .frame(width: 9, height: 9)
                        Text(item.label).font(.caption)
                        Spacer()
                        Text(item.value == item.value.rounded()
                             ? String(Int(item.value)) : String(format: "%.1f", item.value))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(theme.chatText.opacity(0.7))
                    }
                }
            }
            .frame(maxWidth: 320)
        }
    }

    private static let palette: [Color] = [
        .blue, .orange, .purple, .teal, .pink, .green, .indigo, .red
    ]

    private var dateField: DBField? {
        viewModel.fields.first { $0.type == .date && $0.id == viewModel.activeView?.dateFieldID }
            ?? viewModel.fields.first { $0.type == .date }
    }

    private var lineData: [(date: Date, value: Double)] {
        guard let field = dateField else { return [] }
        var buckets: [Date: Double] = [:]
        for row in viewModel.rows {
            guard let date = row.date(for: field.id) else { continue }
            let day = Calendar.current.startOfDay(for: date)
            let amount = chartKind.isSum
                ? (numberField.flatMap { row.number(for: $0.id) } ?? 0)
                : 1
            buckets[day, default: 0] += amount
        }
        return buckets.sorted { $0.key < $1.key }
            .map { (date: $0.key, value: $0.value) }
    }

    private var lineChart: some View {
        let points = lineData
        let peak = max(points.map(\.value).max() ?? 0, 1)
        return Group {
            if points.isEmpty {
                Text("No dated rows to chart")
                    .font(.caption)
                    .foregroundStyle(theme.chatText.opacity(0.6))
            } else {
                GeometryReader { geometry in
                    let width = geometry.size.width
                    let height = geometry.size.height
                    ZStack(alignment: .bottomLeading) {
                        Path { path in
                            for (index, point) in points.enumerated() {
                                let x = points.count == 1
                                    ? width / 2
                                    : CGFloat(index) / CGFloat(points.count - 1) * width
                                let y = height - CGFloat(point.value / peak) * (height - 20)
                                if index == 0 { path.move(to: CGPoint(x: x, y: y)) }
                                else { path.addLine(to: CGPoint(x: x, y: y)) }
                            }
                        }
                        .stroke(theme.accent, lineWidth: 2)
                        ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                            let x = points.count == 1
                                ? width / 2
                                : CGFloat(index) / CGFloat(points.count - 1) * width
                            let y = height - CGFloat(point.value / peak) * (height - 20)
                            Circle()
                                .fill(theme.accent)
                                .frame(width: 6, height: 6)
                                .offset(x: x - 3, y: y - 3)
                        }
                    }
                }
                .frame(height: 240)
                HStack {
                    if let first = points.first {
                        Text(first.date.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption2)
                    }
                    Spacer()
                    Text("max \(String(format: "%.0f", peak))")
                        .font(.caption2)
                    Spacer()
                    if let last = points.last {
                        Text(last.date.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption2)
                    }
                }
                .foregroundStyle(theme.chatText.opacity(0.6))
            }
        }
    }

    private func bar(_ item: (label: String, value: Double)) -> some View {
        let formatted = item.value == item.value.rounded()
            ? String(Int(item.value)) : String(format: "%.1f", item.value)
        return HStack(spacing: 10) {
            Text(item.label)
                .font(.caption)
                .frame(width: 150, alignment: .leading)
                .lineLimit(1)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(theme.secondaryBackground.opacity(0.7))
                    RoundedRectangle(cornerRadius: 4)
                        .fill(theme.accent.opacity(0.75))
                        .frame(width: max(2, geometry.size.width * CGFloat(item.value / maxValue)))
                }
            }
            .frame(height: 22)
            Text(formatted)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(theme.chatText.opacity(0.7))
                .frame(width: 50, alignment: .trailing)
        }
    }
}

import Charts
import FanCurveCore
import SwiftUI

struct ContentView: View {
    @Bindable var model: FanModel

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                Headline(
                    isOn: $model.isOn, isOnBattery: model.isOnBattery, needsApproval: model.needsApproval,
                    hasProblem: model.error != nil)
                if model.needsApproval {
                    Notice(text: "Allow Fan Curve in Login Items to use your curve.", openLoginItems: model.openLoginItems)
                } else if let error = model.error {
                    Notice(text: error, openLoginItems: model.isHelperSilent ? { model.openLoginItems() } : nil)
                }
            }
            Readings(hottest: model.hottest, fans: model.fans)
            CurveEditor(
                curves: $model.curves, hasBattery: model.hasBattery, isOnBattery: model.isOnBattery,
                isRunning: model.isOn && !model.needsApproval && model.error == nil, temperature: model.hottest?.temperature)
            SensorList(readings: model.readings, hottest: model.hottest?.id)
        }
        .padding([.horizontal, .bottom], 28).padding(.top, 8)
        .frame(minWidth: 600)
        .background(Style.canvas.ignoresSafeArea())
        .tint(Style.tint)
    }
}

/// Who runs the fans.
private struct Headline: View {
    @Binding var isOn: Bool
    let isOnBattery: Bool
    let needsApproval: Bool
    let hasProblem: Bool

    private var title: LocalizedStringKey {
        if needsApproval || (!isOn && !hasProblem) { return "macOS runs the fans" }
        if hasProblem { return "Fan Curve has a problem" }
        return isOnBattery ? "Your battery curve runs the fans" : "Your curve runs the fans"
    }

    var body: some View {
        HStack {
            Text(title).font(Style.figure).lineLimit(1).accessibilityAddTraits(.isHeader)
            Spacer()
            Picker("Fan control", selection: $isOn) {
                Text("macOS").tag(false)
                Text("My Curve").tag(true)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize().tint(Style.fill)
        }
    }
}

/// What stands in the way, with the way out where there is one.
private struct Notice: View {
    let text: String
    let openLoginItems: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Label(text, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(Style.error)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            if let openLoginItems { Button("Open Login Items", action: openLoginItems) }
        }
    }
}

private struct Readings: View {
    let hottest: Reading?
    let fans: [Fan]

    var body: some View {
        // Fixed fan columns hold still while the hottest core's name changes.
        HStack(spacing: 16) {
            Figure(
                title: hottest.map { "Hottest: \($0.name)" } ?? "Hottest",
                value: hottest.map { "\(Int($0.temperature.rounded()))" } ?? "–", unit: "°C")
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(fans) { fan in
                Figure(title: "Fan \(fan.id + 1)", value: fan.rpm.formatted(), unit: "RPM")
                    .frame(width: 120, alignment: .leading)
            }
        }
    }
}

private struct Figure: View {
    let title: String
    let value: String
    let unit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).foregroundStyle(Style.muted)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(Style.figure).monospacedDigit()
                Text(unit).foregroundStyle(Style.muted)
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

private struct CurveEditor: View {
    @Binding var curves: FanCurves
    let hasBattery: Bool
    let isOnBattery: Bool
    let isRunning: Bool
    let temperature: Double?
    /// The curve picked to edit; until then, the one for the current power source.
    @State private var picked: Bool?
    @State private var lastSelected = 0

    private var showsBattery: Bool { picked ?? isOnBattery }
    private var isCurrent: Bool { showsBattery == isOnBattery }
    private var curve: FanCurve { curves[onBattery: showsBattery] }
    private var standard: FanCurve { FanCurves.standard[onBattery: showsBattery] }
    /// The two curves, and a reset one, can have fewer points than the last selection.
    private var selected: Int { min(lastSelected, curve.points.count - 1) }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                if hasBattery {
                    Picker("Curve to edit", selection: Binding(get: { showsBattery }, set: { picked = $0 })) {
                        Text("Power Adapter").tag(false)
                        Text("Battery").tag(true)
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize().tint(Style.fill)
                }
                Spacer()
                Button("Reset Curve") { curves[onBattery: showsBattery] = standard }
                    .buttonStyle(.borderless)
                    .opacity(curve == standard ? 0 : 1)
                    .disabled(curve == standard)
                    .accessibilityHidden(curve == standard)
            }
            CurveChart(
                curve: $curves[onBattery: showsBattery], selected: Binding(get: { selected }, set: { lastSelected = $0 }),
                temperature: isCurrent ? temperature : nil, isRunning: isRunning && isCurrent)
                .frame(minHeight: 220, maxHeight: .infinity)
            PointControls(curve: $curves[onBattery: showsBattery], selected: Binding(get: { selected }, set: { lastSelected = $0 }))
        }
        .card(padding: 20)
    }
}

private struct CurveChart: View {
    @Binding var curve: FanCurve
    @Binding var selected: Int
    let temperature: Double?
    let isRunning: Bool
    @State private var isDragging = false
    @State private var hovered: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Grey while this curve is not the one running the fans.
    private var color: Color { isRunning ? Style.tintGraphic : Style.idle }

    /// The curve as it runs: flat past both ends, then full speed.
    private var line: [(temperature: Int, speed: Int)] {
        let points = curve.points
        let end = FanCurve.fullSpeedTemperature
        return [(30, points[0].speed)] + points.map { ($0.temperature, $0.speed) }
            + [(end, points[points.count - 1].speed), (end, 100), (100, 100)]
    }

    var body: some View {
        Chart {
            ForEach(Array(line.enumerated()), id: \.offset) { _, point in
                AreaMark(x: .value("Temperature", point.temperature), y: .value("Fan speed", point.speed), stacking: .unstacked)
                    .foregroundStyle(.linearGradient(
                        colors: [color.opacity(0.28), color.opacity(0.03)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Temperature", point.temperature), y: .value("Fan speed", point.speed))
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            .accessibilityHidden(true)
            if let temperature {
                RuleMark(x: .value("Now", min(max(temperature, 30), 100)))
                    .foregroundStyle(Style.muted)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    .annotation(position: .top, spacing: 2, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        Text("Now").font(.caption).foregroundStyle(Style.muted)
                    }
            }
            ForEach(Array(curve.points.enumerated()), id: \.offset) { index, point in
                PointMark(x: .value("Temperature", point.temperature), y: .value("Fan speed", point.speed))
                    .symbol { Handle(color: color, isSelected: index == selected, isHovered: index == hovered) }
                    .annotation(position: .topLeading, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        if isDragging, index == selected {
                            Text("\(point.temperature)° \(point.speed)%").fontWeight(.semibold).monospacedDigit()
                        }
                    }
            }
        }
        .chartXScale(domain: 30...100, range: .plotDimension(padding: 8))
        .chartYScale(domain: 0...100, range: .plotDimension(padding: 10))
        .chartXAxis { axis(values: Array(stride(from: 40, through: 90, by: 10)), unit: "°", anchor: .top) }
        .chartYAxis { axis(values: [0, 25, 50, 75, 100], unit: "%", anchor: .leading) }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .gesture(drag(proxy, geometry))
                    .onContinuousHover { phase in
                        guard case .active(let location) = phase, let frame = proxy.plotFrame else { return hovered = nil }
                        let origin = geometry[frame].origin
                        hovered = nearestPoint(to: CGPoint(x: location.x - origin.x, y: location.y - origin.y), proxy)
                    }
                    .pointerStyle(isDragging ? .grabActive : hovered != nil ? .grabIdle : nil)
            }
        }
        .animation(isDragging || reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8), value: curve)
    }

    private func axis(values: [Int], unit: String, anchor: UnitPoint) -> some AxisContent {
        AxisMarks(values: values) { value in
            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Color.primary.opacity(0.12))
            AxisValueLabel(anchor: anchor) { Text("\(value.as(Int.self) ?? 0)\(unit)").monospacedDigit().foregroundStyle(Style.muted) }
        }
    }

    private func drag(_ proxy: ChartProxy, _ geometry: GeometryProxy) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard let frame = proxy.plotFrame else { return }
                let origin = geometry[frame].origin
                let x = value.location.x - origin.x, y = value.location.y - origin.y
                let start = CGPoint(x: value.startLocation.x - origin.x, y: value.startLocation.y - origin.y)
                if !isDragging {
                    guard let index = nearestPoint(to: start, proxy) else { return }
                    selected = index
                    isDragging = true
                }
                // A click only selects.
                guard value.translation != .zero,
                      let temperature = proxy.value(atX: x, as: Double.self),
                      let speed = proxy.value(atY: y, as: Double.self) else { return }
                curve.movePoint(selected, temperature: Int(temperature.rounded()), speed: Int(speed.rounded()))
            }
            .onEnded { _ in isDragging = false }
    }

    private func nearestPoint(to location: CGPoint, _ proxy: ChartProxy) -> Int? {
        let distances = curve.points.enumerated().compactMap { index, point -> (Int, CGFloat)? in
            guard let x = proxy.position(forX: point.temperature), let y = proxy.position(forY: point.speed) else { return nil }
            return (index, hypot(x - location.x, y - location.y))
        }
        return distances.filter { $0.1 < 24 }.min { $0.1 < $1.1 }?.0
    }
}

/// A point on the curve; the selected one is filled.
private struct Handle: View {
    let color: Color
    let isSelected: Bool
    let isHovered: Bool

    private var size: CGFloat { isSelected || isHovered ? 17 : 13 }

    var body: some View {
        Circle()
            .fill(isSelected ? color : Style.cardFill)
            .strokeBorder(isSelected ? Style.cardFill : color, lineWidth: 2.5)
            .frame(width: size, height: size)
    }
}

/// Selects a point and sets it exactly.
private struct PointControls: View {
    @Binding var curve: FanCurve
    @Binding var selected: Int

    private var point: FanCurve.Point { curve.points[selected] }

    var body: some View {
        HStack(spacing: 20) {
            Stepper("Point \(selected + 1)") {
                selected = min(selected + 1, curve.points.count - 1)
            } onDecrement: {
                selected = max(selected - 1, 0)
            }
            .accessibilityLabel("Selected point")
            .accessibilityValue("\(selected + 1) of \(curve.points.count)")
            HStack(spacing: 8) {
                Button("Remove Point", systemImage: "minus") { curve.removePoint(selected) }
                    .disabled(!curve.canRemovePoint)
                    .help("Remove this point")
                Button("Add Point", systemImage: "plus") {
                    let index = selected
                    curve.addPoint(after: index)
                    selected = index + 1
                }
                .disabled(curve.pointToAdd(after: selected) == nil)
                .help("Add a point after this one")
            }
            .labelStyle(.iconOnly)
            Spacer()
            Stepper("Temperature \(point.temperature)°") {
                curve.movePoint(selected, temperature: point.temperature + 1, speed: point.speed)
            } onDecrement: {
                curve.movePoint(selected, temperature: point.temperature - 1, speed: point.speed)
            }
            .accessibilityLabel("Temperature")
            .accessibilityValue("\(point.temperature) degrees")
            Stepper("Fan speed \(point.speed)%") {
                curve.movePoint(selected, temperature: point.temperature, speed: point.speed + 5)
            } onDecrement: {
                curve.movePoint(selected, temperature: point.temperature, speed: point.speed - 5)
            }
            .accessibilityLabel("Fan speed")
            .accessibilityValue("\(point.speed) percent")
        }
        .monospacedDigit()
    }
}

private struct SensorList: View {
    let readings: [Reading]
    let hottest: String?
    @AppStorage("showsSensors") private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { isExpanded.toggle() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right").imageScale(.small).foregroundStyle(Style.muted)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    Text("Sensors").fontWeight(.semibold)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            if isExpanded {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 40), GridItem(.flexible())], spacing: 6) {
                    ForEach(readings) { reading in
                        HStack {
                            Text(reading.name)
                            Spacer()
                            Text(reading.isAsleep ? "Off" : "\(Int(reading.temperature.rounded()))°").monospacedDigit()
                        }
                        .fontWeight(reading.id == hottest ? .semibold : .regular)
                        .foregroundStyle(reading.id == hottest ? Color.primary : Style.muted)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }
}

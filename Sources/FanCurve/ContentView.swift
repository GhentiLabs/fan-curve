import Charts
import FanCurveCore
import SwiftUI

struct ContentView: View {
    @Bindable var model: FanModel

    private var title: LocalizedStringKey {
        if model.needsApproval || (!model.isOn && model.error == nil) { return "macOS runs the fans" }
        if model.error != nil { return "Fan Curve has a problem" }
        return model.isOnBattery ? "Your battery curve runs the fans" : "Your curve runs the fans"
    }

    /// The one colour, which warms and cools with the chip. From the average, so it does not flicker.
    private var tint: Color { Thermal.tint(at: model.average ?? Thermal.range.lowerBound) }

    var body: some View {
        VStack(spacing: 16) {
            Hero(hottest: model.hottest, fans: model.fans, title: title, tint: tint)
            if model.needsApproval {
                Notice(text: "Allow Fan Curve in Login Items to use your curve.", openLoginItems: model.openLoginItems)
            } else if let error = model.error {
                Notice(text: error, openLoginItems: model.isHelperSilent ? { model.openLoginItems() } : nil)
            }
            HStack(spacing: 16) {
                CurveEditor(
                    curves: $model.curves, hasBattery: model.hasBattery, isOnBattery: model.isOnBattery,
                    isRunning: model.isOn && !model.needsApproval && model.error == nil,
                    temperature: model.average, tint: tint)
                SensorList(readings: model.readings, hottest: model.hottest?.id, tint: tint)
                    .frame(width: 290)
            }
        }
        .padding([.horizontal, .bottom], 24).padding(.top, 40)
        .overlay(alignment: .topTrailing) {
            // Until the helper is approved macOS still runs the fans; choosing My Curve again reopens Login Items.
            Segments(
                label: "Fan control", selection: Binding(get: { model.isOn && !model.needsApproval }, set: { model.isOn = $0 }),
                options: [(false, "macOS"), (true, "My Curve")])
                .padding(.trailing, 24).padding(.top, 6)
        }
        // Up into the hidden title bar, so the switch shares a row with the window buttons.
        .ignoresSafeArea(edges: .top)
        // No taller than the layout holds together, whatever size an earlier version left the window.
        .frame(minWidth: 860, maxWidth: 1100, maxHeight: 732)
        .background(Style.canvas.ignoresSafeArea())
        .animation(.easeInOut(duration: 0.6), value: tint)
    }
}

/// The hottest chip temperature, with a fan gauge on either side.
private struct Hero: View {
    let hottest: Reading?
    let fans: [Fan]
    let title: LocalizedStringKey
    let tint: Color

    var body: some View {
        HStack(spacing: 56) {
            gauges(startingAt: 0)
            VStack(spacing: 0) {
                // Which sensor is hottest changes every few seconds; the list below shows it.
                Text(hottest == nil ? "No reading" : "Hottest sensor").font(.title3.weight(.medium)).foregroundStyle(Style.secondary)
                // Nudged right so the digits, not the degree sign, sit on the centre line.
                Text(hottest.map { "\(Int($0.temperature.rounded()))°" } ?? "–")
                    .font(.system(size: 84, weight: .semibold, design: .rounded)).monospacedDigit()
                    .padding(.leading, hottest == nil ? 0 : 36)
                    .contentTransition(.numericText())
                    .animation(.default, value: hottest?.temperature.rounded())
                Text(title).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            gauges(startingAt: 1)
        }
    }

    /// Every other fan, so two fans flank the temperature.
    private func gauges(startingAt first: Int) -> some View {
        HStack(spacing: 16) {
            ForEach(fans.filter { $0.id % 2 == first }) { FanGauge(fan: $0, tint: tint) }
        }
    }
}

/// A fan's speed as a share of its range.
private struct FanGauge: View {
    let fan: Fan
    let tint: Color

    private var share: Double {
        fan.max > fan.min ? min(max(Double(fan.rpm - fan.min) / Double(fan.max - fan.min), 0), 1) : 0
    }

    var body: some View {
        ZStack {
            arc(1).stroke(Style.track, style: StrokeStyle(lineWidth: 8, lineCap: .round))
            arc(share).stroke(tint, style: StrokeStyle(lineWidth: 8, lineCap: .round))
            VStack(spacing: 0) {
                Text(fan.rpm.formatted()).font(Style.figure).monospacedDigit().contentTransition(.numericText())
                Text("RPM").font(.caption).foregroundStyle(Style.secondary)
            }
        }
        .padding(4)
        .frame(width: 124, height: 124)
        // The name sits in the gap at the bottom of the arc.
        .overlay(alignment: .bottom) { Text("Fan \(fan.id + 1)").font(.callout.weight(.medium)) }
        .animation(.smooth, value: fan)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fan \(fan.id + 1)")
        .accessibilityValue("\(fan.rpm) RPM, \(Int((share * 100).rounded())) percent of its range")
    }

    /// Three quarters of a circle, open at the bottom.
    private func arc(_ share: Double) -> some Shape {
        Circle().trim(from: 0, to: 0.75 * share).rotation(.degrees(135))
    }
}

/// What stands in the way, with the way out where there is one.
private struct Notice: View {
    let text: String
    let openLoginItems: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Style.warning)
                .frame(width: 36, height: 36)
                .background(Style.warning.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .accessibilityHidden(true)
            Text(text).fontWeight(.medium).fixedSize(horizontal: false, vertical: true)
            Spacer()
            if let openLoginItems {
                Button("Open Login Items", action: openLoginItems).buttonStyle(Pill(isProminent: true))
            }
        }
        .card()
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A choice between a few options, one always selected.
private struct Segments<Value: Hashable>: View {
    let label: LocalizedStringKey
    @Binding var selection: Value
    let options: [(value: Value, title: LocalizedStringKey)]
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.title).fontWeight(.medium)
                        .foregroundStyle(isSelected ? Color.primary : Style.secondary)
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background {
                            if isSelected {
                                Capsule().fill(Style.thumb).shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                                    .matchedGeometryEffect(id: "selection", in: namespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Style.track, in: Capsule())
        .animation(.snappy(duration: 0.2), value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// A capsule button: dark for the main action, quiet otherwise.
private struct Pill: ButtonStyle {
    var isProminent = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.fontWeight(.medium)
            .foregroundStyle(isProminent ? Style.onInk : Color.primary)
            .padding(.horizontal, 12).frame(minWidth: 28, minHeight: 28)
            .background(isProminent ? Style.ink : Style.track, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : isEnabled ? 1 : 0.4)
            .contentShape(Capsule())
    }
}

private struct CurveEditor: View {
    @Binding var curves: FanCurves
    let hasBattery: Bool
    let isOnBattery: Bool
    let isRunning: Bool
    let temperature: Double?
    let tint: Color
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
        VStack(spacing: 14) {
            HStack {
                if hasBattery {
                    Segments(
                        label: "Curve to edit", selection: Binding(get: { showsBattery }, set: { picked = $0 }),
                        options: [(false, "Power Adapter"), (true, "Battery")])
                } else {
                    Text("Fan curve").font(.callout.weight(.semibold)).foregroundStyle(Style.secondary)
                }
                Spacer()
                Button("Reset Curve", systemImage: "arrow.counterclockwise") { curves[onBattery: showsBattery] = standard }
                    .buttonStyle(Pill())
                    .opacity(curve == standard ? 0 : 1)
                    .disabled(curve == standard)
                    .accessibilityHidden(curve == standard)
            }
            CurveChart(
                curve: $curves[onBattery: showsBattery], selected: Binding(get: { selected }, set: { lastSelected = $0 }),
                temperature: isCurrent ? temperature : nil, isRunning: isRunning && isCurrent, tint: tint)
                .frame(minHeight: 230, maxHeight: .infinity)
                .padding(.top, 8)
            PointControls(curve: $curves[onBattery: showsBattery], selected: Binding(get: { selected }, set: { lastSelected = $0 }))
        }
        .card()
    }
}

private struct CurveChart: View {
    @Binding var curve: FanCurve
    @Binding var selected: Int
    let temperature: Double?
    let isRunning: Bool
    let tint: Color
    @State private var isDragging = false
    @State private var hovered: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Coloured only while this curve runs the fans.
    private var stroke: Color { isRunning ? tint : Style.secondary }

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
                    .foregroundStyle(.linearGradient(colors: [tint.opacity(0.2), tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                    .opacity(isRunning ? 1 : 0)
                LineMark(x: .value("Temperature", point.temperature), y: .value("Fan speed", point.speed))
                    .foregroundStyle(stroke)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round, dash: isRunning ? [] : [1, 7]))
            }
            .accessibilityHidden(true)
            if let temperature {
                let now = min(max(temperature, Thermal.range.lowerBound), Thermal.range.upperBound)
                RuleMark(x: .value("Average", now))
                    .foregroundStyle(Style.secondary.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    .annotation(position: .top, spacing: 2, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        Text("Average").font(.caption.weight(.medium)).foregroundStyle(Style.secondary)
                    }
                // Across to the speed the curve asks for right now.
                RuleMark(
                    xStart: .value("Average", now), xEnd: .value("Average", Thermal.range.upperBound),
                    y: .value("Fan speed", temperature >= Double(FanCurve.fullSpeedTemperature) ? 100 : curve.speed(at: temperature)))
                    .foregroundStyle(Style.secondary.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    .accessibilityHidden(true)
            }
            ForEach(Array(curve.points.enumerated()), id: \.offset) { index, point in
                PointMark(x: .value("Temperature", point.temperature), y: .value("Fan speed", point.speed))
                    .symbol {
                        Handle(color: stroke, isSelected: index == selected, isHovered: index == hovered)
                    }
                    .annotation(position: .topLeading, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        if isDragging, index == selected {
                            Text("\(point.temperature)° \(point.speed)%").fontWeight(.semibold).monospacedDigit()
                                .foregroundStyle(Style.onInk)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Style.ink, in: Capsule())
                        }
                    }
            }
        }
        .chartXScale(domain: Thermal.range, range: .plotDimension(padding: 8))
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
            AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(Style.track)
            AxisValueLabel(anchor: anchor) { Text("\(value.as(Int.self) ?? 0)\(unit)").monospacedDigit().foregroundStyle(Style.secondary) }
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

/// A point on the curve: a ringed knob, filled when selected.
private struct Handle: View {
    let color: Color
    let isSelected: Bool
    let isHovered: Bool

    private var size: CGFloat { isSelected ? 21 : isHovered ? 17 : 13 }

    var body: some View {
        Circle()
            .fill(isSelected ? color : Style.card)
            .strokeBorder(isSelected ? Style.card : color, lineWidth: 3)
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
    }
}

/// Selects a point and sets it exactly.
private struct PointControls: View {
    @Binding var curve: FanCurve
    @Binding var selected: Int

    private var point: FanCurve.Point { curve.points[selected] }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            ValueStepper(label: "Point", value: "\(selected + 1) of \(curve.points.count)", icons: ("chevron.left", "chevron.right")) {
                selected = max(selected - 1, 0)
            } increment: {
                selected = min(selected + 1, curve.points.count - 1)
            }
            Group {
                Button("Add Point", systemImage: "plus") {
                    let index = selected
                    curve.addPoint(after: index)
                    selected = index + 1
                }
                .disabled(curve.pointToAdd(after: selected) == nil)
                .help("Add a point after this one")
                Button("Remove Point", systemImage: "trash") { curve.removePoint(selected) }
                    .disabled(!curve.canRemovePoint)
                    .help("Remove this point")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(Pill())
            Spacer()
            ValueStepper(label: "Temperature", value: "\(point.temperature)°") {
                curve.movePoint(selected, temperature: point.temperature - 1, speed: point.speed)
            } increment: {
                curve.movePoint(selected, temperature: point.temperature + 1, speed: point.speed)
            }
            ValueStepper(label: "Fan speed", value: "\(point.speed)%") {
                curve.movePoint(selected, temperature: point.temperature, speed: point.speed - 5)
            } increment: {
                curve.movePoint(selected, temperature: point.temperature, speed: point.speed + 5)
            }
        }
    }
}

/// A value with a button on either side to step it.
private struct ValueStepper: View {
    let label: LocalizedStringKey
    let value: String
    var icons = ("minus", "plus")
    let decrement: () -> Void
    let increment: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption).foregroundStyle(Style.secondary).padding(.leading, 10)
            HStack(spacing: 0) {
                step(icons.0, decrement)
                Text(value).fontWeight(.semibold).monospacedDigit().lineLimit(1).frame(minWidth: 40)
                step(icons.1, increment)
            }
            .background(Style.track, in: Capsule())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityAdjustableAction { $0 == .increment ? increment() : decrement() }
    }

    private func step(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.caption.weight(.bold)).frame(width: 28, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
    }
}

private struct SensorList: View {
    let readings: [Reading]
    let hottest: String?
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Sensors", systemImage: "thermometer.medium")
                .font(.callout.weight(.semibold)).foregroundStyle(Style.secondary)
            if readings.isEmpty {
                Text("No readings").foregroundStyle(Style.secondary)
            }
            ForEach(readings) { reading in
                HStack(spacing: 10) {
                    Text(reading.name).lineLimit(1)
                    Spacer(minLength: 0)
                    ThermalBar(temperature: reading.isAsleep ? nil : reading.temperature, tint: tint).frame(width: 64, height: 5)
                    Text(reading.isAsleep ? "Off" : "\(Int(reading.temperature.rounded()))°")
                        .monospacedDigit().frame(width: 32, alignment: .trailing)
                }
                .fontWeight(reading.id == hottest ? .semibold : .regular)
                .foregroundStyle(reading.id == hottest ? Color.primary : Style.secondary)
                .frame(maxHeight: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
        .card()
    }
}

/// A temperature's place on the chart's range.
private struct ThermalBar: View {
    let temperature: Double?
    let tint: Color

    var body: some View {
        GeometryReader { geometry in
            // Never narrower than a dot, so the coolest reading still shows.
            Capsule().fill(tint)
                .frame(width: temperature.map { max(geometry.size.width * Thermal.share(of: $0), geometry.size.height) } ?? 0)
        }
        .background(Style.track, in: Capsule())
            .accessibilityHidden(true)
    }
}

import Charts
import FanCurveCore
import SwiftUI

/// One slider for the whole curve, and the curve itself for the details.
struct CurveEditor: View {
    @Bindable var model: FanModel
    let tint: Color
    /// The curve picked to edit; until then, the one for the current power source.
    @State private var picked: Bool?
    @State private var lastSelected: Int?
    @Environment(\.undoManager) private var undoManager

    private var showsBattery: Bool { picked ?? model.isOnBattery }
    /// Whether the curve on show is the one running the fans.
    private var isLive: Bool { model.isRunning && showsBattery == model.isOnBattery }
    private var curve: FanCurve { model.curves[onBattery: showsBattery] }
    private var standard: FanCurve { FanCurves.standard[onBattery: showsBattery] }
    /// Undo and Reset can leave fewer points than the last selection.
    private var selected: Int? { lastSelected.flatMap { $0 < curve.points.count ? $0 : nil } }

    var body: some View {
        let remember = { model.rememberCurves(undoManager) }
        let curve = $model.curves[onBattery: showsBattery]
        let selection = Binding(get: { selected }, set: { lastSelected = $0 })
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                if model.hasBattery {
                    Tabs(
                        label: "Curve to edit",
                        selection: Binding(get: { showsBattery }, set: { picked = $0; lastSelected = nil }),
                        options: [(false, "On Power Adapter"), (true, "On Battery")])
                }
                Spacer()
                Button("Reset") {
                    remember()
                    lastSelected = nil
                    curve.wrappedValue = standard
                }
                .buttonStyle(Pill())
                .opacity(self.curve == standard ? 0 : 1)
                .disabled(self.curve == standard)
                .accessibilityHidden(self.curve == standard)
                .animation(Style.spring, value: self.curve == standard)
            }
            .frame(height: 34)
            CoolingSlider(curve: curve, onEdit: remember)
            VStack(spacing: 0) {
                CurveChart(
                    curve: curve, selected: selection, onEdit: remember,
                    temperature: isLive ? model.temperature : nil, tint: isLive ? tint : Style.muted)
                    .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 10)
                Rectangle().fill(Style.rule).frame(height: 1)
                PointBar(curve: curve, selected: selection, onEdit: remember)
                    .padding(.horizontal, 18).frame(height: 54)
            }
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Style.rule) }
        }
    }
}

/// Slides the whole curve: left for cooler and louder, right for quieter and warmer.
private struct CoolingSlider: View {
    @Binding var curve: FanCurve
    let onEdit: () -> Void
    @State private var isDragging = false
    @FocusState private var isFocused: Bool

    private let thumb: CGFloat = 22

    /// Where the curve sits between its coolest and its quietest.
    private var share: Double {
        let range = curve.slideRange
        return range.isEmpty || range.count == 1 ? 0.5 : Double(-range.lowerBound) / Double(range.count - 1)
    }

    var body: some View {
        HStack(spacing: 14) {
            Text("Cooler")
            GeometryReader { geometry in
                let width = geometry.size.width - thumb
                ZStack(alignment: .leading) {
                    Capsule().fill(Style.muted.opacity(0.3)).frame(height: 6)
                    Circle().fill(Style.ink).strokeBorder(Style.page, lineWidth: 3)
                        .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
                        .frame(width: thumb, height: thumb)
                        .overlay { Circle().stroke(Style.ink, lineWidth: 2).opacity(isFocused ? 1 : 0) }
                        .scaleEffect(isDragging ? 1.12 : 1)
                        .offset(x: width * share)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if !isDragging { onEdit() }
                            isDragging = true
                            let range = curve.slideRange
                            let position = min(max((value.location.x - thumb / 2) / max(width, 1), 0), 1)
                            slide(by: range.lowerBound + Int((position * Double(range.count - 1)).rounded()))
                        }
                        .onEnded { _ in isDragging = false })
            }
            .frame(height: 30)
            // Like a system slider: in the Tab order only with keyboard navigation on.
            .focusable(interactions: .activate)
            .focusEffectDisabled()
            .focused($isFocused)
            .onMoveCommand { direction in
                guard direction == .left || direction == .right else { return }
                onEdit()
                slide(by: direction == .left ? -1 : 1)
            }
            Text("Quieter")
            Rectangle().fill(Style.rule).frame(width: 1, height: 20).padding(.horizontal, 4)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("Full speed at").foregroundStyle(Style.muted)
                Text("\(curve.fullSpeedAt)°").font(.title3.weight(.semibold)).monospacedDigit()
            }
            .fixedSize()
        }
        .font(.body.weight(.medium))
        .padding(.horizontal, 18).frame(height: 54)
        .background(Style.well, in: RoundedRectangle(cornerRadius: 16))
        .animation(Style.spring, value: isDragging)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cooler to quieter")
        .accessibilityValue("Full speed at \(curve.fullSpeedAt) degrees")
        .accessibilityAdjustableAction {
            onEdit()
            slide(by: $0 == .increment ? 1 : -1)
        }
    }

    private func slide(by degrees: Int) {
        if degrees != 0 { curve = curve.slid(by: degrees) }
    }
}

private struct CurveChart: View {
    /// What the pointer is over: a point, or a place on the line where a click adds one.
    private enum Target: Equatable { case point(Int), line(Int) }

    @Binding var curve: FanCurve
    @Binding var selected: Int?
    let onEdit: () -> Void
    /// What the fans are set for, while this curve runs them.
    let temperature: Double?
    let tint: Color
    @State private var isDragging = false
    @State private var hovered: Target?
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                    .foregroundStyle(.linearGradient(colors: [tint.opacity(0.16), tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Temperature", point.temperature), y: .value("Fan speed", point.speed))
                    .foregroundStyle(tint)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            if let temperature {
                let now = min(max(temperature, Thermal.range.lowerBound), Thermal.range.upperBound)
                let speed = curve.speed(at: now)
                RuleMark(x: .value("Temperature", now))
                    .foregroundStyle(Style.muted.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        Text("Fans set to \(Int(speed.rounded()))%").font(.callout.weight(.medium)).monospacedDigit().foregroundStyle(Style.muted)
                    }
                PointMark(x: .value("Temperature", now), y: .value("Fan speed", speed))
                    .symbol { Circle().fill(Style.ink).frame(width: 9, height: 9) }
            }
            ForEach(Array(curve.points.enumerated()), id: \.offset) { index, point in
                PointMark(x: .value("Temperature", point.temperature), y: .value("Fan speed", point.speed))
                    .symbol { Handle(color: tint, isSelected: index == selected, isHovered: hovered == .point(index)) }
                    .annotation(position: .topLeading, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        if hovered == .point(index) || (isDragging && index == selected) {
                            Text("\(point.temperature)°  \(point.speed)%").font(.callout.weight(.medium)).monospacedDigit()
                                .foregroundStyle(Style.page)
                                .padding(.horizontal, 9).padding(.vertical, 4)
                                .background(Style.ink, in: Capsule())
                        }
                    }
            }
            if case .line(let temperature) = hovered, !isDragging {
                PointMark(x: .value("Temperature", temperature), y: .value("Fan speed", curve.speed(at: Double(temperature))))
                    .symbol {
                        Image(systemName: "plus").font(.system(size: 10, weight: .bold)).foregroundStyle(Style.page)
                            .frame(width: 20, height: 20).background(Style.ink, in: Circle())
                    }
            }
        }
        .chartXScale(domain: Thermal.range, range: .plotDimension(padding: 8))
        .chartYScale(domain: 0...100, range: .plotDimension(padding: 10))
        .chartXAxis { axis(values: Array(stride(from: 40, through: 90, by: 10)), unit: "°", anchor: .top) }
        .chartYAxis { axis(values: [0, 25, 50, 75, 100], unit: "%", anchor: .leading) }
        .padding(.top, 18)
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .gesture(drag(proxy, geometry))
                    .onContinuousHover { phase in
                        guard case .active(let location) = phase else { return hovered = nil }
                        hovered = target(at: location, proxy, geometry)
                    }
                    .pointerStyle(isDragging ? .grabActive : hovered == nil ? nil : .grabIdle)
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onMoveCommand(perform: move)
        .onKeyPress(.space) {
            selected = selected.map { ($0 + 1) % curve.points.count } ?? 0
            return .handled
        }
        .onDeleteCommand { removeSelected() }
        .onExitCommand { selected = nil }
        .animation(isDragging || reduceMotion ? nil : Style.spring, value: curve)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fan curve")
        .accessibilityValue(selected.map { "Point \($0 + 1) of \(curve.points.count), \(curve.points[$0].temperature) degrees, \(curve.points[$0].speed) percent" }
            ?? "\(curve.points.count) points")
        .accessibilityAdjustableAction { direction in
            let last = curve.points.count - 1
            selected = selected.map { min(max($0 + (direction == .increment ? 1 : -1), 0), last) } ?? 0
        }
    }

    private func axis(values: [Int], unit: String, anchor: UnitPoint) -> some AxisContent {
        AxisMarks(values: values) { value in
            AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(Style.rule)
            AxisValueLabel(anchor: anchor) {
                Text("\(value.as(Int.self) ?? 0)\(unit)").font(.subheadline).monospacedDigit().foregroundStyle(Style.muted)
            }
        }
    }

    private func drag(_ proxy: ChartProxy, _ geometry: GeometryProxy) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if !isDragging {
                    isFocused = true
                    switch target(at: value.startLocation, proxy, geometry) {
                    case .point(let index):
                        selected = index
                        // A click only selects.
                        guard value.translation != .zero else { return }
                        onEdit()
                    case .line(let temperature):
                        onEdit()
                        selected = curve.addPoint(at: temperature)
                    case nil:
                        return selected = nil
                    }
                    hovered = nil
                    isDragging = true
                }
                guard value.translation != .zero, let selected, let frame = proxy.plotFrame,
                      let temperature = proxy.value(atX: value.location.x - geometry[frame].minX, as: Double.self),
                      let speed = proxy.value(atY: value.location.y - geometry[frame].minY, as: Double.self) else { return }
                curve.movePoint(selected, temperature: Int(temperature.rounded()), speed: Int(speed.rounded()))
            }
            .onEnded { _ in isDragging = false }
    }

    private func target(at location: CGPoint, _ proxy: ChartProxy, _ geometry: GeometryProxy) -> Target? {
        guard let frame = proxy.plotFrame else { return nil }
        let origin = geometry[frame].origin
        func distance(_ temperature: Int, _ speed: Double) -> CGFloat {
            guard let x = proxy.position(forX: temperature), let y = proxy.position(forY: speed) else { return .infinity }
            return hypot(origin.x + x - location.x, origin.y + y - location.y)
        }
        let points = curve.points.indices.map { ($0, distance(curve.points[$0].temperature, Double(curve.points[$0].speed))) }
        if let nearest = points.min(by: { $0.1 < $1.1 }), nearest.1 < 20 { return .point(nearest.0) }
        let places = FanCurve.temperatures.filter(curve.canAddPoint).map { ($0, distance($0, curve.speed(at: Double($0)))) }
        if let nearest = places.min(by: { $0.1 < $1.1 }), nearest.1 < 14 { return .line(nearest.0) }
        return nil
    }

    private func move(_ direction: MoveCommandDirection) {
        guard let selected else { return selected = 0 }
        let point = curve.points[selected]
        onEdit()
        switch direction {
        case .left: curve.movePoint(selected, temperature: point.temperature - 1, speed: point.speed)
        case .right: curve.movePoint(selected, temperature: point.temperature + 1, speed: point.speed)
        case .up: curve.movePoint(selected, temperature: point.temperature, speed: point.speed + 1)
        case .down: curve.movePoint(selected, temperature: point.temperature, speed: point.speed - 1)
        @unknown default: break
        }
    }

    private func removeSelected() {
        guard let index = selected, curve.canRemovePoint else { return }
        onEdit()
        selected = nil
        curve.removePoint(index)
    }
}

/// A point on the curve: a ringed knob, filled when selected.
private struct Handle: View {
    let color: Color
    let isSelected: Bool
    let isHovered: Bool

    private var size: CGFloat { isSelected || isHovered ? 20 : 15 }

    var body: some View {
        Circle()
            .fill(isSelected ? color : Style.page)
            .strokeBorder(isSelected ? Style.page : color, lineWidth: 3)
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
    }
}

/// Sets the selected point exactly.
private struct PointBar: View {
    @Binding var curve: FanCurve
    @Binding var selected: Int?
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 20) {
            if let selected {
                let point = curve.points[selected]
                ValueStepper(label: "Temperature", value: "\(point.temperature)°") { step in
                    onEdit()
                    curve.movePoint(selected, temperature: point.temperature + step, speed: point.speed)
                }
                ValueStepper(label: "Fan speed", value: "\(point.speed)%") { step in
                    onEdit()
                    curve.movePoint(selected, temperature: point.temperature, speed: point.speed + step)
                }
                Spacer(minLength: 0)
                Button("Remove Point") {
                    onEdit()
                    self.selected = nil
                    curve.removePoint(selected)
                }
                .buttonStyle(Pill())
                .disabled(!curve.canRemovePoint)
            } else {
                Text("Drag a point to reshape the curve, or click the line to add one.")
                    .foregroundStyle(Style.muted)
                Spacer(minLength: 0)
            }
        }
    }
}

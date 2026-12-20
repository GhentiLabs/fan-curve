import Charts
import FanCurveCore
import SwiftUI

struct ContentView: View {
    @Bindable var model: FanModel

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Headline(isOn: $model.isOn, isOnBattery: model.isOnBattery, needsApproval: model.needsApproval, error: model.error, openLoginItems: model.openLoginItems)
            Stats(hottest: model.hottest, fans: model.fans)
            CurveSection(
                curves: $model.curves, hasBattery: model.hasBattery, isOnBattery: model.isOnBattery,
                temperature: model.hottest?.temperature)
            SensorSection(readings: model.readings)
        }
        .padding([.horizontal, .bottom], 28).padding(.top, 8)
        .frame(minWidth: 600)
        .background(Style.canvas.ignoresSafeArea())
        .tint(Style.tint)
    }
}

/// Who runs the fans, and what stands in the way.
private struct Headline: View {
    @Binding var isOn: Bool
    let isOnBattery: Bool
    let needsApproval: Bool
    let error: String?
    let openLoginItems: () -> Void

    private var title: LocalizedStringKey {
        if needsApproval { return "Allow Fan Curve in Login Items" }
        if error != nil { return "Fan Curve has a problem" }
        guard isOn else { return "macOS runs the fans" }
        return isOnBattery ? "Your battery curve runs the fans" : "Your curve runs the fans"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Text(title).font(.system(size: 24, weight: .semibold, design: .rounded)).lineLimit(1)
                Spacer()
                if needsApproval { Button("Open Settings", action: openLoginItems).buttonStyle(.borderedProminent) }
                Picker("Fan control", selection: $isOn) {
                    Text("macOS").tag(false)
                    Text("My Curve").tag(true)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            if !needsApproval, let error {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
            }
        }
    }
}

private struct Stats: View {
    let hottest: Reading?
    let fans: [Fan]

    var body: some View {
        HStack(spacing: 0) {
            StatTile(
                title: hottest.map { "Hottest: \($0.name)" } ?? "Hottest",
                value: hottest.map { "\(Int($0.temperature.rounded()))" } ?? "–", unit: "°C")
            ForEach(fans) { fan in
                StatTile(title: "Fan \(fan.id + 1)", value: fan.rpm.formatted(), unit: "RPM")
            }
        }
        .card(padding: 18)
    }
}

private struct CurveSection: View {
    @Binding var curves: FanCurves
    let hasBattery: Bool
    let isOnBattery: Bool
    let temperature: Double?
    /// The curve picked to edit; until then, the one in use.
    @State private var picked: Bool?
    @State private var lastSelected = 0

    private var showsBattery: Bool { picked ?? isOnBattery }
    private var curve: FanCurve { curves[onBattery: showsBattery] }
    private var standard: FanCurve { FanCurves.standard[onBattery: showsBattery] }
    /// The two curves, and a reset one, can have fewer points than the last selection.
    private var selected: Int { min(lastSelected, curve.points.count - 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Curve") {
                HStack(spacing: 16) {
                    Button("Reset Curve") { curves[onBattery: showsBattery] = standard }
                        .buttonStyle(.borderless)
                        .disabled(curve == standard)
                    if hasBattery {
                        Picker("Curve to edit", selection: Binding(get: { showsBattery }, set: { picked = $0 })) {
                            Text("Power Adapter").tag(false)
                            Text("Battery").tag(true)
                        }
                        .pickerStyle(.segmented).labelsHidden().fixedSize()
                    }
                }
            }
            VStack(spacing: 14) {
                CurveChart(
                    curve: $curves[onBattery: showsBattery], selected: Binding(get: { selected }, set: { lastSelected = $0 }),
                    temperature: showsBattery == isOnBattery ? temperature : nil)
                    .frame(minHeight: 200, maxHeight: .infinity)
                HStack(spacing: 8) {
                    ForEach(Array(curve.points.enumerated()), id: \.offset) { index, point in
                        PointTile(number: index + 1, point: point, isSelected: index == selected) { lastSelected = index }
                    }
                }
                PointEditor(
                    number: selected + 1, point: curve.points[selected],
                    canAdd: curve.pointToAdd(after: selected) != nil, canRemove: curve.canRemovePoint,
                    add: {
                        let index = selected
                        curves[onBattery: showsBattery].addPoint(after: index)
                        lastSelected = index + 1
                    },
                    remove: { curves[onBattery: showsBattery].removePoint(selected) },
                    move: { curves[onBattery: showsBattery].movePoint(selected, temperature: $0, speed: $1) })
            }
            .card(padding: 18)
        }
    }
}

private struct CurveChart: View {
    @Binding var curve: FanCurve
    @Binding var selected: Int
    let temperature: Double?
    @State private var isDragging = false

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
                        colors: [Style.tintGraphic.opacity(0.28), Style.tintGraphic.opacity(0.03)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Temperature", point.temperature), y: .value("Fan speed", point.speed))
                    .foregroundStyle(Style.tintGraphic)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            .accessibilityHidden(true)
            if let temperature {
                RuleMark(x: .value("Now", min(max(temperature, 30), 100)))
                    .foregroundStyle(Color.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
            }
            ForEach(Array(curve.points.enumerated()), id: \.offset) { index, point in
                PointMark(x: .value("Temperature", point.temperature), y: .value("Fan speed", point.speed))
                    .symbol { Handle(isSelected: index == selected) }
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
            }
        }
    }

    private func axis(values: [Int], unit: String, anchor: UnitPoint) -> some AxisContent {
        AxisMarks(values: values) { value in
            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Color.primary.opacity(0.12))
            AxisValueLabel(anchor: anchor) { Text("\(value.as(Int.self) ?? 0)\(unit)").monospacedDigit() }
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
    let isSelected: Bool

    var body: some View {
        Circle()
            .fill(isSelected ? Style.tintGraphic : Style.cardFill)
            .strokeBorder(isSelected ? Style.cardFill : Style.tintGraphic, lineWidth: 2.5)
            .frame(width: isSelected ? 17 : 13, height: isSelected ? 17 : 13)
    }
}

private struct PointTile: View {
    let number: Int
    let point: FanCurve.Point
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(spacing: 1) {
                Text("\(point.temperature)°").font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(isSelected ? AnyShapeStyle(Style.tint) : AnyShapeStyle(.primary))
                Text("\(point.speed)%").font(.callout).foregroundStyle(.secondary)
            }
            .monospacedDigit()
            .frame(maxWidth: .infinity).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 9).fill(isSelected ? Style.tint.opacity(0.12) : Color.primary.opacity(0.04)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Point \(number): \(point.temperature) degrees, \(point.speed) percent")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct PointEditor: View {
    let number: Int
    let point: FanCurve.Point
    let canAdd: Bool
    let canRemove: Bool
    let add: () -> Void
    let remove: () -> Void
    let move: (_ temperature: Int, _ speed: Int) -> Void

    var body: some View {
        HStack(spacing: 20) {
            HStack(spacing: 8) {
                Text("Point \(number)").foregroundStyle(.secondary)
                Button("Remove Point", systemImage: "minus", action: remove).disabled(!canRemove).help("Remove this point")
                Button("Add Point", systemImage: "plus", action: add).disabled(!canAdd).help("Add a point after this one")
            }
            .labelStyle(.iconOnly)
            Spacer()
            Stepper("Temperature \(point.temperature) °C") {
                move(point.temperature + 1, point.speed)
            } onDecrement: {
                move(point.temperature - 1, point.speed)
            }
            .accessibilityLabel("Point \(number) temperature")
            .accessibilityValue("\(point.temperature) degrees")
            Stepper("Fan speed \(point.speed)%") {
                move(point.temperature, point.speed + 5)
            } onDecrement: {
                move(point.temperature, point.speed - 5)
            }
            .accessibilityLabel("Point \(number) fan speed")
            .accessibilityValue("\(point.speed) percent")
        }
        .monospacedDigit()
    }
}

private struct SensorSection: View {
    let readings: [Reading]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Sensors") { EmptyView() }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 32), GridItem(.flexible())], spacing: 7) {
                ForEach(readings) { SensorRow(reading: $0) }
            }
            .card(padding: 18)
        }
    }
}

private struct SensorRow: View {
    let reading: Reading

    private var temperature: Double { reading.temperature }
    private var degrees: Int { Int(temperature.rounded()) }

    var body: some View {
        HStack(spacing: 10) {
            Text(reading.name)
            Spacer(minLength: 0)
            Capsule().fill(.quaternary)
                .overlay(alignment: .leading) {
                    Capsule().fill(Style.tintGraphic).frame(width: 64 * min(max((temperature - 30) / 70, 0.08), 1))
                        .opacity(reading.isAsleep ? 0 : 1)
                }
                .frame(width: 64, height: 5)
            Text(reading.isAsleep ? "Off" : "\(degrees)°").monospacedDigit().frame(width: 36, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(reading.name)
        .accessibilityValue(reading.isAsleep ? "Off" : "\(degrees) degrees")
    }
}

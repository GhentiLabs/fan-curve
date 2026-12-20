import Charts
import FanCurveCore
import SwiftUI

struct ContentView: View {
    @Bindable var model: FanModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            StatusHeader(hottest: model.hottest, fans: model.fans, isOn: $model.isOn)
            if model.needsApproval {
                ApprovalNotice(open: model.openLoginItems)
            } else if let error = model.error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
            }
            CurveChart(curve: $model.curve, temperature: model.hottest?.temperature)
                .frame(minHeight: 200, maxHeight: .infinity)
            PointFields(curve: $model.curve)
            SensorList(readings: model.readings)
        }
        .padding(20)
        .frame(minWidth: 520)
    }
}

private struct StatusHeader: View {
    let hottest: Reading?
    let fans: [Fan]
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading) {
                Text(hottest.map { "\(Int($0.temperature.rounded())) °C" } ?? "–")
                    .font(.largeTitle.monospacedDigit())
                Text(hottest.map { "Hottest: \($0.name)" } ?? "No reading")
                    .foregroundStyle(.secondary)
            }
            ForEach(fans) { fan in
                VStack(alignment: .leading) {
                    Text("\(fan.rpm)").font(.largeTitle.monospacedDigit())
                    Text("Fan \(fan.id + 1) RPM").foregroundStyle(.secondary)
                }
            }
            Spacer()
            Toggle("Use curve", isOn: $isOn).toggleStyle(.switch).fixedSize()
        }
    }
}

private struct ApprovalNotice: View {
    let open: () -> Void

    var body: some View {
        HStack {
            Label("Allow Fan Curve in Login Items to control the fans.", systemImage: "lock")
            Spacer()
            Button("Open Settings", action: open)
        }
    }
}

private struct CurveChart: View {
    @Binding var curve: FanCurve
    let temperature: Double?
    @State private var dragged: Int?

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
                LineMark(x: .value("Temperature", point.temperature), y: .value("Fan speed", point.speed))
            }
            .accessibilityHidden(true)
            ForEach(Array(curve.points.enumerated()), id: \.offset) { index, point in
                PointMark(x: .value("Temperature", point.temperature), y: .value("Fan speed", point.speed))
                    .symbolSize(dragged == index ? 220 : 120)
            }
            if let temperature {
                RuleMark(x: .value("Now", min(max(temperature, 30), 100)))
                    .foregroundStyle(.orange)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        .chartXScale(domain: 30...100)
        .chartYScale(domain: 0...100)
        .chartXAxisLabel("Hottest sensor, °C")
        .chartYAxisLabel("Fan speed, %")
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .gesture(drag(proxy, geometry))
            }
        }
    }

    private func drag(_ proxy: ChartProxy, _ geometry: GeometryProxy) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard let frame = proxy.plotFrame else { return }
                let origin = geometry[frame].origin
                let x = value.location.x - origin.x, y = value.location.y - origin.y
                let start = CGPoint(x: value.startLocation.x - origin.x, y: value.startLocation.y - origin.y)
                guard let index = dragged ?? nearestPoint(to: start, proxy),
                      let temperature = proxy.value(atX: x, as: Double.self),
                      let speed = proxy.value(atY: y, as: Double.self) else { return }
                dragged = index
                curve.movePoint(index, temperature: Int(temperature.rounded()), speed: Int(speed.rounded()))
            }
            .onEnded { _ in dragged = nil }
    }

    private func nearestPoint(to location: CGPoint, _ proxy: ChartProxy) -> Int? {
        let distances = curve.points.enumerated().compactMap { index, point -> (Int, CGFloat)? in
            guard let x = proxy.position(forX: point.temperature), let y = proxy.position(forY: point.speed) else { return nil }
            return (index, hypot(x - location.x, y - location.y))
        }
        return distances.filter { $0.1 < 24 }.min { $0.1 < $1.1 }?.0
    }
}

private struct PointFields: View {
    @Binding var curve: FanCurve

    var body: some View {
        HStack(alignment: .bottom) {
            ForEach(curve.points.indices, id: \.self) { index in
                PointField(number: index + 1, point: curve.points[index]) { temperature, speed in
                    curve.movePoint(index, temperature: temperature, speed: speed)
                }
                Spacer()
            }
            Button("Reset") { curve = .standard }
                .disabled(curve == .standard)
        }
    }
}

private struct PointField: View {
    let number: Int
    let point: FanCurve.Point
    let move: (_ temperature: Int, _ speed: Int) -> Void

    var body: some View {
        VStack(alignment: .trailing) {
            Stepper("\(point.temperature) °C") {
                move(point.temperature + 1, point.speed)
            } onDecrement: {
                move(point.temperature - 1, point.speed)
            }
            .accessibilityLabel("Point \(number) temperature")
            .accessibilityValue("\(point.temperature) degrees")
            Stepper("\(point.speed)%") {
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

private struct SensorList: View {
    let readings: [Reading]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 28), GridItem(.flexible())], spacing: 6) {
            ForEach(readings) { reading in
                HStack {
                    Text(reading.name)
                    Spacer()
                    Text("\(reading.temperature, specifier: "%.1f") °C").monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

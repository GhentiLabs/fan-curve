import Testing
@testable import FanCurveCore

struct FanCurveTests {
    @Test func interpolatesAndHoldsTheEnds() {
        let curve = FanCurve([.init(40, 10), .init(60, 50), .init(80, 100)])
        #expect(curve.speed(at: 20) == 10)
        #expect(curve.speed(at: 50) == 30)
        #expect(curve.speed(at: 60) == 50)
        #expect(curve.speed(at: 90) == 100)
    }

    @Test func movingAPointStopsAtItsNeighbours() {
        var curve = FanCurve.standard
        curve.movePoint(2, temperature: 10, speed: 0)
        #expect(curve.points[2] == .init(56, 20))
        curve.movePoint(2, temperature: 200, speed: 200)
        #expect(curve.points[2] == .init(74, 70))
        curve.movePoint(4, temperature: 200, speed: 200)
        #expect(curve.points[4] == .init(95, 100))
        #expect(curve.isValid)
    }

    @Test(arguments: [
        [FanCurve.Point](),
        [.init(50, 10)],
        [.init(50, 50), .init(60, 40)],
        [.init(60, 10), .init(60, 40)],
        [.init(50, -5), .init(60, 40)],
        [.init(50, 10), .init(60, 101)],
        [.init(50, 10), .init(120, 40)],
    ])
    func rejectsUnusableCurves(points: [FanCurve.Point]) {
        #expect(!FanCurve(points).isValid)
    }
}

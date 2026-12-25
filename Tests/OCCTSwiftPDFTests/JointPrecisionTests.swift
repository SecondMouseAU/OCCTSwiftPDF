import Foundation
import Testing

@testable import OCCTSwiftPDF

/// How far a smooth joint of curves may turn: the writer's own rounding says, where the file shows
/// no grid.
@Suite("Joint precision")
struct JointPrecisionTests {
    typealias P = ArcShapes.P

    /// The ellipse of semi-axes `a` along x and `b` from parameter `start` through `sweep` degrees,
    /// as `curves` Bezier curves of equal parameter step, each meeting the next with one tangent.
    static func ellipticalArc(
        centre: P, a: Double, b: Double, from start: Double, sweep: Double, curves: Int
    ) -> [ArcElement] {
        func at(_ t: Double) -> P { P(centre.x + a * cos(t), centre.y + b * sin(t)) }
        func slope(_ t: Double) -> P { P(-a * sin(t), b * cos(t)) }
        let step = sweep * .pi / 180 / Double(curves)
        let reach = 4.0 / 3.0 * tan(step / 4)
        return (0..<curves).map { index in
            let t0 = start * .pi / 180 + Double(index) * step
            let t1 = t0 + step
            return .curve(
                at(t0), at(t0) + reach * slope(t0), at(t1) - reach * slope(t1), at(t1))
        }
    }

    /// `elements` with every coordinate rounded to a multiple of `step`.
    static func rounded(_ elements: [ArcElement], to step: Double) -> [ArcElement] {
        func round(_ p: P) -> P { P((p.x / step).rounded() * step, (p.y / step).rounded() * step) }
        return elements.map {
            switch $0 {
            case .line(let a, let b): .line(round(a), round(b))
            case .curve(let a, let b, let c, let d): .curve(round(a), round(b), round(c), round(d))
            }
        }
    }

    /// `elements` rotated by `degrees` about `pivot`.
    static func turned(_ elements: [ArcElement], about pivot: P, degrees: Double) -> [ArcElement] {
        EllipseRecoveryTests.turned(elements, about: pivot, degrees: degrees)
    }

    /// `count` two-curve chains, each meeting at a joint with handles `reach` long, the control
    /// points near it moved by a deterministic noise of a step `grid` (uniform, so the standard
    /// deviation is a step over the square root of 12).
    static func roundedChains(count: Int, reach: Double, grid: Double) -> [[ArcElement]] {
        var state: UInt64 = 12345
        func noise() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return (Double(state >> 11) / Double(1 << 53) - 0.5) * grid
        }
        return (0..<count).map { index in
            let joint = P(10 * Double(index), 0)
            func moved(_ p: P) -> P { p + P(noise(), noise()) }
            let shared = moved(joint)
            return [
                .curve(
                    joint - P(3 * reach, 1), moved(joint - P(2 * reach, 0.3)),
                    moved(joint - P(reach, 0)), shared),
                .curve(
                    shared, moved(joint + P(reach, 0)), joint + P(2 * reach, 0.3),
                    joint + P(3 * reach, 1)),
            ]
        }
    }

    // MARK: What the joints show

    @Test("the middle of the joints' turns over their handles is the grid they were rounded to")
    func scatterOfRoundedJoints() {
        let grid = 0.01
        let chains = Self.roundedChains(count: 200, reach: 3, grid: grid)
        let found = JointPrecision.scatter(of: chains, limit: 10 * .pi / 180)
        #expect(found > 0.6 * grid && found < 1.5 * grid)
        // Handles of other lengths give the same grid: the turn is read over the handle.
        let short = JointPrecision.scatter(
            of: Self.roundedChains(count: 200, reach: 0.8, grid: grid), limit: 10 * .pi / 180)
        #expect(short > 0.6 * grid && short < 1.5 * grid)
    }

    @Test("a point repeated at a joint does not hide it: the same grid as without the point")
    func scatterAcrossRepeatedPoints() {
        let chains = Self.roundedChains(count: 200, reach: 3, grid: 0.01)
        let plain = JointPrecision.scatter(of: chains, limit: 10 * .pi / 180)
        let repeated = chains.map { RepeatedPointTests.repeating($0, at: 1) }
        #expect(plain > 0)
        #expect(JointPrecision.scatter(of: repeated, limit: 10 * .pi / 180) == plain)
    }

    @Test("a page with too few joints, or with exact ones, shows no grid")
    func scatterNeedsJoints() {
        let few = Self.roundedChains(count: JointPrecision.minimumJoints - 1, reach: 3, grid: 0.01)
        #expect(JointPrecision.scatter(of: few, limit: 10 * .pi / 180) == 0)
        let exact = Self.roundedChains(count: 100, reach: 3, grid: 0)
        #expect(JointPrecision.scatter(of: exact, limit: 10 * .pi / 180) == 0)
    }

    @Test("the grid of a joint is the noise's, or the page's joints' where that is coarser")
    func jointGrid() {
        var model = CoordinateNoise(override: nil, grids: [], producer: nil)
        let floor = CoordinateNoise.floor * 12.0.squareRoot()
        #expect(abs(model.jointGrid(grid: 0) - floor) < 1e-12)
        #expect(abs(model.jointGrid(grid: 0.0212) - 0.0212) < 1e-12)
        model.jointScatter = 0.01
        #expect(model.jointGrid(grid: 0) == 0.01)
        #expect(model.jointGrid(grid: 0.0212) == 0.0212)
    }

    // MARK: Healing

    @Test("a short handle moves to a long one's direction, not the long one to the short's")
    func healedByLength() throws {
        let turn = 0.01
        let before = ArcElement.curve(P(-4, 0), P(-3, 0), P(-2, 0), P(0, 0))
        let after = ArcElement.curve(
            P(0, 0), P(0.2 * cos(turn), 0.2 * sin(turn)), P(1, 1), P(2, 2))
        let healed = CurveJoints.healed([before, after], grid: 0.01, limit: 0.2)
        // Neither handle moves by more than the turn times the shorter handle.
        #expect(healed.moved <= turn * 0.2 + 1e-12)
        #expect(healed.moved > 0)
        guard case .curve(_, _, let c, _) = healed.curves[0] else { return }
        #expect(abs(c.y) < 1e-3)
    }

    // MARK: On a page

    @Test("an elliptical arc of two curves rounded to three decimals is one ellipse arc")
    func roundedEllipseArc() throws {
        let arc = Self.rounded(
            Self.ellipticalArc(
                centre: P(300, 300), a: 90, b: 54, from: 20, sweep: 150, curves: 2),
            to: 0.001)
        let fitted = try TypedRecoveryTests.fitted(arc)
        let fit = try #require(fitted.ellipses.first)
        #expect(fitted.ellipses.count == 1 && fit.input == .curves && fit.segments == 2)
    }

    @Test("a corner at the joint is kept: two curves that turn by a few degrees are no ellipse")
    func cornerStays() throws {
        let first = Self.ellipticalArc(
            centre: P(300, 300), a: 90, b: 54, from: 20, sweep: 75, curves: 1)
        let second = Self.ellipticalArc(
            centre: P(300, 300), a: 90, b: 54, from: 95, sweep: 75, curves: 1)
        let joint = first[0].end
        let bent = Self.rounded(
            first + Self.turned(second, about: joint, degrees: 2), to: 0.001)
        let fitted = try TypedRecoveryTests.fitted(bent)
        #expect(fitted.ellipses.isEmpty && fitted.chains.isEmpty)
        #expect(SplineChainTests.splines(fitted.drawing).count == 2)
    }
}

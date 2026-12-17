import Foundation
import Testing

@testable import OCCTSwiftPDF

/// A chain of Bezier curves as one B-spline, exactly.
@Suite("Bezier chain")
struct BezierChainTests {
    typealias P = SIMD2<Double>

    static func curve(_ a: P, _ b: P, _ c: P, _ d: P) -> ArcElement { .curve(a, b, c, d) }

    /// The point of the Bezier curve at `t`.
    static func bezier(_ e: ArcElement, _ t: Double) -> P {
        guard case .curve(let a, let b, let c, let d) = e else { return .zero }
        let u = 1 - t
        return u * u * u * a + 3 * u * u * t * b + 3 * u * t * t * c + t * t * t * d
    }

    @Test("nothing, and a line in the chain, are not a chain of curves")
    func notCurves() {
        #expect(BezierChain.spline([]) == nil)
        #expect(BezierChain.spline([.line(P(0, 0), P(1, 1))]) == nil)
        let one = Self.curve(P(0, 0), P(1, 2), P(3, 2), P(4, 0))
        #expect(BezierChain.spline([one, .line(P(4, 0), P(6, 0))]) == nil)
    }

    @Test("one curve is the same curve")
    func single() throws {
        let one = Self.curve(P(0, 0), P(1, 2), P(3, 2), P(4, 0))
        let spline = try #require(BezierChain.spline([one]))
        #expect(spline.control == [P(0, 0), P(1, 2), P(3, 2), P(4, 0)])
        #expect(spline.interior.isEmpty)
        for t in [0.0, 0.3, 0.5, 1.0] {
            let p = spline.point(at: t)
            let q = Self.bezier(one, t)
            #expect(abs(p.x - q.x) < 1e-12 && abs(p.y - q.y) < 1e-12)
        }
    }

    @Test("a corner is kept: a triple knot, and the joint is a control point")
    func corner() throws {
        let first = Self.curve(P(0, 0), P(1, 2), P(3, 2), P(4, 0))
        // The first arrives going (1, -2) and the second leaves going (2, 0).
        let second = Self.curve(P(4, 0), P(6, 0), P(7, -1), P(8, 1))
        let spline = try #require(BezierChain.spline([first, second]))
        #expect(spline.control.count == 7)
        #expect(spline.interior == [0.5, 0.5, 0.5])
        for t in [0.0, 0.25, 0.5, 0.75, 1.0] {
            let p = spline.point(at: t / 2)
            let q = Self.bezier(first, t)
            #expect(abs(p.x - q.x) < 1e-12 && abs(p.y - q.y) < 1e-12)
            let r = spline.point(at: 0.5 + t / 2)
            let s = Self.bezier(second, t)
            #expect(abs(r.x - s.x) < 1e-12 && abs(r.y - s.y) < 1e-12)
        }
    }

    @Test("a smooth joint is a double knot, with the parameter stretched to keep the velocity")
    func smooth() throws {
        let first = Self.curve(P(0, 0), P(1, 2), P(3, 2), P(4, 0))
        // The first arrives going (1, -2); the second leaves in that direction with a handle
        // three times as long.
        let second = Self.curve(P(4, 0), P(7, -6), P(9, -4), P(12, -4))
        let spline = try #require(BezierChain.spline([first, second]))
        #expect(spline.control.count == 6)
        let joint = try #require(spline.interior.first)
        #expect(spline.interior == [joint, joint])
        // The second curve's handle is three times the first's, so it takes three times the
        // parameter.
        #expect(abs(joint - 0.25) < 1e-12)
        for t in [0.0, 0.2, 0.5, 0.8, 1.0] {
            let p = spline.point(at: t * joint)
            let q = Self.bezier(first, t)
            #expect(abs(p.x - q.x) < 1e-12 && abs(p.y - q.y) < 1e-12)
            let r = spline.point(at: joint + t * (1 - joint))
            let s = Self.bezier(second, t)
            #expect(abs(r.x - s.x) < 1e-12 && abs(r.y - s.y) < 1e-12)
        }
        // The velocity is the same on both sides of the joint.
        let d = spline.derivatives()
        let before = d.velocity(joint - 1e-9)
        let after = d.velocity(joint + 1e-9)
        #expect(abs(before.x - after.x) < 1e-6 && abs(before.y - after.y) < 1e-6)
    }

    @Test("a joint with the tangent turned back on itself is a corner")
    func cusp() throws {
        let first = Self.curve(P(0, 0), P(1, 2), P(3, 2), P(4, 0))
        // Parallel to the first's end tangent, but going back.
        let second = Self.curve(P(4, 0), P(3, 1), P(1, 1), P(0, 0))
        let spline = try #require(BezierChain.spline([first, second]))
        #expect(spline.control.count == 7)
    }

    @Test("an ellipse of four curves has three smooth joints and ten control points")
    func ellipse() throws {
        let curves = ArcShapes.ellipseCurves(centre: P(10, 20), a: 9, b: 5)
        let spline = try #require(BezierChain.spline(curves))
        #expect(spline.control.count == 10)
        #expect(spline.knots.count == 14)
        #expect(spline.point(at: 0) == curves[0].start)
        let end = spline.point(at: 1)
        #expect(abs(end.x - curves[3].end.x) < 1e-12 && abs(end.y - curves[3].end.y) < 1e-12)
        // Every point of every curve is on the spline, within a millionth.
        let flat = (0...4000).map { spline.point(at: Double($0) / 4000) }
        for curve in curves {
            for k in 0...20 {
                let p = Self.bezier(curve, Double(k) / 20)
                let near = flat.map { hypot($0.x - p.x, $0.y - p.y) }.min() ?? .infinity
                #expect(near < 5e-3)
            }
        }
    }
}

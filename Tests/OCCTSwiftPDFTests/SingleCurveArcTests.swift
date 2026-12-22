import Foundation
import Testing

@testable import OCCTSwiftPDF

/// A single Bezier curve held to the bound of an arc drawn as one.
///
/// With `singleCurveNoises` set, a curve is an arc only where it is no further from its circle than
/// the usual approximation's own error and that many noises. By default it is held to the
/// tolerance, as a longer run is.
@Suite("A single curve as an arc")
struct SingleCurveArcTests {
    typealias P = ArcShapes.P

    static let centre = P(300, 300)

    /// The farthest, over its length, that the one curve in `elements` is from the circle it was
    /// drawn on, about `centre` and of `radius`.
    static func radialError(of elements: [ArcElement], centre: P, radius: Double) -> Double {
        guard case .curve(let a, let b, let c, let d) = elements[0] else { return 0 }
        var worst = 0.0
        for step in 0...2000 {
            let t = Double(step) / 2000
            let u = 1 - t
            let p = u * u * u * a + 3 * u * u * t * b + 3 * u * t * t * c + t * t * t * d
            worst = max(worst, abs(hypot(p.x - centre.x, p.y - centre.y) - radius))
        }
        return worst
    }

    @Test("the error of the usual Bezier arc is what the formula gives")
    func bezierError() {
        for degrees in [30.0, 60, 90, 120] {
            let arc = ArcShapes.bezierArc(
                centre: Self.centre, radius: 100, from: 10, sweep: degrees, curves: 1)
            let measured = Self.radialError(of: arc, centre: Self.centre, radius: 100)
            let formula = ArcRecovery.bezierArcError(radius: 100, sweep: degrees * .pi / 180)
            #expect(abs(measured - formula) < 0.03 * formula)
        }
        // A quarter turn is off by 0.027 per cent of its radius.
        #expect(abs(ArcRecovery.bezierArcError(radius: 1, sweep: .pi / 2) - 2.7253e-4) < 1e-6)
        // A sweep over a half turn is no worse than one of a half turn, and it is not a number
        // that blows up.
        #expect(
            ArcRecovery.bezierArcError(radius: 1, sweep: 5)
                == ArcRecovery.bezierArcError(radius: 1, sweep: .pi))
    }

    @Test("the bound is the usual arc's error and 3.5 noises")
    func bound() {
        let error = ArcRecovery.bezierArcError(radius: 20, sweep: 1)
        let bound = ArcRecovery.singleCurveBound(radius: 20, sweep: 1, sigma: 0.002)
        #expect(abs(bound - (error + 0.007)) < 1e-12)
        #expect(ArcRecovery.singleCurveBound(radius: 20, sweep: -1, sigma: 0.002) == bound)
    }

    /// The options that hold a single curve to the bound, at its usual 3.5 noises.
    static let bounded = PDF.ArcFitting(singleCurveNoises: 3.5)

    /// A curve of the ellipse of semi-axes 100 and 80 points: 40 degrees of its parameter from 60.
    ///
    /// Its circle leaves 0.0116 mm over, within the 0.017 that a run of curves is held to, and
    /// far over the 0.0018 of a curve drawn as an arc.
    static let ellipticalPiece = JointPrecisionTests.ellipticalArc(
        centre: centre, a: 100, b: 80, from: 60, sweep: 40, curves: 1)

    @Test("a single curve drawn as an arc is an arc, rounded or not")
    func arcStays() throws {
        let arc = ArcShapes.bezierArc(
            centre: Self.centre, radius: 113, from: 10, sweep: 60, curves: 1)
        let exact = try SplineChainTests.fitted(arc, Self.bounded)
        #expect(exact.fits.count == 1 && exact.drawing.counts.spline == 0)
        let rounded = try SplineChainTests.fitted(
            JointPrecisionTests.rounded(arc, to: 0.001), Self.bounded)
        #expect(rounded.fits.count == 1)
    }

    @Test("a single curve that is a piece of an ellipse is no arc, and stays a curve")
    func ellipticalPieceIsNoArc() throws {
        let fitted = try SplineChainTests.fitted(Self.ellipticalPiece, Self.bounded)
        #expect(fitted.fits.isEmpty)
        #expect(fitted.drawing.counts.spline == 1)
    }

    @Test("by default the same piece is an arc, held to the tolerance")
    func offByDefault() throws {
        #expect(PDF.ArcFitting().singleCurveNoises == nil)
        let fitted = try SplineChainTests.fitted(Self.ellipticalPiece)
        #expect(fitted.fits.count == 1)
        #expect(fitted.drawing.counts.spline == 0)
    }

    @Test("the same piece is an arc to a writer whose noise says so")
    func noisyWriterTakesIt() throws {
        let fitted = try SplineChainTests.fitted(
            Self.ellipticalPiece,
            PDF.ArcFitting(coordinateNoise: 0.01, singleCurveNoises: 3.5))
        #expect(fitted.fits.count == 1)
    }

    @Test("two curves of one ellipse are held to the tolerance, as they were")
    func twoCurvesAreNotHeldToTheBound() throws {
        // A run of two curves sees the circle at more places: the bound is for one curve.
        let arc = ArcShapes.bezierArc(
            centre: Self.centre, radius: 113, from: 10, sweep: 120, curves: 2)
        let fitted = try SplineChainTests.fitted(arc, Self.bounded)
        #expect(fitted.fits.count == 1)
    }
}

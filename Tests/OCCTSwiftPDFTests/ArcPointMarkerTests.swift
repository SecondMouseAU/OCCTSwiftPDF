import Foundation
import Testing

@testable import OCCTSwiftPDF

/// Which fitted circles `PDF.compareArcs` takes for a `POINT` of the reference, which Jw_cad
/// prints as a small circle: those whose centre is where the point is placed (issue 111).
@Suite("Circle on a reference point")
struct ArcPointMarkerTests {
    static let placement = ArcComparisonTests.placement

    /// A reference `POINT` that lies `shift` millimetres on the paper from the centre of `fit`.
    static func point(by fit: PDF.ArcFit, shift: Double) -> DXF.Entity {
        .point(
            at: ArcComparisonTests.reference(of: DXF.Point(fit.center.x + shift, fit.center.y)),
            layer: "0", color: 7)
    }

    @Test("a circle is on a point within what a reference is placed apart by, and no further")
    func nearThePoint() throws {
        let fitted = try ArcComparisonTests.fitted()
        try #require(fitted.fits.count == 3)
        let small = fitted.fits[2]
        try #require(small.shape == .circle && small.radius < 1)
        /// The comparison with one point `shift` millimetres from the small circle's centre.
        func compared(_ shift: Double, within bound: Double = 0.5, onCircle: Double? = nil)
            -> PDF.ArcComparison
        {
            let reference = DXF.Drawing(entities: [Self.point(by: small, shift: shift)])
            guard let onCircle else {
                return PDF.compareArcs(
                    fitted, with: reference, placedBy: Self.placement, within: bound)
            }
            return PDF.compareArcs(
                fitted, with: reference, placedBy: Self.placement, within: bound,
                onCircle: onCircle)
        }
        // 0.19 mm is what the worst placed of the paired sheets has; 0.3 mm was a marker while
        // the reach of the search for circles (0.5 mm) was asked of points as well.
        for shift in [0, 0.1, 0.19, -0.19] {
            let result = compared(shift)
            #expect(result.pointMarkers == [2], "\(shift)")
            #expect(result.unmatchedFits == [0, 1], "\(shift)")
        }
        for shift in [0.21, 0.3, 0.45, -0.3] {
            let result = compared(shift)
            #expect(result.pointMarkers.isEmpty, "\(shift)")
            #expect(result.unmatchedFits == [0, 1, 2], "\(shift)")
        }
        // A wider reach for circles does not reach further for a point.
        #expect(compared(0.3, within: 2).pointMarkers.isEmpty)
        #expect(compared(0.19, within: 0.1).pointMarkers == [2])
        // A reference placed worse is the caller's to say, as for a circle.
        #expect(compared(0.3, onCircle: 0.4).pointMarkers == [2])
        #expect(compared(0.19, onCircle: 0.1).pointMarkers.isEmpty)
    }

    @Test("an arc about a point is not a marker, and a circle with a reference circle is matched")
    func onlyCirclesWithNoReference() throws {
        let fitted = try ArcComparisonTests.fitted()
        try #require(fitted.fits.count == 3)
        let arc = fitted.fits[1]
        let small = fitted.fits[2]
        try #require(arc.shape == .arc && small.shape == .circle)
        let result = PDF.compareArcs(
            fitted,
            with: DXF.Drawing(entities: [
                Self.point(by: arc, shift: 0), Self.point(by: small, shift: 0.05),
                ArcOnCircleTests.circle(by: small),
            ]),
            placedBy: Self.placement)
        #expect(result.pointMarkers.isEmpty)
        #expect(result.matches.map(\.fit) == [2])
        #expect(result.unmatchedFits == [0, 1])
    }
}

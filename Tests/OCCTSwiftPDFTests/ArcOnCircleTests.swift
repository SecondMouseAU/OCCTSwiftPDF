import Foundation
import Testing

@testable import OCCTSwiftPDF

/// Whether `PDF.compareArcs` takes a fit and a reference circle for one circle: by where the
/// fit's points are, not by how near the two centres and the two radii are (issue 99).
@Suite("Arc on the circle of its reference")
struct ArcOnCircleTests {
    static let placement = ArcComparisonTests.placement

    /// A reference circle whose centre on the paper is `shift` millimetres from the fit's and
    /// whose radius is `offset` millimetres more.
    static func circle(
        by fit: PDF.ArcFit, shift: (x: Double, y: Double) = (0, 0), offset: Double = 0
    ) -> DXF.Entity {
        let centre = DXF.Point(fit.center.x + shift.x, fit.center.y + shift.y)
        return .circle(
            center: ArcComparisonTests.reference(of: centre),
            radius: (fit.radius + offset) / Self.placement.scale, layer: "0", color: 7)
    }

    /// A reference arc of the fit's angles, its centre and radius moved likewise.
    static func arc(
        by fit: PDF.ArcFit, shift: (x: Double, y: Double) = (0, 0), offset: Double = 0
    ) -> DXF.Entity {
        let centre = DXF.Point(fit.center.x + shift.x, fit.center.y + shift.y)
        let turn = Self.placement.rotationDeg
        return .arc(
            center: ArcComparisonTests.reference(of: centre),
            radius: (fit.radius + offset) / Self.placement.scale,
            startDeg: fit.startDeg - turn, endDeg: fit.endDeg - turn, layer: "0", color: 7)
    }

    /// The farthest of 20,000 points along the fit from the circle, counted one by one.
    static func counted(_ fit: PDF.ArcFit, _ centre: DXF.Point2, _ radius: Double) -> Double {
        var worst = 0.0
        let steps = 20_000
        for step in 0...steps {
            let degrees: Double = fit.startDeg + fit.sweepDeg * Double(step) / Double(steps)
            let point = fit.point(atDeg: degrees)
            let from = DXF.Point2(point.x, point.y).distance(to: centre)
            worst = max(worst, abs(from - radius))
        }
        return worst
    }

    @Test("the farthest point of a fit from a circle is found as counting along it finds it")
    func farthest() throws {
        let fitted = try ArcComparisonTests.fitted()
        try #require(fitted.fits.count == 3)
        let circle = fitted.fits[0]
        let arc = fitted.fits[1]
        try #require(circle.shape == .circle && arc.shape == .arc)
        // About one centre the two circles are apart by their radii, all the way round.
        let same = DXF.Point2(circle.center.x, circle.center.y)
        #expect(
            abs(PDF.farthest(of: circle, fromCircleAt: same, radius: circle.radius + 0.3) - 0.3)
                < 1e-12)
        // A whole circle reaches the line through the centres on both sides: the distance
        // between them and the difference of the radii together.
        let moved = DXF.Point2(circle.center.x + 0.12, circle.center.y - 0.05)
        let whole = PDF.farthest(of: circle, fromCircleAt: moved, radius: circle.radius - 0.04)
        #expect(abs(whole - (0.13 + 0.04)) < 1e-9, "\(whole)")
        // An arc reaches it where its angles do, so every direction of the other centre is
        // tried, for a larger and a smaller radius.
        var seen: [Double] = []
        for direction in stride(from: 0.0, to: 360, by: 15) {
            for offset in [-0.3, 0, 0.25] {
                let angle: Double = direction * Double.pi / 180
                let centre = DXF.Point2(
                    arc.center.x + 0.4 * cos(angle), arc.center.y + 0.4 * sin(angle))
                let found = PDF.farthest(of: arc, fromCircleAt: centre, radius: arc.radius + offset)
                let counted = Self.counted(arc, centre, arc.radius + offset)
                #expect(abs(found - counted) < 1e-6, "\(direction) \(offset): \(found) \(counted)")
                seen.append(found)
            }
        }
        // The directions differ: from the two errors against one another to their sum.
        #expect((seen.min() ?? 1) < 0.15 && (seen.max() ?? 0) > 0.65)
    }

    @Test("the farthest point of an arc through 0 degrees is found as counting along it finds it")
    func farthestThroughZero() {
        // From 300 degrees round to 60, and the other way about from 60 to 300: the two reach
        // the line through the centres in different places, each across 0 or not.
        var seen: [Double] = []
        for (start, end) in [(300.0, 60.0), (60.0, 300.0), (350.0, 10.0), (0.0, 180.0)] {
            let arc = PDF.ArcFit(
                entityIndex: 0, shape: .arc, input: .lines, center: DXF.Point(50, 40), radius: 10,
                startDeg: start, endDeg: end, maxResidual: 0, rmsResidual: 0, stepRatio: 1,
                segments: 24, sources: [], lineWidth: 0.1)
            let sweep: Double = start < end ? end - start : end - start + 360
            #expect(abs(arc.sweepDeg - sweep) < 1e-9, "\(start) \(end)")
            for direction in stride(from: 0.0, to: 360, by: 15) {
                for offset in [-0.3, 0, 0.25] {
                    let angle: Double = direction * Double.pi / 180
                    let centre = DXF.Point2(
                        arc.center.x + 0.4 * cos(angle), arc.center.y + 0.4 * sin(angle))
                    let found = PDF.farthest(
                        of: arc, fromCircleAt: centre, radius: arc.radius + offset)
                    let counted = Self.counted(arc, centre, arc.radius + offset)
                    #expect(
                        abs(found - counted) < 1e-6,
                        "\(start) \(end) \(direction) \(offset): \(found) \(counted)")
                    seen.append(found)
                }
            }
        }
        #expect(seen.count == 4 * 24 * 3)
        #expect((seen.min() ?? 1) < 0.15 && (seen.max() ?? 0) > 0.65)
    }

    @Test("a reference placed worse than the tolerance is matched where the caller widens it")
    func widened() throws {
        let fitted = try ArcComparisonTests.fitted()
        try #require(fitted.fits.count == 3)
        let fit = fitted.fits[0]
        try #require(fit.shape == .circle)
        // The same circle, 0.3 mm to one side: within the bound of 0.5 in centre and radius,
        // and 0.3 mm from the fit where the two are furthest apart.
        let moved = DXF.Drawing(entities: [Self.circle(by: fit, shift: (0.3, 0))])
        let usual = PDF.compareArcs(fitted, with: moved, placedBy: Self.placement)
        #expect(usual.onCircle == PDF.onCircleTolerance)
        #expect(usual.unmatchedFits.contains(0))
        #expect(!usual.matches.contains { $0.fit == 0 })
        #expect(usual.unmatchedReference.map(\.index) == [0])
        let wide = PDF.compareArcs(fitted, with: moved, placedBy: Self.placement, onCircle: 0.4)
        #expect(wide.onCircle == 0.4)
        let match = try #require(wide.matches.first { $0.fit == 0 })
        #expect(abs(match.centreError - 0.3) < 0.01 && abs(match.radiusError) < 0.01)
        #expect(wide.unmatchedReference.isEmpty)
        // Narrowed, the circle 0.12 mm small that the default takes is not taken.
        let small = DXF.Drawing(entities: [Self.circle(by: fit, offset: -0.12)])
        let narrow = PDF.compareArcs(fitted, with: small, placedBy: Self.placement, onCircle: 0.1)
        #expect(narrow.unmatchedFits.contains(0))
        #expect(PDF.compareArcs(fitted, with: small, placedBy: Self.placement).matches.count == 1)
    }

    @Test("a circle recovered from dashes is matched by the same rule, and the same parameter")
    func dashed() throws {
        let fitted = try FittedDrawingTests.page(DashedArcTests.circle)
            .fittedDrawing(DashedArcTests.merged)
        let arc = try #require(fitted.dashedArcs.first)
        try #require(fitted.dashedArcs.count == 1 && arc.shape == .circle)
        let asDrawn = PDF.Placement(scale: 1, rotationDeg: 0, translationX: 0, translationY: 0)
        /// The comparison with a reference circle about the same centre, `offset` larger.
        func compared(_ offset: Double, onCircle: Double? = nil) -> PDF.ArcComparison {
            let reference = DXF.Drawing(entities: [
                .circle(center: arc.center, radius: arc.radius + offset, layer: "0", color: 7)
            ])
            guard let onCircle else {
                return PDF.compareDashedArcs(fitted, with: reference, placedBy: asDrawn)
            }
            return PDF.compareDashedArcs(
                fitted, with: reference, placedBy: asDrawn, onCircle: onCircle)
        }
        #expect(compared(0).matches.map(\.fit) == [0])
        #expect(compared(0.1).matches.map(\.fit) == [0])
        // 0.3 mm outside is within the bound of 0.5 and off the circle.
        let outside = compared(0.3)
        #expect(outside.matches.isEmpty && outside.unmatchedFits == [0])
        #expect(outside.unmatchedReference.count == 1)
        let wide = compared(0.3, onCircle: 0.4)
        #expect(wide.matches.map(\.fit) == [0] && wide.onCircle == 0.4)
    }

    @Test("a circle a little inside or outside the fit's, about the same centre, is not its match")
    func concentricNeighbour() throws {
        let fitted = try ArcComparisonTests.fitted()
        try #require(fitted.fits.count == 3)
        let fit = fitted.fits[0]
        // 0.3 mm more in radius is within the bound of 0.5 on the centre and on the radius,
        // which was all that was asked: every point of the fit is 0.3 mm from that circle.
        for offset in [0.3, -0.3] {
            let alone = PDF.compareArcs(
                fitted, with: DXF.Drawing(entities: [Self.circle(by: fit, offset: offset)]),
                placedBy: Self.placement)
            #expect(alone.unmatchedFits.contains(0), "\(offset)")
            #expect(!alone.matches.contains { $0.fit == 0 })
            #expect(alone.unmatchedReference.map(\.index) == [0])
        }
        // What the same circle can be out by is still a match: 0.12 mm in radius, which is
        // what Acrobat PDFWriter draws a circle small by, and 0.06 in centre.
        let near = PDF.compareArcs(
            fitted,
            with: DXF.Drawing(entities: [Self.circle(by: fit, shift: (0.06, 0), offset: 0.12)]),
            placedBy: Self.placement)
        let match = try #require(near.matches.first { $0.fit == 0 })
        #expect(abs(match.radiusError + 0.12) < 0.01 && abs(match.centreError - 0.06) < 0.01)
        #expect(near.unmatchedReference.isEmpty)
    }

    @Test("an arc whose centre and radius are out, but whose points are on the circle, is a match")
    func fittingError() throws {
        let fitted = try ArcComparisonTests.fitted()
        try #require(fitted.fits.count == 3)
        let fit = fitted.fits[1]
        try #require(fit.shape == .arc && abs(fit.sweepDeg - 90) < 1)
        // The reference's circle touches the arc at its middle from a centre 0.35 mm further
        // back, with 0.35 mm more of radius: what a short arc leaves open of its circle. The
        // ends of the fit are 0.35 * (1 - cos 45) = 0.10 mm inside it.
        let middle: Double = (fit.startDeg + fit.sweepDeg / 2) * Double.pi / 180
        let back = (x: -0.35 * cos(middle), y: -0.35 * sin(middle))
        let own = Self.arc(by: fit, shift: back, offset: 0.35)
        let alone = PDF.compareArcs(
            fitted, with: DXF.Drawing(entities: [own]), placedBy: Self.placement)
        let match = try #require(alone.matches.first { $0.fit == 1 })
        #expect(abs(match.centreError - 0.35) < 0.01 && abs(match.radiusError + 0.35) < 0.01)
        // An arc about the fit's own centre with 0.3 mm more of radius is nearer in centre
        // and radius (0.3 against 0.7), and was the one taken; the fit is 0.3 mm from it all
        // along, so it is taken no more, in either order of the file.
        let neighbour = Self.arc(by: fit, offset: 0.3)
        for (entities, expected) in [([neighbour, own], 1), ([own, neighbour], 0)] {
            let result = PDF.compareArcs(
                fitted, with: DXF.Drawing(entities: entities), placedBy: Self.placement)
            let paired = try #require(result.matches.first { $0.fit == 1 })
            #expect(paired.reference == expected)
            #expect(result.unmatchedReference.map(\.index) == [1 - expected])
        }
        // Of two circles the fit is on, it has the nearer in centre and radius, as it always
        // had: one about its own centre with 0.15 mm more of radius, before the first.
        let nearer = Self.arc(by: fit, offset: 0.15)
        for (entities, expected) in [([nearer, own], 0), ([own, nearer], 1)] {
            let both = PDF.compareArcs(
                fitted, with: DXF.Drawing(entities: entities), placedBy: Self.placement)
            #expect(both.matches.first { $0.fit == 1 }?.reference == expected)
        }
    }
}

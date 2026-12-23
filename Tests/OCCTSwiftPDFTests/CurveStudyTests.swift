import Foundation
import Testing

@testable import OCCTSwiftPDF

/// The synthetic study of how far a circle is told from a curve that is not one.
@Suite("Curve study")
struct CurveStudyTests {
    static func cells(aspects: [Double], drawn: PDF.CurveStudy.Drawn) -> [PDF.CurveStudy.Cell] {
        PDF.CurveStudy.run(
            drawn: [drawn], grids: [0.0212], radii: [20], aspects: aspects, sweepsDeg: [120],
            trials: 8, seed: 3)
    }

    @Test("a circle drawn as curves or as chords is accepted, an ellipse of aspect 0.6 is not")
    func circleAgainstEllipse() {
        for drawn in PDF.CurveStudy.Drawn.allCases {
            let found = Self.cells(aspects: [1, 0.6], drawn: drawn)
            #expect(found.count == 2)
            guard found.count == 2 else { continue }
            #expect(found[0].tested == 8 && found[1].tested == 8)
            #expect(found[0].accepted == 1)
            #expect(found[1].accepted == 0)
            #expect(found[1].medianVariation > 0.05)
            #expect(found[0].medianVariation < found[1].medianVariation)
        }
    }

    @Test("the same seed gives the same cells")
    func repeats() {
        let a = Self.cells(aspects: [0.9], drawn: .chords)
        let b = Self.cells(aspects: [0.9], drawn: .chords)
        #expect(a.count == 1 && b.count == 1)
        guard let x = a.first, let y = b.first else { return }
        #expect(x.medianChiSquare == y.medianChiSquare)
        #expect(x.medianRadiusSigma == y.medianRadiusSigma)
        #expect(x.accepted == y.accepted)
    }

    @Test("a point's grid rounds it to the grid, and no grid leaves it alone")
    func drawing() {
        let rounded = PDF.CurveStudy.drawing(
            .chords, radius: 20, aspect: 1, start: 0, sweep: .pi / 2, offset: SIMD2(10.003, 7.007),
            grid: 0.5)
        for element in rounded {
            for point in [element.start, element.end] {
                #expect(abs(point.x / 0.5 - (point.x / 0.5).rounded()) < 1e-9)
                #expect(abs(point.y / 0.5 - (point.y / 0.5).rounded()) < 1e-9)
            }
        }
        let curves = PDF.CurveStudy.drawing(
            .curves, radius: 20, aspect: 1, start: 0, sweep: .pi, offset: .zero, grid: 0)
        #expect(curves.count == 2 && curves.allSatisfy { $0.isCurve })
        // The ends meet.
        #expect(curves[0].end == curves[1].start)
    }
}

// Page+SplineChains.swift
// OCCTSwiftPDF
//
// A chain of Bezier curves, two or more, that no circle or arc took, as one B-spline: where the
// writer cut one smooth curve into pieces, the drawing has the curve. The spline is the curves
// exactly (`BezierChain`); the sampled fit (`BSplineFit`) was tried for this and needs more control
// points than the curves have where the curves are exact, so it is not used.

import Foundation

extension PDF.Page {
    /// The chain of curves that starts at `index` of `segments`, as one spline, or `nil` where it
    /// is under two curves.
    ///
    /// `start` is where the segment at `index` starts, and `owners` says, for each segment, the arc
    /// that took it or `-1`: a curve an arc took ends the chain.
    func splineChain(
        _ segments: [PDF.Segment], from index: Int, start: CGPoint, owners: [Int32]?,
        _ options: PDF.ArcFitting
    ) -> (spline: BSpline2D, curves: Int, report: PDF.CurveChain)? {
        let transform = toPaper
        func paper(_ p: CGPoint) -> SIMD2<Double> {
            let q = p.applying(transform)
            return SIMD2(q.x, q.y)
        }
        var elements: [ArcElement] = []
        var from = paper(start)
        var end = index
        while end < segments.count, owners.map({ $0[end] < 0 }) ?? true,
            case .curve(let c1, let c2, let to) = segments[end]
        {
            elements.append(.curve(from, paper(c1), paper(c2), paper(to)))
            from = paper(to)
            end += 1
        }
        guard elements.count >= 2, let spline = BezierChain.spline(elements) else { return nil }
        var report = PDF.CurveChain(
            entityIndex: 0, curves: elements.count, controlPoints: spline.control.count,
            sources: [])
        // The test reads the chain's samples, at their distance along it.
        var points = [elements[0].start]
        for element in elements { points += element.samples }
        var positions = [0.0]
        for (a, b) in zip(points, points.dropFirst()) {
            let d = b - a
            positions.append(positions[positions.count - 1] + (d.x * d.x + d.y * d.y).squareRoot())
        }
        if let test = CircleTest.run(
            points: points, positions: positions, length: positions[positions.count - 1],
            sigma: options.coordinateNoise ?? 0.0005)
        {
            report.isCircular = test.isCircular
            report.radius = test.circle.radius
            report.radiusSigma = test.radiusSigma
            report.curvatureVariation = test.curvatureVariation
            report.chiSquare = test.chiSquare
        }
        return (spline, elements.count, report)
    }
}

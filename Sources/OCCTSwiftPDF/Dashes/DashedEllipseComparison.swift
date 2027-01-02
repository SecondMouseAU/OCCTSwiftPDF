// DashedEllipseComparison.swift
// OCCTSwiftPDF
//
// Spike tooling: how the ellipses recovered from dashes compare with a reference drawing of the
// same sheet, by coordinates.

import Foundation
import SwiftDXF

extension PDF {
    /// Measurement tooling, not part of the reader: what `reference` has along each ellipse
    /// of ``FittedDrawing/dashedEllipses``, one ``DashedEllipseMatch`` for each, in their
    /// order.
    ///
    /// A chord is a line of the reference, or a straight side of one of its polylines, whose
    /// two ends lie within `bound` millimetres on the paper of the ellipse and that is no
    /// longer than the semi-minor axis, so that a line across the ellipse is not one. A
    /// reference `ELLIPSE` is the same ellipse where its centre and the ends of its axes are
    /// within `bound` of the recovered one's.
    public static func compareDashedEllipses(
        _ fitted: FittedDrawing, with reference: DXF.Drawing, placedBy location: Placement,
        within bound: Double = 0.05
    ) -> [DashedEllipseMatch] {
        guard !fitted.dashedEllipses.isEmpty else { return [] }
        let placement = Similarity(
            scale: location.scale, rotation: location.rotationDeg * .pi / 180,
            tx: location.translationX, ty: location.translationY)
        func placed(_ p: DXF.Point) -> SIMD2<Double> {
            let q = placement.apply(DXF.Point2(p.x, p.y))
            return SIMD2(q.x, q.y)
        }
        var sides: [(SIMD2<Double>, SIMD2<Double>)] = []
        var ovals: [(index: Int, ellipse: Ellipse)] = []
        for (index, entity) in reference.entities.enumerated() {
            switch entity {
            case .line(let a, let b, _, _):
                sides.append((placed(a), placed(b)))
            case .polyline(let vertices, let closed, _, _):
                let ring = closed && vertices.count >= 2 ? vertices + [vertices[0]] : vertices
                for (v, w) in zip(ring, ring.dropFirst()) where abs(v.bulge) < 1e-12 {
                    sides.append((placed(v.point), placed(w.point)))
                }
            case .ellipse(let c, let major, let ratio, let start, let end, _, _):
                let sweep = end - start
                guard abs(abs(sweep) - 2 * .pi) < 1e-6 || abs(sweep) < 1e-9 else { continue }
                let centre = placed(c)
                let tip = placed(DXF.Point(c.x + major.x, c.y + major.y)) - centre
                let length = (tip.x * tip.x + tip.y * tip.y).squareRoot()
                guard length > 0, ratio > 0 else { continue }
                ovals.append(
                    (
                        index,
                        Ellipse(
                            centre: centre, major: length, minor: length * min(ratio, 1),
                            angle: atan2(tip.y, tip.x))
                    ))
            default: break
            }
        }
        return fitted.dashedEllipses.enumerated().map { position, found in
            let ellipse = Ellipse(
                centre: SIMD2(found.center.x, found.center.y), major: found.semiMajor,
                minor: found.semiMinor, angle: atan2(found.majorAxis.y, found.majorAxis.x))
            let reach = found.semiMajor + bound
            func near(_ p: SIMD2<Double>) -> Bool {
                abs(p.x - ellipse.centre.x) <= reach && abs(p.y - ellipse.centre.y) <= reach
                    && abs(ellipse.deviation(of: p)) <= bound
            }
            var ends: [SIMD2<Double>] = []
            for (a, b) in sides
            where DashStroke.distance(a, b) <= found.semiMinor && near(a) && near(b) {
                ends.append(a)
                ends.append(b)
            }
            // A chord starts where the one before it ended: an end is counted once.
            let unique = DistinctPoints.of(ends.sorted { ($0.x, $0.y) < ($1.x, $1.y) }).points
            let distances = unique.map { abs(ellipse.deviation(of: $0)) }.sorted()
            let parameters = unique.map { EllipseTest.normalised(ellipse.parameter(of: $0)) }
                .sorted()
            var widest = 2 * Double.pi
            if let first = parameters.first, let last = parameters.last {
                widest = first + 2 * .pi - last
                for (a, b) in zip(parameters, parameters.dropFirst()) {
                    widest = max(widest, b - a)
                }
            }
            let axes = [0, Double.pi / 2, .pi, 1.5 * .pi]
            let same = ovals.first { other in
                let d = other.ellipse.centre - ellipse.centre
                guard (d.x * d.x + d.y * d.y).squareRoot() <= bound else { return false }
                return axes.allSatisfy {
                    abs(ellipse.deviation(of: other.ellipse.point(atParameter: $0))) <= bound
                }
            }
            return DashedEllipseMatch(
                ellipse: position, ends: unique.count, maxDistance: distances.last ?? 0,
                medianDistance: distances.isEmpty ? 0 : distances[distances.count / 2],
                widestGapDeg: widest * 180 / .pi, referenceEllipse: same?.index)
        }
    }
}

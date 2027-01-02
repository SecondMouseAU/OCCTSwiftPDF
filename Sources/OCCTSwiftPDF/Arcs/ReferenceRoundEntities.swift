// ReferenceRoundEntities.swift
// OCCTSwiftPDF
//
// Spike tooling: the circles a reference draws as something other than a `CIRCLE` or an `ARC`.
// `compareArcs` pairs a fit with those two kinds alone, so a circle the reference holds as an
// `ELLIPSE` of equal axes or as a polyline with bulges has no match; it is not a circle the
// reference lacks, though (issue 149: `ArcComparison.otherRoundsInReach`).

import Foundation
import SwiftDXF

extension PDF {
    /// A circle, or part of one, that a reference draws as an `ELLIPSE` or in a polyline.
    struct ReferenceRoundEntity {
        /// The centre, placed on the paper.
        var centre: DXF.Point2
        /// The radius, in millimetres on the paper.
        var radius: Double

        /// How far the ratio of the axes of an `ELLIPSE` may be from 1 for it to be a circle.
        static let equalAxes = 0.001

        /// The circles `reference` draws as an `ELLIPSE` whose axes are equal within
        /// ``equalAxes``, whatever its span, and as the bulged segments of its polylines,
        /// placed by `placement`.
        static func all(
            of reference: DXF.Drawing, placedBy placement: Similarity
        ) -> [ReferenceRoundEntity] {
            var out: [ReferenceRoundEntity] = []
            for entity in reference.entities {
                switch entity {
                case .ellipse(let centre, let major, let ratio, _, _, _, _):
                    let radius: Double = hypot(major.x, major.y)
                    guard abs(ratio - 1) <= equalAxes, radius > 0, radius.isFinite else {
                        continue
                    }
                    out.append(
                        ReferenceRoundEntity(
                            centre: placement.apply(DXF.Point2(centre.x, centre.y)),
                            radius: radius * placement.scale))
                case .polyline(let vertices, let closed, _, _):
                    let ring = closed && vertices.count >= 2 ? vertices + [vertices[0]] : vertices
                    for (from, to) in zip(ring, ring.dropFirst()) {
                        guard
                            let round = bulged(
                                from: DXF.Point2(from.point.x, from.point.y),
                                to: DXF.Point2(to.point.x, to.point.y), bulge: from.bulge)
                        else { continue }
                        out.append(
                            ReferenceRoundEntity(
                                centre: placement.apply(round.centre),
                                radius: round.radius * placement.scale))
                    }
                default: break
                }
            }
            return out
        }

        /// The circle of a polyline's segment from `from` to `to` with the bulge `bulge` (the
        /// tangent of a quarter of the angle it turns through, positive to the left), in
        /// the reference's own units, or `nil` for a straight segment.
        static func bulged(
            from: DXF.Point2, to: DXF.Point2, bulge: Double
        ) -> ReferenceRoundEntity? {
            let chord: Double = from.distance(to: to)
            guard abs(bulge) >= 1e-12, bulge.isFinite, chord > 0, chord.isFinite else {
                return nil
            }
            let radius: Double = chord * (1 + bulge * bulge) / (4 * abs(bulge))
            // The centre is on the left of the chord for a bulge under 1 to the left.
            let along: Double = chord * (1 - bulge * bulge) / (4 * bulge)
            let midX: Double = (from.x + to.x) / 2
            let midY: Double = (from.y + to.y) / 2
            let normalX: Double = -(to.y - from.y) / chord
            let normalY: Double = (to.x - from.x) / chord
            return ReferenceRoundEntity(
                centre: DXF.Point2(midX + along * normalX, midY + along * normalY),
                radius: radius)
        }
    }
}

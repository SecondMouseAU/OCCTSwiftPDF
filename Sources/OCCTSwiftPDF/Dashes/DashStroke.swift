// DashStroke.swift
// OCCTSwiftPDF
//
// One stroke that could be a dash of a dashed line drawn stroke by stroke: a straight, solid
// piece of the drawing, with what it must share with the strokes beside it.

import Foundation
import SwiftDXF

/// A straight solid stroke of a page's drawing, in millimetres on the paper.
struct DashStroke {
    /// What the strokes of one dashed line share.
    struct Style: Equatable {
        var layer: String
        var colour: Int
        /// The stroke width, in millimetres on the paper.
        var width: Double
        /// The Form XObjects the stroke was reached through (`DXF.Identity.via`): the dashes of
        /// one line are drawn in one place, and a merged line can say only one.
        var forms: [String] = []

        static func == (a: Style, b: Style) -> Bool {
            a.layer == b.layer && a.colour == b.colour && a.forms == b.forms
                && abs(a.width - b.width) <= 1e-6 * max(a.width, b.width, 1e-6)
        }
    }

    /// The index of the entity in the drawing.
    var entity: Int
    /// The place of the operator that painted it among the page's operators
    /// (`PDF.Source.operatorIndex`).
    var order = 0
    /// The ends, as drawn.
    var a: SIMD2<Double>
    var b: SIMD2<Double>
    var style: Style

    var length: Double { Self.distance(a, b) }

    /// Whether the stroke has no length: a move and a line to the same point, which is how a
    /// writer draws a dash that the page's grid rounds to nothing and the end of a line whose
    /// last dash is cut to nothing.
    var isPoint: Bool { a == b }

    static func distance(_ p: SIMD2<Double>, _ q: SIMD2<Double>) -> Double {
        let d = q - p
        return (d.x * d.x + d.y * d.y).squareRoot()
    }

    /// The stroke `entity` is, if it is a line or an open polyline that runs straight.
    ///
    /// A printer driver ends a stroke with a second point on its last one, or a device step
    /// beside it, so the last dash of a line is often a polyline of three points. A polyline is
    /// straight where every vertex is within `tolerance` of the line from its first vertex to
    /// the one farthest from it, and it never doubles back by more than that; its ends are then
    /// those two.
    init?(
        _ entity: DXF.Entity, index: Int, width: Double, forms: [String] = [], order: Int = 0,
        tolerance: Double
    ) {
        switch entity {
        case .line(let a, let b, let layer, let colour):
            self.init(
                entity: index, a: SIMD2(a.x, a.y), b: SIMD2(b.x, b.y),
                style: Style(layer: layer, colour: colour, width: width, forms: forms))
        case .polyline(let vertices, let closed, let layer, let colour):
            guard !closed, vertices.count >= 2, vertices.allSatisfy({ $0.bulge == 0 }) else {
                return nil
            }
            let points = vertices.map { SIMD2($0.point.x, $0.point.y) }
            let start = points[0]
            var far = start
            var reach = 0.0
            for point in points {
                let d = Self.distance(start, point)
                if d > reach {
                    reach = d
                    far = point
                }
            }
            guard reach > 0 else {
                // Every vertex on one point: a stroke of no length, as a `LINE` of none is.
                self.init(
                    entity: index, a: start, b: start,
                    style: Style(layer: layer, colour: colour, width: width, forms: forms))
                break
            }
            let u = (far - start) / reach
            var along = 0.0
            for point in points {
                let d = point - start
                guard abs(d.x * u.y - d.y * u.x) <= tolerance else { return nil }
                let t = d.x * u.x + d.y * u.y
                guard t >= along - tolerance else { return nil }
                along = max(along, t)
            }
            self.init(
                entity: index, a: start, b: far,
                style: Style(layer: layer, colour: colour, width: width, forms: forms))
        default:
            return nil
        }
        guard a.x.isFinite, a.y.isFinite, b.x.isFinite, b.y.isFinite else { return nil }
        self.order = order
    }

    init(entity: Int, a: SIMD2<Double>, b: SIMD2<Double>, style: Style) {
        self.entity = entity
        self.a = a
        self.b = b
        self.style = style
    }
}

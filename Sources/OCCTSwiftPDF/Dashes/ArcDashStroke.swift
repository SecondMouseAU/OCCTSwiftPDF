// ArcDashStroke.swift
// OCCTSwiftPDF
//
// One stroke that could be a dash of a dashed circle or arc drawn stroke by stroke: a solid line
// or open polyline of the drawing, as the points it was drawn through.

import Foundation
import SwiftDXF

/// A solid line or open polyline of a page's drawing, in millimetres on the paper.
///
/// A writer that flattens its curves draws a dash of an arc as a chord or as a few chords, so the
/// stroke is its vertices; whether they lie on a circle is asked of the run, since one short dash
/// does not say which circle it is on.
struct ArcDashStroke {
    /// The index of the entity in the drawing.
    var entity: Int
    /// The place of the operator that painted it among the page's operators.
    var order = 0
    /// The vertices as drawn, each once where the writer repeated one: two or more, or one
    /// for a stroke of no length.
    var points: [SIMD2<Double>]
    var style: DashStroke.Style

    /// The length along the vertices.
    var length: Double {
        zip(points, points.dropFirst()).reduce(0) { $0 + DashStroke.distance($1.0, $1.1) }
    }

    /// Whether the stroke has no length: every vertex on one point.
    var isPoint: Bool { points.count == 1 }

    /// The stroke `entity` is, if it is a line or an open polyline of straight segments.
    init?(
        _ entity: DXF.Entity, index: Int, width: Double, forms: [String] = [], order: Int = 0
    ) {
        let drawn: [SIMD2<Double>]
        let layer: String
        let colour: Int
        switch entity {
        case .line(let a, let b, let itsLayer, let itsColour):
            drawn = [SIMD2(a.x, a.y), SIMD2(b.x, b.y)]
            layer = itsLayer
            colour = itsColour
        case .polyline(let vertices, let closed, let itsLayer, let itsColour):
            guard !closed, vertices.allSatisfy({ $0.bulge == 0 }) else { return nil }
            drawn = vertices.map { SIMD2($0.point.x, $0.point.y) }
            layer = itsLayer
            colour = itsColour
        default:
            return nil
        }
        var points: [SIMD2<Double>] = []
        for point in drawn {
            guard point.x.isFinite, point.y.isFinite else { return nil }
            if points.last != point { points.append(point) }
        }
        guard !points.isEmpty else { return nil }
        self.entity = index
        self.order = order
        self.points = points
        style = DashStroke.Style(layer: layer, colour: colour, width: width, forms: forms)
    }
}

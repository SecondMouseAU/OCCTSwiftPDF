// CurveSampler.swift
// TypedScoring
//
// An entity of a DXF.Drawing as sampled curves, with the parameters of a circle or ellipse.

import SwiftDXF
import simd

/// One curve of an entity: a whole entity, or one segment of a polyline.
public struct EntityCurve: Sendable {
    public var curve: SampledCurve
    /// The parameters of a circle, arc or ellipse; `nil` for a line or spline.
    public var conic: ConicShape?
    /// The kind the entity's type says, before what a truth or recovered drawing adds to it.
    public var kind: CurveKind
}

/// Samples the entities of a drawing.
public struct CurveSampler: Sendable {
    /// The longest piece of a sampled curve.
    public var spacing: Double
    /// How far a flattened spline may be from the spline.
    public var flatness: Double

    public init(spacing: Double = 0.1, flatness: Double = 0.0005) {
        self.spacing = spacing
        self.flatness = flatness
    }

    /// The curves of an entity: none for text, points and the like, one per segment for a
    /// polyline.
    public func curves(of entity: DXF.Entity) -> [EntityCurve] {
        switch entity {
        case .line(let a, let b, _, _):
            return [line(xy(a), xy(b))]
        case .polyline(let vertices, let closed, _, _):
            return polyline(vertices, closed: closed)
        case .circle(let c, let r, _, _):
            return [round(xy(c), r, from: 0, sweep: 360, kind: .circle)]
        case .arc(let c, let r, let start, let end, _, _):
            var sweep = (end - start).truncatingRemainder(dividingBy: 360)
            if sweep <= 1e-9 { sweep += 360 }
            return [round(xy(c), r, from: start, sweep: sweep, kind: .arc)]
        case .ellipse(let c, let major, let ratio, let start, let end, _, _):
            return [ellipse(xy(c), xy(major), ratio, start: start, end: end)]
        case .spline(let spline):
            let points = spline.flattened(tolerance: flatness).map(xy)
            return [
                EntityCurve(
                    curve: SampledCurve(points: points, spacing: spacing), conic: nil,
                    kind: .spline)
            ]
        default:
            return []
        }
    }

    private func xy(_ p: DXF.Point) -> SIMD2<Double> { SIMD2(p.x, p.y) }

    private func line(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> EntityCurve {
        EntityCurve(
            curve: SampledCurve(points: [a, b], spacing: spacing), conic: nil, kind: .line)
    }

    private func polyline(_ vertices: [DXF.PolyVertex], closed: Bool) -> [EntityCurve] {
        guard vertices.count > 1 else { return [] }
        var result: [EntityCurve] = []
        let count = closed ? vertices.count : vertices.count - 1
        for index in 0..<count {
            let from = vertices[index]
            let a = xy(from.point)
            let b = xy(vertices[(index + 1) % vertices.count].point)
            guard from.bulge != 0 else {
                result.append(line(a, b))
                continue
            }
            // A bulge is the tangent of a quarter of the arc's angle, positive counterclockwise.
            let angle = 4 * atan(from.bulge)
            let chord = b - a
            let normal = SIMD2(-chord.y, chord.x)
            let centre = (a + b) / 2 + normal / (2 * tan(angle / 2))
            let radius = simd_length(a - centre)
            let start = atan2(a.y - centre.y, a.x - centre.x) * 180 / .pi
            let sweep = angle * 180 / .pi
            let begin = sweep < 0 ? start + sweep : start
            result.append(round(centre, radius, from: begin, sweep: abs(sweep), kind: .arc))
        }
        return result
    }

    private func round(
        _ centre: SIMD2<Double>, _ radius: Double, from: Double, sweep: Double, kind: CurveKind
    ) -> EntityCurve {
        let start = from * .pi / 180
        let angle = sweep * .pi / 180
        let count = max(8, Int((radius * angle / spacing).rounded(.up)))
        let points = (0...count).map { step -> SIMD2<Double> in
            let t = start + angle * Double(step) / Double(count)
            return centre + radius * SIMD2(cos(t), sin(t))
        }
        return EntityCurve(
            curve: SampledCurve(points: points, spacing: spacing),
            conic: .circle(center: centre, radius: radius, sweepDeg: sweep), kind: kind)
    }

    private func ellipse(
        _ centre: SIMD2<Double>, _ major: SIMD2<Double>, _ ratio: Double, start: Double, end: Double
    ) -> EntityCurve {
        var sweep = (end - start).truncatingRemainder(dividingBy: 2 * .pi)
        if sweep <= 1e-9 { sweep += 2 * .pi }
        let whole = sweep >= 2 * .pi - 1e-4
        let radius = simd_length(major)
        let minor = SIMD2(-major.y, major.x) * ratio
        let count = max(16, Int((radius * sweep / spacing).rounded(.up)))
        let points = (0...count).map { step -> SIMD2<Double> in
            let t = start + sweep * Double(step) / Double(count)
            return centre + major * cos(t) + minor * sin(t)
        }
        let shape = ConicShape(
            center: centre, major: radius, minor: radius * ratio,
            rotationDeg: atan2(major.y, major.x) * 180 / .pi, sweepDeg: sweep * 180 / .pi)
        return EntityCurve(
            curve: SampledCurve(points: points, spacing: spacing), conic: shape,
            kind: whole ? .ellipse : .ellipseArc)
    }
}

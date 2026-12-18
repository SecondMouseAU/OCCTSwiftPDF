// RecoveredCurve.swift
// TypedScoring
//
// The curves of a drawing read from a PDF, moved onto the sheet of the truth.

import SwiftDXF
import simd

/// The move from the paper a PDF was read on to the sheet of the truth: `q = p * scale + offset`.
public struct SheetTransform: Sendable, Equatable {
    public var scale: Double
    public var offset: SIMD2<Double>

    public static let identity = SheetTransform(scale: 1, offset: .zero)

    public init(scale: Double, offset: SIMD2<Double> = .zero) {
        self.scale = scale
        self.offset = offset
    }

    /// The move for a page read in millimetres at 25.4/72 per point from the corner of its crop
    /// box at (`cropX`, `cropY`) points, where the truth is `pdf_pt / pointsPerMillimetre`.
    public init(pointsPerMillimetre: Double, cropX: Double = 0, cropY: Double = 0) {
        scale = 72 / 25.4 / pointsPerMillimetre
        offset = SIMD2(cropX, cropY) / pointsPerMillimetre
    }

    public func apply(_ p: SIMD2<Double>) -> SIMD2<Double> { p * scale + offset }
}

/// One curve of a recovered drawing.
public struct RecoveredCurve: Sendable {
    /// The index of its entity in the drawing; a polyline's segments share it.
    public var entity: Int
    public var kind: CurveKind
    /// The parameters of a circle, arc or ellipse.
    public var conic: ConicShape?
    public var curve: SampledCurve

    public init(entity: Int, kind: CurveKind, conic: ConicShape? = nil, curve: SampledCurve) {
        self.entity = entity
        self.kind = kind
        self.conic = conic
        self.curve = curve
    }

    /// The curves of `drawing` on the truth's sheet.
    ///
    /// A spline whose identity ends in `:FITTED` is one the reader fitted; any other is one Bezier
    /// curve of the page left as it was drawn.
    public static func curves(
        of drawing: DXF.Drawing, moved transform: SheetTransform = .identity,
        sampler: CurveSampler = CurveSampler()
    ) -> [RecoveredCurve] {
        var result: [RecoveredCurve] = []
        for (index, entity) in drawing.entities.enumerated() {
            let fitted = drawing.identity(ofEntityAt: index).locator.hasSuffix(":FITTED")
            for found in sampler.curves(of: moved(entity, transform)) {
                let kind = found.kind == .spline && !fitted ? .bezier : found.kind
                result.append(
                    RecoveredCurve(
                        entity: index, kind: kind, conic: found.conic, curve: found.curve))
            }
        }
        return result
    }

    private static func moved(_ entity: DXF.Entity, _ t: SheetTransform) -> DXF.Entity {
        func point(_ p: DXF.Point) -> DXF.Point {
            let q = t.apply(SIMD2(p.x, p.y))
            return DXF.Point(q.x, q.y)
        }
        switch entity {
        case .line(let a, let b, let layer, let color):
            return .line(a: point(a), b: point(b), layer: layer, color: color)
        case .circle(let c, let r, let layer, let color):
            return .circle(center: point(c), radius: r * t.scale, layer: layer, color: color)
        case .arc(let c, let r, let start, let end, let layer, let color):
            return .arc(
                center: point(c), radius: r * t.scale, startDeg: start, endDeg: end, layer: layer,
                color: color)
        case .ellipse(let c, let m, let ratio, let start, let end, let layer, let color):
            return .ellipse(
                center: point(c), majorAxis: DXF.Point(m.x * t.scale, m.y * t.scale),
                ratio: ratio, startParam: start, endParam: end, layer: layer, color: color)
        case .polyline(let vertices, let closed, let layer, let color):
            return .polyline(
                vertices: vertices.map { DXF.PolyVertex(point($0.point), bulge: $0.bulge) },
                closed: closed, layer: layer, color: color)
        case .spline(var spline):
            spline.controlPoints = spline.controlPoints.map(point)
            spline.fitPoints = spline.fitPoints.map(point)
            return .spline(spline)
        default:
            return entity
        }
    }
}

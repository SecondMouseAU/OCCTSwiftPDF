import Foundation
import SwiftDXF
import TypedScoring

/// Hand-built truth and recovered drawings for the typed comparison, in millimetres on the sheet.
enum TypedShapes {
    static func line(_ a: (Double, Double), _ b: (Double, Double)) -> DXF.Entity {
        .line(a: DXF.Point(a.0, a.1), b: DXF.Point(b.0, b.1), layer: "0", color: 7)
    }

    static func circle(_ x: Double, _ y: Double, _ radius: Double) -> DXF.Entity {
        .circle(center: DXF.Point(x, y), radius: radius, layer: "0", color: 7)
    }

    static func arc(_ x: Double, _ y: Double, _ radius: Double, _ from: Double, _ to: Double)
        -> DXF.Entity
    {
        .arc(
            center: DXF.Point(x, y), radius: radius, startDeg: from, endDeg: to, layer: "0",
            color: 7)
    }

    /// An ellipse about the origin with its major axis along x, from `from` to `to` radians.
    static func ellipse(
        _ major: Double, _ minor: Double, from: Double = 0, to: Double = 2 * .pi
    ) -> DXF.Entity {
        .ellipse(
            center: DXF.Point(0, 0), majorAxis: DXF.Point(major, 0), ratio: minor / major,
            startParam: from, endParam: to, layer: "0", color: 7)
    }

    /// A closed polyline of `chords` chords on the circle about the origin.
    static func chordedCircle(radius: Double, chords: Int) -> DXF.Entity {
        let vertices = (0..<chords).map { step -> DXF.PolyVertex in
            let angle = 2 * Double.pi * Double(step) / Double(chords)
            return DXF.PolyVertex(DXF.Point(radius * cos(angle), radius * sin(angle)))
        }
        return .polyline(vertices: vertices, closed: true, layer: "0", color: 7)
    }

    /// The ellipse about the origin as `pieces` circular arcs, each through three of its points.
    static func ellipseAsArcs(_ major: Double, _ minor: Double, pieces: Int) -> [DXF.Entity] {
        func point(_ t: Double) -> (x: Double, y: Double) { (major * cos(t), minor * sin(t)) }
        return (0..<pieces).map { piece in
            let step = 2 * Double.pi / Double(pieces)
            let a = point(Double(piece) * step)
            let b = point((Double(piece) + 0.5) * step)
            let c = point((Double(piece) + 1) * step)
            let d = 2 * (a.x * (b.y - c.y) + b.x * (c.y - a.y) + c.x * (a.y - b.y))
            func square(_ p: (x: Double, y: Double)) -> Double { p.x * p.x + p.y * p.y }
            let x =
                (square(a) * (b.y - c.y) + square(b) * (c.y - a.y) + square(c) * (a.y - b.y)) / d
            let y =
                (square(a) * (c.x - b.x) + square(b) * (a.x - c.x) + square(c) * (b.x - a.x)) / d
            func angle(_ p: (x: Double, y: Double)) -> Double {
                atan2(p.y - y, p.x - x) * 180 / .pi
            }
            return arc(x, y, hypot(a.x - x, a.y - y), angle(a), angle(c))
        }
    }

    /// Truth curves as the manifest of a front view would make them.
    static func truth(
        _ entities: [(TruthKind, DXF.Entity)], furniture: [DXF.Entity] = []
    ) -> TruthDrawing {
        let sampler = CurveSampler()
        var geometry: [TruthCurve] = []
        for (index, entry) in entities.enumerated() {
            for found in sampler.curves(of: entry.1) {
                geometry.append(
                    TruthCurve(
                        handle: "\(index)", kind: entry.0, conic: found.conic, curve: found.curve))
            }
        }
        let rest = furniture.flatMap { sampler.curves(of: $0) }.map {
            TruthCurve(handle: "f", kind: .line, layer: "CENTER", curve: $0.curve)
        }
        return TruthDrawing(
            geometry: geometry, furniture: rest, viewBoxes: [(SIMD2(-50, -50), SIMD2(50, 50))])
    }

    /// The curves of a recovered drawing; `fitted` marks each spline as one the reader fitted.
    static func recovered(_ entities: [DXF.Entity], fitted: Bool = false) -> [RecoveredCurve] {
        var drawing = DXF.Drawing(entities: entities)
        drawing.identities = entities.indices.map {
            DXF.Identity(locator: "p1:op\($0)" + (fitted ? ":FITTED" : ""))
        }
        return RecoveredCurve.curves(of: drawing)
    }

    static func score(
        _ truth: TruthDrawing, _ recovered: [RecoveredCurve], tolerance: Double = 0.04
    ) -> PairScore {
        PairScorer(settings: ScoreSettings(tolerance: tolerance)).score(truth, against: recovered)
    }
}

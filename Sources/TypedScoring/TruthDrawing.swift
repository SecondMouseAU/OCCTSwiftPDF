// TruthDrawing.swift
// TypedScoring
//
// The ground truth DXF, parted into the geometry of the views, which is scored, and the rest of
// the sheet (border, title block, projection symbol, centre lines, dimension lines), which is not.

import SwiftDXF
import simd

/// One curve of the truth.
public struct TruthCurve: Sendable {
    /// The DXF handle of its entity; a polyline's segments share it.
    public var handle: String
    public var kind: TruthKind
    public var view: String
    public var layer: String
    /// The parameters of a circle, arc or ellipse, or the circle of a spline that lies on one.
    public var conic: ConicShape?
    public var curve: SampledCurve

    public init(
        handle: String, kind: TruthKind, view: String = "front", layer: String = "VISIBLE",
        conic: ConicShape? = nil, curve: SampledCurve
    ) {
        self.handle = handle
        self.kind = kind
        self.view = view
        self.layer = layer
        self.conic = conic
        self.curve = curve
    }
}

/// The truth of one sheet.
public struct TruthDrawing: Sendable {
    /// The geometry of the views: the `VISIBLE` and `HIDDEN` entities of a view.
    public var geometry: [TruthCurve]
    /// Everything else the sheet draws with a curve.
    public var furniture: [TruthCurve]
    /// The bounds of the views, to tell a stray curve inside a view from one elsewhere.
    public var viewBoxes: [(min: SIMD2<Double>, max: SIMD2<Double>)]

    public init(
        geometry: [TruthCurve], furniture: [TruthCurve] = [],
        viewBoxes: [(min: SIMD2<Double>, max: SIMD2<Double>)] = []
    ) {
        self.geometry = geometry
        self.furniture = furniture
        self.viewBoxes = viewBoxes
    }

    /// An entity of the DXF that the manifest does not list.
    public struct Unlisted: Error, CustomStringConvertible {
        public var handle: String
        public var description: String { "the manifest has no entity with handle \(handle)" }
    }

    /// The layers whose entities in a view are the geometry of the solid.
    public static let geometryLayers: Set<String> = ["VISIBLE", "HIDDEN"]

    /// The truth of `drawing`, whose entities `manifest` says the views and circles of.
    public init(
        drawing: DXF.Drawing, manifest: PairManifest, sampler: CurveSampler = CurveSampler()
    ) throws {
        var listed: [String: PairManifest.Entity] = [:]
        for entity in manifest.entities { listed[entity.handle] = entity }
        geometry = []
        furniture = []
        viewBoxes = manifest.views.compactMap { view in
            guard view.bounds.count == 2, view.bounds.allSatisfy({ $0.count == 2 }) else {
                return nil
            }
            return (
                SIMD2(view.bounds[0][0], view.bounds[0][1]),
                SIMD2(view.bounds[1][0], view.bounds[1][1])
            )
        }
        for (index, entity) in drawing.entities.enumerated() {
            let curves = sampler.curves(of: entity)
            guard !curves.isEmpty else { continue }
            let handle = drawing.identity(ofEntityAt: index).handle ?? ""
            guard let entry = listed[handle] else { throw Unlisted(handle: handle) }
            let scored = Self.geometryLayers.contains(entry.layer) && entry.view != "sheet"
            for found in curves {
                var conic = found.conic
                var kind = Self.kind(of: found.kind)
                if kind == .spline, let radius = entry.circleRadius,
                    let centre = entry.circleCenter, centre.count == 2,
                    (entry.circleDeviation ?? 0) <= 0.005
                {
                    kind = .circularSpline
                    conic = .circle(center: SIMD2(centre[0], centre[1]), radius: radius)
                } else if kind == .spline, let ellipse = Self.ellipse(on: found.curve) {
                    kind = .ellipticSpline
                    conic = ellipse
                }
                let curve = TruthCurve(
                    handle: handle, kind: kind, view: entry.view, layer: entry.layer, conic: conic,
                    curve: found.curve)
                if scored { geometry.append(curve) } else { furniture.append(curve) }
            }
        }
    }

    /// The ellipse `curve` lies within 0.005 mm of, if it does.
    private static func ellipse(on curve: SampledCurve) -> ConicShape? {
        let points = curve.pieces.map(\.mid) + [curve.start, curve.end]
        guard let found = EllipseThrough.fit(points), found.deviation <= 0.005,
            found.shape.major <= 2_000
        else { return nil }
        return found.shape
    }

    private static func kind(of kind: CurveKind) -> TruthKind {
        switch kind {
        case .line: .line
        case .circle: .circle
        case .arc: .arc
        case .ellipse: .ellipse
        case .ellipseArc: .ellipseArc
        case .spline, .bezier: .spline
        }
    }

    /// Whether `point` is within `margin` of the bounds of a view.
    public func isInView(_ point: SIMD2<Double>, margin: Double) -> Bool {
        viewBoxes.contains { box in
            point.x >= box.min.x - margin && point.x <= box.max.x + margin
                && point.y >= box.min.y - margin && point.y <= box.max.y + margin
        }
    }
}

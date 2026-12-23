// EllipseCensus.swift
// pdfprobe
//
// `pdfprobe ellipse-census`: the ellipses and elliptical arcs of each reference drawing, placed on
// the paper, with what the PDF's `drawing()` has along each (how many splines, lines and
// polylines have a point within 0.1 mm of it, which says how the writer drew it) and whether
// `fittedDrawing()` has an ellipse that is it. Then every ellipse `fittedDrawing()` made, with
// whether the reference has one there: the reference rows say how many are found, the fit rows
// how many that are found are not there.

#if os(macOS)
    import Foundation
    import OCCTSwiftPDF
    import SwiftDXF

    /// A reference ellipse placed on the paper.
    struct PlacedEllipse {
        var centre: DXF.Point
        /// The major axis from the centre.
        var major: DXF.Point
        var ratio: Double
        var start: Double
        var end: Double
        var layer: String

        var isFull: Bool { abs((end - start) - 2 * Double.pi) < 1e-6 }
        var semiMajor: Double { hypot(major.x, major.y) }
        var angle: Double { atan2(major.y, major.x) }
        /// The sweep of the parameter, in degrees.
        var sweepDeg: Double {
            isFull
                ? 360
                : ((end - start).truncatingRemainder(dividingBy: 2 * .pi) + 2 * .pi)
                    .truncatingRemainder(dividingBy: 2 * .pi) * 180 / .pi
        }

        func point(at t: Double) -> (x: Double, y: Double) {
            let a = semiMajor
            let b = a * ratio
            let c = cos(angle)
            let s = sin(angle)
            let u = a * cos(t)
            let v = b * sin(t)
            return (centre.x + c * u - s * v, centre.y + s * u + c * v)
        }

        /// Points along it, every 0.1 mm or so.
        func samples() -> [(x: Double, y: Double)] {
            let length = sweepDeg * .pi / 180 * (semiMajor + semiMajor * ratio) / 2
            let count = max(16, min(4_000, Int(length / 0.1)))
            let sweep = isFull ? 2 * Double.pi : sweepDeg * .pi / 180
            return (0..<count).map { point(at: start + sweep * (Double($0) + 0.5) / Double(count)) }
        }
    }

    /// The reference's ellipses and elliptical arcs on the paper.
    func placedEllipses(
        _ reference: DXF.Drawing, _ placement: PDF.Placement
    ) -> [PlacedEllipse] {
        let c = cos(placement.rotationDeg * .pi / 180) * placement.scale
        let s = sin(placement.rotationDeg * .pi / 180) * placement.scale
        var out: [PlacedEllipse] = []
        for entity in reference.entities {
            guard
                case .ellipse(let centre, let major, let ratio, let start, let end, let layer, _) =
                    entity
            else { continue }
            out.append(
                PlacedEllipse(
                    centre: DXF.Point(
                        c * centre.x - s * centre.y + placement.translationX,
                        s * centre.x + c * centre.y + placement.translationY),
                    major: DXF.Point(c * major.x - s * major.y, s * major.x + c * major.y),
                    ratio: ratio, start: start, end: end, layer: layer))
        }
        return out
    }

    /// A segment of the reference on the paper.
    struct PlacedSegment {
        var a: (x: Double, y: Double)
        var b: (x: Double, y: Double)

        func distance(to p: (x: Double, y: Double)) -> Double {
            let dx = b.x - a.x
            let dy = b.y - a.y
            let length2 = dx * dx + dy * dy
            let t =
                length2 > 0 ? max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / length2)) : 0
            return hypot(p.x - a.x - t * dx, p.y - a.y - t * dy)
        }
    }

    /// The reference's circles and arcs (as circles, the angle ignored), lines and polylines
    /// (segments), and splines (the segments of the control polygon), on the paper.
    func placedReferenceCurves(
        _ reference: DXF.Drawing, _ placement: PDF.Placement
    ) -> (
        circles: [(x: Double, y: Double, r: Double)], segments: [PlacedSegment],
        polygons: [PlacedSegment]
    ) {
        let c = cos(placement.rotationDeg * .pi / 180) * placement.scale
        let s = sin(placement.rotationDeg * .pi / 180) * placement.scale
        func at(_ p: DXF.Point) -> (x: Double, y: Double) {
            (
                c * p.x - s * p.y + placement.translationX,
                s * p.x + c * p.y + placement.translationY
            )
        }
        var circles: [(x: Double, y: Double, r: Double)] = []
        var segments: [PlacedSegment] = []
        var polygons: [PlacedSegment] = []
        for entity in reference.entities {
            switch entity {
            case .circle(let centre, let radius, _, _), .arc(let centre, let radius, _, _, _, _):
                let q = at(centre)
                circles.append((q.x, q.y, radius * placement.scale))
            case .line(let a, let b, _, _):
                segments.append(PlacedSegment(a: at(a), b: at(b)))
            case .polyline(let vertices, let closed, _, _):
                let points = vertices.map { at($0.point) }
                for (a, b) in zip(points, points.dropFirst()) {
                    segments.append(PlacedSegment(a: a, b: b))
                }
                if closed, let first = points.first, let last = points.last {
                    segments.append(PlacedSegment(a: last, b: first))
                }
            case .spline(let spline):
                let points = spline.controlPoints.map { at(DXF.Point($0.x, $0.y)) }
                for (a, b) in zip(points, points.dropFirst()) {
                    polygons.append(PlacedSegment(a: a, b: b))
                }
            default: break
            }
        }
        return (circles, segments, polygons)
    }

    func ellipseCensus(_ folder: URL, excluded: Set<String>) {
        var cache = PlacementCache()
        defer { cache.save() }
        print(
            "row\tfile\tproducer\tkind\tmajor\tratio\tsweep\tsplines\tlines\tpolylines"
                + "\tpolyVertices\tcircles\tarcs\tlayer\tfitted\tcentreErr\tmajorOver\tratioFit"
                + "\tinput\timprovement\tmaxResidual\tonCircle\tonLine\tonSpline")
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for file in files.sorted() where file.lowercased().hasSuffix(".pdf") {
            let stem = String(file.dropLast(4))
            guard let paired = pairedReference(folder, stem),
                let document = try? PDF.read(
                    contentsOf: folder.appendingPathComponent(file), maximumPages: 1),
                let page = document.pages.first,
                var reference = try? referenceDrawing(at: paired)
            else { continue }
            if !excluded.isEmpty {
                reference.entities.removeAll { excluded.contains(PDF.describe(layerOf: $0)) }
            }
            let key = PlacementCache.key(
                folder: folder, file: file, paired: paired, excluded: excluded)
            guard let placement = cache.placement(key, page: page, reference: reference) else {
                continue
            }
            let drawing = page.drawing()
            let result = page.fittedDrawing()
            let fitted = result.drawing
            let reals = placedEllipses(reference, placement)
            /// Whether a recovered ellipse is a reference one: the centre within a tenth of a
            /// millimetre and a tenth of the major axis, the major axis within a tenth of itself
            /// and the ratio within 0.15.
            func same(_ fit: PDF.EllipseFit, _ real: PlacedEllipse) -> Bool {
                let centre = hypot(fit.center.x - real.centre.x, fit.center.y - real.centre.y)
                return centre <= 0.1 + 0.1 * real.semiMajor
                    && abs(fit.semiMajor - real.semiMajor) <= 0.1 * real.semiMajor + 0.05
                    && abs(fit.ratio - real.ratio) <= 0.15
            }
            for ellipse in reals {
                let samples = ellipse.samples()
                func near(_ x: Double, _ y: Double) -> Bool {
                    samples.contains { hypot($0.x - x, $0.y - y) <= 0.1 }
                }
                var splines = 0
                var lines = 0
                var polylines = 0
                var vertices = 0
                for entity in drawing.entities {
                    switch entity {
                    case .spline(let spline):
                        if spline.controlPoints.contains(where: { near($0.x, $0.y) }) {
                            splines += 1
                        }
                    case .line(let a, let b, _, _):
                        if near(a.x, a.y) || near(b.x, b.y) { lines += 1 }
                    case .polyline(let points, _, _, _):
                        let hits = points.filter { near($0.point.x, $0.point.y) }.count
                        if hits > 0 {
                            polylines += 1
                            vertices += hits
                        }
                    default: break
                    }
                }
                var circles = 0
                var arcs = 0
                for entity in fitted.entities {
                    switch entity {
                    case .circle(let c, let r, _, _):
                        if samples.contains(where: { abs(hypot($0.x - c.x, $0.y - c.y) - r) < 0.1 })
                        {
                            circles += 1
                        }
                    case .arc(let c, let r, _, _, _, _):
                        if samples.contains(where: { abs(hypot($0.x - c.x, $0.y - c.y) - r) < 0.1 })
                        {
                            arcs += 1
                        }
                    default: break
                    }
                }
                let found = result.ellipses.first { same($0, ellipse) }
                var tail = "\t0\t\t\t\t\t\t"
                if let found {
                    let centre = hypot(
                        found.center.x - ellipse.centre.x, found.center.y - ellipse.centre.y)
                    tail = String(
                        format: "\t1\t%.4f\t%.4f\t%.4f\t%@\t%.1f\t%.4f", centre,
                        found.semiMajor / ellipse.semiMajor, found.ratio,
                        found.input.rawValue, found.improvement, found.maxResidual)
                }
                print(
                    "ref\t\(file)\t\(producerName(document))\t\(ellipse.isFull ? "ellipse" : "arc")"
                        + String(
                            format: "\t%.3f\t%.4f\t%.1f", ellipse.semiMajor, ellipse.ratio,
                            ellipse.sweepDeg)
                        + "\t\(splines)\t\(lines)\t\(polylines)\t\(vertices)\t\(circles)\t\(arcs)"
                        + "\t\(ellipse.layer)" + tail)
            }
            let placedCircles = placedReferenceCurves(reference, placement)
            for fit in result.ellipses {
                let hit = reals.contains { same(fit, $0) }
                // The fraction of the ellipse's points within 0.08 mm of a reference circle or
                // arc, of a reference line or polyline, and of a reference spline's polygon.
                var onCircle = 0
                var onLine = 0
                var onSpline = 0
                let count = 48
                for step in 0..<count {
                    let t =
                        fit.shape == .ellipse
                        ? 2 * Double.pi * (Double(step) + 0.5) / Double(count)
                        : fit.startParameter + fit.sweep * (Double(step) + 0.5) / Double(count)
                    let q = fit.point(atParameter: t)
                    if placedCircles.circles.contains(where: {
                        abs(hypot(q.x - $0.x, q.y - $0.y) - $0.r) < 0.08
                    }) {
                        onCircle += 1
                    }
                    if placedCircles.segments.contains(where: {
                        $0.distance(to: (q.x, q.y)) < 0.08
                    }) {
                        onLine += 1
                    }
                    if placedCircles.polygons.contains(where: {
                        $0.distance(to: (q.x, q.y)) < 0.08
                    }) {
                        onSpline += 1
                    }
                }
                print(
                    "fit\t\(file)\t\(producerName(document))\t\(fit.shape.rawValue)"
                        + String(
                            format: "\t%.3f\t%.4f\t%.1f", fit.semiMajor, fit.ratio,
                            fit.sweep * 180 / .pi)
                        + "\t\t\t\t\t\t\t\t\(hit ? 1 : 0)\t\t\t\t\(fit.input.rawValue)"
                        + String(format: "\t%.1f\t%.4f", fit.improvement, fit.maxResidual)
                        + String(
                            format: "\t%.2f\t%.2f\t%.2f", Double(onCircle) / Double(count),
                            Double(onLine) / Double(count), Double(onSpline) / Double(count)))
            }
        }
    }
#endif

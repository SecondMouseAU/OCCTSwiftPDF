// EllipseCensus.swift
// pdfprobe
//
// `pdfprobe ellipse-census`: the ellipses and elliptical arcs of each reference drawing, placed on
// the paper, with what the PDF's `drawing()` has along each: how many splines, lines and
// polylines have a point within 0.1 mm of it, which says how the writer drew it.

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
            isFull ? 360 : ((end - start).truncatingRemainder(dividingBy: 2 * .pi) + 2 * .pi)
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
            guard case .ellipse(let centre, let major, let ratio, let start, let end, let layer, _)
                = entity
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

    func ellipseCensus(_ folder: URL, excluded: Set<String>) {
        var cache = PlacementCache()
        defer { cache.save() }
        print(
            "file\tproducer\tkind\tmajor\tratio\tsweep\tsplines\tlines\tpolylines\tpolyVertices"
                + "\tcircles\tarcs\tlayer")
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for file in files.sorted() where file.lowercased().hasSuffix(".pdf") {
            let stem = String(file.dropLast(4))
            guard let paired = pairedReference(folder, stem),
                let document = try? PDF.read(
                    contentsOf: folder.appendingPathComponent(file), maximumPages: 1),
                let page = document.pages.first,
                var reference = try? referenceDrawing(at: paired)
            else { continue }
            guard
                reference.entities.contains(where: {
                    if case .ellipse = $0 { true } else { false }
                })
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
            let fitted = page.fittedDrawing().drawing
            for ellipse in placedEllipses(reference, placement) {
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
                print(
                    "\(file)\t\(producerName(document))\t\(ellipse.isFull ? "ellipse" : "arc")"
                        + String(
                            format: "\t%.3f\t%.4f\t%.1f", ellipse.semiMajor, ellipse.ratio,
                            ellipse.sweepDeg)
                        + "\t\(splines)\t\(lines)\t\(polylines)\t\(vertices)\t\(circles)\t\(arcs)"
                        + "\t\(ellipse.layer)")
            }
        }
    }
#endif

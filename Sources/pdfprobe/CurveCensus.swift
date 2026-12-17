// CurveCensus.swift
// pdfprobe
//
// `pdfprobe curve-census`: what curved things the reference drawings hold, by the producer of the
// PDF beside each, so a classifier of arcs against free-form curves knows what it must separate.

#if os(macOS)
    import Foundation
    import OCCTSwiftPDF
    import SwiftDXF

    func curveCensus(_ folder: URL, excluded: Set<String>) {
        struct Counts {
            var pairs = 0
            var circles = 0
            var arcs = 0
            var ellipses = 0
            var ellipseArcs = 0
            var nearRound = 0
            var splines = 0
            var splineLength = 0.0
            var bulges = 0
            var lines = 0
            var polylines = 0
        }
        var byProducer: [String: Counts] = [:]
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for file in files.sorted() where file.lowercased().hasSuffix(".pdf") {
            let stem = String(file.dropLast(4))
            guard let paired = pairedReference(folder, stem),
                let document = try? PDF.read(
                    contentsOf: folder.appendingPathComponent(file), maximumPages: 1),
                var reference = try? referenceDrawing(at: paired)
            else { continue }
            if !excluded.isEmpty {
                reference.entities.removeAll { excluded.contains(PDF.describe(layerOf: $0)) }
            }
            var counts = byProducer[producerName(document), default: Counts()]
            counts.pairs += 1
            for entity in reference.entities {
                switch entity {
                case .line: counts.lines += 1
                case .circle: counts.circles += 1
                case .arc: counts.arcs += 1
                case .ellipse(_, _, let ratio, let a, let b, _, _):
                    // A ratio of 1 is a circle; a ratio within 2% is one a fit may take for it.
                    if ratio > 0.98 { counts.nearRound += 1 }
                    if abs((b - a) - 2 * Double.pi) < 1e-6 {
                        counts.ellipses += 1
                    } else {
                        counts.ellipseArcs += 1
                    }
                case .spline(let spline):
                    counts.splines += 1
                    let points = spline.flattened(tolerance: 0.05)
                    for (p, q) in zip(points, points.dropFirst()) {
                        counts.splineLength += hypot(q.x - p.x, q.y - p.y)
                    }
                case .polyline(let vertices, _, _, _):
                    counts.polylines += 1
                    counts.bulges += vertices.filter { $0.bulge != 0 }.count
                default: break
                }
            }
            byProducer[producerName(document)] = counts
        }
        print(
            "producer\tpairs\tlines\tpolylines\tbulges\tcircles\tarcs\tellipses\tellipseArcs"
                + "\tnearRound\tsplines\tsplineLen")
        var total = Counts()
        for (producer, c) in byProducer.sorted(by: { $0.key < $1.key }) {
            print(
                "\(producer)\t\(c.pairs)\t\(c.lines)\t\(c.polylines)\t\(c.bulges)\t\(c.circles)"
                    + "\t\(c.arcs)\t\(c.ellipses)\t\(c.ellipseArcs)\t\(c.nearRound)\t\(c.splines)"
                    + "\t\(String(format: "%.0f", c.splineLength))")
            total.pairs += c.pairs
            total.lines += c.lines
            total.polylines += c.polylines
            total.bulges += c.bulges
            total.circles += c.circles
            total.arcs += c.arcs
            total.ellipses += c.ellipses
            total.ellipseArcs += c.ellipseArcs
            total.nearRound += c.nearRound
            total.splines += c.splines
            total.splineLength += c.splineLength
        }
        print(
            "TOTAL\t\(total.pairs)\t\(total.lines)\t\(total.polylines)\t\(total.bulges)"
                + "\t\(total.circles)\t\(total.arcs)\t\(total.ellipses)\t\(total.ellipseArcs)"
                + "\t\(total.nearRound)\t\(total.splines)\t\(String(format: "%.0f", total.splineLength))"
        )
    }
#endif

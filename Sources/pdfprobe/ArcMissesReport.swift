// ArcMissesReport.swift
// pdfprobe
//
// `pdfprobe arc-misses`: for each PDF beside a DXF (or a JWW) of the same drawing, the reference's
// circles and arcs that no fit matched, with what the reference has at their ends and what the PDF
// drew along them, and a table of every fit with what the PDF has at its ends.

#if os(macOS)
    import Foundation
    import OCCTSwiftPDF
    import SwiftDXF

    /// `pdfprobe arc-misses [--bound <mm>] [--on-circle <mm>] [--misses <file>] [--fits <file>]
    /// <folder>`.
    ///
    /// Uses the placements `arc-pairs` keeps with `PDFPROBE_PLACEMENTS`, and makes (and keeps,
    /// where that is set) the ones that are missing, which takes minutes over a folder. Returns
    /// `false`, having said why, when no pair was read or a table could not be written.
    func arcMisses(
        _ folder: URL, _ options: PDF.ArcFitting, excluded: Set<String>, bound: Double,
        onCircle: Double = PDF.onCircleTolerance,
        missesPath: String?, fitsPath: String?, look: (file: String, refs: Set<Int>)? = nil
    ) -> Bool {
        var missRows: [String] = [
            "file\tproducer\tscale\tref\tshape\tradius\tsweep\trefMet\trefTan\tpdfMet\tpdfTan"
                + "\tsupport\tcovered\tcurves\tlines\twidest\trun\tlayer\tshadowed\trunMax\trunRms"
                + "\trunStep\trunMaxStep\trunRadErr\trunChi\trunVar\trunRadSigma\tnoise\trunDup"
        ]
        var fitRows: [String] = [
            "file\tproducer\tscale\tmatched\tshape\tinput\tsegments\tsweep\tradius\tmax\trms"
                + "\tstepRatio\tsupport\tpdfMet\tpdfTan\tgrid"
        ]
        var cache = PlacementCache()
        defer { cache.save() }
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        var pairs = 0
        for file in files.sorted() where file.lowercased().hasSuffix(".pdf") {
            if let look, look.file != file { continue }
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
            pairs += 1
            let fitted = page.fittedDrawing(options)
            let comparison = PDF.compareArcs(
                fitted, with: reference, placedBy: placement, within: bound, onCircle: onCircle)
            if let look {
                let drawing = page.drawing()
                for round in comparison.unmatchedReference where look.refs.contains(round.index) {
                    lookAround(drawing, round)
                }
                continue
            }
            let producer = producerName(document)
            let scale = String(format: "%.6f", placement.scale)
            var rounds: [Int: PDF.ReferenceRound] = [:]
            for round in comparison.unmatchedReference { rounds[round.index] = round }
            let noise = options.coordinateNoise ?? coordinateNoise(producer)
            for miss in PDF.missedArcs(
                on: page, comparison: comparison, reference: reference, placedBy: placement,
                noise: noise)
            {
                let run = miss.run
                let fields: [String] = [
                    file, producer, scale, "\(miss.reference)", miss.isCircle ? "circle" : "arc",
                    String(format: "%.4f", miss.radius), String(format: "%.2f", miss.sweepDeg),
                    "\(miss.referenceContacts.met)", "\(miss.referenceContacts.tangent)",
                    "\(miss.pdfContacts.met)", "\(miss.pdfContacts.tangent)",
                    String(format: "%.3f", miss.support), String(format: "%.3f", miss.covered),
                    "\(miss.curves)", "\(miss.lines)", String(format: "%.2f", miss.widestPiece),
                    "\(miss.longestRun)", PDF.describe(layerOf: reference.entities[miss.reference]),
                    "\(rounds[miss.reference].map { shadowingFits($0, fitted.fits, bound, onCircle) } ?? 0)",
                    run.map { String(format: "%.5f", $0.maxResidual) } ?? "",
                    run.map { String(format: "%.5f", $0.rmsResidual) } ?? "",
                    run.map { String(format: "%.3f", $0.stepRatio) } ?? "",
                    run.map { String(format: "%.2f", $0.maxStepDeg) } ?? "",
                    run.map { String(format: "%.4f", $0.radiusError) } ?? "",
                    run.map { String(format: "%.2f", $0.chiSquare) } ?? "",
                    run.map { String(format: "%.4f", $0.curvatureVariation) } ?? "",
                    run.map { String(format: "%.5f", $0.radiusSigma) } ?? "",
                    String(format: "%.5f", noise), run.map { "\($0.coincident)" } ?? "",
                ]
                missRows.append(fields.joined(separator: "\t"))
            }
            let contacts = PDF.fitContacts(fitted, on: page)
            var byFit: [Int: PDF.ArcMatch] = [:]
            for match in comparison.matches { byFit[match.fit] = match }
            for (position, fit) in fitted.fits.enumerated() {
                let state =
                    byFit[position] != nil
                    ? "1" : (comparison.pointMarkers.contains(position) ? "2" : "0")
                let fields: [String] = [
                    file, producer, scale, state, fit.shape.rawValue, fit.input.rawValue,
                    "\(fit.segments)", String(format: "%.3f", fit.sweepDeg),
                    String(format: "%.4f", fit.radius), String(format: "%.5f", fit.maxResidual),
                    String(format: "%.5f", fit.rmsResidual), String(format: "%.3f", fit.stepRatio),
                    String(format: "%.3f", comparison.support[position]),
                    "\(contacts[position].met)", "\(contacts[position].tangent)",
                    String(format: "%.4f", fit.gridStep),
                ]
                fitRows.append(fields.joined(separator: "\t"))
            }
        }
        if let look {
            if pairs == 0 { print("arc-misses: no pair named \(look.file) in \(folder.path)") }
            return pairs > 0
        }
        guard pairs > 0 else {
            print("arc-misses: no pair read in \(folder.path); nothing written")
            return false
        }
        var written = true
        for (path, rows) in [(missesPath, missRows), (fitsPath, fitRows)] {
            guard let path else { continue }
            do {
                try rows.joined(separator: "\n").write(
                    toFile: path, atomically: true, encoding: .utf8)
            } catch {
                print("arc-misses: cannot write \(path): \(error.localizedDescription)")
                written = false
            }
        }
        print("arc-misses: \(pairs) pairs, \(missRows.count - 1) missed, \(fitRows.count - 1) fits")
        return written
    }

    /// How many fits satisfy the match for `round` (centre and radius within `bound`, every point
    /// within `onCircle` of its circle, angles overlapping) and were paired with
    /// another reference circle or arc: a reference drawn twice, or one a little inside another,
    /// leave all but one of them unmatched though the page has them.
    func shadowingFits(
        _ round: PDF.ReferenceRound, _ fits: [PDF.ArcFit], _ bound: Double,
        _ onCircle: Double = PDF.onCircleTolerance
    ) -> Int {
        func ccw(_ a: Double, _ b: Double) -> Double {
            var d = (b - a).truncatingRemainder(dividingBy: 360)
            if d < 0 { d += 360 }
            return d
        }
        var count = 0
        for fit in fits {
            let centre = hypot(fit.center.x - round.center.x, fit.center.y - round.center.y)
            guard centre <= bound, abs(fit.radius - round.radius) <= bound else { continue }
            let off = PDF.farthest(
                of: fit, fromCircleAt: DXF.Point2(round.center.x, round.center.y),
                radius: round.radius)
            guard off <= onCircle else { continue }
            if fit.shape == .arc, let span = round.spanDeg {
                let lengthB = ccw(span[0], span[1])
                let overlaps =
                    ccw(span[0], fit.startDeg) <= lengthB
                    || ccw(fit.startDeg, span[0]) <= ccw(fit.startDeg, fit.endDeg)
                if !overlaps { continue }
            }
            count += 1
        }
        return count
    }

    /// The standard deviation of a coordinate the producer's grid leaves, in millimetres on the
    /// paper: Acrobat PDFWriter rounds to 0.1 point and Distiller to 1/1200 inch, and a grid of `g`
    /// leaves `g / sqrt(12)`; any other writer is taken to be exact to a few microns.
    func coordinateNoise(_ producer: String) -> Double {
        switch producer {
        case "Acrobat PDFWriter": 0.0353 / 12.0.squareRoot()
        case "Acrobat Distiller": 0.0212 / 12.0.squareRoot()
        default: 0.0005
        }
    }

    /// What the page's drawing has along the circle or arc `round`: each piece with a vertex
    /// within 0.3 mm of the circle, with its vertices' distances from the circle and positions
    /// along the span.
    func lookAround(_ drawing: DXF.Drawing, _ round: PDF.ReferenceRound) {
        let cx = round.center.x
        let cy = round.center.y
        let r = round.radius
        let start = round.spanDeg?[0] ?? 0
        var sweep = 360.0
        if let span = round.spanDeg {
            sweep = (span[1] - span[0]).truncatingRemainder(dividingBy: 360)
            if sweep <= 0 { sweep += 360 }
        }
        print(
            String(
                format: "ref %d: centre (%.3f, %.3f) r %.4f from %.2f sweep %.2f", round.index, cx,
                cy, r, start, sweep))
        for (index, entity) in drawing.entities.enumerated() {
            var points: [(Double, Double)] = []
            var kind = ""
            switch entity {
            case .line(let a, let b, _, _):
                kind = "line"
                points = [(a.x, a.y), (b.x, b.y)]
            case .polyline(let vertices, _, _, _):
                kind = "polyline \(vertices.count)"
                points = vertices.map { ($0.point.x, $0.point.y) }
            case .spline(let spline):
                kind = "spline"
                points = spline.flattened(tolerance: 0.01).map { ($0.x, $0.y) }
            default:
                continue
            }
            let samples: [(d: Double, offset: Double)] = points.map { p in
                let d = hypot(p.0 - cx, p.1 - cy) - r
                var offset = atan2(p.1 - cy, p.0 - cx) * 180 / Double.pi - start
                offset = offset.truncatingRemainder(dividingBy: 360)
                if offset < 0 { offset += 360 }
                if offset > 359 { offset -= 360 }
                return (d, offset)
            }
            guard samples.contains(where: { abs($0.d) <= 0.3 && $0.offset <= sweep + 2 }) else {
                continue
            }
            let shown = samples.prefix(14).map { String(format: "%.3f@%.1f", $0.d, $0.offset) }
            let more = samples.count > 14 ? " ... (\(samples.count))" : ""
            print("  [\(index)] \(kind): \(shown.joined(separator: " "))\(more)")
        }
    }
#endif

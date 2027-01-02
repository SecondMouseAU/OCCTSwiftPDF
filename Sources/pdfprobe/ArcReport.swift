// ArcReport.swift
// pdfprobe
//
// `pdfprobe arcs`: the circles and arcs recovered from each PDF, counted by the producer that wrote
// the file, with how well each fits.

#if os(macOS)
    import Foundation
    import OCCTSwiftPDF
    import SwiftDXF

    /// The arc recovery options from `--traced <pixel mm>`, `--min-sagitta`, `--tolerance`,
    /// `--relative`, `--line-tolerance`,
    /// `--min-sweep`, `--min-curve-sweep`, `--max-step`, `--min-lines`, `--max-ratio`,
    /// `--min-radius`, `--max-radius`, the grid flags, `--noise <mm|producer>`, `--corner`,
    /// `--single-curve <noises>`, `--continuation never|changing|always`,
    /// `--continuation-curvature`, `--no-spline-chains`, `--no-chain-circles`,
    /// `--no-closed-curve-circles`, `--no-ellipses` and `--no-smooth-chords`, and what is left
    /// of the arguments.
    ///
    /// A flag whose value is not a number, or not one of its words, ends the run with a message.
    func arcOptions(_ raw: [String]) -> (options: PDF.ArcFitting, rest: [String]) {
        var options = PDF.ArcFitting()
        var rest = raw
        func take(_ flag: String) -> Double? {
            guard let at = rest.firstIndex(of: flag) else { return nil }
            guard at + 1 < rest.count, let value = Double(rest[at + 1]) else {
                print("\(flag) needs a number")
                exit(2)
            }
            rest.removeSubrange(at...(at + 1))
            return value
        }
        // The preset first, wherever it stands, so that the other flags change what it set.
        if let pixel = take("--traced") {
            guard pixel.isFinite, pixel > 0 else {
                print("--traced needs the size of a pixel in millimetres, above 0")
                exit(2)
            }
            options = .traced(pixel: pixel)
        }
        if let value = take("--tolerance") { options.tolerance = value }
        if let value = take("--relative") { options.relativeTolerance = value }
        if let value = take("--line-tolerance") { options.lineTolerance = value }
        if let value = take("--min-sweep") { options.minimumSweepDeg = value }
        if let value = take("--min-curve-sweep") { options.minimumCurveSweepDeg = value }
        if let value = take("--max-step") { options.maximumLineStepDeg = value }
        if let value = take("--min-lines") {
            guard let whole = Int(exactly: value) else {
                print("--min-lines needs a whole number")
                exit(2)
            }
            options.minimumLineSegments = whole
        }
        if let value = take("--max-ratio") { options.maximumStepRatio = value }
        if let value = take("--min-radius") { options.minimumRadius = value }
        if let value = take("--max-radius") { options.maximumRadius = value }
        if let value = take("--min-sagitta") { options.minimumSagitta = value }
        if let value = take("--grid-line-tolerance") { options.gridLineTolerance = value }
        if let value = take("--grid-min-step") { options.gridLineMinimumStep = value }
        if let value = take("--grid-max-step") { options.gridLineMaximumStep = value }
        if let value = take("--grid-radius") { options.gridMinimumRadius = value }
        if let value = take("--grid-chord") { options.gridMinimumChord = value }
        if let value = take("--grid-max-chord") { options.gridMaximumChord = value }
        if let value = take("--grid-end-chords") { options.gridAbsorbEndChords = value != 0 }
        // `--noise producer` was the opt-in before the library read the file's own noise: it is
        // what no value gives now.
        if let at = rest.firstIndex(of: "--noise"), at + 1 < rest.count, rest[at + 1] == "producer"
        {
            rest.removeSubrange(at...(at + 1))
            options.coordinateNoise = nil
        }
        if let value = take("--noise") { options.coordinateNoise = value }
        if let value = take("--corner") { options.cornerDeg = value }
        if let value = take("--single-curve") { options.singleCurveNoises = value }
        if let at = rest.firstIndex(of: "--spline-chains") {
            rest.remove(at: at)
            options.splineChains = true
        }
        if let at = rest.firstIndex(of: "--no-spline-chains") {
            rest.remove(at: at)
            options.splineChains = false
        }
        if let at = rest.firstIndex(of: "--dashes") {
            let modes: [String: PDF.DashRecovery] = [
                "off": .off, "marked": .marked, "merged": .merged,
            ]
            guard at + 1 < rest.count, let mode = modes[rest[at + 1]] else {
                print("--dashes needs off, marked or merged")
                exit(2)
            }
            rest.removeSubrange(at...(at + 1))
            options.dashedLines = mode
        }
        if let at = rest.firstIndex(of: "--no-dashed-arcs") {
            rest.remove(at: at)
            options.dashedLines.arcs = false
        }
        if let at = rest.firstIndex(of: "--no-zero-length") {
            rest.remove(at: at)
            options.dashedLines.zeroLengthStrokes = false
        }
        if let value = take("--min-arc-dashes") {
            guard let whole = Int(exactly: value) else {
                print("--min-arc-dashes needs a whole number")
                exit(2)
            }
            options.dashedLines.minimumArcDashes = whole
        }
        if let at = rest.firstIndex(of: "--no-dashed-ellipses") {
            rest.remove(at: at)
            options.dashedLines.ellipses = false
        }
        if let value = take("--min-ellipse-dashes") {
            guard let whole = Int(exactly: value) else {
                print("--min-ellipse-dashes needs a whole number")
                exit(2)
            }
            options.dashedLines.minimumEllipseDashes = whole
        }
        if let value = take("--arc-radius-error") {
            options.dashedLines.maximumArcRadiusError = value
        }
        if let at = rest.firstIndex(of: "--no-ellipses") {
            rest.remove(at: at)
            options.ellipses = false
        }
        if let at = rest.firstIndex(of: "--no-smooth-chords") {
            rest.remove(at: at)
            options.smoothChords = false
        }
        if let value = take("--continuation-curvature") {
            guard value.isFinite, value >= 0 else {
                print("--continuation-curvature needs a fraction of 0 or more")
                exit(2)
            }
            options.continuationCurvature = value
        }
        if let at = rest.firstIndex(of: "--continuation") {
            guard at + 1 < rest.count,
                let mode = PDF.ArcFitting.Continuation(rawValue: rest[at + 1])
            else {
                print("--continuation needs never, changing or always")
                exit(2)
            }
            rest.removeSubrange(at...(at + 1))
            options.curveContinuation = mode
        }
        if let at = rest.firstIndex(of: "--no-chain-circles") {
            rest.remove(at: at)
            options.chainCircles = false
        }
        if let at = rest.firstIndex(of: "--no-closed-curve-circles") {
            rest.remove(at: at)
            options.closedCurveCircles = false
        }
        return (options, rest)
    }

    /// What recovery found in one file.
    struct ArcFileResult {
        var name: String
        var producer: String
        var pages: Int
        var fits: [PDF.ArcFit] = []
        var chains: [PDF.CurveChain] = []
        var ellipses: [PDF.EllipseFit] = []
        var curvesReplaced = 0
        var linesReplaced = 0
        /// The default drawing's curve and polyline-vertex counts, to show what the fits came from.
        var splines = 0
        var polylines = 0
        var lines = 0
        /// Pairs of arcs on one page that meet end to start on the same circle: a circle or arc
        /// that the writer split between paths, or subpaths, and recovery did not join.
        var joinable = 0
    }

    /// The number of pairs of arcs, one ending where the other starts, on the same circle: the
    /// centres, the radii and the ends within 0.02 mm plus 0.04 percent of the radius.
    func joinablePairs(_ fits: [PDF.ArcFit]) -> Int {
        func end(_ fit: PDF.ArcFit, _ degrees: Double) -> (Double, Double) {
            let point = fit.point(atDeg: degrees)
            return (point.x, point.y)
        }
        let arcs = fits.filter { $0.shape == .arc }
        var cells: [String: [Int]] = [:]
        func key(_ x: Double, _ y: Double) -> String {
            "\(Int((x / 0.5).rounded(.down)))/\(Int((y / 0.5).rounded(.down)))"
        }
        for (index, fit) in arcs.enumerated() {
            let (x, y) = end(fit, fit.endDeg)
            cells[key(x, y), default: []].append(index)
        }
        var pairs = 0
        for (index, fit) in arcs.enumerated() {
            let (sx, sy) = end(fit, fit.startDeg)
            let cx = Int((sx / 0.5).rounded(.down))
            let cy = Int((sy / 0.5).rounded(.down))
            for dx in -1...1 {
                for dy in -1...1 {
                    for other in cells["\(cx + dx)/\(cy + dy)"] ?? [] where other != index {
                        let g = arcs[other]
                        let (ex, ey) = end(g, g.endDeg)
                        let tolerance = 0.02 + 0.0004 * fit.radius
                        let sameCircle =
                            hypot(fit.center.x - g.center.x, fit.center.y - g.center.y)
                            <= tolerance && abs(fit.radius - g.radius) <= tolerance
                        if sameCircle && hypot(sx - ex, sy - ey) <= tolerance { pairs += 1 }
                    }
                }
            }
        }
        return pairs
    }

    func producerName(_ document: PDF.Document) -> String {
        let raw = document.producer ?? document.creator ?? "(none)"
        // Versions and build numbers vary file to file inside one writer.
        let words = raw.split(separator: " ").prefix { !($0.first?.isNumber ?? false) }
        let name = words.joined(separator: " ")
        return name.isEmpty ? raw : name
    }

    func arcResult(_ url: URL, _ options: PDF.ArcFitting) -> ArcFileResult? {
        guard let document = try? PDF.read(contentsOf: url) else { return nil }
        var result = ArcFileResult(
            name: url.lastPathComponent, producer: producerName(document),
            pages: document.pages.count)
        for page in document.pages {
            let fitted = page.fittedDrawing(options)
            result.fits += fitted.fits
            result.chains += fitted.chains
            result.ellipses += fitted.ellipses
            result.curvesReplaced += fitted.curvesReplaced
            result.linesReplaced += fitted.linesReplaced
            result.splines += fitted.drawing.counts.spline
            result.polylines += fitted.drawing.counts.polyline
            result.lines += fitted.drawing.counts.line
            result.joinable += joinablePairs(fitted.fits)
        }
        return result
    }

    func arcLine(_ r: ArcFileResult) -> String {
        let circles = r.fits.filter { $0.shape == .circle }
        let arcs = r.fits.filter { $0.shape == .arc }
        func inputs(_ fits: [PDF.ArcFit]) -> String {
            let by = Dictionary(grouping: fits, by: \.input).mapValues(\.count)
            return "curves \(by[.curves] ?? 0), lines \(by[.lines] ?? 0), mixed \(by[.mixed] ?? 0)"
        }
        let worst = r.fits.map(\.maxResidual).max() ?? 0
        return
            "\(r.name)\t\(r.producer)\tpages \(r.pages)\tcircles \(circles.count) (\(inputs(circles)))"
            + "\tarcs \(arcs.count) (\(inputs(arcs)))\treplaced curves \(r.curvesReplaced), lines "
            + "\(r.linesReplaced)\tleft: splines \(r.splines), polylines \(r.polylines)"
            + String(format: "\tworst residual %.4f mm", worst) + "\tjoinable \(r.joinable)"
    }

    func printArcFit(_ fit: PDF.ArcFit) { printArcFit(fit, note: "") }

    /// Prints the line of a fit with `note` at its end.
    func printArcFit(_ fit: PDF.ArcFit, note: String) {
        print(
            String(
                format:
                    "    %@ r %.4f at (%.3f, %.3f) from %.2f to %.2f  max %.5f rms %.5f  %@ x%d"
                    + "  grid %.4f  %@",
                fit.shape.rawValue, fit.radius, fit.center.x, fit.center.y, fit.startDeg,
                fit.endDeg, fit.maxResidual, fit.rmsResidual, fit.input.rawValue, fit.segments,
                fit.gridStep, fit.sources.map(\.description).joined(separator: ","))
                + (fit.dash.isEmpty
                    ? ""
                    : "  dash " + fit.dash.map { String(format: "%.3f", $0) }.joined(separator: " "))
                + note
        )
    }

    /// The per-producer table: files, files with a fit, circles and arcs by input, and the
    /// residuals.
    func printArcSummary(_ results: [ArcFileResult]) {
        let byProducer = Dictionary(grouping: results, by: \.producer)
        print("\nper producer (files, files with fits, circles, arcs; from curves / lines / mixed)")
        for (producer, files) in byProducer.sorted(by: { $0.key < $1.key }) {
            let fits = files.flatMap(\.fits)
            let circles = fits.filter { $0.shape == .circle }
            let arcs = fits.filter { $0.shape == .arc }
            func split(_ list: [PDF.ArcFit]) -> String {
                let by = Dictionary(grouping: list, by: \.input).mapValues(\.count)
                return "\(by[.curves] ?? 0)/\(by[.lines] ?? 0)/\(by[.mixed] ?? 0)"
            }
            let residuals = fits.map(\.maxResidual).sorted()
            let middle = residuals.isEmpty ? 0 : median(residuals)
            print(
                "  \(producer): files \(files.count), with fits \(files.filter { !$0.fits.isEmpty }.count),"
                    + " circles \(circles.count) (\(split(circles))), arcs \(arcs.count) (\(split(arcs))),"
                    + " curves replaced \(files.reduce(0) { $0 + $1.curvesReplaced }),"
                    + " lines replaced \(files.reduce(0) { $0 + $1.linesReplaced }),"
                    + String(
                        format: " residual median %.4f max %.4f mm", middle, residuals.last ?? 0)
                    + ", joinable pairs \(files.reduce(0) { $0 + $1.joinable })")
        }
        let allChains = results.flatMap(\.chains)
        let chains = allChains.filter { $0.input == .curves }
        if !chains.isEmpty {
            let before = chains.reduce(0) { $0 + 3 * $1.curves + 1 }
            let after = chains.reduce(0) { $0 + $1.controlPoints }
            let circular = chains.filter { $0.isCircular == true }.count
            let notCircular = chains.filter { $0.isCircular == false }.count
            print(
                "spline chains: \(chains.count), replacing \(chains.reduce(0) { $0 + $1.curves })"
                    + " curves; control points \(before) before, \(after) after; the test takes"
                    + " \(circular) for a circle, \(notCircular) not, "
                    + "\(chains.count - circular - notCircular) too short to test; "
                    + "joints moved by the rounding in \(chains.filter { $0.adjustment > 0 }.count)"
            )
        }
        let smoothed = allChains.filter { $0.input == .lines }
        if !smoothed.isEmpty {
            let worst = smoothed.map(\.maxError).max() ?? 0
            print(
                "smoothed chord runs: \(smoothed.count) splines, replacing "
                    + "\(smoothed.reduce(0) { $0 + $1.curves }) chords with "
                    + "\(smoothed.reduce(0) { $0 + $1.controlPoints }) control points; "
                    + String(format: "farthest off the chords %.4f mm", worst))
        }
        let ellipses = results.flatMap(\.ellipses)
        if !ellipses.isEmpty {
            let whole = ellipses.filter { $0.shape == .ellipse }.count
            let curves = ellipses.filter { $0.input == .curves }.count
            print(
                "ellipses: \(ellipses.count) (\(whole) whole, \(ellipses.count - whole) arcs), "
                    + "from \(curves) chains of curves and \(ellipses.count - curves) runs of chords; "
                    + "replacing \(ellipses.reduce(0) { $0 + $1.segments }) segments")
        }
        let all = results.flatMap(\.fits)
        print(
            "total: \(results.count) files, \(results.filter { !$0.fits.isEmpty }.count) with fits, "
                + "circles \(all.filter { $0.shape == .circle }.count), "
                + "arcs \(all.filter { $0.shape == .arc }.count), "
                + "joinable pairs \(results.reduce(0) { $0 + $1.joinable })")
    }

    /// One pair's recovered circles and arcs against the reference's.
    struct ArcPairResult {
        var name: String
        var producer: String
        var scale: Double
        var fits: [PDF.ArcFit]
        var comparison: PDF.ArcComparison
        /// The circles and arcs recovered from dashes, where the options ask for them and
        /// the page has one.
        var dashed: DashedArcPair?
        /// The ellipses recovered from dashes, likewise.
        var dashedEllipses: DashedEllipsePair?
        /// The runs of dashes that were given a line type and no shape.
        var dashedStrokes: [PDF.DashedStrokes] = []
        /// How much of the PDF's length the reference has, and of the reference's the PDF.
        var covered = PDF.CoveredShare(
            pdf: 0, reference: 0, pdfSamples: 0, referenceSamples: 0, tolerance: 0)
        /// The class of each fit with no reference, by its position among the fits.
        var unmatchedClasses: [Int: PDF.UnmatchedFitClass] = [:]
        var matches: [PDF.ArcMatch] { comparison.matches }
    }

    func percentile(_ values: [Double], _ p: Double) -> Double {
        let sorted = values.sorted()
        return sorted.isEmpty ? .nan : sorted[min(sorted.count - 1, Int(Double(sorted.count) * p))]
    }

    /// `pdfprobe arc-pairs <folder>`: for each PDF beside a DXF (or a JWW) of the same drawing,
    /// the recovered circles and arcs against the reference's, by coordinates.
    ///
    /// Placing a reference takes minutes over the whole folder and does not depend on the options
    /// under test, so with `PDFPROBE_PLACEMENTS` set to a file path the placements are kept there
    /// and read back on the next run. `bound` and `onCircle` are the two measures of
    /// `PDF.compareArcs`, the flags `--bound` and `--on-circle`.
    func arcPairs(
        _ folder: URL, _ options: PDF.ArcFitting, excluded: Set<String>, detail: Bool,
        bound: Double, onCircle: Double = PDF.onCircleTolerance, table: String? = nil,
        dashedTable: String? = nil
    ) -> [ArcPairResult] {
        var rows: [String] = []
        var dashedRows: [String] = []
        defer {
            if let dashedTable {
                try? ([DashedArcPair.tableHead] + dashedRows).joined(separator: "\n").write(
                    toFile: dashedTable, atomically: true, encoding: .utf8)
            }
            if let table {
                let head =
                    "file\tproducer\tmatched\tshape\tinput\tsegments\tsweep\tradius"
                    + "\tmax\trms\tstepRatio\tradiusError\tcentreError\tendpointError\tscale\tsupport\tmarker"
                    + "\tradiusSigma\tdecided\tgrid" + ArcMatchQuality.head
                    + ArcSheetCoverage.head
                try? ([head] + rows).joined(separator: "\n").write(
                    toFile: table, atomically: true, encoding: .utf8)
            }
        }
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        var results: [ArcPairResult] = []
        var cache = PlacementCache()
        defer { cache.save() }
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
            let fitted = page.fittedDrawing(options)
            let key = PlacementCache.key(
                folder: folder, file: file, paired: paired, excluded: excluded)
            guard let placement = cache.placement(key, page: page, reference: reference) else {
                continue
            }
            let comparison = PDF.compareArcs(
                fitted, with: reference, placedBy: placement, within: bound, onCircle: onCircle,
                deviceStep: page.deviceStep)
            // The shares are of the default drawing, as `pairs` has them, and of the reference
            // with the layers left out that the comparison leaves out.
            let covered = PDF.coveredShare(of: page.drawing(), with: reference, placedBy: placement)
            var classes: [Int: PDF.UnmatchedFitClass] = [:]
            for (position, found) in zip(
                comparison.unmatchedFits, comparison.unmatchedClasses(of: fitted, on: page))
            {
                classes[position] = found
            }
            let result = ArcPairResult(
                name: file, producer: producerName(document), scale: placement.scale,
                fits: fitted.fits, comparison: comparison,
                dashed: dashedArcPair(
                    fitted, reference: reference, placement: placement, bound: bound,
                    onCircle: onCircle),
                dashedEllipses: dashedEllipsePair(
                    fitted, reference: reference, placement: placement),
                dashedStrokes: fitted.dashedStrokes, covered: covered,
                unmatchedClasses: classes)
            results.append(result)
            if let dashed = result.dashed {
                dashedRows += dashed.rows(
                    file: file, producer: result.producer, scale: placement.scale)
            }
            let errors = result.matches.map { abs($0.radiusError) / placement.scale }
            let scale = String(format: "%.5f", placement.scale)
            let worst = String(
                format: "median %.4f max %.4f", median(errors), errors.max() ?? 0)
            print(
                "\(file)\t\(result.producer)\tscale \(scale)"
                    + "\treference circles+arcs \(comparison.referenceCount)\tfits \(fitted.fits.count)"
                    + "\tmatched \(result.matches.count)"
                    + "\tpoint markers \(comparison.pointMarkers.count)"
                    + "\tunmatched fits \(comparison.unmatchedFits.count)"
                    + "\tunmatched reference \(comparison.unmatchedReference.count)"
                    + "\tfull-size radius error \(worst)" + (result.dashed?.line ?? "")
                    + (result.dashedEllipses?.line ?? "")
                    + dashedStrokesLine(result.dashedStrokes) + ArcSheetCoverage.line(covered))
            if table != nil {
                var byFit: [Int: PDF.ArcMatch] = [:]
                for match in comparison.matches { byFit[match.fit] = match }
                for (position, fit) in fitted.fits.enumerated() {
                    let match = byFit[position]
                    var fields: [String] = [
                        file, result.producer, match == nil ? "0" : "1", fit.shape.rawValue,
                        fit.input.rawValue, "\(fit.segments)", "\(fit.sweepDeg)", "\(fit.radius)",
                        "\(fit.maxResidual)", "\(fit.rmsResidual)", "\(fit.stepRatio)",
                        match.map { "\($0.radiusError)" } ?? "",
                        match.map { "\($0.centreError)" } ?? "",
                        match?.endpointError.map { "\($0)" } ?? "", "\(placement.scale)",
                        "\(comparison.support[position])",
                        comparison.pointMarkers.contains(position) ? "1" : "0",
                        fit.radiusSigma.map { "\($0)" } ?? "", fit.decidedBy.rawValue,
                        "\(fit.gridStep)",
                    ]
                    fields += ArcMatchQuality.fields(
                        fit, match: match,
                        sides: comparison.sides.indices.contains(position)
                            ? comparison.sides[position] : nil, in: comparison)
                    fields += ArcSheetCoverage.fields(
                        position: position, share: covered, comparison: comparison,
                        classes: classes)
                    rows.append(fields.joined(separator: "\t"))
                }
            }
            if detail {
                for line in result.dashedEllipses?.details ?? [] { print(line) }
                for line in dashedStrokesDetails(result.dashedStrokes) { print(line) }
                for position in comparison.unmatchedFits {
                    print("    unmatched ", terminator: "")
                    printArcFit(
                        fitted.fits[position], note: ArcSheetCoverage.detail(classes[position]))
                }
                for round in comparison.unmatchedReference {
                    let span = round.spanDeg.map {
                        String(format: " from %.1f to %.1f", $0[0], $0[1])
                    }
                    print(
                        String(
                            format: "    missed reference r %.4f at (%.3f, %.3f)%@",
                            round.radius, round.center.x, round.center.y, span ?? " (circle)"))
                }
                for match in comparison.matches {
                    let fit = fitted.fits[match.fit]
                    let end = match.endpointError.map { String(format: "%.3f", $0) } ?? "-"
                    print(
                        String(
                            format:
                                "    matched %@ x%d r %.4f (paper) reference r %.4f %@ radius error %.4f centre error %.4f endpoints %@ %@ %@ width %.4f",
                            fit.shape.rawValue, fit.segments, fit.radius,
                            fit.radius - match.radiusError,
                            match.referenceIsCircle ? "circle" : "arc", match.radiusError,
                            match.centreError, end, fit.input.rawValue,
                            fit.sources.map(\.description).joined(separator: ","), fit.lineWidth)
                            + ArcMatchQuality.detail(
                                match,
                                sides: comparison.sides.indices.contains(match.fit)
                                    ? comparison.sides[match.fit] : nil))
                }
            }
        }
        return results
    }

    /// The totals over every pair: how many fits the reference confirms, the errors of those that
    /// it does, in millimetres on the paper and at full size (reference units), and the circles
    /// and arcs of the reference that no fit matched.
    func printArcPairSummary(_ results: [ArcPairResult]) {
        func spread(_ label: String, _ paper: [Double], _ full: [Double]) {
            let first = String(
                format: "median %.4f p90 %.4f max %.4f", median(paper), percentile(paper, 0.9),
                paper.max() ?? 0)
            let second = String(
                format: "median %.4f p90 %.4f max %.4f", median(full), percentile(full, 0.9),
                full.max() ?? 0)
            print("  \(label) on the paper (mm): \(first); at full size: \(second)")
        }
        func block(_ title: String, _ list: [ArcPairResult]) {
            let fits = list.reduce(0) { $0 + $1.fits.count }
            let matched = list.flatMap { r in r.matches.map { (r, $0) } }
            let unmatchedFits = list.reduce(0) { $0 + $1.comparison.unmatchedFits.count }
            let markers = list.reduce(0) { $0 + $1.comparison.pointMarkers.count }
            let reference = list.reduce(0) { $0 + $1.comparison.referenceCount }
            let missed = list.reduce(0) { $0 + $1.comparison.unmatchedReference.count }
            print(
                "\(title): pairs \(list.count), fits \(fits), matched \(matched.count), "
                    + "circles on a reference point \(markers), unmatched fits \(unmatchedFits)")
            print("  reference circles+arcs \(reference), with no fit \(missed)")
            spread(
                "radius error", matched.map { abs($0.1.radiusError) },
                matched.map { abs($0.1.radiusError) / $0.0.scale })
            spread(
                "centre error", matched.map { $0.1.centreError },
                matched.map { $0.1.centreError / $0.0.scale })
            let relative = matched.map {
                abs($0.1.radiusError) / max($0.0.fits[$0.1.fit].radius, 1e-9)
            }
            let share = String(
                format: "median %.5f p90 %.5f max %.5f", median(relative),
                percentile(relative, 0.9), relative.max() ?? 0)
            print("  radius error as a fraction of the radius: \(share)")
            for line in ArcMatchQuality.summary(list) { print(line) }
            for line in ArcSheetCoverage.summary(list) { print(line) }
        }
        block("all", results)
        for (producer, list) in Dictionary(grouping: results, by: \.producer).sorted(by: {
            $0.key < $1.key
        }) {
            block(producer, list)
        }
    }
#endif

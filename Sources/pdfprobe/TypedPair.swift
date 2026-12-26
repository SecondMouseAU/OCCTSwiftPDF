// TypedPair.swift
// pdfprobe
//
// One synthetic pair for `pdfprobe typed`: its PDF read by `fittedDrawing()` at the default options,
// laid over its DXF by the transform the manifest states (no fitting), and scored.

#if os(macOS)
    import Foundation
    import OCCTSwiftPDF
    import SwiftDXF
    import TypedScoring

    /// The bounds one scoring uses: the producer's tolerance scaled, and the direction gate.
    struct TypedSetting: Sendable {
        var label: String
        var toleranceScale: Double
        var gateDeg: Double

        /// The first is the one every table but the sensitivity table reports.
        static let all = [
            TypedSetting(label: "stated", toleranceScale: 1, gateDeg: 30),
            TypedSetting(label: "tolerance x0.5", toleranceScale: 0.5, gateDeg: 30),
            TypedSetting(label: "tolerance x2", toleranceScale: 2, gateDeg: 30),
            TypedSetting(label: "tolerance x4", toleranceScale: 4, gateDeg: 30),
            TypedSetting(label: "gate 15 deg", toleranceScale: 1, gateDeg: 15),
            TypedSetting(label: "gate 60 deg", toleranceScale: 1, gateDeg: 60),
        ]
    }

    struct TypedPairResult: Sendable {
        var pair = ""
        var solid = ""
        var sheet = ""
        var producer = ""
        var tolerance = 0.0
        /// One per setting, in the order of `TypedSetting.all` (only the first with no
        /// sensitivity).
        var scores: [PairScore] = []
        /// The score of `drawing()`, the unrecovered read, at the stated bounds.
        var unrecovered = PairScore()
        /// The distance of the PDF's paths from the DXF, and of the DXF's view geometry from them.
        var toTruth = DeviationHistogram()
        var fromTruth = DeviationHistogram()
        /// Lengths farther than 1 mm, which the histograms leave out.
        var strayPaths = 0.0
        var strayTruth = 0.0
        /// The entities of the circles and arcs that `arc-pairs` would count unmatched.
        var unmatchedArcs: Set<Int> = []
        var seconds = 0.0
        var error: String?
    }

    func typedPair(
        _ manifestURL: URL, sensitivity: Bool, options: PDF.ArcFitting = PDF.ArcFitting()
    ) -> TypedPairResult {
        var result = TypedPairResult()
        let started = Date()
        do {
            let manifest = try PairManifest.read(contentsOf: manifestURL)
            let folder = manifestURL.deletingLastPathComponent()
            let parts = manifest.pair.split(separator: "/").map(String.init)
            result.pair = manifest.pair
            result.solid = parts.first ?? ""
            result.sheet = parts.count > 1 ? parts[1] : ""
            result.producer = manifest.producer.id
            result.tolerance = ProducerTolerance.value(for: manifest.producer.id)

            let reference = try DXF.read(contentsOf: folder.appendingPathComponent("drawing.dxf"))
            let document = try PDF.read(
                contentsOf: folder.appendingPathComponent("drawing.pdf"), maximumPages: 1)
            guard let page = document.pages.first, page.rotation == 0 else {
                result.error = "no upright first page"
                return result
            }
            let perMillimetre = manifest.producer.pointsPerMillimetre
            let transform = SheetTransform(
                pointsPerMillimetre: perMillimetre, cropX: page.cropBox.minX,
                cropY: page.cropBox.minY)
            let truth = try TruthDrawing(drawing: reference, manifest: manifest)
            let fitted = page.fittedDrawing(options)
            let recovered = RecoveredCurve.curves(of: fitted.drawing, moved: transform)
            for setting in sensitivity ? TypedSetting.all : [TypedSetting.all[0]] {
                let scorer = PairScorer(
                    settings: ScoreSettings(
                        tolerance: result.tolerance * setting.toleranceScale,
                        gateDeg: setting.gateDeg))
                result.scores.append(scorer.score(truth, against: recovered))
            }

            let drawn = RecoveredCurve.curves(of: page.drawing(), moved: transform)
            let scorer = PairScorer(settings: ScoreSettings(tolerance: result.tolerance))
            result.unrecovered = scorer.score(truth, against: drawn)
            let sheet = SegmentGrid((truth.geometry + truth.furniture).map(\.curve))
            result.strayPaths = result.toTruth.measure(drawn.map(\.curve), from: sheet)
            let paths = SegmentGrid(drawn.map(\.curve))
            result.strayTruth = result.fromTruth.measure(truth.geometry.map(\.curve), from: paths)

            // `arc-pairs` matches a fit with a reference circle or arc within 0.5 mm in centre and
            // radius whose circle the fit's points are on (`PDF.onCircleTolerance`); the
            // reference is placed on the paper by the same stated transform.
            let points = 25.4 / 72
            let comparison = PDF.compareArcs(
                fitted, with: reference,
                placedBy: PDF.Placement(
                    scale: perMillimetre * points, rotationDeg: 0,
                    translationX: -page.cropBox.minX * points,
                    translationY: -page.cropBox.minY * points))
            result.unmatchedArcs = Set(
                comparison.unmatchedFits.map { fitted.fits[$0].entityIndex })
        } catch {
            result.error = "\(error)"
        }
        result.seconds = Date().timeIntervalSince(started)
        return result
    }
#endif

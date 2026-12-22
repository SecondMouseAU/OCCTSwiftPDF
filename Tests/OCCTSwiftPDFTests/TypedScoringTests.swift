import Foundation
import SwiftDXF
import Testing
import TypedScoring
import simd

/// The scoring behind `pdfprobe typed`, on cases small enough to know the answer.
@Suite("Typed scoring")
struct TypedScoringTests {
    typealias S = TypedShapes

    /// The share of the truth of `kind` with exactly this outcome.
    static func share(_ score: PairScore, _ kind: TruthKind, _ outcome: RecallOutcome) -> Double {
        score.share(kind) { $0 == outcome }
    }

    @Test("The same drawing scores full marks")
    func exactMatch() throws {
        let entities: [(TruthKind, DXF.Entity)] = [
            (.line, S.line((0, 0), (30, 0))),
            (.circle, S.circle(0, 20, 5)),
            (.ellipseArc, S.ellipse(20, 12, from: 0, to: 2)),
        ]
        let score = S.score(S.truth(entities), S.recovered(entities.map(\.1)))
        for kind in [TruthKind.line, .circle, .ellipseArc] {
            #expect(score.sameShare(kind) > 0.999)
        }
        for kind in [CurveKind.line, .circle, .ellipseArc] {
            #expect(score.scoredLength(kind) > 1)
            #expect(score.falseLength(kind) < 0.001)
        }
        let worst = score.conics.map { max($0.center, $0.major, $0.minor) }.max()
        #expect(score.conics.count == 2)
        if let worst { #expect(worst < 1e-9) }
    }

    @Test("A circle left as chords is covered, by lines")
    func chordedCircle() {
        // 72 chords of a 10 mm circle are within 0.0096 mm of it.
        let truth = S.truth([(.circle, S.circle(0, 0, 10))])
        let chords = S.recovered([S.chordedCircle(radius: 10, chords: 72)])
        let score = S.score(truth, chords)
        #expect(Self.share(score, .circle, .recovered(.line)) > 0.999)
        #expect(score.sameShare(.circle) == 0)
        #expect(score.missedShare(.circle) == 0)
        #expect(score.precision[.line]?[.wrong(.circle)] ?? 0 > 62)
        // A tolerance tighter than the sagitta misses the middles of the chords.
        let tight = S.score(truth, chords, tolerance: 0.001)
        #expect(tight.missedShare(.circle) > 0.5)
    }

    @Test("An ellipse read as arcs is covered, by arcs")
    func ellipseReadAsArcs() {
        let truth = S.truth([(.ellipse, S.ellipse(20, 12))])
        let score = S.score(truth, S.recovered(S.ellipseAsArcs(20, 12, pieces: 36)))
        #expect(Self.share(score, .ellipse, .recovered(.arc)) > 0.999)
        #expect(score.sameShare(.ellipse) == 0)
        #expect(score.falseLength(.arc) / score.scoredLength(.arc) > 0.999)
        #expect(score.precision[.arc]?[.wrong(.ellipse)] ?? 0 > 100)
        // None of the arcs is half on truth of its own family, so none has parameter errors.
        #expect(score.conics.isEmpty)
        #expect(score.fits.allSatisfy { $0.support == .truth(.ellipse) })
    }

    @Test("A false ellipse is false over a circle and over nothing")
    func falseEllipse() {
        let truth = S.truth([(.circle, S.circle(0, 0, 5)), (.line, S.line((-9, 9), (9, 9)))])
        let score = S.score(truth, S.recovered([S.ellipse(5, 3)]))
        #expect(score.precision[.ellipse]?[.right] == nil)
        #expect(score.precision[.ellipse]?[.nothingInView] ?? 0 > 15)
        #expect(score.falseLength(.ellipse) == score.scoredLength(.ellipse))
        #expect(score.missedShare(.line) == 1)
        #expect(score.missedShare(.circle) > 0.7)
    }

    @Test("A curve on the sheet's furniture is not scored")
    func furniture() {
        let truth = S.truth([], furniture: [S.line((0, 0), (20, 0))])
        let score = S.score(truth, S.recovered([S.line((0, 0), (20, 0))]))
        #expect(abs((score.precision[.line]?[.furniture] ?? 0) - 20) < 0.001)
        #expect(score.scoredLength(.line) == 0)
    }

    @Test("A circle that joins two truth arcs reads them; over one arc alone it does not")
    func joinedArcs() {
        let halves: [(TruthKind, DXF.Entity)] = [
            (.arc, S.arc(0, 0, 10, 0, 180)), (.arc, S.arc(0, 0, 10, 180, 360)),
        ]
        let joined = S.score(S.truth(halves), S.recovered([S.circle(0, 0, 10)]))
        #expect(Self.share(joined, .arc, .joined(.circle)) > 0.999)
        #expect(joined.sameShare(.arc) > 0.999)
        let over = S.score(S.truth([halves[0]]), S.recovered([S.circle(0, 0, 10)]))
        #expect(Self.share(over, .arc, .recovered(.circle)) > 0.999)
        #expect(over.sameShare(.arc) == 0)
        #expect(over.falseLength(.circle) > 30)
    }

    @Test("A spline on a circle may be read as an arc; another spline may not")
    func circularSpline() {
        let arc = S.arc(0, 0, 10, 0, 90)
        let onCircle = S.score(S.truth([(.circularSpline, arc)]), S.recovered([arc]))
        #expect(onCircle.sameShare(.circularSpline) > 0.999)
        let freeform = S.score(S.truth([(.spline, arc)]), S.recovered([arc]))
        #expect(freeform.sameShare(.spline) == 0)
        #expect(freeform.precision[.arc]?[.wrong(.spline)] ?? 0 > 15)
    }

    @Test("A spline on an ellipse is found to be one, and may be read as one")
    func ellipticSpline() throws {
        let arc = CurveSampler().curves(of: S.ellipse(20, 12, from: 0.3, to: 2.1))
        let found = arc.first.flatMap {
            EllipseThrough.fit($0.curve.pieces.map(\.mid) + [$0.curve.start, $0.curve.end])
        }
        #expect(found != nil)
        if let found {
            #expect(found.deviation < 0.001)
            #expect(abs(found.shape.major - 20) < 0.01)
            #expect(abs(found.shape.minor - 12) < 0.01)
            #expect(simd_length(found.shape.center) < 0.01)
        }
        // A cubic with an inflection is no ellipse.
        let wave = (0...60).map { step -> SIMD2<Double> in
            let x = Double(step) / 3
            return SIMD2(x, 3 * sin(x / 3))
        }
        #expect((EllipseThrough.fit(wave)?.deviation ?? 1) > 0.005)
        let ellipse = S.ellipse(20, 12, from: 0.3, to: 2.1)
        let score = S.score(S.truth([(.ellipticSpline, ellipse)]), S.recovered([ellipse]))
        #expect(score.sameShare(.ellipticSpline) > 0.999)
        #expect(score.falseLength(.ellipseArc) < 0.001)
    }

    @Test("A rounded corner is a corner not passed through")
    func roundedCorner() {
        let truth = S.truth([
            (.line, S.line((0, 0), (10, 0))), (.line, S.line((10, 0), (10, 10))),
        ])
        let sharp = S.score(
            truth, S.recovered([S.line((0, 0), (10, 0)), S.line((10, 0), (10, 10))]))
        #expect(sharp.corners == 1)
        #expect(sharp.cornerMisses.isEmpty)
        // The corner cut off by a quarter circle of 1 mm, which passes 0.414 mm from it.
        let rounded = S.score(
            truth,
            S.recovered([
                S.line((0, 0), (9, 0)), S.arc(9, 1, 1, 270, 360), S.line((10, 1), (10, 10)),
            ]))
        #expect(rounded.cornerMisses.count == 1)
        if let distance = rounded.cornerMisses.first {
            #expect(abs(distance - (2.0.squareRoot() - 1)) < 0.001)
        }
    }

    @Test("A spline that strays from the truth reports how far")
    func strayingSpline() throws {
        let truth = S.truth([(.line, S.line((0, 0), (10, 0)))])
        let bulge = DXF.Entity.spline(
            DXF.Spline(
                degree: 3,
                controlPoints: [
                    DXF.Point(0, 0), DXF.Point(3, 4), DXF.Point(7, 4), DXF.Point(10, 0),
                ], knots: [0, 0, 0, 0, 1, 1, 1, 1], layer: "0", color: 7))
        let score = S.score(truth, S.recovered([S.line((0, 0), (10, 0)), bulge], fitted: true))
        #expect(score.precision[.spline]?[.nothingInView] ?? 0 > 9)
        // Only curves lying mostly on the views are listed, and this one lies mostly off them.
        #expect(score.splines.isEmpty)
    }

    @Test("Recovered curves are moved by the stated transform")
    func sheetTransform() {
        let transform = SheetTransform(pointsPerMillimetre: 2.8346, cropX: 2.8346, cropY: 0)
        let drawing = DXF.Drawing(entities: [S.circle(10, 20, 5)])
        let moved = RecoveredCurve.curves(of: drawing, moved: transform)
        #expect(moved.count == 1)
        if let conic = moved.first?.conic {
            let scale = 72 / 25.4 / 2.8346
            #expect(abs(conic.major - 5 * scale) < 1e-12)
            #expect(abs(conic.center.x - (10 * scale + 1)) < 1e-12)
            #expect(abs(conic.center.y - 20 * scale) < 1e-12)
        }
    }

    @Test("The manifest says which entities are a view's and which splines are circles")
    func manifest() throws {
        let json = """
            {"pair": "s/sheet/p", "producer": {"id": "p", "pointsPerMillimetre": 2.834645669},
             "views": [{"name": "front", "bounds": [[0, 0], [10, 10]]}],
             "entities": [
               {"handle": "1", "kind": "LINE", "layer": "VISIBLE", "view": "front"},
               {"handle": "2", "kind": "SPLINE", "layer": "HIDDEN", "view": "front",
                "circleCenter": [0, 0], "circleRadius": 4, "circleDeviation": 0.001},
               {"handle": "3", "kind": "LINE", "layer": "DIMENSION", "view": "front"}]}
            """
        let manifest = try JSONDecoder().decode(PairManifest.self, from: Data(json.utf8))
        var drawing = DXF.Drawing(entities: [
            S.line((0, 0), (10, 0)),
            .spline(
                DXF.Spline(
                    degree: 1, controlPoints: [DXF.Point(4, 0), DXF.Point(0, 4)],
                    knots: [0, 0, 1, 1])),
            S.line((0, 5), (10, 5)),
        ])
        drawing.identities = ["1", "2", "3"].enumerated().map {
            DXF.Identity(handle: $0.element, locator: "ENTITIES:\($0.offset)")
        }
        let truth = try TruthDrawing(drawing: drawing, manifest: manifest)
        #expect(truth.geometry.map(\.kind) == [.line, .circularSpline])
        #expect(truth.furniture.map(\.layer) == ["DIMENSION"])
        if let conic = truth.geometry.last?.conic { #expect(conic.major == 4) }
    }

    @Test(
        "A recovered spline reports the farthest it stands from the truth, and a truth spline how far the drawing is from it"
    )
    func splineDistances() throws {
        // A cubic Bezier with controls 0.04 off a line is 0.03 off it at its middle.
        let nearLine = DXF.Entity.spline(
            DXF.Spline(
                degree: 3,
                controlPoints: [
                    DXF.Point(0, 0), DXF.Point(3, 0.04), DXF.Point(7, 0.04), DXF.Point(10, 0),
                ], knots: [0, 0, 0, 0, 1, 1, 1, 1], layer: "0", color: 7))
        let line = S.truth([(.line, S.line((0, 0), (10, 0)))])
        let score = S.score(line, S.recovered([nearLine], fitted: true))
        let recovered = try #require(score.splines.first)
        #expect(score.splines.count == 1)
        #expect(abs(recovered.maxDistance - 0.03) < 0.005)
        // The truth is a line, not a spline.
        #expect(!recovered.onSpline)
        // A truth spline that bulges 3 mm from the only line drawn is 3 mm from the drawing.
        let bulge = DXF.Entity.spline(
            DXF.Spline(
                degree: 3,
                controlPoints: [
                    DXF.Point(0, 0), DXF.Point(3, 4), DXF.Point(7, 4), DXF.Point(10, 0),
                ], knots: [0, 0, 0, 0, 1, 1, 1, 1], layer: "0", color: 7))
        let apart = S.score(
            S.truth([(.spline, bulge)]), S.recovered([S.line((0, 0), (10, 0))]))
        let truthSpline = try #require(apart.truthSplines.first)
        #expect(apart.truthSplines.count == 1)
        #expect(abs(truthSpline.maxDistance - 3) < 0.1)
    }

    @Test("A line that crosses a curve steeply does not cover it, unless the gate is open")
    func directionGate() {
        // The truth line is 1 mm long and the other crosses it at 60 degrees, so each stands
        // within the tolerance of 1 mm of the other along its length.
        let truth = S.truth([(.line, S.line((0, 0), (1, 0)))])
        let crossing = S.recovered([S.line((0, 0), (2, 3.4641))])
        let gated = PairScorer(settings: ScoreSettings(tolerance: 1)).score(
            truth, against: crossing)
        let open = PairScorer(settings: ScoreSettings(tolerance: 1, gateDeg: 90))
            .score(truth, against: crossing)
        #expect(open.sameShare(.line) > 0.99)
        #expect(gated.sameShare(.line) < 0.01)
    }
}

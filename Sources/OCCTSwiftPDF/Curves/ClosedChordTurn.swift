// ClosedChordTurn.swift
// OCCTSwiftPDF
//
// What a subpath of chords that closes on itself is, where its vertices are those of a circle
// cut in equal steps: the circle, or a polygon. The vertices do not say which, a regular
// polygon being exactly a circle stepped round by one angle; the length of the chords does.

import Foundation

/// What a closed stroke of chords, whose vertices are those of a circle cut in equal steps, is
/// read as.
enum ClosedChordTurn: Sendable {
    /// One circle.
    case circle(CurveCircle)
    /// A polygon: the stroke stays its chords, and no piece of it is an arc or a spline.
    ///
    /// Its chords are longer than a driver cuts a circle into
    /// (``CurveClassifier/isLongChord(_:on:grid:_:)``, issue 108).
    case polygon

    /// The circle, where it is one.
    var circle: CurveCircle? {
        if case .circle(let circle) = self { circle } else { nil }
    }
}

extension CurveClassifier {
    /// The chord of a turn cut into `chords` equal chords on `circle`, in the circle's units.
    static func turnChord(_ chords: Int, on circle: Circle) -> Double {
        2 * circle.radius * sin(.pi / Double(max(chords, 1)))
    }

    /// Whether a whole turn of `chords` chords on `circle` is in chords longer than a driver
    /// at device resolution cuts a circle into: more than
    /// ``PDF/ArcFitting/gridMaximumChord`` steps of `grid` (issue 108).
    ///
    /// A driver cuts to the device and not to an angle. On the paired sheets, which are of
    /// one application through one driver, each of the 510 closed strokes of seven chords or
    /// more that the rule reads as a circle is in chords of 1.64 to 2.24 grid steps, whatever
    /// its radius: a circle of 5 steps in radius has 16 chords and one of 177 steps has 557.
    /// A polygon that a CAD draws has as many sides at any size, so its sides grow with it:
    /// sixteen sides are over three steps each from a circumradius of 7.7 steps, and
    /// thirty-two from 15.3. The number is the one the tolerances ask of a run the grid's
    /// tolerance lets through, and the closed-stroke rule of a stroke of fewer than fifteen
    /// chords. It was not fitted to these strokes.
    ///
    /// What it costs is a true circle that a writer cut into chords of more than that many
    /// steps: its vertices are those of the polygon, and it is read as one.
    static func isLongChord(
        _ chords: Int, on circle: Circle, grid: Double, _ options: PDF.ArcFitting
    ) -> Bool {
        turnChord(chords, on: circle) > options.gridMaximumChord * grid
    }

    /// Whether `arc`, a run of chords the test's search found, goes all the way round in
    /// chords longer than a driver cuts (``isLongChord(_:on:grid:_:)``): a polygon's turn,
    /// which is no circle though its vertices are those of a circle cut in equal steps.
    ///
    /// A vertex the writer repeats is no chord, as in ``chordCircle(_:_:sigma:grid:closed:)``.
    static func isLongTurn(
        _ arc: RecoveredArc, grid: Double, _ options: PDF.ArcFitting
    ) -> Bool {
        guard arc.isCircle else { return false }
        let chords = max(1, DistinctPoints.of(arc.points).points.count - 1)
        return isLongChord(chords, on: arc.circle, grid: grid, options)
    }
}

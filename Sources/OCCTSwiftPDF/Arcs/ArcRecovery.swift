// ArcRecovery.swift
// OCCTSwiftPDF
//
// Finds the runs of a subpath that are one circle or arc: consecutive straight segments and Bezier
// curves, in millimetres on the paper, that one circle passes within the tolerance of everywhere.

import Foundation

/// One straight segment or Bezier curve of a subpath, in millimetres on the paper.
enum ArcElement: Equatable, Sendable {
    case line(SIMD2<Double>, SIMD2<Double>)
    case curve(SIMD2<Double>, SIMD2<Double>, SIMD2<Double>, SIMD2<Double>)

    var start: SIMD2<Double> {
        switch self {
        case .line(let a, _): a
        case .curve(let a, _, _, _): a
        }
    }

    var end: SIMD2<Double> {
        switch self {
        case .line(_, let b): b
        case .curve(_, _, _, let d): d
        }
    }

    var isCurve: Bool {
        if case .curve = self { true } else { false }
    }

    /// Whether the element is a point the subpath repeats: a straight segment to where the pen
    /// already is.
    ///
    /// Its two ends are the same numbers through the same transform, so they are compared
    /// exactly. It is a vertex written twice and no segment of a run (``DrawnElements``).
    var isPoint: Bool {
        if case .line(let a, let b) = self { a == b } else { false }
    }

    /// The direction the element leaves its start in, or `nil` if it has no length.
    var startDirection: SIMD2<Double>? {
        switch self {
        case .line(let a, let b): Self.direction(from: a, to: b)
        case .curve(let a, let b, let c, let d):
            Self.direction(from: a, to: b) ?? Self.direction(from: a, to: c)
                ?? Self.direction(from: a, to: d)
        }
    }

    /// The direction the element arrives at its end in, or `nil` if it has no length.
    var endDirection: SIMD2<Double>? {
        switch self {
        case .line(let a, let b): Self.direction(from: a, to: b)
        case .curve(let a, let b, let c, let d):
            Self.direction(from: c, to: d) ?? Self.direction(from: b, to: d)
                ?? Self.direction(from: a, to: d)
        }
    }

    private static func direction(from a: SIMD2<Double>, to b: SIMD2<Double>) -> SIMD2<Double>? {
        let d = b - a
        let length = (d.x * d.x + d.y * d.y).squareRoot()
        return length > 1e-12 ? d / length : nil
    }

    /// Curve samples per Bezier curve, the last being its end.
    static let curveSamples = 8

    /// The points the fit is made over after the start: a line's end, and for a curve points along
    /// it at equal steps of the parameter, ending at its end.
    var samples: [SIMD2<Double>] {
        switch self {
        case .line(_, let b):
            return [b]
        case .curve(let p0, let p1, let p2, let p3):
            var out: [SIMD2<Double>] = []
            for k in 1...Self.curveSamples {
                let t = Double(k) / Double(Self.curveSamples)
                let u: Double = 1 - t
                // The Bernstein weights, then the sum in steps, so the compiler has little to infer.
                let w0: Double = u * u * u
                let w1: Double = 3 * u * u * t
                let w2: Double = 3 * u * t * t
                let w3: Double = t * t * t
                var point = w0 * p0
                point += w1 * p1
                point += w2 * p2
                point += w3 * p3
                out.append(point)
            }
            return out
        }
    }
}

/// A run of consecutive elements that one circle fits.
struct RecoveredArc: Equatable, Sendable {
    /// The positions in the subpath's elements.
    var range: Range<Int>
    var circle: Circle
    /// The angle of the run's first point about the centre, in radians.
    var startAngle: Double
    /// The signed sweep in radians: positive counterclockwise.
    var sweep: Double
    /// Whether the run closes on itself and goes all the way round.
    var isCircle: Bool
    var maxResidual: Double
    var rmsResidual: Double
    var curves: Int
    var lines: Int
    /// The largest sweep of one element over the smallest: 1 for a run cut into equal steps, as a
    /// writer that flattens a circle cuts it.
    var stepRatio: Double
    /// The points the circle was fitted over, in the order the run went.
    var points: [SIMD2<Double>] = []
    /// The middles of the straight segments of a run that has curves in it, which the circle must
    /// also pass within the tolerance of: a chord there is claimed to lie on the circle, where a
    /// run of chords only is a polygon on it.
    var chordMiddles: [SIMD2<Double>] = []
    /// The step of the grid the run's coordinates lie on, in millimetres on the paper, or 0.
    var grid = 0.0
    /// The chords taken in at an end with the step ratio not asked of them, by position among
    /// the steps between `points` (``ArcRecovery/absorbingEndChords(_:_:_:_:grid:taken:)``).
    ///
    /// A run joined from several keeps those of its members, which are then inside it.
    var endChords: [Int] = []

    /// The angles of the first and last points, in degrees from 0 to 360.
    var firstDeg: Double { Self.degrees(startAngle) }
    var lastDeg: Double { Self.degrees(startAngle + sweep) }

    /// Where the arc starts and ends going counterclockwise, as a DXF `ARC` has it, whichever way
    /// the run was drawn.
    var counterclockwiseDeg: (start: Double, end: Double) {
        sweep >= 0 ? (firstDeg, lastDeg) : (lastDeg, firstDeg)
    }

    private static func degrees(_ radians: Double) -> Double {
        let d = (radians * 180 / .pi).truncatingRemainder(dividingBy: 360)
        return d < 0 ? d + 360 : d
    }
}

/// Counts the fits a search makes, so a test can see its cost without a clock.
final class SearchCount {
    var fits = 0
}

enum ArcRecovery {
    /// A run may go this far past a full turn (1 degree) and still be one circle.
    static let overdraw = 1 * Double.pi / 180

    /// How far back along the circle a point of a run may fall behind the one before it, in
    /// radians: the position noise of two points at the tolerance.
    static func backwardsBound(tolerance: Double, radius: Double) -> Double {
        2 * tolerance / radius
    }

    /// The tolerance a run is held to: that of chords for a run of chords only, and the larger of
    /// the absolute and the relative one for a run with curves.
    static func tolerance(
        curves: Int, radius: Double, grid: Double = 0, _ options: PDF.ArcFitting
    ) -> Double {
        let base =
            curves == 0
            ? options.lineTolerance
            : max(options.tolerance, options.relativeTolerance * radius)
        return max(base, noise(grid: grid, radius: radius, curves: curves, options))
    }

    /// The farthest a point of a run of chords may lie off the circle for the grid its coordinates
    /// were rounded to, or 0 where the grid is not one that matters, or the circle is too small
    /// for it.
    static func noise(
        grid: Double, radius: Double, curves: Int, _ options: PDF.ArcFitting
    ) -> Double {
        guard curves == 0, options.gridLineTolerance > 0, grid > 0,
            grid >= options.gridLineMinimumStep, grid <= options.gridLineMaximumStep,
            radius >= options.gridMinimumRadius * grid
        else { return 0 }
        return options.gridLineTolerance * grid
    }

    /// The largest step ratio a run of `lines` chords sweeping `sweep` radians on a circle may
    /// have: the options', or where the grid moves the chords by more than that, what two points
    /// that far off the circle make of a chord.
    static func stepRatioLimit(
        grid: Double, radius: Double, lines: Int, sweep: Double, _ options: PDF.ArcFitting
    ) -> Double {
        let off = noise(grid: grid, radius: radius, curves: 0, options)
        guard off > 0, lines > 0 else { return options.maximumStepRatio }
        let chord = 2 * radius * sin(abs(sweep) / Double(lines) / 2)
        guard chord > 2 * off else { return .infinity }
        return max(options.maximumStepRatio, (chord + 2 * off) / (chord - 2 * off))
    }

    /// The largest distance of `points` and `extra` from the circle, and the sum of squares of the
    /// distances of `points`.
    static func residuals(
        of points: [SIMD2<Double>], and extra: [SIMD2<Double>] = [], about circle: Circle
    ) -> (worst: Double, squares: Double) {
        var worst = 0.0
        var squares = 0.0
        for point in points {
            let distance = abs(circle.deviation(of: point))
            worst = max(worst, distance)
            squares += distance * distance
        }
        for point in extra { worst = max(worst, abs(circle.deviation(of: point))) }
        return (worst, squares)
    }

    /// How far an arc of `sweep` radians on a circle of `radius` bows from the chord between its
    /// ends: the radius itself from a half turn on.
    static func sagitta(radius: Double, sweep: Double) -> Double {
        radius * (1 - cos(min(abs(sweep), .pi) / 2))
    }

    /// Whether an arc of a circle bows too little for the options
    /// (``PDF/ArcFitting/minimumSagitta``).
    static func isTooFlat(radius: Double, sweep: Double, _ options: PDF.ArcFitting) -> Bool {
        isTooFlat(bow: sagitta(radius: radius, sweep: sweep), options)
    }

    /// Whether a curve that bows `bow` millimetres from its chord bows too little for the
    /// options.
    static func isTooFlat(bow: Double, _ options: PDF.ArcFitting) -> Bool {
        options.minimumSagitta > 0 && bow < options.minimumSagitta
    }

    /// How one stretch of elements fared against the circle fitted over it.
    enum Evaluation {
        /// Too little to fit yet: a single straight segment.
        case provisional
        /// No acceptable circle, so no longer stretch will do either.
        case infeasible
        case feasible(RecoveredArc)
    }

    /// The farthest a single Bezier curve strays from the circle it is drawn as an arc of, for a
    /// circle of `radius` and an arc of `sweep` radians: the error of the usual approximation,
    /// whose handles are four thirds of the tangent of a quarter of the sweep long.
    ///
    /// This is the radial error of that curve, `2/27 sin^6(s/4) / cos^2(s/4)` of the radius
    /// (0.027 per cent at a quarter turn). A sweep over a half turn is read as one, since a curve
    /// that long is no approximation of an arc.
    static func bezierArcError(radius: Double, sweep: Double) -> Double {
        let quarter = min(abs(sweep), .pi) / 4
        let cosine = cos(quarter)
        return radius * (2.0 / 27.0) * pow(sin(quarter), 6) / (cosine * cosine)
    }

    /// The most a single Bezier curve may lie off the best circle for it to be an arc drawn as
    /// one: what the usual approximation of an arc leaves, and `noises` standard deviations of
    /// the coordinates' noise `sigma`.
    ///
    /// A longer run of curves sees the circle at more places and is held to the tolerance alone;
    /// one curve has only its own shape to show, and an elliptical arc or a piece of a spline a
    /// few degrees long lies within the tolerance of a circle as easily as an arc does.
    static func singleCurveBound(
        radius: Double, sweep: Double, sigma: Double, noises: Double = 3.5
    ) -> Double {
        noises * sigma + bezierArcError(radius: radius, sweep: sweep)
    }

    /// The arcs in `elements`, from the left, each the longest run that one circle fits, with the
    /// elements none of them took left as they are.
    ///
    /// A run with curves in it needs only `curveSweepDeg` of sweep. Where that is not given, a run
    /// of curves only needs the options' curve floor and a run with chords the general minimum: a
    /// caller that will join arcs sets it lower and applies the minimum afterwards, so that a
    /// circle drawn in pieces is found from pieces that are each short.
    ///
    /// `sigma` is the standard deviation of a coordinate, in millimetres on the paper. Where the
    /// options' ``PDF/ArcFitting/singleCurveNoises`` is set, a single curve is an arc only where it
    /// is no further from its circle than that many of them and the usual approximation of an arc
    /// allow (``singleCurveBound(radius:sweep:sigma:noises:)``).
    ///
    /// A point the subpath repeats (``ArcElement/isPoint``) is a vertex written twice: the runs
    /// are looked for in the elements that have length, so it is one sample of a fit and no
    /// segment of a run, and a run's range takes in those between its elements and next to it.
    /// `drawn` is where those elements came from, for a search made in them: it says how many
    /// points were between two, which only the length of a driver's chords is read from
    /// (``verdict(_:_:curveSweepDeg:sigma:repeats:)``).
    ///
    /// Where an arc of chords may have fewer than ``firstRun`` of them, the arcs are those the
    /// search finds when it may not, and then the shorter runs in the chords those left
    /// (``shortRuns(_:_:taken:grid:count:)``): a short run never takes a chord of an
    /// arc that the search for the longer ones found.
    static func recover(
        _ elements: [ArcElement], _ options: PDF.ArcFitting, curveSweepDeg: Double? = nil,
        grid: Double = 0, sigma: Double = CoordinateNoise.floor, count: SearchCount? = nil,
        maximumRun: Int = ArcRecovery.defaultMaximumRun, drawn given: DrawnElements? = nil
    ) -> [RecoveredArc] {
        if options.minimumLineSegments < firstRun {
            var longer = options
            longer.minimumLineSegments = firstRun
            let long = recover(
                elements, longer, curveSweepDeg: curveSweepDeg, grid: grid, sigma: sigma,
                count: count, maximumRun: maximumRun)
            var taken = [Bool](repeating: false, count: elements.count)
            for arc in long {
                for index in arc.range { taken[index] = true }
            }
            let short = shortRuns(elements, options, taken: taken, grid: grid, count: count)
            return (long + short).sorted { $0.range.lowerBound < $1.range.lowerBound }
        }
        if given == nil, let drawn = DrawnElements(elements) {
            let found = recover(
                drawn.elements, options, curveSweepDeg: curveSweepDeg, grid: grid, sigma: sigma,
                count: count, maximumRun: maximumRun, drawn: drawn)
            // The points next to a run are its end vertices written again: those after it, and
            // those before it that the run before did not take.
            var taken = 0
            return found.map { arc in
                var placed = arc
                var range = drawn.placed(arc.range)
                var lower = range.lowerBound
                var upper = range.upperBound
                while lower > taken, elements[lower - 1].isPoint { lower -= 1 }
                while upper < elements.count, elements[upper].isPoint { upper += 1 }
                range = lower..<upper
                taken = upper
                placed.range = range
                return placed
            }
        }
        let curveCount = elements.filter(\.isCurve).count
        guard elements.count >= 1, curveCount > 0 || elements.count >= options.minimumLineSegments
        else { return [] }
        let samples = elements.map(\.samples)
        var found: [RecoveredArc] = []
        var first = 0
        // Where the run from the start before ended: the run from the next start fits at least
        // that far, since it is a part of that run.
        var hint = 0
        while first < elements.count {
            let (best, skip, reach) = longest(
                from: first, elements, samples, options, curveSweepDeg: curveSweepDeg,
                grid: grid, sigma: sigma, count: count, maximumRun: maximumRun, hint: hint,
                drawn: given)
            if let best {
                found.append(best)
                first = best.range.upperBound
                hint = 0
            } else {
                first += skip
                hint = skip == 1 ? reach : 0
            }
        }
        if options.gridAbsorbEndChords && grid > 0 {
            return absorbingEndChords(found, elements, samples, options, grid: grid)
        }
        return found
    }

    /// The longest run from `first` that is taken as an arc, or `nil`, how many elements to step
    /// over before looking again, and where the longest run that fits ends.
    ///
    /// The longest run that fits is found by growing the length until a run does not fit and
    /// halving the gap, from `hint`, where the run from the start before ended, if there is one.
    /// Where it has chords of unlike steps a few shorter runs are tried; a run cut by the most
    /// elements tried, and no arc, is stepped over whole.
    private static func longest(
        from first: Int, _ elements: [ArcElement], _ samples: [[SIMD2<Double>]],
        _ options: PDF.ArcFitting, curveSweepDeg: Double?, grid: Double, sigma: Double,
        count: SearchCount?, maximumRun: Int, hint: Int, drawn: DrawnElements?
    ) -> (RecoveredArc?, skip: Int, reach: Int) {
        let limit = min(elements.count, first + maximumRun)
        // A run of straight segments is tested from the fewest chords an arc may have, which
        // here is `firstRun` or more: a few points of a finely flattened arc are too close to
        // straight for their circle to mean anything, and on a coarse grid the circle of a few
        // chords of a small one is not the circle of them all.
        var length = 1
        let wanted = max(1, options.minimumLineSegments)
        if first + wanted <= limit,
            !elements[first..<(first + wanted)].contains(where: \.isCurve)
        {
            length = wanted
        }
        var good = 0
        // From a hint, grow by 1, 2, 4 and so on past it; otherwise by doubling the length.
        var step = 0
        if hint > first + 1, hint <= limit {
            good = hint - first
            length = good + 1
            step = 1
        }
        var arcs: [Int: RecoveredArc] = [:]
        var bad: Int?
        func probe(_ length: Int) -> Bool {
            count?.fits += 1
            switch evaluate(elements, samples, first..<(first + length), grid, options) {
            case .infeasible:
                return false
            case .provisional:
                return true
            case .feasible(let arc):
                arcs[length] = arc
                return true
            }
        }
        while first + length <= limit {
            if probe(length) {
                good = length
                if first + length == limit { break }
                step = step > 0 ? step * 2 : length
                length = min(good + step, limit - first)
            } else {
                bad = length
                break
            }
        }
        if let failed = bad {
            var low = good
            var high = failed
            while high - low > 1 {
                let middle = (low + high) / 2
                if probe(middle) { low = middle } else { high = middle }
            }
            good = low
        }
        // The longest run that fits, or one of the few just under it. A run cut by the most
        // elements tried, not by the end of the subpath, is stepped over whole when it is no arc.
        let cut = first + maximumRun < elements.count && good >= maximumRun
        var tried = 0
        var candidate = good
        while candidate >= 1, tried < 4 {
            if arcs[candidate] == nil { _ = probe(candidate) }
            if let arc = arcs[candidate] {
                let skip = cut ? good : 1
                let repeats = drawn?.repeats(in: arc.range) ?? 0
                switch verdict(
                    arc, options, curveSweepDeg: curveSweepDeg, sigma: sigma, repeats: repeats)
                {
                case .taken:
                    // A run that is part of a longer curve is no arc, and nor is one a little shorter.
                    if carriesOn(elements, arc) { return (nil, skip, first + good) }
                    return (arc, 0, first + good)
                case .tooShort:
                    // A shorter run is shorter still.
                    return (nil, skip, first + good)
                case .uneven:
                    break
                }
            }
            candidate -= 1
            tried += 1
        }
        return (nil, cut ? good : 1, first + good)
    }

    /// The chords of the first run tried from a start, where the run has that many and an arc
    /// may have no more.
    ///
    /// The search grows a run from here and a run that does not fit is taken not to fit at any
    /// greater length, so what the first run is decides what is found. Eight is what the
    /// tolerances were measured with: with fewer, a circle of forty chords ten grid steps in
    /// radius is not found, since its first seven fit a smaller circle that the grid's
    /// tolerance does not reach. It is also what parts the two searches of
    /// ``recover(_:_:curveSweepDeg:grid:sigma:count:maximumRun:drawn:)``: the arcs of this
    /// many chords or more are found first, as if an arc could have no fewer, and a run of
    /// fewer is looked for only in the chords they left.
    static let firstRun = 8

    /// The most elements one run is tried over, which bounds the work on a long polyline.
    static let defaultMaximumRun = 65_536

    /// How a run that fits stands as an arc.
    enum Verdict {
        case taken
        /// Too little sweep, or too few chords: any shorter run is too.
        case tooShort
        /// Chords of steps too unlike: a shorter run, without an odd chord at an end, may do.
        case uneven
    }

    /// How `arc` stands, where the subpath repeats `repeats` points between its segments.
    ///
    /// Those are chords the driver cut that the rounding left no length, so the length of its
    /// chords, which says whether the grid's tolerance may be what lets the run through, is
    /// read with them. They count nowhere else.
    static func verdict(
        _ arc: RecoveredArc, _ options: PDF.ArcFitting, curveSweepDeg: Double?, sigma: Double,
        repeats: Int
    ) -> Verdict {
        // Chords are held to the general minimum; curves to the first look's floor where the plan
        // gives one, and otherwise to their own, which a mixed run does not have.
        let minimum: Double
        if arc.curves == 0 {
            minimum = options.minimumSweepDeg
        } else if let curveSweepDeg {
            minimum = curveSweepDeg
        } else {
            minimum = arc.lines == 0 ? options.curveFloorDeg : options.minimumSweepDeg
        }
        if abs(arc.sweep) < minimum * .pi / 180 - 1e-9 { return .tooShort }
        if let noises = options.singleCurveNoises, arc.curves == 1, arc.lines == 0,
            arc.maxResidual
                > singleCurveBound(
                    radius: arc.circle.radius, sweep: arc.sweep, sigma: sigma, noises: noises)
        {
            return .tooShort
        }
        if arc.curves == 0 {
            // A flattened circle is cut into equal steps; the chords of a freehand or elliptical
            // curve are not.
            if arc.lines < options.minimumLineSegments { return .tooShort }
            // Where the grid is what lets the run through, its chords must be what a driver at
            // device resolution draws: longer than the grid moves them, and not a CAD's own.
            if arc.maxResidual > options.lineTolerance,
                noise(grid: arc.grid, radius: arc.circle.radius, curves: 0, options) > 0
            {
                let cut = Double(arc.lines + repeats)
                let chord = 2 * arc.circle.radius * sin(abs(arc.sweep) / cut / 2)
                if chord < options.gridMinimumChord * arc.grid
                    || chord > options.gridMaximumChord * arc.grid
                {
                    return .tooShort
                }
            }
            let limit = stepRatioLimit(
                grid: arc.grid, radius: arc.circle.radius, lines: arc.lines, sweep: arc.sweep,
                options)
            if arc.stepRatio > limit { return .uneven }
        }
        return .taken
    }

    /// Whether a run of straight segments is only part of a curve that goes on bending the same
    /// way past either end: a piece of an ellipse, a spiral or a freehand curve is locally round,
    /// and so is the polyline's whole run of them, but an arc ends where the polyline does, at a
    /// corner, or on a line that leaves it tangent (which turns by half a step, not a whole one).
    static func carriesOn(_ elements: [ArcElement], _ arc: RecoveredArc) -> Bool {
        // A whole circle that the polyline goes on round is still a circle.
        guard arc.curves == 0, arc.lines > 0, !arc.isCircle else { return false }
        let direction: Double = arc.sweep >= 0 ? 1 : -1
        let step = abs(arc.sweep) / Double(arc.lines)
        func turn(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double {
            atan2(a.x * b.y - a.y * b.x, a.x * b.x + a.y * b.y) * direction
        }
        func bends(_ angle: Double) -> Bool { angle >= 0.75 * step && angle <= 1.35 * step }
        let first = arc.range.lowerBound
        let last = arc.range.upperBound - 1
        if first > 0, let before = elements[first - 1].endDirection,
            let along = elements[first].startDirection, bends(turn(before, along))
        {
            return true
        }
        if last + 1 < elements.count, let along = elements[last].endDirection,
            let after = elements[last + 1].startDirection, bends(turn(along, after))
        {
            return true
        }
        return false
    }

    static func evaluate(
        _ elements: [ArcElement], _ samples: [[SIMD2<Double>]], _ range: Range<Int>,
        _ grid: Double, _ options: PDF.ArcFitting
    ) -> Evaluation {
        var points = [elements[range.lowerBound].start]
        var curves = 0
        for index in range {
            points.append(contentsOf: samples[index])
            if elements[index].isCurve { curves += 1 }
        }
        let lines = range.count - curves
        if points.count < 3 { return .provisional }
        guard let circle = Circle.fitting(points),
            circle.radius >= options.minimumRadius, circle.radius <= options.maximumRadius
        else { return .infeasible }
        let tolerance = Self.tolerance(
            curves: curves, radius: circle.radius, grid: grid, options)
        // A chord in a run with curves is claimed to be on the circle, so its middle is checked.
        var chordMiddles: [SIMD2<Double>] = []
        if curves > 0 {
            for index in range {
                if case .line(let a, let b) = elements[index] { chordMiddles.append((a + b) / 2) }
            }
        }
        let (worst, squares) = residuals(of: points, and: chordMiddles, about: circle)
        guard worst <= tolerance else { return .infeasible }

        // Walk the points round the centre: the run must go one way, and not more than once round.
        let backwards = backwardsBound(tolerance: tolerance, radius: circle.radius)
        let (total, deltas) = walk(points, about: circle)
        let startAngle = atan2(points[0].y - circle.centre.y, points[0].x - circle.centre.x)
        let direction: Double = total >= 0 ? 1 : -1
        if deltas.contains(where: { $0 * direction < -backwards }) { return .infeasible }
        if abs(total) > 2 * .pi + overdraw { return .infeasible }
        // A straight segment is one step (the first delta is the start's own), a curve's samples
        // are several.
        var cursor = 0
        // Rounding to the grid moves a chord's end, and so the angle it subtends.
        let maximumStep =
            options.maximumLineStepDeg * .pi / 180
            + 2 * noise(grid: grid, radius: circle.radius, curves: curves, options)
            / circle.radius
        var largest = 0.0
        var smallest = Double.infinity
        for index in range {
            let count = samples[index].count
            if !elements[index].isCurve && abs(deltas[cursor]) > maximumStep + 1e-9 {
                return .infeasible
            }
            let sweep = abs(deltas[cursor..<(cursor + count)].reduce(0, +))
            // A segment of no length (a vertex written twice) has no step to compare.
            if sweep > 1e-12 {
                largest = max(largest, sweep)
                smallest = min(smallest, sweep)
            }
            cursor += count
        }

        let closes = closed(
            first: points[0], last: points[points.count - 1], sweep: total, tolerance)
        return .feasible(
            RecoveredArc(
                range: range, circle: circle, startAngle: startAngle, sweep: total,
                isCircle: closes, maxResidual: worst,
                rmsResidual: (squares / Double(points.count)).squareRoot(), curves: curves,
                lines: lines, stepRatio: smallest > 1e-12 ? largest / smallest : .infinity,
                points: points, chordMiddles: chordMiddles, grid: grid))
    }

    /// The angular steps between consecutive points about the circle's centre, each in
    /// (-pi, pi], and their sum.
    static func walk(_ points: [SIMD2<Double>], about circle: Circle) -> (
        total: Double, steps: [Double]
    ) {
        var total = 0.0
        var previous = atan2(points[0].y - circle.centre.y, points[0].x - circle.centre.x)
        var steps: [Double] = []
        steps.reserveCapacity(points.count - 1)
        for point in points.dropFirst() {
            let next = atan2(point.y - circle.centre.y, point.x - circle.centre.x)
            var delta = next - previous
            while delta > .pi { delta -= 2 * .pi }
            while delta <= -.pi { delta += 2 * .pi }
            steps.append(delta)
            total += delta
            previous = next
        }
        return (total, steps)
    }

    /// Whether a run goes all the way round: it ends where it starts, or it is drawn past its start
    /// by a little (a circle overdrawn by a degree is still a circle, not an arc of 361 degrees).
    static func closed(
        first: SIMD2<Double>, last: SIMD2<Double>, sweep: Double, _ tolerance: Double
    ) -> Bool {
        let turn = abs(sweep)
        if turn > 2 * .pi + 1e-4 { return true }
        return distance(first, last) <= 2 * tolerance && turn >= 2 * .pi - (1 * .pi / 180)
    }

    static func distance(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double {
        let d = a - b
        return (d.x * d.x + d.y * d.y).squareRoot()
    }
}

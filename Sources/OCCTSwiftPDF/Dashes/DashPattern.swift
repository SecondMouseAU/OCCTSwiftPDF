// DashPattern.swift
// OCCTSwiftPDF
//
// The line type a run of strokes shows, if it shows one: the test that tells the dashes of a
// dashed line from a row of separate short lines, by their lengths alone.

import Foundation

/// The pattern read from the stroke lengths and gaps of a run.
struct DashPattern: Equatable {
    /// The dash lengths of one period, in the order the run has them.
    var period: [Double]
    /// The gap after each dash.
    var gap: Double

    /// The most dashes a period may have: a long dash and three short ones.
    static let longestPeriod = 4
    /// How far apart two lengths may be, beyond the tolerance, as a fraction of the longer: a
    /// pattern scaled to its line is rounded with it.
    static let relative = 0.03

    /// Whether two lengths are one, to the tolerance.
    static func same(_ a: Double, _ b: Double, _ tolerance: Double) -> Bool {
        abs(a - b) <= tolerance + relative * max(a, b)
    }

    /// The number of lengths in `lengths` that differ from one another.
    static func distinct(_ lengths: [Double], _ tolerance: Double) -> Int {
        let sorted = lengths.sorted()
        var count = sorted.isEmpty ? 0 : 1
        for (a, b) in zip(sorted, sorted.dropFirst()) where !same(a, b, tolerance) { count += 1 }
        return count
    }

    /// The pattern the run of `dashes` (stroke lengths, in order) and `gaps` (between them) is
    /// a piece of, or `nil` where it is not the dashes of one line type.
    ///
    /// The gaps must all be one. The dashes must repeat in a period of at most
    /// ``longestPeriod`` that has at most two lengths, where the first stroke and the last may
    /// each be shorter than the period says (a line type is cut where its line ends). Of the
    /// periods that fit, the shortest is taken in which the run shows a length twice: a
    /// pattern is free to choose its distinct lengths and how short each cut end is, so the
    /// strokes that are not cut must number more than the lengths. Three strokes are then a
    /// pattern as `L s L`, `L s s`, `s s L`, `d d d`, or two whole dashes and a cut one
    /// (`d d c`, `c d d`), and not as three lengths that only happen to have equal gaps, nor
    /// as one whole dash between two cut ones. A period is not asked to have one long dash
    /// only: `L L s` passes as `L s` does.
    static func read(
        dashes: [Double], gaps: [Double], tolerance: Double, options: PDF.DashRecovery,
        minimum: Int? = nil
    ) -> DashPattern? {
        let count = dashes.count
        guard count >= max(minimum ?? options.minimumDashes, 3), gaps.count == count - 1,
            let widest = gaps.max(), let narrowest = gaps.min(), widest - narrowest <= tolerance,
            let longest = dashes.max(), longest > 0
        else { return nil }
        // A short stroke each side of a long one is a line broken twice, not a line type: a
        // chain line starts and ends on its long dash.
        func longer(_ a: Double, than b: Double) -> Bool { a > b && !same(a, b, tolerance) }
        if count == 3, longer(dashes[1], than: dashes[0]), longer(dashes[1], than: dashes[2]) {
            return nil
        }
        let gap = gaps.reduce(0, +) / Double(gaps.count)
        let ratio = gap / longest
        guard ratio >= options.minimumGapRatio, ratio <= options.maximumGapRatio else {
            return nil
        }
        for length in 1...min(longestPeriod, count) {
            guard repeats(dashes, every: length, tolerance) else { continue }
            // Each dash of the period: the middle of the strokes that show it and are not at
            // an end, which may be cut; with none, the longest of those that are.
            var period: [Double] = []
            for place in 0..<length {
                let places = stride(from: place, to: count, by: length)
                let inner = places.filter { $0 > 0 && $0 < count - 1 }.map { dashes[$0] }.sorted()
                period.append(
                    inner.isEmpty ? (places.map { dashes[$0] }.max() ?? 0) : inner[inner.count / 2])
            }
            let kinds = distinct(period, tolerance)
            guard kinds <= 2 else { continue }
            let cut =
                (same(dashes[0], period[0], tolerance) ? 0 : 1)
                + (same(dashes[count - 1], period[(count - 1) % length], tolerance) ? 0 : 1)
            guard count - kinds - cut >= 1 else { continue }
            return DashPattern(period: levelled(period, tolerance), gap: gap)
        }
        return nil
    }

    /// `period`, which has at most two lengths, with each dash given the mean of the dashes of
    /// its length: the two short dashes of a two-dot chain line are one length, and are named
    /// as one.
    private static func levelled(_ period: [Double], _ tolerance: Double) -> [Double] {
        let sorted = period.sorted()
        // Where the short dashes end and the long ones begin, if there are both.
        let split = zip(sorted, sorted.dropFirst()).first { !same($0, $1, tolerance) }
        let edge = split.map { ($0 + $1) / 2 } ?? .infinity
        let short = sorted.filter { $0 <= edge }
        let long = sorted.filter { $0 > edge }
        let shortMean = short.reduce(0, +) / Double(max(short.count, 1))
        let longMean = long.reduce(0, +) / Double(max(long.count, 1))
        return period.map { $0 <= edge ? shortMean : longMean }
    }

    /// Whether `dashes` repeat every `length` strokes, the first and the last being free to be
    /// shorter than the stroke a period away.
    private static func repeats(
        _ dashes: [Double], every length: Int, _ tolerance: Double
    ) -> Bool {
        let count = dashes.count
        for index in 0..<(count - length) {
            let a = dashes[index]
            let b = dashes[index + length]
            if same(a, b, tolerance) { continue }
            if index == 0 && a < b { continue }
            if index + length == count - 1 && b < a { continue }
            return false
        }
        return true
    }

    /// One period as a dash array, drawn then skipped, in millimetres on the paper.
    var measured: [Double] { period.flatMap { [$0, gap] } }

    /// ``measured`` with each length to two significant figures of a micrometre count, which is
    /// about what a few strokes rounded to a writer's grid give: the dash array the line type
    /// is named from.
    var rounded: [Double] { measured.map(Self.twoFigures) }

    /// `length` (millimetres) to two significant figures, and to a whole micrometre.
    static func twoFigures(_ length: Double) -> Double {
        let micrometres = length * 1000
        guard micrometres.isFinite, micrometres >= 1 else { return 0 }
        let exponent = (log10(micrometres)).rounded(.down) - 1
        guard exponent > 0 else { return micrometres.rounded() / 1000 }
        let unit = pow(10, exponent)
        return (micrometres / unit).rounded() * unit / 1000
    }
}

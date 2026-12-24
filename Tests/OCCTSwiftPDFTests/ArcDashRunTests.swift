// ArcDashRunTests.swift
// OCCTSwiftPDF
//
// The search for the dashes of one circle, on strokes built by hand: what ends a run, where the
// next one starts, and what a run must be to be a circle's.

import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

@Suite("Runs of dashes on one circle")
struct ArcDashRunTests {
    typealias P = ArcShapes.P

    /// A stroke round `centre` from `from` to `to` degrees, a vertex every `step` degrees or
    /// one chord where `step` is nothing.
    static func stroke(
        _ index: Int, from: Double, to: Double, centre: P = P(0, 0), radius: Double = 10,
        step: Double = 2.5
    ) -> ArcDashStroke? {
        let chords = step > 0 ? max(1, Int((abs(to - from) / step).rounded(.up))) : 1
        let vertices = (0...chords).map { vertex -> DXF.PolyVertex in
            let angle = from + (to - from) * Double(vertex) / Double(chords)
            let p = ArcShapes.point(centre, radius, angle)
            return DXF.PolyVertex(DXF.Point(p.x, p.y))
        }
        return ArcDashStroke(
            .polyline(vertices: vertices, closed: false, layer: "0", color: 7), index: index,
            width: 0.1)
    }

    /// Strokes of `dash` degrees with `gap` between them, from `start`, the first with `index`.
    static func dashes(
        _ count: Int, dash: Double = 10, gap: Double = 5, from start: Double = 0, first: Int = 0,
        radius: Double = 10
    ) -> [ArcDashStroke?] {
        (0..<count).map { index in
            let at = start + Double(index) * (dash + gap)
            return stroke(first + index, from: at, to: at + dash, radius: radius)
        }
    }

    static func run(_ strokes: [ArcDashStroke?], tolerance: Double = 0.02) -> ArcDashRun? {
        ArcDashRun(
            strokes.compactMap { $0 }.map { ArcDashRun.Dash(strokes: [$0], parts: [$0.points]) },
            tolerance: tolerance)
    }

    @Test("a run too flat to rise three tolerances off its chord is no circle's")
    func rise() {
        // Four dashes of 2 mm with 1 mm between, 11 mm from end to end: on a radius of 1000 mm
        // they rise 0.015 mm, and on one of 100 mm 0.15.
        func flat(_ radius: Double) -> ArcDashRun? {
            let turn = 180 / (Double.pi * radius)
            return Self.run(Self.dashes(4, dash: 2 * turn, gap: turn, radius: radius))
        }
        #expect(flat(1000) == nil)
        #expect(flat(100) != nil)
        // The bound is three tolerances: 0.15 mm is under three of 0.06.
        let turn = 180 / (Double.pi * 100)
        let strokes = Self.dashes(4, dash: 2 * turn, gap: turn, radius: 100)
        #expect(Self.run(strokes, tolerance: 0.06) == nil)
    }

    @Test("a run that turns back on itself, or goes round more than once, is no circle's")
    func oneWayOnce() {
        // Out along five dashes, and a sixth back over the fourth.
        let out = Self.dashes(5)
        let back = out + [Self.stroke(5, from: 55, to: 45)]
        #expect(Self.run(out) != nil)
        #expect(Self.run(back) == nil)
        // A dash whose vertices go forward, back and forward again, as a scribble does: it
        // ends ahead of where it starts, so only its steps say that it turned.
        let vertices = [15.0, 22, 18, 25].map { angle -> DXF.PolyVertex in
            let p = ArcShapes.point(P(0, 0), 10, angle)
            return DXF.PolyVertex(DXF.Point(p.x, p.y))
        }
        let scribble = ArcDashStroke(
            .polyline(vertices: vertices, closed: false, layer: "0", color: 7), index: 1,
            width: 0.1)
        #expect(Self.run([out[0], scribble, out[2], out[3]]) == nil)
        #expect(Self.run([out[0], out[1], out[2], out[3]]) != nil)
        // Twenty-four dashes go once round, and fifty twice.
        #expect(Self.run(Self.dashes(24)) != nil)
        #expect(Self.run(Self.dashes(50)) == nil)
    }

    @Test("a run of too few dashes gives its last stroke to the run that follows")
    func lastStrokeStartsTheNext() {
        // Two dashes 20 degrees apart, then four more 5 degrees apart: the second dash is the
        // first of a run of five, though it was taken with the first before the gap changed.
        var strokes = [Self.stroke(0, from: 0, to: 10)]
        strokes += Self.dashes(5, from: 30, first: 1)
        let runs = ArcDashRun.find(strokes, tolerance: 0.02, options: .merged)
        #expect(runs.map(\.first) == [1])
        #expect(runs.map(\.count) == [5])
    }

    @Test("a stroke carried over that is not on the circle of those after it is left out")
    func carriedStrokeLeftOut() {
        // A dash, then a single chord of 40 degrees a wide gap on, then five dashes: the chord
        // ends on the circle, so it is taken with the dashes after it, and its middle is
        // 0.6 mm inside, so the five are a run without it.
        var strokes = [Self.stroke(0, from: 0, to: 10)]
        strokes.append(Self.stroke(1, from: 30, to: 70, step: 0))
        strokes += Self.dashes(5, from: 75, first: 2)
        let runs = ArcDashRun.find(strokes, tolerance: 0.02, options: .merged)
        #expect(runs.map(\.first) == [2])
        #expect(runs.map(\.count) == [5])
    }

    @Test("an arc that runs into a line keeps its dashes: the line's first are left out")
    func arcIntoLine() {
        // Twenty dashes, then one or two more at the same spacing that lie 0.03 mm outside
        // the circle, as the first dashes of a tangent line do: within two tolerances of the
        // circle through the run, so they are taken, and more than one off, so the run with
        // them is no circle's.
        for extra in 1...2 {
            var strokes = Self.dashes(20)
            strokes += Self.dashes(extra, from: 300, first: 20, radius: 10.03)
            strokes.append(nil)
            let runs = ArcDashRun.find(strokes, tolerance: 0.02, options: .merged)
            #expect(runs.map(\.first) == [0])
            #expect(runs.map(\.count) == [20])
            #expect(runs.first.map { abs($0.circle.radius - 10) < 1e-6 } == true)
        }
    }

    @Test("a stroke off the circle that opens a run is left out of it")
    func lineStrokeOpensArc() {
        // After an entity that is no stroke: one dash 0.03 mm outside the circle, then twenty
        // on it. Nothing was carried over from a run before, and the twenty are still a run.
        var strokes: [ArcDashStroke?] = [nil]
        strokes += Self.dashes(1, from: 0, first: 1, radius: 10.03)
        strokes += Self.dashes(20, from: 15, first: 2)
        let runs = ArcDashRun.find(strokes, tolerance: 0.02, options: .merged)
        #expect(runs.map(\.first) == [2])
        #expect(runs.map(\.count) == [20])
        // One at each end.
        strokes += Self.dashes(1, from: 315, first: 22, radius: 10.03)
        let both = ArcDashRun.find(strokes, tolerance: 0.02, options: .merged)
        #expect(both.map(\.first) == [2])
        #expect(both.map(\.count) == [20])
    }

    @Test("an entity that is no stroke ends the run, and no stroke before it starts the next")
    func otherEntityBetween() {
        // Four dashes, an entity that is no stroke (a circle, say), and four more on the same
        // circle at the same spacing: two runs of four, with no stroke in both.
        var strokes = Self.dashes(4)
        strokes.append(nil)
        strokes += Self.dashes(4, from: 60, first: 5)
        let runs = ArcDashRun.find(strokes, tolerance: 0.02, options: .merged)
        #expect(runs.map(\.first) == [0, 5])
        #expect(runs.map(\.count) == [4, 4])
    }
}

import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// The whole circles of a sheet a driver laid out in whole device units, in `PDF.compareArcs`
/// (issue 140): which rule the sheet shows, which of two reference circles about one centre a
/// ring is paired with, and what a match says of it, on fits and references written by hand.
@Suite("Whole circles laid out in device units")
struct ArcDeviceLayoutTests {
    typealias Quality = ArcMatchQualityTests
    typealias Along = ArcAlongTests
    typealias Layout = PDF.DeviceLayout

    /// The device step at 300 to the inch, in millimetres on the paper.
    static let step = 25.4 / 300

    /// A whole turn of curves of `units` device steps about `centre`.
    static func ring(_ units: Double, at centre: DXF.Point, step: Double = step) -> PDF.ArcFit {
        Quality.fit(at: centre, radius: units * step)
    }

    static func circle(_ units: Double, at centre: DXF.Point, step: Double = step) -> DXF.Entity {
        .circle(center: centre, radius: units * step, layer: "0", color: 7)
    }

    @Test("the rule a sheet shows: the fraction dropped, the nearest unit, either, or none")
    func shown() throws {
        let drawn: [Double] = [1.5, 3.5, 6.5, 7.5, 11.5, 25.5]
        func turns(_ over: [Double]) -> [(radius: Double, references: [Double])] {
            zip(drawn, over).map { ($0 * Self.step, [($0 + 0.5 + $1) * Self.step]) }
        }
        // References 0.6 to 0.9 of a unit over the whole number: the fraction was dropped.
        let dropped = try #require(
            Layout.shown(step: Self.step, turns: turns([0.6, 0.7, 0.9, 0.86, 0.82, 0.59])))
        #expect(dropped.rule == .truncated && dropped.step == Self.step)
        // References up to half a unit under it: the nearest.
        let nearest = try #require(
            Layout.shown(step: Self.step, turns: turns([-0.4, -0.1, 0.3, -0.45, 0.2, -0.3])))
        #expect(nearest.rule == .nearest)
        // References that both rules allow, and as many of the one as of the other: either.
        #expect(
            Layout.shown(step: Self.step, turns: turns([0.1, 0.2, 0.3, 0.4, 0.45, 0.0]))?.rule
                == .either)
        #expect(
            Layout.shown(step: Self.step, turns: turns([0.7, -0.2, 0.3, 0.4, 0.45, 0.0]))?.rule
                == .either)
        // A turn with two circles to choose from says nothing of the rule.
        var two = turns([0.1, 0.2, 0.3, 0.4, 0.45, 0.7])
        two[5].references.append(24.4 * Self.step)
        #expect(Layout.shown(step: Self.step, turns: two)?.rule == .either)
        // Four turns are too few, and so are six of which two are off the half unit.
        let four = Array(turns([0.6, 0.7, 0.9, 0.86, 0, 0])[..<4])
        #expect(Layout.shown(step: Self.step, turns: four) == nil)
        var off = turns([0.6, 0.7, 0.9, 0.86, 0.82, 0.59])
        off[0].radius = 1.8 * Self.step
        off[3].radius = 7.2 * Self.step
        #expect(Layout.shown(step: Self.step, turns: off) == nil)
        // Five of six are four in five.
        off[3].radius = 7.5 * Self.step
        #expect(Layout.shown(step: Self.step, turns: off)?.rule == .truncated)
        #expect(Layout.shown(step: 0, turns: turns([0.6, 0.7, 0.9, 0.86, 0.82, 0.59])) == nil)
    }

    @Test("radii are counted, not turns: equal circles are one sample")
    func distinctRadii() throws {
        func turn(_ drawn: Double, _ over: Double) -> (radius: Double, references: [Double]) {
            (drawn * Self.step, [(drawn + 0.5 + over) * Self.step])
        }
        // Six equal holes at a half unit are one radius: no layout, where six turns of
        // which one decided the rule made the sheet "truncated".
        let holes = Array(repeating: turn(2.5, 0.7), count: 6)
        #expect(Layout.shown(step: Self.step, turns: holes) == nil)
        // Three radii show a layout. One of them says the fraction was dropped, and two
        // say nothing: either. So with two that say it; with three, the fraction dropped.
        let quiet = [turn(4.5, 0.2), turn(6.5, 0.3)]
        for count in 1...3 {
            let said = [turn(2.5, 0.7), turn(8.5, 0.8), turn(10.5, 0.9)].prefix(count)
            let turns = Array(repeating: turn(2.5, 0.7), count: 4) + quiet + said
            #expect(
                Layout.shown(step: Self.step, turns: turns)?.rule
                    == (count == 3 ? .truncated : .either), "\(count)")
        }
        // The same for the nearest unit, and as many radii for each is either.
        let nearest = [turn(2.5, -0.3), turn(8.5, -0.2), turn(10.5, -0.4)]
        #expect(Layout.shown(step: Self.step, turns: quiet + nearest)?.rule == .nearest)
        let dropped = [turn(3.5, 0.7), turn(12.5, 0.8), turn(14.5, 0.9)]
        #expect(Layout.shown(step: Self.step, turns: quiet + nearest + dropped)?.rule == .either)
        // A reference within 0.05 unit of the end of a range says nothing of the rule.
        let edge = [turn(2.5, 0.52), turn(8.5, 0.54), turn(10.5, -0.04), turn(12.5, 1.02)]
        #expect(Layout.shown(step: Self.step, turns: quiet + edge)?.rule == .either)
        // A circle the reference draws twice is one reference, and decides as one does.
        var twice = dropped
        for place in twice.indices { twice[place].references += twice[place].references }
        #expect(Layout.shown(step: Self.step, turns: quiet + twice)?.rule == .truncated)
    }

    @Test("what each rule makes of a reference radius")
    func follows() {
        let dropped = Layout(step: Self.step, rule: .truncated)
        let nearest = Layout(step: Self.step, rule: .nearest)
        let either = Layout(step: Self.step, rule: .either)
        func asks(_ layout: Layout, _ drawn: Double, _ reference: Double) -> Bool {
            layout.follows(drawn: drawn * Self.step, reference: reference * Self.step)
        }
        // Drawn at 7.5 units, which is k = 8.
        #expect(asks(dropped, 7.5, 8.86) && asks(dropped, 7.5, 8.0) && !asks(dropped, 7.5, 9.1))
        #expect(!asks(dropped, 7.5, 7.39) && !asks(dropped, 7.5, 7.9))
        // A reference of exactly k units, as it computes, and one 0.04 unit either side of
        // an end of the range: a placement's scale leaves that much.
        #expect(asks(dropped, 7.5, 8 - 1e-13) && asks(dropped, 7.5, 7.96))
        #expect(asks(dropped, 7.5, 9.04) && !asks(dropped, 7.5, 9.06))
        #expect(asks(nearest, 7.5, 8.54) && asks(nearest, 7.5, 7.46) && !asks(nearest, 7.5, 7.44))
        #expect(asks(nearest, 7.5, 7.6) && asks(nearest, 7.5, 8.4) && !asks(nearest, 7.5, 8.86))
        #expect(!asks(nearest, 7.5, 7.39))
        #expect(asks(either, 7.5, 7.6) && asks(either, 7.5, 8.86) && !asks(either, 7.5, 7.39))
        // A radius that is no whole number and a half follows nothing; one within 0.06 does.
        #expect(!asks(dropped, 7.3, 8.5) && !asks(either, 7.42, 8.2) && asks(either, 7.45, 8.2))
        #expect(dropped.units(ofRadius: 7.5 * Self.step) == 8)
        #expect(dropped.units(ofRadius: 0.5 * Self.step) == 1)
        #expect(dropped.units(ofRadius: 7.0 * Self.step) == nil)
    }

    /// A sheet of the driver's: four rings with a reference circle each, and one symbol of
    /// two rings about one centre, drawn at 7.5 and 6.5 units for references of 8.86 and 7.39.
    static func sheet(scaled: Double = 1) -> (fits: [PDF.ArcFit], entities: [DXF.Entity]) {
        var fits: [PDF.ArcFit] = []
        var entities: [DXF.Entity] = []
        let singles: [(drawn: Double, reference: Double)] = [
            (2.5, 3.69), (4.5, 5.91), (10.5, 11.82), (20.5, 21.6),
        ]
        for (place, single) in singles.enumerated() {
            let centre = DXF.Point(Along.centre.x + 10 * Double(place), Along.centre.y)
            fits.append(ring(single.drawn * scaled, at: centre))
            entities.append(circle(single.reference * scaled, at: centre))
        }
        let symbol = DXF.Point(Along.centre.x, Along.centre.y + 10)
        fits += [ring(7.5 * scaled, at: symbol), ring(6.5 * scaled, at: symbol)]
        entities += [circle(8.86 * scaled, at: symbol), circle(7.39 * scaled, at: symbol)]
        return (fits, entities)
    }

    /// What a comparison pairs: for each match its fit and references, and the references
    /// with no fit.
    static func pairing(of comparison: PDF.ArcComparison) -> [[Int]] {
        comparison.matches.map { [$0.fit] + $0.references }
            + [comparison.unmatchedReference.map(\.index)]
    }

    static func compare(
        _ fits: [PDF.ArcFit], _ entities: [DXF.Entity], step: Double = step
    ) throws -> PDF.ArcComparison {
        PDF.compareArcs(
            try Quality.fitted(fits), with: DXF.Drawing(entities: entities),
            placedBy: Quality.onPaper, within: 0.5, onCircle: PDF.onCircleTolerance,
            deviceStep: step)
    }

    @Test("a reference at the end of the range the rule allows is still the ring's own")
    func boundary() throws {
        // A ring of 7.5 units, which is k = 8, whose reference is exactly 8 units as it
        // computes, or 0.04 unit either side: its own. About the same centre a circle of
        // 9.6 units, which the rule allows too where the first is at 8 or just over. The
        // ring has the nearer, its own, in each; with a reference that failed the rule by
        // a hair the other was the one circle given and the ring's own was left out.
        let (fits, entities) = Self.sheet()
        let centre = DXF.Point(Along.centre.x + 20, Along.centre.y + 10)
        for own in [8 - 1e-13, 7.96, 8.04] {
            for other in [8.6, 9.02] {
                let ring = Self.ring(7.5, at: centre)
                for turned in [false, true] {
                    let more = [Self.circle(own, at: centre), Self.circle(other, at: centre)]
                    let all = entities + (turned ? Array(more.reversed()) : more)
                    let result = try Self.compare(fits + [ring], all)
                    try #require(result.layout?.rule == .truncated)
                    let match = try #require(result.matches.first { $0.fit == 6 })
                    #expect(match.reference == (turned ? 7 : 6), "\(own) \(other)")
                    #expect(match.followsLayout, "\(own) \(other)")
                }
            }
        }
    }

    @Test("an accurately drawn circle keeps its own reference beside a ring the rule gives")
    func accurateCircle() throws {
        // A turn of 7.5 units with a reference circle of 7.5 units, its own radius, and
        // about the same centre a circle of 8.3 units, which the rule gives for 7.5. The
        // reference of the turn's own radius is not left out for the rule.
        let (fits, entities) = Self.sheet()
        let centre = DXF.Point(Along.centre.x + 20, Along.centre.y + 10)
        for drawn in [7.5, 7.46, 7.54] {
            for turned in [false, true] {
                let more = [Self.circle(7.5, at: centre), Self.circle(8.3, at: centre)]
                let all = entities + (turned ? Array(more.reversed()) : more)
                let result = try Self.compare(fits + [Self.ring(drawn, at: centre)], all)
                try #require(result.layout?.rule == .truncated)
                let match = try #require(result.matches.first { $0.fit == 6 })
                #expect(match.reference == (turned ? 7 : 6), "\(drawn)")
                #expect(abs(match.radiusError) < 0.05 * Self.step, "\(drawn)")
            }
        }
    }

    @Test("the nearest unit and either rule, through the comparison")
    func nearestAndEither() throws {
        // Four rings whose references are under the whole number (the nearest unit) or up
        // to 0.45 over it (which both rules allow), and a symbol of two rings of 7.5 and
        // 6.5 units about one centre for references of 8.3 and 7.4: 7.4 is 0.1 unit from
        // the outer ring and no unit's nearest for it, and 8.3 is what both rules give.
        let sheets: [(rule: Layout.Rule, references: [Double])] = [
            (.nearest, [2.7, 4.8, 10.6, 20.9]), (.either, [3.2, 5.3, 11.1, 21.4]),
        ]
        for sheet in sheets {
            var fits: [PDF.ArcFit] = []
            var entities: [DXF.Entity] = []
            for (place, drawn) in [2.5, 4.5, 10.5, 20.5].enumerated() {
                let centre = DXF.Point(Along.centre.x + 10 * Double(place), Along.centre.y)
                fits.append(Self.ring(drawn, at: centre))
                entities.append(Self.circle(sheet.references[place], at: centre))
            }
            let symbol = DXF.Point(Along.centre.x, Along.centre.y + 10)
            fits += [Self.ring(7.5, at: symbol), Self.ring(6.5, at: symbol)]
            entities += [Self.circle(8.3, at: symbol), Self.circle(7.4, at: symbol)]
            for order in [Array(0..<6), Array((0..<6).reversed()), [4, 0, 5, 1, 3, 2]] {
                for turned in [false, true] {
                    let result = try Self.compare(
                        order.map { fits[$0] }, turned ? Array(entities.reversed()) : entities)
                    #expect(result.layout?.rule == sheet.rule)
                    try #require(result.matches.count == 6)
                    for match in result.matches {
                        let fit = order[match.fit]
                        #expect(match.reference == (turned ? 5 - fit : fit), "\(sheet.rule)")
                        #expect(match.followsLayout, "\(sheet.rule) \(fit)")
                    }
                    #expect(result.unmatchedReference.isEmpty)
                }
            }
        }
    }

    @Test("a circle from chords is not asked the layout, and does not show one")
    func chords() throws {
        // The outer ring of the symbol as a circle of 24 chords: it is not drawn in the
        // driver's box, so it is paired as with no step, and does not follow.
        var (fits, entities) = Self.sheet()
        fits[4] = Quality.fit(at: fits[4].center, radius: fits[4].radius, chords: 24)
        let result = try Self.compare(fits, entities)
        let plain = try Self.compare(fits, entities, step: 0)
        try #require(result.layout != nil)
        #expect(Self.pairing(of: result) == Self.pairing(of: plain))
        #expect(result.matches.first { $0.fit == 4 }?.followsLayout == false)
        // Circles from chords that are not at a half unit do not count against the sheet,
        // and those that are do not count for it.
        var more = fits
        for place in 0..<8 {
            let centre = DXF.Point(Along.centre.x + 10 * Double(place), Along.centre.y + 30)
            more.append(Quality.fit(at: centre, radius: 3.2 * Self.step, chords: 24))
        }
        #expect(try Self.compare(more, entities).layout != nil)
        let chorded = fits.map { Quality.fit(at: $0.center, radius: $0.radius, chords: 24) }
        #expect(try Self.compare(chorded, entities).layout == nil)
    }

    @Test("a ring drawn inside its own circle has that one, not the next ring in")
    func concentric() throws {
        let (fits, entities) = Self.sheet()
        var fitted = try Quality.fitted(fits)
        // In the file as it is and turned round: where each fit's reference is.
        let files: [(entities: [DXF.Entity], own: [Int])] = [
            (entities, [0, 1, 2, 3, 4, 5]), (Array(entities.reversed()), [5, 4, 3, 2, 1, 0]),
        ]
        let orders = [
            Array(0..<6), Array((0..<6).reversed()), [4, 0, 5, 1, 3, 2], [5, 4, 3, 0, 1, 2],
            [2, 5, 0, 4, 1, 3],
        ]
        for order in orders {
            fitted.fits = order.map { fits[$0] }
            for (entities, own) in files {
                let drawing = DXF.Drawing(entities: entities)
                let result = PDF.compareArcs(
                    fitted, with: drawing, placedBy: Quality.onPaper, within: 0.5,
                    onCircle: PDF.onCircleTolerance, deviceStep: Self.step)
                #expect(result.layout == Layout(step: Self.step, rule: .truncated))
                #expect(result.deviceStep == Self.step)
                try #require(result.matches.count == 6)
                for match in result.matches {
                    let fit = order[match.fit]
                    #expect(match.reference == own[fit], "\(order) fit \(fit)")
                    #expect(match.followsLayout && match.sharing == 0, "\(order) fit \(fit)")
                }
                #expect(result.unmatchedReference.isEmpty)
                let outer = try #require(result.matches.first { order[$0.fit] == 4 })
                let units = try #require(outer.radiusErrorSteps)
                #expect(abs(units + 1.36) < 1e-9, "\(units)")
                #expect(abs(outer.radiusError + 1.36 * Self.step) < 1e-9)
                // A step of 0 is no step: the comparison is the one made without it.
                let plain = PDF.compareArcs(fitted, with: drawing, placedBy: Quality.onPaper)
                let none = PDF.compareArcs(
                    fitted, with: drawing, placedBy: Quality.onPaper, within: 0.5,
                    onCircle: PDF.onCircleTolerance, deviceStep: 0)
                #expect(none.layout == nil && none.deviceStep == 0)
                #expect(
                    none.matches.allSatisfy { !$0.followsLayout && $0.radiusErrorSteps == nil })
                #expect(Self.pairing(of: none) == Self.pairing(of: plain))
                // And the step is what gives the outer ring its circle.
                #expect(Self.pairing(of: none) != Self.pairing(of: result))
            }
        }
    }

    @Test("a circle of one unit, drawn at half a unit, follows and its radius is not doubted")
    func oneUnit() throws {
        // The driver's smallest circle: a box of one unit, a radius of half a unit, for
        // references of 1.03, 1.5 and 1.99 units, which is under half of each. Beside the
        // rings of the sheet, which show the layout.
        var (fits, entities) = Self.sheet()
        let references: [Double] = [1.03, 1.5, 1.99]
        for (place, reference) in references.enumerated() {
            let centre = DXF.Point(Along.centre.x + 10 * Double(place), Along.centre.y - 10)
            fits.append(Self.ring(0.5, at: centre))
            entities.append(Self.circle(reference, at: centre))
        }
        var fitted = try Quality.fitted(fits)
        for order in [Array(0..<9), Array((0..<9).reversed()), [7, 2, 8, 0, 6, 4, 1, 5, 3]] {
            fitted.fits = order.map { fits[$0] }
            for turned in [false, true] {
                let drawing = DXF.Drawing(entities: turned ? Array(entities.reversed()) : entities)
                let result = PDF.compareArcs(
                    fitted, with: drawing, placedBy: Quality.onPaper, within: 0.5,
                    onCircle: PDF.onCircleTolerance, deviceStep: Self.step)
                #expect(result.layout?.rule == .truncated)
                let small = result.matches.filter { order[$0.fit] >= 6 }
                try #require(small.count == 3)
                for match in small {
                    let own = order[match.fit]
                    #expect(match.reference == (turned ? 8 - own : own), "\(order)")
                    #expect(match.radiusRatio < 0.5 && match.radiusRatio > 0.25)
                    #expect(match.followsLayout && !match.radiusIsDoubtful, "\(order)")
                    let units = try #require(match.radiusErrorSteps)
                    #expect(abs(units - (0.5 - references[own - 6])) < 1e-9, "\(units)")
                }
                // With no step given the same three are under half their reference's
                // radius and nothing says why: the radius is doubted.
                let plain = PDF.compareArcs(fitted, with: drawing, placedBy: Quality.onPaper)
                let doubted = plain.matches.filter { order[$0.fit] >= 6 }
                #expect(doubted.count == 3 && doubted.allSatisfy(\.radiusIsDoubtful))
                let rings = plain.matches.filter { order[$0.fit] < 6 }
                #expect(rings.count == 6 && rings.allSatisfy { !$0.radiusIsDoubtful })
            }
        }
        // A circle of half a unit for a reference of 2.2 units is not the driver's: it
        // does not follow, and its radius is doubted with the step as without.
        let centre = DXF.Point(Along.centre.x + 30, Along.centre.y - 10)
        fitted.fits = fits + [Self.ring(0.5, at: centre)]
        let result = PDF.compareArcs(
            fitted, with: DXF.Drawing(entities: entities + [Self.circle(2.2, at: centre)]),
            placedBy: Quality.onPaper, within: 0.5, onCircle: PDF.onCircleTolerance,
            deviceStep: Self.step)
        let off = try #require(result.matches.first { $0.fit == 9 })
        #expect(!off.followsLayout && off.radiusIsDoubtful)
    }

    @Test("a sheet whose rings are not drawn at half units is paired as with no step")
    func noLayout() throws {
        // The same sheet 1.07 times the size: no ring is a whole number of units and a half.
        let (fits, entities) = Self.sheet(scaled: 1.07)
        let fitted = try Quality.fitted(fits)
        let result = PDF.compareArcs(
            fitted, with: DXF.Drawing(entities: entities), placedBy: Quality.onPaper, within: 0.5,
            onCircle: PDF.onCircleTolerance, deviceStep: Self.step)
        #expect(result.layout == nil && result.deviceStep == Self.step)
        try #require(result.matches.count == 6)
        #expect(result.matches.allSatisfy { !$0.followsLayout })
        let plain = PDF.compareArcs(
            fitted, with: DXF.Drawing(entities: entities), placedBy: Quality.onPaper)
        #expect(Self.pairing(of: result) == Self.pairing(of: plain))
        // The radius error in units is said wherever the page has a step.
        let single = try #require(result.matches.first { $0.fit == 0 })
        let units = try #require(single.radiusErrorSteps)
        #expect(abs(units - (2.5 - 3.69) * 1.07) < 1e-9, "\(units)")
    }

    @Test("a ring that only a circle the layout does not give is beside keeps that circle")
    func nothingGiven() throws {
        // The symbol with its outer reference circle left out: the ring of 7.5 units has the
        // circle of 7.39, which is all there is, and does not follow the layout.
        let (fits, entities) = Self.sheet()
        let fitted = try Quality.fitted(fits)
        let result = PDF.compareArcs(
            fitted, with: DXF.Drawing(entities: Array(entities[..<4]) + [entities[5]]),
            placedBy: Quality.onPaper, within: 0.5, onCircle: PDF.onCircleTolerance,
            deviceStep: Self.step)
        try #require(result.layout != nil && result.matches.count == 6)
        let outer = try #require(result.matches.first { $0.fit == 4 })
        #expect(outer.reference == 4 && !outer.followsLayout)
        let units = try #require(outer.radiusErrorSteps)
        #expect(abs(units - 0.11) < 1e-9, "\(units)")
    }
}

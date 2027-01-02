import CoreGraphics
import Foundation
import Testing

@testable import OCCTSwiftPDF

/// A `lineto` to where the pen is, where a run of lines meets a curve or a recovered entity
/// (issue 67): the typed read has the joint as one vertex of the polyline, as if the path wrote
/// it once, and the unrecovered read has it twice, as the file does.
@Suite("Joint vertices")
struct JointVertexTests {
    typealias P = ArcShapes.P

    static let centre = P(200, 200)

    /// What a run of lines can meet: three curves of an ellipse, a chain of four curves, one
    /// curve that stays a spline, 60 chords of an ellipse, and two curves of a circle.
    enum Neighbour: String, CaseIterable, Sendable {
        case ellipse, chain, curve, ellipseChords, arc

        var elements: [ArcElement] {
            switch self {
            case .ellipse:
                Array(ArcShapes.ellipseCurves(centre: JointVertexTests.centre, a: 90, b: 60)[0..<3])
            case .chain:
                ArcShapes.waveCurves(origin: P(100, 300), wavelength: 200, amplitude: 30, count: 4)
            case .curve:
                [ArcShapes.ellipseCurves(centre: JointVertexTests.centre, a: 90, b: 60)[0]]
            case .ellipseChords:
                ArcShapes.ellipse(
                    centre: JointVertexTests.centre, a: 90, b: 60, from: 0, sweep: 200,
                    segments: 60)
            case .arc:
                ArcShapes.bezierArc(
                    centre: JointVertexTests.centre, radius: 72, from: 10, sweep: 120, curves: 2)
            }
        }

        /// The entity the typed read has for it.
        var kind: String {
            switch self {
            case .ellipse, .ellipseChords: "ELLIPSE"
            case .chain, .curve: "SPLINE"
            case .arc: "ARC"
            }
        }
    }

    /// `count` lines that start at `from`.
    static func linesAfter(_ from: P, count: Int) -> [ArcElement] {
        let corners = [from, P(400, 400), P(450, 380)]
        return (0..<count).map { .line(corners[$0], corners[$0 + 1]) }
    }

    /// `count` lines that end at `to`.
    static func linesBefore(_ to: P, count: Int) -> [ArcElement] {
        let corners = [P(20, 30), P(40, 80)].suffix(count) + [to]
        return (0..<count).map {
            .line(corners[corners.startIndex + $0], corners[corners.startIndex + $0 + 1])
        }
    }

    static func typed(_ elements: [ArcElement]) throws -> PDF.FittedDrawing {
        try FittedDrawingTests.page(FittedDrawingTests.operators(elements) + " S").fittedDrawing()
    }

    /// The vertices of the entity at `index`, if it is a polyline.
    static func vertices(_ drawing: DXF.Drawing, at index: Int) -> [DXF.Point]? {
        guard drawing.entities.indices.contains(index),
            case .polyline(let vertices, _, _, _) = drawing.entities[index]
        else { return nil }
        return vertices.map(\.point)
    }

    /// The piece numbers and marks of a drawing's identities: what follows the operator.
    static func pieces(_ drawing: DXF.Drawing) -> [String] {
        drawing.entities.indices.map {
            let id = drawing.identity(ofEntityAt: $0).id
            return id.split(separator: ":").dropFirst(2).joined(separator: ":")
        }
    }

    @Test(
        "a point repeated between a curve or a recovered entity and the lines after it is one vertex",
        arguments: Neighbour.allCases, [1, 2])
    func after(_ neighbour: Neighbour, points: Int) throws {
        let shape = neighbour.elements
        let plain = shape + Self.linesAfter(shape[shape.count - 1].end, count: 2)
        var written = plain
        for _ in 0..<points { written = RepeatedPointTests.repeating(written, at: shape.count) }
        let fitted = try Self.typed(written)
        let expected = try Self.typed(plain)
        #expect(RepeatedPointTests.kinds(fitted.drawing) == [neighbour.kind, "POLYLINE"])
        #expect(Self.vertices(fitted.drawing, at: 1)?.count == 3)
        // It is the read of the path that writes the joint once, piece for piece.
        #expect(
            RepeatedPointTests.entities(fitted.drawing)
                == RepeatedPointTests.entities(expected.drawing))
        #expect(Self.pieces(fitted.drawing) == Self.pieces(expected.drawing))
        #expect(fitted.drawing.counts.polyline == 1 && fitted.drawing.counts.line == 0)
    }

    @Test(
        "a point repeated between lines and the curve or recovered entity after them is one vertex",
        arguments: Neighbour.allCases, [1, 2])
    func before(_ neighbour: Neighbour, points: Int) throws {
        let shape = neighbour.elements
        let plain = Self.linesBefore(shape[0].start, count: 2) + shape
        var written = plain
        for _ in 0..<points { written = RepeatedPointTests.repeating(written, at: 2) }
        let fitted = try Self.typed(written)
        let expected = try Self.typed(plain)
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["POLYLINE", neighbour.kind])
        #expect(Self.vertices(fitted.drawing, at: 0)?.count == 3)
        #expect(
            RepeatedPointTests.entities(fitted.drawing)
                == RepeatedPointTests.entities(expected.drawing))
        #expect(Self.pieces(fitted.drawing) == Self.pieces(expected.drawing))
    }

    @Test(
        "one line beside the repeated point is a LINE, as it is where the joint is written once",
        arguments: Neighbour.allCases)
    func oneLine(_ neighbour: Neighbour) throws {
        // Three vertices, two of them the joint, are two: a run of two vertices is a `LINE`.
        let shape = neighbour.elements
        let after = shape + Self.linesAfter(shape[shape.count - 1].end, count: 1)
        let fitted = try Self.typed(RepeatedPointTests.repeating(after, at: shape.count))
        #expect(RepeatedPointTests.kinds(fitted.drawing) == [neighbour.kind, "LINE"])
        #expect(RepeatedPointTests.points(in: fitted.drawing) == 0)
        #expect(fitted.drawing.counts.line == 1 && fitted.drawing.counts.polyline == 0)
        #expect(
            RepeatedPointTests.entities(fitted.drawing)
                == RepeatedPointTests.entities(try Self.typed(after).drawing))
        let before = Self.linesBefore(shape[0].start, count: 1) + shape
        let second = try Self.typed(RepeatedPointTests.repeating(before, at: 1))
        #expect(RepeatedPointTests.kinds(second.drawing) == ["LINE", neighbour.kind])
        #expect(second.drawing.counts.line == 1 && second.drawing.counts.polyline == 0)
        #expect(
            RepeatedPointTests.entities(second.drawing)
                == RepeatedPointTests.entities(try Self.typed(before).drawing))
    }

    @Test("a line between two curves with the point at each end of it is a LINE")
    func betweenCurves() throws {
        let ellipse = ArcShapes.ellipseCurves(centre: Self.centre, a: 90, b: 60)
        let plain = [ellipse[0], .line(ellipse[0].end, ellipse[2].start), ellipse[2]]
        var written = RepeatedPointTests.repeating(plain, at: 2)
        written = RepeatedPointTests.repeating(written, at: 1)
        let fitted = try Self.typed(written)
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["SPLINE", "LINE", "SPLINE"])
        #expect(
            RepeatedPointTests.entities(fitted.drawing)
                == RepeatedPointTests.entities(try Self.typed(plain).drawing))
        #expect(Self.pieces(fitted.drawing) == ["0", "1", "2"])
    }

    @Test("lines that come back to the curve the subpath starts with meet it at one vertex")
    func backToTheStart() throws {
        // The joint is where the path began: the run of lines ends on the first curve.
        let curve = Neighbour.curve.elements
        let corner = P(400, 400)
        let plain =
            curve + [.line(curve[curve.count - 1].end, corner), .line(corner, curve[0].start)]
        let written = RepeatedPointTests.repeating(plain, at: plain.count)
        let fitted = try Self.typed(written)
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["SPLINE", "POLYLINE"])
        #expect(Self.vertices(fitted.drawing, at: 1)?.count == 3)
        #expect(
            RepeatedPointTests.entities(fitted.drawing)
                == RepeatedPointTests.entities(try Self.typed(plain).drawing))
        // Lines that come back to a start that is no curve's keep the vertex, as elsewhere.
        let lines: [ArcElement] = [
            .line(P(100, 100), P(300, 100)), .line(P(300, 100), corner),
            .line(corner, P(100, 100)),
        ]
        let closing = try Self.typed(RepeatedPointTests.repeating(lines, at: lines.count))
        #expect(Self.vertices(closing.drawing, at: 0)?.count == 5)
    }

    @Test("the unrecovered read has the joint twice, as the file writes it")
    func unrecovered() throws {
        let curve = Neighbour.curve.elements
        let plain = curve + Self.linesAfter(curve[0].end, count: 2)
        let content =
            FittedDrawingTests.operators(RepeatedPointTests.repeating(plain, at: 1)) + " S"
        let drawing = try FittedDrawingTests.page(content).drawing()
        #expect(RepeatedPointTests.kinds(drawing) == ["SPLINE", "POLYLINE"])
        let vertices = try #require(Self.vertices(drawing, at: 1))
        #expect(vertices.count == 4 && vertices[0] == vertices[1])
    }

    @Test("a vertex repeated inside the lines, or where the subpath ends, stays in the polyline")
    func elsewhere() throws {
        // Only the joint is read once: the rule is that of the run that is one point (issue
        // 56), which lies beside a curve or a recovered entity too.
        let curve = Neighbour.curve.elements
        var written = curve + Self.linesAfter(curve[0].end, count: 2)
        written = RepeatedPointTests.repeating(written, at: 3)
        written = RepeatedPointTests.repeating(written, at: 2)
        written = RepeatedPointTests.repeating(written, at: 1)
        let fitted = try Self.typed(written)
        let vertices = try #require(Self.vertices(fitted.drawing, at: 1))
        // The joint, the corner twice, the end twice.
        #expect(vertices.count == 5)
        #expect(vertices[0] != vertices[1] && vertices[1] == vertices[2])
        #expect(vertices[3] == vertices[4])
    }

    @Test("a subpath of no length with a curve in it stays whole")
    func noLength() throws {
        // The curve goes nowhere, so the points before it are no joint written twice: there
        // is nothing they are beside.
        let content = "100 100 m 100 100 l 100 100 l 100 100 100 100 100 100 c S"
        let page = try FittedDrawingTests.page(content)
        let plain = FittedDrawingTests.described(page.drawing())
        #expect(!plain.isEmpty)
        #expect(FittedDrawingTests.described(page.fittedDrawing().drawing) == plain)
    }

    @Test("the vertices at a joint are read once whichever of them the run keeps")
    func joined() {
        let a = DXF.Point(1, 1)
        let b = DXF.Point(2, 3)
        let c = DXF.Point(5, 3)
        #expect(PDF.Page.joined([a, a, a, b, c, c], after: true, before: false) == [a, b, c, c])
        #expect(PDF.Page.joined([a, a, b, c, c, c], after: false, before: true) == [a, a, b, c])
        #expect(PDF.Page.joined([a, a, b, b], after: true, before: true) == [a, b])
        #expect(PDF.Page.joined([a, a, b, b], after: false, before: false) == [a, a, b, b])
        // A run that is one point throughout is left two vertices: whether it is an entity
        // is the question of issue 56, asked before this.
        #expect(PDF.Page.joined([a, a, a], after: true, before: true) == [a, a])
        #expect(PDF.Page.joined([a], after: true, before: true) == [a])
    }
}

// LineTypeTable.swift
// OCCTSwiftPDF
//
// The line types of one drawing: each stroke's dash array as the name its entities carry, and the
// records of the names in use.

import Foundation
import SwiftDXF

/// The line types met while a page is turned into a drawing.
struct LineTypeTable {
    /// The record of each dashed line type, by name.
    private var records: [String: DXF.LineType] = [:]

    /// A dash array of a path, in page units, as millimetres on the paper: the lengths of its
    /// shortest period as ``StrokeStyle/pattern(of:)`` reads it, empty for a solid line.
    static func millimetres(of dash: [Double]) -> [Double] {
        StrokeStyle.pattern(of: dash).map { $0 * 25.4 / 72 }
    }

    /// The name of the line type of a stroke whose dash pattern, in millimetres on the paper, is
    /// `dash`.
    mutating func name(ofDash dash: [Double]) -> String {
        let name = PDF.lineTypeName(ofDash: dash)
        if name != PDF.continuousLineType, records[name] == nil {
            records[name] = Self.record(ofDash: dash, named: name)
        }
        return name
    }

    /// The record of the line type `dash` is, which is called `name`: the pattern the name is
    /// made of (``PDF/lineTypePattern(ofDash:)``), so that it does not depend on which stroke of
    /// that name was met first.
    static func record(ofDash dash: [Double], named name: String) -> DXF.LineType {
        let pattern = PDF.lineTypePattern(ofDash: dash)
        let lengths = pattern.map { String(format: "%.3f", $0) }.joined(separator: " ")
        // A DXF pattern: a dash is positive, a gap negative, and a dash of no length is a dot.
        // No gap is of no length here, so none is a negative zero.
        return DXF.LineType(
            name: name, identity: identity(name),
            description: "PDF dash pattern, mm on the paper: \(lengths)",
            pattern: pattern.enumerated().map { $0.offset % 2 == 0 ? $0.element : -$0.element },
            patternLength: pattern.reduce(0, +))
    }

    /// The records of a drawing whose entities carry `names`: the continuous line, then each
    /// dashed line type in use, in the order the entities first have it.
    func records(for names: [String?]) -> [DXF.LineType] {
        var out = [
            DXF.LineType(
                name: PDF.continuousLineType, identity: Self.identity(PDF.continuousLineType),
                description: "Solid line")
        ]
        var listed: Set<String> = [PDF.continuousLineType]
        for case let name? in names where listed.insert(name).inserted {
            if let record = records[name] { out.append(record) }
        }
        return out
    }

    private static func identity(_ name: String) -> DXF.Identity {
        DXF.Identity(locator: "LTYPE:\(name)")
    }
}

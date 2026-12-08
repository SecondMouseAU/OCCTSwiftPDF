// LayerNames.swift
// OCCTSwiftPDF
//
// The layer name of each optional content group of a document. A PDF tells its groups apart by
// object and a drawing tells its layers apart by name, so a group whose name is already in use,
// as a DXF compares names, is numbered.

import CoreGraphics
import Foundation

/// The layer names of one document's optional content groups.
///
/// `0` is the layer of content in no group, so no group gets it. The groups the catalog lists are
/// named first, from the list alone: each keeps its own name unless that is blank or in use, and
/// then it is `<name>_2`, `_3` and so on (`unnamed` for a blank one). So a group has one name on
/// every page, whichever pages are read, and the same name from one read of the file to the next.
///
/// One per read, shared by the interpreters of the pages, which run one after another: not
/// thread-safe.
final class LayerNames {
    /// The layer of each listed group, by the address CoreGraphics gives its object.
    private var listed: [Int: String] = [:]
    /// The layer a group's own name stands for, for a dictionary that is not a listed group: that
    /// of the first group listed under the name, or one made for a name only such dictionaries have.
    private var byName: [String: String] = [:]
    /// The names of the listed groups' layers, as a DXF compares them.
    private var taken: Set<String> = [LayerNames.key("0")]
    /// The first number not yet tried for a name, so that many groups of one name are not each
    /// counted up from 2.
    private var nextNumber: [String: Int] = [:]

    /// Names the groups of the catalog's `/OCProperties /OCGs`, in its order.
    init(listed dictionaries: [CGPDFDictionaryRef]) {
        let groups: [(object: Int, name: String)] = dictionaries.compactMap { group in
            let name = PDFObjects.text(group, "Name")
            guard name != nil || PDFObjects.name(group, "Type") == "OCG" else { return nil }
            return (PageInterpreter.key(group), name ?? "")
        }
        // Every name that can stay is claimed before any is numbered, so that no number takes the
        // name another group has.
        for group in groups where listed[group.object] == nil {
            if claim(group.name) { listed[group.object] = group.name }
        }
        for group in groups {
            let layer = listed[group.object] ?? numbered(group.name)
            listed[group.object] = layer
            if byName[group.name] == nil { byName[group.name] = layer }
        }
    }

    /// The layer of an optional content group.
    ///
    /// A dictionary the catalog does not list, and one written into the content stream (`isInline`),
    /// which is no object of the file, goes by its name alone.
    ///
    /// - Returns: `nil` for such a dictionary with no `/Name`, which is then no layer.
    func layer(of group: CGPDFDictionaryRef, isInline: Bool = false) -> String? {
        if !isInline, let layer = listed[PageInterpreter.key(group)] { return layer }
        guard let name = PDFObjects.text(group, "Name") else { return nil }
        if let layer = byName[name] { return layer }
        // A name no listed group has is settled from it and the listed groups alone: nothing is
        // left taken, so it is the same whichever pages have been read before.
        let listedOnly = (taken, nextNumber)
        let layer = claim(name) ? name : numbered(name)
        (taken, nextNumber) = listedOnly
        byName[name] = layer
        return layer
    }

    /// Takes `name` as it is, if it is not blank and not in use.
    private func claim(_ name: String) -> Bool {
        !Self.isBlank(name) && taken.insert(Self.key(name)).inserted
    }

    /// Takes a free name made from `name`, in characters a DXF layer name may hold.
    private func numbered(_ name: String) -> String {
        let blank = Self.isBlank(name)
        let base =
            blank
            ? "unnamed"
            : name.trimmingCharacters(in: Self.ignoredAtEnds)
                .components(separatedBy: Self.forbidden).joined(separator: "_")
        // The first blank one is `unnamed` itself, where no group is called that.
        if blank, claim(base) { return base }
        var number = nextNumber[Self.key(base), default: 2]
        while true {
            let suffix = "_\(number)"
            let candidate = String(base.prefix(Self.longestName - suffix.count)) + suffix
            number += 1
            if claim(candidate) {
                nextNumber[Self.key(base)] = number
                return candidate
            }
        }
    }

    /// A DXF symbol name holds at most this many characters.
    private static let longestName = 255

    /// What a DXF layer name may not hold.
    private static let forbidden = CharacterSet(charactersIn: "<>/\\\":;?*|,=`")
        .union(.controlCharacters).union(.newlines)

    /// What does not tell two names apart at their ends in a DXF: spaces, which SwiftDXF's reader
    /// takes off a layer name, and line breaks and control characters, which a name there cannot
    /// hold.
    private static let ignoredAtEnds = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)

    private static func isBlank(_ name: String) -> Bool {
        name.trimmingCharacters(in: ignoredAtEnds).isEmpty
    }

    /// A name as a DXF compares it, which is without regard to case, as SwiftDXF looks a layer up.
    private static func key(_ name: String) -> String {
        name.trimmingCharacters(in: ignoredAtEnds)
            .folding(options: .caseInsensitive, locale: nil)
    }
}

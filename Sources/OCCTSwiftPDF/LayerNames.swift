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
/// named from the list alone: each keeps its own name unless that is blank or in use, and then it
/// is `<name>_2`, `_3` and so on (`unnamed` for a blank one). So a group has one name on every
/// page, whichever pages are read, and the same name from one read of the file to the next.
///
/// Nothing changes once the list is named, so no layer depends on which pages were read before.
struct LayerNames {
    /// The layer of each listed group, by the address CoreGraphics gives its object.
    private var listed: [Int: String] = [:]
    /// The layer of the first group listed under each name, which a dictionary that is not a listed
    /// group shares.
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
        return byName[name] ?? unlisted(name)
    }

    /// The layer of a name that no listed group has, which follows from the name and the list alone.
    ///
    /// A name that cannot stay is marked, and so is one that already carries the mark, so that no
    /// name kept as it is can be one that was made. Two names get one made layer only if they clean
    /// to the same text, and only a blank name cleans to nothing.
    private func unlisted(_ name: String) -> String {
        let key = Self.key(name)
        if !Self.isBlank(name), !taken.contains(key), !key.contains(Self.mark) { return name }
        let base = Self.cleaned(name)
        var layer = Self.suffixed(base, Self.mark)
        var number = 2
        while taken.contains(Self.key(layer)) {
            layer = Self.suffixed(base, "\(Self.mark)_\(number)")
            number += 1
        }
        return layer
    }

    /// Takes `name` as it is, if it is not blank and not in use.
    private mutating func claim(_ name: String) -> Bool {
        !Self.isBlank(name) && taken.insert(Self.key(name)).inserted
    }

    /// Takes a free name made from `name`, in characters a DXF layer name may hold.
    private mutating func numbered(_ name: String) -> String {
        let blank = Self.isBlank(name)
        let base = blank ? "unnamed" : Self.cleaned(name)
        // The first blank one is `unnamed` itself, where no group is called that.
        if blank, claim(base) { return base }
        var number = nextNumber[Self.key(base), default: 2]
        while true {
            let candidate = Self.suffixed(base, "_\(number)")
            number += 1
            if claim(candidate) {
                nextNumber[Self.key(base)] = number
                return candidate
            }
        }
    }

    /// What tells the layer made for an unlisted name from a numbered one.
    private static let mark = "_unlisted"

    /// A DXF symbol name holds at most this many characters.
    private static let longestName = 255

    /// What a DXF layer name may not hold.
    private static let forbidden = CharacterSet(charactersIn: "<>/\\\":;?*|,=`")
        .union(.controlCharacters).union(.newlines)

    /// What does not tell two names apart at their ends in a DXF: spaces, which SwiftDXF's reader
    /// takes off a layer name, and line breaks and control characters, which a name there cannot
    /// hold.
    private static let ignoredAtEnds = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)

    /// A name without what is ignored at its ends, with `_` for what a layer name may not hold.
    private static func cleaned(_ name: String) -> String {
        name.trimmingCharacters(in: ignoredAtEnds)
            .components(separatedBy: forbidden).joined(separator: "_")
    }

    /// `base` and `suffix`, with `base` cut so that the two make a name no longer than a DXF's.
    private static func suffixed(_ base: String, _ suffix: String) -> String {
        String(base.prefix(longestName - suffix.count)) + suffix
    }

    private static func isBlank(_ name: String) -> Bool {
        name.trimmingCharacters(in: ignoredAtEnds).isEmpty
    }

    /// A name as a DXF compares it, which is without regard to case, as SwiftDXF looks a layer up.
    private static func key(_ name: String) -> String {
        name.trimmingCharacters(in: ignoredAtEnds)
            .folding(options: .caseInsensitive, locale: nil)
    }
}

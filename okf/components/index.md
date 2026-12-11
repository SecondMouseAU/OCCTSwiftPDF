---
type: component
title: Components index
resource: https://github.com/SecondMouseAU/OCCTSwiftPDF
tags: [index]
description: Public modules and API surfaces exposed by OCCTSwiftPDF.
timestamp: 2026-12-11
---

# Components

- **`OCCTSwiftPDF`** (library). It re-exports SwiftDXF, whose `DXF.Drawing` is what a PDF is read
  into.
  - `PDF.read(contentsOf:maximumPages:)` reads a document into `PDF.Document`: per page, painted
    `PDF.Path`s (subpaths of lines and Bezier curves in page coordinates, with paint, line width,
    dash, colours, layer and source), `PDF.TextRun`s (characters, how they were decoded, origin,
    direction, size, width, box, font, visibility, layer, source), placed `PDF.Image`s, and counts
    of clip paths, Form XObjects, inline images and shadings. The document also gives its page
    count, the layers (optional content groups) its catalog declares, and those its default
    configuration turns off. A file encrypted with an empty password is opened.
    Groups are told apart by object, not by name: `0` is the layer of content in no group, a group
    whose name is in use (compared as a DXF does, ignoring case, and spaces, line breaks and control
    characters at its ends) is `<name>_2`, `_3` and so on, and a group with no name is `unnamed`. A
    group dictionary the catalog does not list goes by its name, or is `<name>_unlisted` where that
    cannot stay. Every layer name the library gives, `layersOff` included, follows these rules; the
    README's "Layers" has the whole of them.
  - `PDF.read(contentsOf:pages:)` reads only the pages with those numbers and interprets no others.
    Each is the `PDF.Page` a read of the whole document gives; they come in page order, a number
    with no page is passed over, and the document's own facts are given whatever is asked for (an
    empty set gives them alone).
  - `PDF.read(data:maximumPages:)` and `PDF.read(data:pages:)` are the same reads of bytes in
    memory, which are both interpreted and given to PDFKit, with no file opened for them. The
    document differs from that of a file of those bytes only in `url`, which is
    `PDF.Document.inMemoryURL`: not a file URL, and nothing loads from it.
  - `PDF.Page.kind` says whether a page is `vector`, `raster` (a scanned sheet), `mixed` or
    `empty`, from the fraction of the page images cover (`imageCoverage`), whether `drawing()` would
    have an entity, and the number of segments painted (fills included). A page whose images cover
    a quarter of it or more and whose drawing would be empty is `raster`, so a `mixed` page always
    has something drawn. A `raster` page's `drawing()` is not necessarily empty: it still holds its
    text layer, if it has one, and strokes up to 199 segments; its images are left out, as on any
    page (`skipped["IMAGE"]`). The thresholds are in the README's "What it does not read".
  - `PDF.Page.drawing()` turns a page into a `DXF.Drawing` in millimetres on the upright sheet:
    lines, polylines and one degree-3 spline per Bezier curve (so SwiftDXF's
    `Entity.fitted(tolerance:)` can fit arcs), and text. Each entity's identity names the page,
    the operator and any Form XObjects it came through, with the piece's place among those one
    painted path became (`p1:op120:0`, via `Fm0#1`). Filled-only paths, images, text with no
    characters and a closed rectangular outline on the crop box's edge (a page border) are counted
    in `skipped`, and by layer in `skippedByLayer` (an image has no layer and is filed under `0`).
  - `PDF.Page.fittedDrawing(_:)` is `drawing()` with each run of Bezier curves, or of short
    straight lines, that is really one circle or arc replaced by that circle or arc, with the
    radius fitted over the whole run. It returns a `PDF.FittedDrawing`: the drawing, and one
    `PDF.ArcFit` per circle or arc (shape, centre, radius, angles, the largest and RMS residual in
    millimetres on the paper, what the run was made of, the operators that drew it, the stroke
    width). The provenance is `FITTED` (`PDF.ArcFit.provenance`), and the entity's identity locator
    ends in `:FITTED` (`p1:op120:0:FITTED`). `drawing()` itself is unchanged: curves are still
    one spline each.
    A run is taken only if one circle passes within `PDF.ArcFitting`'s tolerance of every vertex
    and of points sampled along every curve (0.01 mm on the paper for a run with curves, or 0.0004
    of the radius if that is larger; 0.003 mm for a run of chords only) and it sweeps at least 25
    degrees if it is curves only (`minimumCurveSweepDeg`) and at least 45 if it has chords. A run
    of both that stays under 45 gives up its chords and its curves are judged alone, so a short
    stub beside an arc does not lose the arc. A run of chords also needs at least 8 of them, each subtending at most 24 degrees,
    the largest no more than 1.5 times the smallest, and the polyline must not carry on in the
    same curve past either end: that keeps ellipses, spirals and freehand curves from being cut
    into arcs. Arcs that meet end to start on one circle, in one layer and colour, are joined
    across subpaths and strokes and fitted again as one, because DraftingCAD through Quartz draws a
    circle as two half circles in two strokes, with different pens.
  - `PDF.Source` is where something came from: page, operator index, Form XObjects.
  - The library builds for macOS 15, iOS 18 and visionOS 1, as OCCTSwiftIO does.
  - `PDF.readReference(at:)` (spike tooling, macOS only) reads the drawing to compare with from a
    DXF, or from a zip holding exactly one entry, a DXF, through `/usr/bin/unzip`.
  - `PDF.compare(_:with:tolerance:)` (spike tooling) places a reference drawing of the same sheet
    on the paper, by a similarity transform fitted robustly to the texts that occur once in each
    (the pair of anchors most others agree with) and refined on the geometry, and reports how much
    of each drawing lies within the tolerance of the other, with the reference's uncovered
    geometry by layer and entity type. The result's `placement` (`PDF.Placement`: scale, rotation,
    translation) is where the reference lies on the paper.
  - `PDF.compareArcs(_:with:placedBy:within:)` (spike tooling) matches a `FittedDrawing`'s circles
    and arcs with the reference's, placed by that transform: each fit to the reference circle or
    arc nearest in centre and radius within the bound (angles overlapping, for arcs), with the
    radius, centre and endpoint errors; the circles centred on a reference `POINT` (Jw_cad prints
    points as small circles); the fits with no reference circle or arc; the reference's that no
    fit matched; and for each fit the fraction of its length within 0.1 mm of any reference
    geometry.
  - `PDF.missedArcs(on:comparison:reference:placedBy:join:)` and `PDF.fitContacts(_:on:join:)`
    (spike tooling) say why a reference arc went unrecovered. A `PDF.MissedArc` has the arc's
    radius and sweep, the fraction of it within 0.1 mm of the page's drawing (`support`), the
    fraction of its sweep covered by pieces that lie on its circle (`covered`) with how many are
    curves and how many straight segments, and the contacts (`PDF.EndContacts`: how many of its
    two ends meet another piece within `join`, and how many of those leave in its own direction)
    in the reference and on the page. `fitContacts` gives the same contacts for each fit.
- **Read path**: `PDF.read` (`PDF+Read.swift`) opens a `CGPDFDocument` and runs each page through
  the interpreter, which decodes text with the fonts as it goes, then through text pairing and text
  assembly. `PDF.Page.drawing()` (`Page+Drawing.swift`) is the only place that converts to the output
  model. Its `toPaper` is the one coordinate transform (crop box to origin, the page's `/Rotate`,
  points to millimetres), and text rotation is corrected for the page rotation there too.
- **Interpreter** (`Interpreter/PageInterpreter.swift`): runs a page's content stream through
  `CGPDFScanner`, keeping the graphics state stack, the current path, the text state, marked
  content (`BDC /OC` and a Form XObject's `/OC` become layers) and Form XObjects (followed with
  their matrix and resources, at most 16 deep, never into themselves). Colours are read in device,
  calibrated, ICC-based and Separation spaces; others draw black. It emits paths, text runs and
  images in page coordinates (points, y up), and is single-use and not thread-safe: one instance per
  page.
- **Layer names** (`LayerNames.swift`): every read, of a file or of bytes and whichever pages it
  asks for, names the catalog's groups before any page, keyed by the address CoreGraphics gives each
  group's object (its public API exposes no object numbers, and gives one address for every
  reference to an object). The pages' interpreters ask it for the layer of each group they meet, and
  nothing in it changes after the list is named. A group's `/Name` is not its layer.
- **Fonts** (`Fonts/`): how a font's bytes split into codes (one byte, two, Shift-JIS lead bytes,
  or the code space of a CMap), each character's advance (`Widths`, `W`, `DW`), and decoding:
  `ToUnicode` (a code it does not cover takes the font's own character when that is known, and
  U+FFFD otherwise), Shift-JIS (`*-RKSJ-*`), Unicode CMaps, and simple encodings
  (`WinAnsiEncoding`, `MacRomanEncoding`, `StandardEncoding`, `Differences` with standard glyph
  names). In a symbolic, TrueType, Type 3 or embedded font with no base encoding, codes the
  `Differences` array does not name are read as ASCII and marked `asciiGuess`.
  An `Identity` CID font that has no `ToUnicode` map and embeds a TrueType program (`FontFile2`) is
  read from the program (`FontCharacters.swift`): the code is a CID, the `CIDToGIDMap` gives its
  glyph, and the font's own Unicode `cmap` (formats 4 and 12) gives the character, marked
  `embeddedFont`. A code with no character is U+FFFD, except a space the subset left out, which is
  read as a space where the font has shown its CIDs are Unicode (at least two resolve, and every one
  resolves to itself). A font that has a map keeps it, gaps included; CFF programs (`FontFile3`) and
  other encodings are not read this way.
- **Text pairing** (`TextPairing.swift`, `TextPairing+PDFKit.swift`): asks PDFKit for each run's
  characters (inside its box for a run along or across the page, from its first character to its end
  for an inclined one), as a check on this reader's decoding and as its fallback where this reader
  has no characters. For a run along or across the page, PDFKit's characters also replace guessed ASCII
  they contradict and a reading with U+FFFD; an inclined run's axis-aligned box can take in its
  neighbours, so there they never replace this reader's own reading and fill in only when they
  number its codes.
- **Text assembly** (`TextAssembly.swift`): joins runs that continue one another along a baseline,
  since some writers show one character per operation.
- **Arc recovery** (`Arcs/`): `CircleFit` (a least-squares circle, Kasa then Gauss-Newton on the
  geometric distance, so the radius is not biased), `ArcRecovery` (from the left of each subpath,
  the longest run of segments one circle fits, grown while it stays feasible), `ArcJoining` (arcs
  that meet on one circle, fitted again over all their points), `Page+ArcPlan` (what the page's
  paths hold, across subpaths and strokes, before anything is put in the drawing) and
  `ArcComparison`, `ArcMisses` and `PieceEnds` (the spike tooling above: which reference arcs went
  unrecovered, and what the page draws along them and at their ends). `Page+Drawing.swift` puts the plan in the
  drawing. An arc of Bezier curves only is taken from `minimumCurveSweepDeg` (25 degrees), where
  one of chords, or of chords and curves, needs `minimumSweepDeg` (45); the first is never larger
  than the second.
- **Comparison support** (`Comparison+Sampling.swift`, `Similarity.swift`, `SegmentIndex.swift`):
  drawings as straight segments sampled at a fixed step, the similarity fit (least squares, and
  robust with a fixed-seed sampler so results repeat), and a grid index for nearest-segment queries.
  Spike tooling, not part of the reader: `pdfprobe` and the corpus tests are its callers.
- **`pdfprobe`** (executable): `pdfprobe [--detail] <file-or-folder>...` reports what each PDF is
  made of; `pdfprobe arcs [--detail] <file-or-folder>...` counts the circles and arcs recovered
  per producer (`--tolerance`, `--line-tolerance`, `--relative`, `--min-sweep`,
  `--min-curve-sweep`, `--max-step`, `--min-lines`, `--max-ratio`, `--min-radius` and
  `--max-radius` set the options);
  `pdfprobe arc-pairs [--detail] [--bound <mm>] [--table <file>] <folder>` compares them with the
  circles and arcs of each PDF's DXF or JWW by coordinates
  (`PDFPROBE_PLACEMENTS=<file>` keeps the placements between runs); `pdfprobe arc-misses
  [--bound <mm>] [--misses <file>] [--fits <file>] <folder>` writes a row for each reference arc
  no fit matched, and for each fit, with what the page has along and at the ends of it (it takes
  the options of `arcs`, uses the placements `arc-pairs` kept and makes the missing ones, and
  `--look <pdf> --refs <n,...>` prints the geometry round chosen arcs instead);
  `pdfprobe digest` prints a
  hash of each page's `drawing()`, to show that a change left it alone;
  `pdfprobe compare <pdf> <dxf-or-zip>` and `pdfprobe pairs <folder>` compare PDFs with
  the DXFs of the same drawings, or with their JWWs where the DXF is missing (read through
  SwiftJWW at full size, without Jw_cad's auxiliary lines and colours, number 9);
  `--exclude-layer <name>` leaves a DXF layer out, and `pairs` ends with the figures the experiment
  page reports; `pdfprobe debug-text <pdf> <text>` shows where
  this reader and PDFKit each put a text.

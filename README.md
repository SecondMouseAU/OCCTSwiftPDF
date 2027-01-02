# OCCTSwiftPDF

[![License](https://img.shields.io/badge/license-LGPL--2.1-blue)](LICENSE)

Reads **vector PDF drawings** into `DXF.Drawing`, the drawing model of
[SwiftDXF](https://github.com/SecondMouseAU/SwiftDXF), the same model that DXF, DWG
([SwiftDWG](https://github.com/SecondMouseAU/SwiftDWG)) and JWW
([SwiftJWW](https://github.com/SecondMouseAU/SwiftJWW)) drawings are read into. OCCTSwiftIO's
`DrawingLoader` reads PDFs through it (2.6.0 and later), as it reads the other formats.

It uses Apple's frameworks only: CoreGraphics' PDF scanner for the drawing operations (paths,
transforms, text placement, marked content), the package's own font decoding for the text, and
PDFKit as a cross-check on that decoding and a fallback where it has no characters. No third-party
PDF library is linked.

It builds for macOS, iOS and visionOS, as OCCTSwiftIO does. The comparison tooling
(`PDF.readReference`) and `pdfprobe` are macOS only.

## Dependencies

The two version requirements are set so that a package which also depends on OCCTSwiftIO 2.6.0 can
resolve both. Both are `from:` requirements on a tag, which allow any later version below the next
major and are not capped at the minor:

- **SwiftDXF** `from: "0.7.1"` (below 1.0.0). OCCTSwiftIO 2.6.0 requires 0.7.0, which admits it.
  From 0.7.1 a rebuilt linear dimension's `defPoint2` and `defPoint3` are out along its extension
  lines, not on the dimension line. A fresh resolve takes every later 0.y. A SwiftDXF minor can add
  `DXF.Entity` cases (0.6.0 added `.tolerance`, `.solid`, `.wipeout` and `.face3D`), and the
  `default` arms in this package's comparison code pass over such a case without saying so. The code
  that reads a PDF does not switch over `DXF.Entity`.
- **SwiftJWW** `from: "2.2.0"` (below 3.0.0), for `pdfprobe` only, which OCCTSwiftIO 2.6.0
  requires. 2.0.0 was a major release for two source breaks (`JWW.RecoveredDimension.elementIndices` is get-only, and
  `DXFWriter.Report.init` no longer takes `recoveredDimensionElements:`); `pdfprobe` uses neither: it
  calls `JWW.read`, filters `elements` by their `attributes`, and calls `DXFWriter.output` with
  `DXFWriter.Options` and reads its `text`.

## Status

**Spike.** The question it answers is whether Apple's frameworks are enough to read the vector
PDFs that CAD programs produce, or whether PDFium is needed. The results are in
[`okf/experiments/option-1-spike.md`](okf/experiments/option-1-spike.md).

What it does: interprets each page (paths, transforms, Form XObjects, layers, clipping), decodes
text with its own font decoding and checks it against PDFKit, joins text shown a character at a
time into lines, says whether each page is vector, raster, mixed or empty, and turns a page into a
`DXF.Drawing` in millimetres with an identity and a line type on every entity (a dashed stroke is
told from a solid one; see "Line types").

Dimensions and scale are inferred on request: a page's dimensions are rebuilt from its loose
pieces and the scale from the values against the drawn lengths, with the evidence (see below and
[`okf/experiments/dimensions-and-scale.md`](okf/experiments/dimensions-and-scale.md)).

Circles and arcs are recovered on request (`fittedDrawing()` below): `drawing()` leaves curves as
splines.

Opt-in, not part of a plain read: text drawn as shapes (filled outlines or strokes, so there is no
text to read) can be recovered by OCR with Apple Vision, accepted only where the result agrees with
the measured geometry and marked as OCR (see below).

Not built yet: diameter and radius dimensions (the rebuild works on `drawing()`, where circles are
still splines). OCCTSwiftIO's `DrawingLoader` reads a page with `fittedDrawing().drawing` (since
OCCTSwiftIO 2.8.0), so it has the recovered circles, arcs, ellipses and splines; it offers neither
the OCR text nor the rebuilt dimensions. It passes the drawing on as it is, so the line types
arrive in `DrawingResult.drawing` (`entityLineTypes`, `lineTypes`) once it takes a release that
has them; the edges its shapes path builds carry none, for any format
([OCCTSwiftIO#143](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/143)).

## What it does not read

A scanned or bitmap PDF. It holds a picture of a drawing, and nothing in a picture is read: each
placed image is counted in `drawing().skipped["IMAGE"]` and is not drawn, and recognising lines or
text from pixels is not done. What else is in the page's content stream is read as on any page, so
a scan with an invisible OCR text layer gives text entities, as far as its fonts can be decoded
(text with no characters is counted in `skipped["TEXT"]`), and strokes drawn over it give lines.
PDF annotations (`/Annots`, such as markup added in a viewer) are not read. An empty drawing is
therefore not what marks a scan. `PDF.Page.kind` classifies a page from `imageCoverage`, whether
`drawing()` would have an entity, and the number of segments painted:

- `.raster`: images cover at least a quarter of the page and nothing is drawn (each painted path is
  a fill or the page border, and no text has characters), or images cover at least half of it and
  fewer than 200 segments are painted.
- `.mixed`: images cover at least a quarter of the page, something is drawn, and either images cover
  under half of it or 200 or more segments are painted: a drawing beside a bitmap, or one of 200 or
  more segments over a full-page bitmap. A `.mixed` page's drawing always has an entity.
- `.vector`: images cover under a quarter of the page, and a path or text is on it.
- `.empty`: images cover under a quarter of the page, and no path or text is on it.

A line or a Bezier curve is one segment and a rectangle is four. Every painted path counts towards
the 200, a fill or the frame on the page edge as much as a stroke, though neither is drawn: a few
strokes and many fills over a full-page bitmap are `.mixed`. `imageCoverage` is approximate: it
adds up the bounding rectangles of the images clipped to the crop box, so overlapping images count
twice and a clip path is ignored. A caller that has to refuse a scan should test `imageCoverage` (a
half is a figure to start from), and not
`kind == .raster` alone or whether the drawing has entities: an OCR text layer gives a scan
entities, and a scan with something drawn and 200 or more segments painted over it is `.mixed`.

The pixels of a scan are not read, but a caller can have them, with where each is on the sheet:
`PDF.Document.raster(of:onPage:)` gives the part of the page an image covers as an 8-bit grey
`CGImage` at the image's own density, and `raster(ofPage:area:pixelsPerUnit:)` gives any part of a
page at a density the caller names. Each is a `PDF.PageRaster`, whose `toPaper` takes a pixel
position (from the picture's top left corner, y down) to millimetres on the upright sheet, the
coordinates of `drawing()`. So a tracer or a text recogniser outside this package can put what it
finds on the same sheet as what was read. An image whose sides lie along the page's comes back
with its own count of pixels each way. The page's content stream is rendered by CoreGraphics, so
the pixels are the image and whatever is painted over it; annotations are not drawn.

On any page, filled-only paths (arrowheads, text drawn as filled outlines), images, text with no
characters and a closed rectangular outline on the crop box's edge (a page border) are not drawn
either. `drawing().skipped` counts them under `FILL`, `IMAGE`, `TEXT` and `PAGE BORDER`.

## Use

```swift
import OCCTSwiftPDF

let document = try PDF.read(contentsOf: url)
for page in document.pages where page.kind == .vector {   // see "What it does not read"
    let drawing = page.drawing()   // DXF.Drawing, millimetres on the sheet
}

// What a drawing is for a reader that builds geometry: each smooth stretch is typed as what it is.
// A run of curves or of short lines that is one circle or arc becomes that circle or arc (radius
// fitted over the whole run, residual and radius uncertainty reported); one that is an ellipse
// or an elliptical arc becomes an ELLIPSE; a chain of Bezier curves, or a long smooth run of
// chords, that is neither becomes ONE spline; the rest stays lines. Each is tagged FITTED.
// `drawing()` above is the unrecovered read: a spline for each curve, lines for each chord.
// A `lineto` to where the pen already is, in a subpath that draws more, is no entity here
// (`drawing()` has a LINE of no length for one beside a curve) and no segment of a circle, arc,
// ellipse or chain, which is fitted across it as if the vertex were written once; a point drawn
// as a subpath of its own (`m` and `l` to one place) is a LINE of no length in both.
let fitted = page.fittedDrawing()
for fit in fitted.fits { print(fit.shape, fit.radius, fit.radiusSigma as Any, fit.decidedBy) }
// A stroke of chords alone that closes on itself, on a writer's coarse grid (0.04 to 0.09 mm), is
// also asked whole whether it is one circle: after the tolerances and the ellipses have read it
// and before the test searches it for runs. Where it is one (15 chords or more, each vertex within
// half a grid step of its place on a circle stepped round by one angle, which is what a driver's
// rounding leaves) it is one CIRCLE (`decidedBy == .test`), and the arcs the
// tolerances made of its pieces are released. That is how a circle under ten grid steps in radius
// comes to be one circle and not two or three arcs. A stroke of 7 to 14 chords is asked too, where
// it carries two marks of a turn a driver cut, since a small polygon is a circle stepped by one
// angle as well: chords of 1.5 to 3 grid steps on its circle (`gridMinimumChord`,
// `gridMaximumChord`), and a first vertex written twice. One the rule refuses is read as before:
// a circle not cut in equal steps, and a stroke of under 15 chords without those marks (a polygon
// of the size of a symbol, or one a CAD drew). A run that the test's
// search finds going all the way round is asked the same where its chords average 1.41 grid steps
// or more, and is a CIRCLE only where it is one.
// At any number of chords, a whole turn in chords of over 3 grid steps on its circle
// (`gridMaximumChord`) is a polygon and stays its chords, though its vertices are those of a
// circle cut in equal steps: a driver cuts a circle of any size into chords of about two steps,
// and the sides of a polygon a CAD drew grow with it (16 sides are over 3 steps from 7.7 grid
// steps of circumradius). Three things it does not reach: an arc the tolerances took of a few
// sides of a stroke that does not close, a stroke one arc of which is also drawn in another
// subpath, and a polygon of 16 sides or more on a finer grid, which the tolerances read as a
// circle (issue 130).
// A stroke of curves alone that closes on itself, where the tolerances made arcs of its pieces,
// is asked whole too (`closedCurveCircles`, on by default): where it is within the tolerance, or
// 3.5 noises where that is more, of one circle and once round, it is one CIRCLE
// (`decidedBy == .test`), not two arcs that lie over one another or an arc a degree short of the
// turn. Where the 3.5 noises are at least the tolerance (a grid of 0.0099 mm or coarser, and a
// circle of up to 2,526 grid steps in radius), its second to sixth harmonics must also be under
// a limit; on a finer file, or with a wider `tolerance`, the tolerance alone decides.
// The stroke must also be cut as a circle is cut (`closedCurvePieces`, on by default): two
// pieces of a step at most, and its other curves of one sweep, which a square or a hexagon
// with rounded corners is not ("Upgrading from 0.22.0" and "from 0.24.0" below).
// A stroke of curves alone that goes once round and ends half a step of the page's own grid from
// where it starts is a CIRCLE too (`gridGapCircles`, on by default): a printer driver that
// writes each `m` as a whole number of device units starts its circles so ("Upgrading from
// 0.18.1" below). Under the same option the driver's smallest circle, four curves in a box of
// one step of the grid, is a CIRCLE of half a step in radius, under `minimumRadius`
// ("Upgrading from 0.19.0" below). A circle drawn as two half strokes that close in the file,
// read a step of that grid short of the turn, is a CIRCLE as well (`bridgedCircles`, on by
// default; "Upgrading from 0.21.0" below), where the loop is cut as a circle is cut
// ("Upgrading from 0.24.0" below).
// A dashed (hidden) arc is never joined to a solid one: `fit.dash` is the pattern, empty for solid.
// Every entity says how it was stroked, as a DXF's does ("Line types" below; a dashed line that
// the writer drew dash by dash is recovered only with `PDF.ArcFitting(dashedLines: .merged)`).
for index in fitted.drawing.entities.indices {
    let name = fitted.drawing.effectiveLineType(ofEntityAt: index)   // "Continuous", "PDF_3000_2000"
    let hidden = fitted.drawing.lineType(named: name)?.isContinuous == false
}
for ellipse in fitted.ellipses { print(ellipse.semiMajor, ellipse.ratio, ellipse.sweep) }
for chain in fitted.chains { print(chain.input, chain.curves, chain.controlPoints) }

// Each kind can be turned off, and the noise of the file's coordinates replaced.
let arcsOnly = PDF.ArcFitting(
    coordinateNoise: 0.01, splineChains: false, ellipses: false, smoothChords: false)
// An arc of chords has seven of them or more (a point the subpath repeats is no chord). All that
// is found with 8 is found first, so the read with 8 has the same circles, arcs and ellipses
// without the short runs, but for an arc that a short run carries on, which is one longer arc
// with it. The splines of chords may differ where a short run took their chords. The read with 8
// is not the one 0.11.0 made with 8: it has the closed strokes above as circles ("Upgrading from
// 0.11.0" below), those of seven chords left out.
let eightOrMore = PDF.ArcFitting(minimumLineSegments: 8)

// For a writer that draws ellipses and splines as Bezier curves: a short piece of one that a
// circle fits is given back to the curve that carries it on, and is no arc. Off by default,
// because on real drawings it also gives back true arcs: under .always an arc that a curve of the
// same curvature runs on from (a transition curve, a blend), and arcs of one circle whose radii
// do not quite agree; under .changing fewer, small ones (the experiment page has the counts).
let pieces = PDF.ArcFitting(curveContinuation: .changing)   // or .always

// A scanned page: its pixels, and where each is on the sheet, for a tracer or OCR of the caller's.
if let scan = page.images.max(by: { $0.area < $1.area }),
    let raster = try document.raster(of: scan, onPage: page.number)
{
    let onSheet = CGPoint(x: 10.5, y: 20.5).applying(raster.toPaper)   // a pixel centre, in mm
}

// Only when asked: text a writer drew as shapes, recovered by OCR where it agrees with the shapes.
let recovery = try document.recoveringShapeText()
let report = recovery.reports[1]            // regions found, accepted, rejected and why
let text = recovery.document.pages[0].texts // the accepted runs have decoding == .ocr and a confidence
```

`PDF.read` and `drawing()` never call Vision. Recovery renders the page, finds lines of small filled
or stroked shapes, recognises each, and keeps the result only if its position, direction and height
agree with the shapes and its characters are plausible for their number. Accepted text is `.ocr`
(never read from the file), and a wrong string is worse than none, so everything else is counted in
the report with its reason. Each cluster's `ShapeTextDecision` has what was read in it even where
that was refused, and in `attempts` each reading made (the size it was rendered at, which way
round, its string and its own outcome), so a caller with another source for a value can check it against every string:
a cluster refused as `inconsistent` shows there what the readings disagreed on (`71.6` at one
size, `71.0` at the next). It is slow (about a minute for a thousand clusters, three readings each)
and synchronous: call it off the main thread. OCR can still confuse look-alike characters that the
geometry cannot tell apart (`/` read as `V`, `&` as a dot, `±` as `+`, which changes what a
tolerance means); `okf/experiments/option-1-spike.md` has the measured rate. Only what the shapes
draw can be read: a mark the file does not hold (a decimal point that a tracer of a scan dropped
as a speck) is missing from the string, and nothing in the geometry says so. A line is taken to read
left to right or upward on the page as shown, so text that runs the other way can be read upside
down (`86` as `98`). Text that is read only once turned the other way round, or on a line that
points steeply down the page, is refused when every letter and digit of it could be a look-alike
from that side (`666` and `999`): nothing is given, whichever of the two the page holds. The angle
given for an inclined line can be some 20 degrees out.

Dimensions and scale are an inference, so they are a separate, opt-in call. The page's drawing stays
at the paper's size; the scale is a fact the caller reads and applies:

```swift
let recovery = page.recoveringDimensions(
    PDF.DimensionOptions(numbers: .commaSeparatesThousands))   // a Jw_cad PDF writes 1,829 for 1829
recovery.scale                    // 80 for a sheet at 1:80, or nil: no credible scale
recovery.sheet?.supporting        // the values that scale explains, and sheet?.contradicting
for view in recovery.views {      // pieces that lie together, apart from the others
    view.dimensions               // DXF.Dimension, each with `rebuilt` set (recovered, not stored)
    view.warnings                 // each value no dimension explains, with the reason
    view.alternative              // another scale the view's own values favour, not applied
}
let withDimensions = recovery.applied(to: page.drawing())
```

`PDF.read` reads every page, or the first `maximumPages`. To read pages by number and interpret no
others, give `pages:`; to read bytes already in memory, give `data:`:

```swift
let data = try Data(contentsOf: url)                // the bytes to hash, say
let document = try PDF.read(data: data, pages: [3]) // or PDF.read(contentsOf: url, pages: [3])
let third = document.pages.first                    // nil if the document has no page 3
print(document.pageCount, document.layers, document.layersOff)   // the document's own, whatever was read
```

- A page read by number is the same `PDF.Page` as in a read of the whole document. The pages come in
  page order, a number the document has no page for is passed over, and an empty set reads the
  document's own facts alone.
- A read from `Data` opens no file for the bytes, so what is hashed is what is interpreted and
  checked against PDFKit. (A memory-mapped `Data` can show later writes to its file, so read the
  file without mapping where that has to hold.) The `PDF.Document` is the one a file of those bytes
  gives, except `url`: no file was read, so it is `PDF.Document.inMemoryURL`, which is not a file URL
  and loads nothing. Assign `url` if you know where the bytes came from. The document keeps the
  bytes, which is what `recoveringShapeText` renders; for a file it renders the file at `url`.
- A read, and the page drawing in `recoveringShapeText`, hold one process-wide lock
  (`FontServiceGate`) while CoreGraphics loads a page's fonts, so reading from several tasks or
  queues at once does not stop. For a font it cannot use, CoreGraphics asks the system font service
  for a substitute, and with every thread of a pool asking at once in a fresh process the replies
  never came (0% CPU, as `swift test` once did). Only the PDFKit step of a read queues; the
  interpreter and the text assembly run side by side. CoreGraphics PDF drawing outside this
  package, in the same process, is not covered by the lock.
- **Upgrading from 0.11.0**, `fittedDrawing()` reads a closed stroke of chords on a coarse grid
  whole (above), where it has at least `minimumLineSegments` chords and no fewer than eight: at
  the default of 7 and at 8 alike, and at a larger value only the strokes of that many chords.
  What changes: such a stroke that is one circle is one `CIRCLE` with `decidedBy ==
  .test`, where 0.11.0 gave one to three `ARC`s of its pieces, an arc of some 340 degrees with a
  chord or two left over, or nothing but its chords. On the paired corpus that is 64 circles
  on three sheets of Acrobat PDFWriter's, in place of 69 arcs; the other 323 sheets read the
  same, row for row. 11 more circles on those three sheets, which 0.11.0 already read whole,
  have another radius and `radiusSigma`: the rule takes them before the search does and counts
  the vertex that closes the stroke once, where the search counts it twice (radii 0.05 to 1.4
  micrometres apart, on circles of 0.48 to 0.64 mm). So "the read with 8" that the documentation of `minimumLineSegments`
  speaks of is no longer what 0.11.0 gave with 8. `PDF.ArcFitting(chainCircles: false)` turns
  the rule off, with everything else the calibrated test finds.
- **Upgrading from 0.12.1**, `fittedDrawing()` joins two arcs of chords on a coarse grid that
  meet on one circle in two strokes where at least one of them took in a chord at an end
  (`gridAbsorbEndChords`), as it joins any other two: a circle a driver drew as two half circles
  of chords is one `CIRCLE` with both strokes in `sources`, where 0.12.1 gave two `ARC`s. On
  the paired corpus that is 23 circles in place of 46 arcs on 16 sheets of Acrobat PDFWriter's
  (each paired with a circle of the reference), and on one of those sheets one arc of 180
  degrees in place of two of 89, a half circle that the reference draws as two arcs laid end to
  end; the other 310 sheets read the same, row for row. One writer and one family of sheets.
  What holds beyond those sheets: the join asks first what 0.12.1 asked (the step ratio of
  all the chords against their limit) and only where that fails asks it of the chords the
  arcs did not take in at an end, so a run of chords that 0.12.1 fitted as one joined arc or
  circle is still fitted as one, and the change can only let through a run it refused. Arcs
  that took no chord in, arcs with curves, and a read with `gridAbsorbEndChords = false` or
  `gridLineTolerance = 0` are joined exactly as before. No option is new. An arc or circle
  joined this way can in turn be what a short run of chords is joined to
  (`minimumLineSegments` under 8), which was not seen on the corpus.
- **Upgrading from 0.13.0**, the closed stroke above is taken for a circle on another question:
  whether each vertex is within half a grid step, in x and in y, of its place on a circle stepped
  round by one angle (issue 94). 0.12.0 to 0.13.0 asked three chi squares of it, and then the
  test's own, which take the errors of rounding as independent. What changes: a true circle
  centred on a point of the grid, or half a step from one, which they refused up to 4 times in
  10 and read as arcs of its pieces or as chords, is one `CIRCLE`, and so is a circle stepped by
  an angle that does not divide the turn, whose last chord is shorter than the others. On the
  paired corpus one entity differs: an `ARC` of 358.7 degrees on `h15a.pdf`, which the reference
  does not have, is a `CIRCLE` of all its 557 chords. The 75 circles 0.13.0 read from closed
  strokes are the same, row for row.
- **Also from 0.13.0**, a run of chords that the test's own search finds going all the way round
  is asked the same (issue 89), where its circle has 1.41 grid steps or more of circumference to
  a chord. A closed oval, or a square or hexagon with rounded corners, that is within the
  rounding of a circle and has no chord over 24 degrees is then no longer a `CIRCLE`: it stays
  its chords, or the arcs the read finds of its pieces. So does a circle in such chords that was
  not cut in equal steps, where its radius is under ten grid steps (issue 105: hand-built,
  of 160 such circles of 5 to 9 steps 139 are still read where the steps are within 5 in 100
  of their mean, 76 within 10 and 16 within 20; no stroke of the paired sheets is one, and
  the rule stays as it is). An oval of 8 grid steps by
  7.6 in 25 chords was a circle at 33 placements of 40 and is one at 7, where its vertices are
  those of a circle. **The limit:** finer chords are not asked, because rounding can put two
  places of a finer cut on one vertex, and such shapes are read as before. The same oval in 40
  chords is a `CIRCLE` at 26 placements of 40 (28 in 0.13.0), and a square of half-side 8 with
  corners of 6 in 41 to 44 chords at 30 (30 in 0.13.0). No sheet of the paired corpus has a
  whole turn the search takes, so these figures are of hand-built strokes. The circles the
  tolerances find (ten grid steps of radius and more, `decidedBy == .gates`) are not asked, and
  are as they were.
- **Upgrading from 0.14.0**, `fittedDrawing()` reads a closed stroke of 7 to 14 chords on a
  coarse grid as one `CIRCLE` (issue 90) where it is a turn a driver cut: each vertex within
  half a grid step of its place on a circle stepped round by one angle, as for the longer
  strokes, and besides that chords of 1.5 to 3 grid steps on that circle (`gridMinimumChord`,
  `gridMaximumChord`) and a first vertex written twice, which is how the one driver measured
  begins every circle and ellipse it draws. Those strokes were `POLYLINE`s. On the 326 paired sheets that is 360 more
  circles on three sheets of one writer (Acrobat PDFWriter; 0.17 to 0.39 mm in radius), each
  of them a `CIRCLE` of the reference, and no other fit changes; with
  `minimumLineSegments = 8` it is 330, the strokes of seven chords left as they were. A
  caller that counts entities, or that reads small closed `POLYLINE`s for symbols, sees
  circles there. **The limit:** the two marks are what tells a circle from a polygon, since
  the vertices of a regular polygon are those of a circle stepped by one angle. The first
  vertex's mark was found by looking for what set the 360 circles apart from the 15 strokes
  of one symbol that pass every other question and are an arc in the reference, all from
  one application through one driver: the paired sheets are what it was read from, and do
  not test it. A polygon of 7 to 14 sides as a CAD draws it (first vertex written once)
  stays a `POLYLINE` at any size, and so does one of the size of a symbol however it starts
  (an octagon from 4.5 grid steps of circumradius, twelve sides from 6.5). With the first
  vertex written twice, an octagon of 2 to 3.9 grid steps, twelve sides of 2.9 to 5.8, or a
  rounded square of 2.5 to 4 steps of half-side is read as a circle; the largest such shape
  is fourteen sides of 6.7 steps, 13.5 grid steps across (1.14 mm at 300 to the inch). The
  mark does not tell an ellipse from a circle either: the driver's ellipses begin twice as
  well (6 on the paired sheets, all of 15 chords or more, which the cut refuses), and a
  hand-built oval of 3.0 by 2.6 grid steps that begins so is a `CIRCLE` at 33 placements of
  40, one of 4.5 by 4.0 at 22. A polygon of 15 sides or more is outside this rule: it is
  asked without the marks, as in 0.14.0, and a regular one of 16 or 20 sides is a `CIRCLE`
  at every placement and size tried, 4 to 40 grid steps (issue 108; since changed, see
  "Upgrading from 0.17.1" below). `chainCircles = false`
  turns the rule off with the rest of the test.
- **Upgrading from 0.16.0**, `fittedDrawing()` asks a closed stroke of curves whole (above),
  where the tolerances made arcs of its pieces (issue 98). What changes: such a stroke that is
  within the tolerance, or 3.5 times the noise of the file's coordinates where that is more, of
  one circle, goes once round it, and (where the noise is what allows the more) has its
  second to sixth harmonics under a limit, is one `CIRCLE` with
  `decidedBy == .test`. 0.16.0 gave either two `ARC`s of two circles, which lay over one
  another or met by where the writer started the stroke, or one `ARC` of 355 to 360 degrees
  from all but one of the curves, with the curve left over a spline of its own. The entities
  of such a sheet are fewer and their identities change: the circle has an identity of its
  own, where each arc and the spline had one, so a caller that keeps identities across
  versions finds those gone. The circle is fitted to the whole stroke and can be further from
  it than `tolerance`, as any fit with `decidedBy == .test` can. On the paired corpus that is
  422 circles in place of 828 arcs on 13 sheets of Acrobat Distiller's, each on a circle of
  the reference; the other 313 sheets read the same, row for row. 406 of the 422 are one
  symbol on three sheets (384 on `es06.pdf`, 21 on `en01.pdf`, 1 on `el06.pdf`: a circle of
  4 grid steps in radius in six curves), and for 214 of those 0.16.0 gave the two halves the
  reference draws the circle as (165 and 181 or 195 degrees), which are now the one circle.
  The radius of these 406 is 0.0848 mm: 9.6 per cent under the reference's 0.0939 on
  `es06.pdf` and 0.0937 on `en01.pdf`, and 13.1 per cent over its 0.0750 on `el06.pdf`, as the
  arcs they replace were out, since the writer's rounding left one shape of 4 grid steps for
  all three (issue 118). The other 16, on eleven sheets, were the one `ARC` of 355 to 360
  degrees, where the stroke starts on the curve of a step or two that the driver puts between
  the two halves. **When the harmonics are asked:** where 3.5 noises are at least the
  tolerance in force, the larger of `tolerance` and `relativeTolerance` times the radius. At
  the defaults that is a grid of 0.0099 mm or coarser and a circle of up to 2,526 grid steps
  in radius (53.5 mm on Distiller's grid of 0.0212 mm). On a file of finer numbers, for a
  larger circle, or with a `tolerance` of 0.0215 mm or more on that grid, the tolerance
  alone decides, as it does for any run of arc recovery, and a rounded square that is within
  the tolerance of a circle all the way round is a `CIRCLE`. **The level of the harmonics is
  nominal:** the limit, 23.21, is the 1 per cent point of chi square with ten degrees of
  freedom, which the statistic does not follow, and it errs towards refusing. Of true
  circles rounded to a grid it refuses none in 4 curves, 6 per cent in 6, 22 in 8, 47 in 12,
  56 in 16 and 66 in 32; a circle it refuses stays the arcs and splines 0.16.0 gave, and no
  circle 0.16.0 read is lost. **The limit:** on a grid, a closed stroke of curves whose
  harmonics are no larger than a rounded circle's is read as a `CIRCLE`. Of hand-built
  shapes of half-width a at 40 placements on a grid of 0.085 mm: under 3 grid steps nearly
  every rounded shape is one (a square with corners rounded to 0.6 a or more at 39 or 40 of
  40, a triangle with corners of 0.8 a at 22 to 32, an obround a quarter longer than it is
  wide at 25 or 26, a hexagon at 9 to 21; those taken are up to 0.7 of a step from their
  circle), and only a square or a triangle with corners of 0.3 a is never one. From 3
  steps: a square with corners of 0.8 a is a `CIRCLE` at 40, 34 and 33 placements where a
  is 3, 4 and 5 steps and at none from 6; one with corners of 0.6 a at 14 where it is 3
  steps and at none from 4 (a square of ten steps with corners of three is refused at all
  40); a hexagon with corners of 0.8 a at 12 to 34 at every size up to the largest tried,
  12 steps, one with corners of 0.3 a at 8 where it is 3 steps and at none from 4; an
  obround a tenth longer than it is wide at 15 to 34 up to 6 steps and at none from 8, and
  one a quarter longer at none; a triangle at 6 where it is 3 steps. One read that was
  right is now wrong: an obround of 4 grid steps by 5 on that grid was two arcs of 199
  degrees in 0.16.0 and is a `CIRCLE` of 0.188 mm. In all, of 960 such strokes of each
  shape on the 0.085 mm grid (sizes of 1.5 to 12 steps), 0.16.0 read 1 square, no hexagon,
  no triangle and 25 obrounds as circles, and this version reads 280, 285, 65 and 237; of
  the 720 of 3 steps or more, 0, 0, 0 and 14 before and 121, 201, 6 and 102 now. On
  Distiller's grid of 0.021 mm nothing under 3 steps is read as a circle (a circle of that
  size is under `minimumRadius`), and of the 720 from 3 steps 0.16.0 read 50 squares, 5
  hexagons, no triangle and 170 obrounds as circles by the test of chains and the
  tolerances, and this version reads 158, 182, 6 and 170. A caller that must tell a rounded
  square or hexagon of a few grid steps from a circle cannot do it from a circle with
  `decidedBy == .test` (`fit.gridStep` is the step, `fit.maxResidual` how far the stroke is
  from the circle). **One option is new:** `PDF.ArcFitting(closedCurveCircles: false)` turns
  this rule off and nothing else, which gives the read of 0.16.0 (on the paired corpus, row
  for row); `chainCircles: false` turns it off too, with everything else the calibrated
  test finds. `pdfprobe arcs` and `arc-pairs` take `--no-closed-curve-circles`. `drawing()`
  is unchanged.
- **Upgrading from 0.17.1**, a regular polygon of many sides is no longer a `CIRCLE` on a
  printer driver's grid (issue 108). The vertices of a regular polygon are those of a circle
  cut in equal steps, so a closed stroke of 15 chords or more was a circle at any size, and
  so was a run of 16 or more that the test's search found going all the way round. What
  tells them is the length of the chords: a driver cuts a circle of any size into chords of
  about two grid steps (1.64 to 2.24 over the 510 closed strokes the rule reads on the
  paired sheets, 7 to 557 chords, one application through one driver), and the sides of a
  polygon grow with it. So a whole turn of chords on a coarse grid whose chord, on its
  circle, is over `gridMaximumChord` grid steps (3) is a polygon: a closed stroke is one
  `POLYLINE` with no fit, a turn that a stroke reaches by a lead stays the chords of that
  stroke, and the search, the short runs and the splines of chords make nothing of its
  sides. A whole circle that the tolerances made of such chords on a coarse grid is given up
  too. Hand-built polygons of 15, 16, 20,
  24 and 32 sides in sides of over 3 steps, at 40 placements and up to 60 grid steps of
  circumradius: 1,400 of 1,400 were a `CIRCLE` on the 0.085 mm grid and all are a
  `POLYLINE` now, with the first vertex written once or twice. On the paired corpus the
  read is the same, row for row. The limits. A polygon in sides of 3 grid steps or fewer
  is within 0.16 of a step of the circle through its corners and is still read as that
  circle: 16 sides up to 7.7 grid steps of circumradius, 20 up to 9.6, 24 up to 11.5, 32
  up to 15.3. And a true circle that a writer cut into equal chords of over 3 grid steps
  has the vertices of its polygon and is now a `POLYLINE`; one in shorter chords is a
  `CIRCLE` as before, however its stroke starts. Where the tolerances took an arc of a
  few sides of a polygon whose stroke does not close, the search does not see the turn
  whole and the arc stays (hand-built with a lead, 20 of 1,040, as before this change);
  a closed stroke one arc of which is joined with another subpath is left as it was read;
  and the rule is of the coarse grids only: a polygon of 16 sides or more written at full
  precision is a `CIRCLE` by the tolerances at any size (issue 130).
  `PDF.ArcFitting(gridMaximumChord:
  .infinity)` (`--grid-max-chord` in `pdfprobe`) reads such a turn as a circle again, and
  also lifts the bound where the tolerances ask it. No option is new, and `drawing()` is
  unchanged.
- **Upgrading from 0.18.1**, a whole circle that Acrobat PDFWriter drew from curves is a
  `CIRCLE` and no longer an `ARC` just short of the turn (issue 138). The driver writes the
  `m` of a stroke as a whole number of device units (0.24 point at 300 to the inch, 0.12 at
  600) and draws a circle as four curves that end on a half unit, so the stroke ends half a
  unit from where it starts: 0.042 or 0.021 mm, which the closing test (359 degrees, and
  ends within 0.02 mm) read as an arc of 341.3 to 359.7 degrees. Now the gap is judged by
  the grid the page shows. The grid is the greatest step that every pen position of the
  page's strokes (each `m` and the end of each `l`) is a whole number of, and a page has
  one where it has at least 32 such positions and that step is 0.01 point to 0.09 mm. All
  of them must lie on it: one stray position leaves no grid, or a finer one (half the step
  where it is half a step off), and the page is then read as before (a grid whose offset
  the file's three decimals split in two is found after 0.21.0; "Upgrading from 0.21.0"
  below). On a page with a grid
  an arc that is the whole of its subpath, every segment a curve, is a circle where its
  ends are within 0.51 of a step of each other (as a distance) and the sweep it lacks is
  no more than 1.1 times what that gap subtends on its circle, nor than 20 degrees (the
  driver's smallest such circle, in a box of three units, lacks 18.7). **What changes for a caller**:
  on such a PDF the entity is a `CIRCLE` where it was an `ARC`, `fittedDrawing().fits`
  has `shape == .circle` there, and the counts of the two kinds move by as many. The
  centre and radius are the ones the arc had (the fit over all the points of the stroke),
  and so are the identity (`p1:op67:0:FITTED`), `decidedBy` (`.gates`), the layer, the
  line type and the residuals; no entity is added or removed, and no other entity changes.
  In OCCTSwiftIO such a circle becomes a closed edge where it was an open one. On the 326
  paired sheets 18,394 arcs on 82 sheets become circles, all from that one driver (17,649
  at 600 to the inch and 745 at 300): the circles go from 56,207 to 74,601 and the arcs
  from 205,446 to 187,052, and of the 17,575 that are paired with the reference, 17,573
  are on a reference `CIRCLE`. No other fit changes, the pairing is the same row for row,
  and the synthetic pairs read the same. Sheets from the other writers are untouched: on
  their pages with a grid no whole turn ends within a step of its start (Distiller's rings
  are open by 5.8 units or more), and a page that shows no grid is read as before, though
  whole turns there end as near as 0.021 mm to their start (one on `el39.pdf` is issue
  144). **The limits.** A real ring whose opening is half a device unit or less, and 20
  degrees or less, cannot be told from the driver's circle and is read as a circle; an
  opening of one unit or more stays an `ARC` (hand-built at 0.5 to 5 units, radii of 1.5
  to 200 units, 40 placements each). A small rounded shape whose stroke the tolerances
  read as one arc is a circle by this rule where its ends are so placed: hand-built with
  the driver's start, only at sizes where the same shape closing on itself is a circle
  already (0.17.0), and with the start moved to the nearest grid point also 2 of 40
  squares with corners of 0.3 of the half width, 0.085 mm across on a grid of 0.06 point,
  where the closed stroke is no circle.
  One stray pen position off the page's grid turns the rule off for that page (none of
  the corpus's pages has one). The rule
  asks that the stroke is the subpath, so a circle drawn with something else in its
  subpath, or one of whose curves the reader gave to another fit, is left as it was. It
  does not read the circle of one device unit (issue 139), which is an arc of two curves
  and a spline; the next note does. This is one driver and one family of sheets. **One
  option is new:** `PDF.ArcFitting(gridGapCircles: false)` turns the rule off and nothing
  else, which gives the read of 0.18.1. `drawing()` is unchanged.
- **Upgrading from 0.19.0**, the same driver's smallest circle, in a box of one device
  unit, is a `CIRCLE` too (issue 139). On a circle of half a unit in radius the rounded `m`
  is a whole radius off the circle, so the stroke as written is no arc within the
  tolerances: at 300 to the inch 0.19.0 read an `ARC` of two of its four curves (107.8
  degrees at 0.056 mm) and a `SPLINE` of the rest, and at 600 to the inch one `SPLINE` and
  no fit. Now, on a page that shows a grid, a stroked subpath of four curves and nothing
  else whose start is off the end of its last curve by no more than 0.51 of a step is read
  with the start put where that curve ends. It is one circle where the four curves then go
  once round and close, every point within the tolerance and within a fifth of a per cent
  of the radius, and the circle's box is a whole number of steps across (to 0.02 of a
  step), one at least. **What changes for a caller**: on such a PDF there is one `CIRCLE`
  where there was an `ARC` and a `SPLINE`, or a `SPLINE` alone, so the splines fall by as
  many and, at 600 to the inch, `fittedDrawing().fits` gains a fit. The circle has the
  identity `p1:op<n>:0:FITTED`, `decidedBy == .gates`, `segments == 4`, and the centre of
  the box to 0.0001 mm. **Its radius is half a step of the grid, 0.042 mm at 300 to the
  inch and 0.021 at 600, which is under `minimumRadius` (0.05 mm by default)**: for this
  one rule the least radius is half a step of the grid the page shows, and
  `minimumRadius` is not asked while it is at its default or under it, so a caller that
  relied on no fit being smaller than the default must now allow for these on a page with
  a grid. A caller who has raised `minimumRadius` over its default keeps what was asked:
  the option is then asked of this circle as of every other fit, and a stroke whose circle
  is under it is left as it was read. **Piece numbers**: at 300 to the inch two pieces of
  the stroke, the arc `p1:op<n>:0:FITTED` and the spline `p1:op<n>:1:FITTED`, become one,
  so where the same painted path has more subpaths after it their pieces are numbered one
  lower than before (`p1:op<n>:2` becomes `p1:op<n>:1`). A path of one subpath, which is
  the driver's usual stroke, has nothing after it and no other identity moves. That is the file's circle; the
  drawing's is half a unit to a unit and a half larger, by the driver's truncation. In
  OCCTSwiftIO each becomes a closed edge. On the 326 paired sheets 6,204 strokes on 41
  sheets become circles, all from Acrobat PDFWriter 3.0J: 1,907 at 300 to the inch (1,831
  of them on a reference `CIRCLE` as the arc was, 76 on the one sheet whose reference
  covers a third of it) and 4,297 at 600 to the inch, every one on a reference `CIRCLE` that
  had no fit. The fits go from 261,653 to 265,950, the circles from 74,601 to 80,805, the
  arcs from 187,052 to 185,145, and the reference circles and arcs with no fit from
  116,821 to 112,527; no fit is gone and no other fit changes, and the synthetic pairs
  read the same. `minimumRadius` itself is unchanged: lowering it reads none of these as
  a circle (they become two arcs) and re-cuts small arcs on every other sheet. **The
  limits.** A real stroke of four quarter curves round a circle of whole grid steps whose
  `m` stands up to half a step off its end is read as that circle; small ovals, squares
  with rounded sides or corners, hexagons, obrounds and C shapes hand-built at 40
  placements read the same as before. A circle of one unit with anything else in its
  subpath, or in more or fewer than four curves, is left as it was; so are four curves in
  a box of no whole number of steps (the grid does not say their start was rounded), a
  stroke of which an arc is joined with a neighbour's, and every stroke on a page that
  shows no grid. One driver and one family of sheets. **No option is
  new**: `PDF.ArcFitting(gridGapCircles: false)` turns this off with the rule of 0.19.0 and
  gives the read of 0.18.1. `drawing()` is unchanged.
- **Upgrading from 0.21.0** (or from 0.20.0, whose read is the same), the grid of a page
  is found on Acrobat Distiller's sheets too (issue 147), and nothing changed by it in any
  drawing measured. The two rules above read the page's grid as the greatest step that every pen position is a whole number of, in
  thousandths of a point. Distiller lays its pages out on steps of 0.06 point (1200 to the
  inch) with the grid half a thousandth of a point off along y, so a file that keeps three
  decimals has two remainders there, a thousandth apart (185.211 and 184.970), and the
  common step of the two axes fell to a thousandth: no grid was found on 121 of its 173
  paired sheets. Now, where the two axes together show no grid, the step is that of one
  axis alone where every coordinate along the other has one of two remainders of it that
  are a thousandth apart. Nothing else is allowed for: the rounding along both axes, a
  third remainder, or two that are further apart leave the page without a grid as before.
  On the 326 paired sheets the grid is found on all 173 of Distiller's (52 before) and on
  the same 116 of PDFWriter's at the same steps; no sheet of the other writers gains one,
  no synthetic pair does (364 pages written at full precision), the three later pages of
  `dt71.pdf`, a Distiller file whose first page is one of the 121, do, and of 1,594 pages
  of unpaired files one does, a Distiller sheet of the same family: 125 pages in all. **No
  entity, fit or identity changes on the 2,426 pages measured**: on the sheets that gain a grid no stroke of curves alone ends
  nearer than 0.98 of a step to its start, and the two rules reach 0.51. A lens of two
  arcs on `el39.pdf` that ends one step from its start, and an open arc of 318.5 degrees
  on `el23.pdf` that ends two steps from it, stay `ARC`s. What it changes is what a later
  rule can ask of those pages, and what the spike's scoring reports: `PDF.Page.deviceStep`
  is no longer 0 on those sheets, so `arc-pairs` has a step on 289 of the 326 paired sheets
  where it had one on 168 and reads a layout on 114 where it read one on 85, with no fit
  paired otherwise and no flag of doubt moved. **This is not behind an option.** The grid
  is what the two older rules ask, so on a page that was not measured, one that gains a
  grid and has a stroke of curves that ends within 0.51 of a step of its start, or four
  curves with a rounded start, those rules now read a `CIRCLE` where 0.21.0 read an `ARC`
  or a spline. A caller who wants the older read of such strokes has
  `PDF.ArcFitting(gridGapCircles: false)`, which turns both off on every page.
  `drawing()` is unchanged.
- **Upgrading from 0.21.0**, also: a circle that Acrobat Distiller drew as two half strokes
  is a `CIRCLE` and no longer an `ARC` one device step short of the turn (issue 148). The
  two strokes meet exactly, so the file has a closed loop, and one of them starts and ends
  with a `c` operator one step of the grid long (0.06 point) whose control points lie on
  its ends: a piece of the circle too short for the grid to bend. The reader joined the
  two strokes into one arc that took in one of the two pieces and not the other, so it
  swept 357.8 to 359.1 degrees with its ends 0.021 mm apart, and the closing test (359
  degrees, and ends within 0.02 mm) read an `ARC`, with the piece left over as a `SPLINE`
  0.021 mm long. Now, on a page that shows a grid, an arc of curves is a circle where the
  subpaths it is in end on each other exactly (one closed loop in the file), one segment
  of them and only one is not the arc's, that segment is a curve no other fit took, no
  longer than a step of the grid, with its control points on the line of its chord and no
  further than a step past its ends, it runs from one end of the arc to the other, and the
  arc is short of the turn by no more than 20 degrees. A notch or a spur of several such
  pieces between the ends is more than one segment and is left as read.
  **What changes for a caller**: on such a PDF there is one `CIRCLE` where there were an
  `ARC` and a `SPLINE`, so `fittedDrawing().fits` has `shape == .circle` and one more in
  `segments` there, `curvesReplaced` is one more and the splines one fewer for each. **Piece
  numbers**: the spline is gone, so the pieces after it in its painted path are numbered
  one lower than before, and the circle is one of them where the piece comes before the
  arc in that path (`p1:op<n>:1:FITTED` becomes `p1:op<n>:0:FITTED`). The centre, the
  radius, the residuals and `decidedBy` of the fit are the arc's.
  In OCCTSwiftIO the circle is a closed edge where there was an open one with a gap. On
  the 326 paired sheets 19 fits on 7 of Distiller's sheets change (`ec39` 6, `ec41` 4,
  `ec42` 4, `ec08` 2, `ec02`, `en48` and `es08` 1 each; radii of 0.55 to 1.33 mm): the
  circles go from 80,805 to 80,824 and the arcs from 185,145 to 185,126. All 19 were read
  by coordinates: at each the reference has two `ARC`s of 180 degrees about one centre, a
  whole circle in two halves, with a radius within 1.5 per cent of the fit's, and no other
  fit is that circle. No other fit changes, the pairing is the same but for which of the
  two halves a circle is listed with, and the synthetic pairs read the same. **The
  limits.** A flat is a straight segment: an arc with a flat drawn by `l`, of any length,
  is not touched by this rule (hand-built at flats of 1, 2 and 5 steps and radii of 0.3 to
  5 mm, as a second stroke, in a keyed hole, and inside the arc's stroke: the same read
  with the rule on and off in every cell). What the rule lets through is a real flat of
  one step of the page's grid, 0.021, 0.042 or 0.085 mm on the three grids the sheets
  have (0.06, 0.12 and 0.24 point), drawn as a `c` curve between the arc's two ends: it is
  read as part of the circle. The 20 degrees keep the rule to circles of 2.9 steps in
  radius or more (0.061, 0.122 and 0.244 mm), and there such a flat is 0.044 of a step
  from the circle at its middle: 0.0009, 0.0019 and 0.0037 mm, and less at every larger
  radius. A piece of two steps or more stays an arc and a spline. The rule does not say
  what the reader made of a flat before: a flat drawn by `l` inside the arc's own stroke,
  short enough to lie within the tolerance of the circle (5 steps at a radius of 0.3 mm,
  10 at 0.55 to 2 mm, 30 at 5 mm), was a `CIRCLE` in 0.20.0 already and still is (issue
  153). A page that shows no grid is read as before, and so is a loop that does not close
  in the file to the last decimal. One writer and one family of sheets. **One option is
  new**, and it is not an argument of the initialiser: `var options = PDF.ArcFitting();
  options.bridgedCircles = false` turns this rule off. That is the read of 0.21.0 on
  every page measured; the grid above is not behind it, so for the older read of the
  strokes the two grid rules ask, `gridGapCircles: false` is needed too. `drawing()` is
  unchanged.
- **Upgrading from 0.22.0**, a closed stroke of curves that is asked whole (the rule of
  0.17.0, above) must also be cut as a circle is cut (issue 125). That rule read small
  squares, hexagons and obrounds with rounded corners as a `CIRCLE` on hand-built pages,
  where the rounding of the file hides the difference in distance: of 1,760 squares of 0.1
  to 5 mm on a grid of 0.085 mm, 268; of 1,320 hexagons, 250; in numbers of five decimals,
  135 and 269, each within the tolerance of 0.01 mm and up to 18 per cent of its radius
  off. **None was found on a real sheet**; in OCCTSwiftIO such a circle would be a closed
  circular edge where the drawing has a rounded square. What the file does show is how the
  stroke was cut. A writer cuts a circle into curves of one sweep, and the one driver
  measured puts a piece of one device step where each of its two halves ends; a polygon
  with rounded corners has a side between every two corners. So now the stroke may have
  two *hooks* at most (a curve whose chord is no more than 1.5 steps of the file's
  rounding, or three times `tolerance` where that is more, and under a third of the
  stroke's longest chord; one curve of no length is not counted), its other curves must
  each sweep the same angle about the centre (to within twice the bound on a point over
  the radius), and where the tolerance decides and not the noise the stroke must be within
  a fifth of a per cent of the radius of its circle, with 3.5 noises and half its longest
  hook more. **What changes for a caller**: a stroke that is refused is read as 0.16.0
  read it and as `closedCurveCircles: false` reads it, an `ARC` for each run the tolerances
  took and a `SPLINE` for each stretch between (a hexagon in exact numbers: three of each),
  with the identities `p1:op<n>:<piece>:FITTED`. The pieces end within about 0.02 mm of one
  another on a fine grid and not exactly, as every stroke read as arcs and splines does.
  On the 326 paired sheets nothing changes: all 422 circles of the rule (13 sheets, one
  driver) are four curves of 70 to 92 degrees and two hooks and are circles still, the
  table of `arc-pairs` is the same row for row, and `digest` and the synthetic pairs read
  the same. On the hand-built shapes the squares read by the rule go from 268 to 210 on
  the 0.085 mm grid, the hexagons from 250 to 95, the pentagons from 233 to 104, the
  octagons from 379 to 131, and from 135, 269, 200 and 255 to 0, 0, 0 and 71 in exact
  numbers; no shape is read as a circle that was not. **The limits.** A shape with no
  sides a few steps across (an ellipse of axis ratio up to 1.25, four curves with long
  handles, a lens of two arcs, an obround a tenth longer than wide) has the stored points a
  circle's could have and is a `CIRCLE` still. **So is a polygon with rounded corners
  while it is small, and not only under three steps:** its sides are then curves of the
  cut that are over a third of the longest chord, so no hooks, and their sweep differs
  from the corners' by less than the rounding of two ends allows (on a hexagon with
  corners of 0.6 of its half-width at 3 steps, 19 degrees against 42, where 38 either
  side of the mean are allowed). Hand-built at 40 placements, any stage of the reader,
  the largest half-width at which any placement is a `CIRCLE`, on grids of 0.085, 0.042
  and 0.021 mm: a square with corners of 0.8 of its half-width 0.42, 0.2 and 0.2 mm (5,
  4.7 and 9.4 steps; none from 0.5 mm on any grid), a hexagon 0.75, 0.3 and 0.3 mm (8.9,
  7.1 and 14.2 steps; none from 1 mm), a pentagon 0.3, 0.2 and 0.3 mm (none from 0.5 mm),
  a triangle 0.2, 0.1 and 0.075 mm (none from 0.3 mm), an octagon 2.5, 1.0 and 0.75 mm
  (2.5 mm, 29.5 steps, is the largest tried, at 1 of 40; none from 1.5 mm on the finer
  two), an obround a tenth longer than wide 0.75, 0.3 and 0.2 mm (none from 1 mm). In the
  band a caller might take for safe, on the 0.085 mm grid and in the table of the issue
  (whose shapes are not turned): a hexagon with corners of 0.6 is a `CIRCLE` at 31, 22, 8
  and 9 of 40 at 3, 4, 5 and 6 steps and at none at 8 and 12; one with corners of 0.8 at
  14, 7, 6 and 9 and at none at 8 and 12; a square with corners of 0.8 at 13, 25 and 13 at
  3, 4 and 5 steps and at none from 6. Each such circle is within
  half a step of the outline at nine in ten and 1.2 steps at most. Every question of size
  or distance that refuses these refuses the 406 confirmed circles of four steps too, and
  a tighter bound on the sweeps does not reach them (the experiment page has the two that
  were measured), so they stay as read. The
  circles the tolerances alone read (a rounded square within 0.01 mm of a circle all the
  way round, in another stage) are not touched. **What it costs:** a true circle whose
  curves round to chords of nothing, one step and two stays the arcs it was in 0.16.0.
  Hand-built on the 0.085 mm grid, that is 32 of 3,600 circles of 2 to 300 steps of
  radius, all in 16 or 32 curves at 2 to 5 steps (none in 4 to 12 curves from 2 steps),
  and 34 of 1,164 circles of 0.05 to 2.5 mm, all in 8 or 12 curves at a radius of 1.2
  steps or less (0.05 to 0.1 mm); none on the 0.021 mm grid. A true circle that a writer
  cut into curves of unequal sweep (120, 120, 60 and 60 degrees, say) is refused too,
  where the difference is more than two ends moved by the bound add to a sweep; it
  matters only where the tolerances had already cut the stroke into arcs, and it then
  stays those arcs. None was found on the sheets and none was hand-built. **One
  option is new:** `closedCurvePieces` (on by default), a property of `PDF.ArcFitting`
  that is not a parameter of its initialiser: `var options = PDF.ArcFitting();
  options.closedCurvePieces = false` gives the read of 0.22.0. `pdfprobe` has no flag for
  it. `drawing()` is unchanged.
- **Upgrading from 0.24.0** (or from 0.23.0, whose `fittedDrawing()` is the same), one more
  read of a small polygon with rounded corners as a `CIRCLE` is mostly gone. It was measured
  on hand-built pages and **was not found on a real sheet**; on every PDF read here (the 326
  pairs among them) nothing changes. The loop that `bridgedCircles` closes is now asked how
  it is cut, as a closed stroke of curves is (issue 164): the one curve of a step must be a
  hook, under a third of the loop's longest chord, with two hooks at most and the other
  curves of one sweep. Of 7,040 hand-built polygons on a grid of 0.021 mm, 18 were a
  `CIRCLE` by that rule and 2 are now; of 720 hexagons on the same grid, 10 and none.
  **What changes for a caller**: a refused loop is read as with `bridgedCircles: false`.
  **What it costs:** 9 of 47,970 hand-built circles read, all in 14 to 32 curves and 3 to 6
  steps in radius (0.063 to 0.127 mm), none in 12 curves or fewer; the two half strokes of
  the driver are kept in all 1,680 hand-built loops that were circles, and on the sheets all
  19. No new option: `closedCurvePieces = false` turns the question off with the rest of
  its rule.

## Line types

`drawing()` and `fittedDrawing()` fill `DXF.Drawing.entityLineTypes` (one name for each entity,
index for index with `entities`) and `DXF.Drawing.lineTypes` (a record for each name in use), the
way a DXF, DWG or JWW read into the same model has them, so SwiftDXF's
`effectiveLineType(ofEntityAt:)`, `lineType(named:)` and `LineType.isContinuous` work on a PDF's
drawing.

- A stroke with no dash pattern is `Continuous` (`PDF.continuousLineType`). So is a dash array
  that draws no gap.
- A dashed stroke is named from its pattern and nothing else: `PDF_` and the lengths of one
  period, drawn then skipped, in whole micrometres on the paper. `PDF_3000_2000` draws 3 mm and
  skips 2 mm; `PDF_8000_2000_2000_2000` is a chain (centre) line. The same pattern has the same
  name on every page and in every read (`PDF.lineTypeName(ofDash:)` gives it for a fit's `dash`).
- The record's `pattern` is in millimetres on the paper, a dash positive and a gap negative as in
  a DXF's `LTYPE`, each a whole number of micrometres: it is the pattern the name is made of
  (`PDF.lineTypePattern(ofDash:)`), so name and record depend on the pattern alone. There is no
  line type scale to apply: the pattern is at the size it has on the sheet, as the geometry is.
- The lengths are rounded to a micrometre first (a half goes up, and a length within a millionth
  of a micrometre of a half counts as one, so float noise does not pick the name), and everything
  else is done on the rounded lengths: a gap of nothing joins the dashes either side (`[3 0 2 1]` is `5 1`), the period is the
  shortest one they repeat in, and it is read from its longest dash. So two arrays that are one
  pattern to the micrometre have one name. A pattern with no gap left, or with every length under
  half a micrometre, is `Continuous`. The dash phase (where in the pattern a stroke starts) is
  not read and is in no name: a DXF's line type has none either.
- A dash of no length is kept as a dot (`0` in the record, as a DXF has it). Whether it shows
  depends on the line cap, which is not read.
- A period of more than 12 dashes and gaps, more than a DXF `LTYPE` record takes, is named
  `PDF_H` and sixteen hexadecimal digits (a hash of its rounded lengths); its record has them all.
- The name is on the entity itself, never `BYLAYER`. A text has `nil`, and resolves to
  `Continuous` through its layer.
- `PDF.ArcFit.dash`, `PDF.EllipseFit.dash` and `PDF.CurveChain.dash` give the pattern of a
  recovered entity directly. No recovered entity is made of strokes of two patterns.

Not read: a dash set through an `/ExtGState` dictionary (`gs`), which no file of the corpus
does, and a page's `/UserUnit` (a unit is taken as 1/72 inch); no file of the corpus sets one.

### Dashed lines drawn as strokes

Some writers, the Acrobat printer drivers most of all, write no dash array: each dash of a hidden
or centre line is a short solid stroke of its own, so by default it reads as many short
`Continuous` lines, and each dash of a hidden circle as a chord or a few. `fittedDrawing` can take
such a run for the one dashed line, circle, arc or ellipse it is:

```swift
let fitted = page.fittedDrawing(PDF.ArcFitting(dashedLines: .merged))
for line in fitted.dashedLines {      // one for each dashed line recovered
    print(line.lineType, line.strokes.count, line.length)   // "PDF_4200_1100_1100_1100", 5, 19.05
}
for arc in fitted.dashedArcs {        // one for each dashed circle or arc recovered
    print(arc.shape, arc.center, arc.radius, arc.sweepDeg, arc.lineType, arc.strokes.count)
}
for ellipse in fitted.dashedEllipses {    // one for each dashed ellipse recovered
    print(ellipse.center, ellipse.semiMajor, ellipse.semiMinor, ellipse.lineType)
}
for run in fitted.dashedStrokes {     // one for each run of dashes with a line type and no shape
    print(run.entities, run.reason, run.lineType, run.strokes.count)
}
```

- `.merged` puts ONE `LINE` in place of the strokes, from the first dash's start to the last
  dash's end, with the line type; its identity is the first stroke's with `:FITTED` added, and
  `PDF.DashedLine.strokes` lists the identities it replaced (`:FITTED` marks an entity the typed
  read put in place of what the file drew; a merged line's report is in `dashedLines`, not in
  `fits`). `.marked` keeps every stroke as its
  own entity and only writes the line type on it. `.off` is the default, and `drawing()` never
  recovers anything.
- Dashes round one circle become ONE `CIRCLE` where they go all the way round, or ONE `ARC` from
  the start of the first dash to the end of the last, in the same two modes, with a
  `PDF.DashedArc` in `dashedArcs` (centre, radius, angles, the largest residual, the standard
  error of the radius, the strokes and the pattern, its lengths measured along the circle). Such
  an arc is not in `fits`. No dash says which circle it is on, being a chord or a few, so the
  circle is fitted to every vertex of the run: the strokes are lines or open polylines that
  follow one another in the file in one style with equal gaps, as for a line, one circle passes
  within the tolerance of every vertex and of the middle of every chord, they go one way round
  it and no further than once, there are at least four dashes (`minimumArcDashes`; two strokes
  that meet end to start are one dash, as where a circle is drawn in halves), and the run bends
  enough to say what its circle is (under a quarter turn it rises more than three tolerances off its chord, its radius is three
  tolerances or more, and the standard error of the radius is at most 2 per cent of it,
  `maximumArcRadiusError`). `PDF.DashRecovery(mode: .merged, arcs: false)` recovers lines only.
- Dashes all the way round one ellipse become ONE `ELLIPSE`, in the same two modes, with a
  `PDF.DashedEllipse` in `dashedEllipses` (centre, major axis, semi-axes, the largest residual,
  how far the best circle is from the vertices, the strokes and the pattern). A dashed circle
  seen at an angle is drawn so, and a few of its dashes lie within the tolerance of one circle,
  so up to 0.8.0 they came out as circular arcs that are not in the drawing. The run is taken
  where one ellipse passes within the tolerance of every vertex and of the middle of every
  chord and no circle does, its minor axis is between a quarter and 0.97 of its major and
  three tolerances or more, there are at least six dashes (`minimumEllipseDashes`), each gap
  is within half as much again of the gap before, and the dashes show a line type measured
  round the circle the ellipse is a squashed copy of (`spacing` is `.parameter`: the dashes of
  a squashed circle shorten towards the ends of the major axis) or, failing that, along the
  strokes (`.length`). An arc of an ellipse is not taken. The arcs and lines that pieces of
  the same strokes make are not kept beside the ellipse: no stroke is in two reports. A stray
  stroke before the first dash or after the last (two at most) is left out, and an ellipse
  whose dashes come back to where they began ends there, so two drawn one after the other
  are two and a dashed line that starts beside the last dash is a line. An ellipse drawn
  after a dashed circle, or after the dashes of a line that turn a corner into it, is found
  as well; one drawn between the dashes of two lines of its style, the first running
  straight into its first dash, is not.
- A run that one circle fits within the tolerance is not taken for a circle or arc where an
  ellipse fits its vertices markedly better: the ellipse leaves no more than the page's noise,
  the circle leaves what `ellipseImprovement` asks of a solid curve by default (25), and there
  are ten vertices or more. Such a run is a piece of an ellipse, or dashes that carry on from
  one curve to the next. Its strokes are dashes all the same: in either mode they stay the
  entities they are and take the line type, and the run has a `PDF.DashedStrokes` in
  `dashedStrokes`: its `entities` (the strokes, in both modes) and their identities, the
  `reason` (`.ellipseFitsBetter`, the only one there is), the pattern and line type as a
  `DashedArc` has them, and the circle that was refused (`circleCenter`, `circleRadius`,
  `circleResidual`), which the dash lengths are measured along and which is not offered as
  the shape. No shape is claimed for it.
- Every entity whose line type the recovery wrote is in ONE report of `dashedLines`,
  `dashedArcs`, `dashedEllipses` or `dashedStrokes`. So a `PDF_` line type on an entity that
  is in none of the four is the one the file states with its dash operator.
  `PDF.DashRecovery(mode: .merged, ellipses: false)` turns both of these off.
- A run is taken only where the strokes are straight, solid, in one layer, colour and width and
  in one Form XObject or none, follow one another in the file along one line with nothing
  painted between them (no fill, image or text either), have equal gaps, at least three of
  them, and lengths that repeat as a line type's do (plain dashes, or long and short ones in an
  order that repeats; the two ends free to be cut short, so 5, 5 and 2 mm are a dashed line). The gap must be between 0.12 and 1.5 of the longest dash, and
  the dash ends inside the run must be free: a row of short lines whose ends meet other geometry
  (rungs between rails, a line broken where others cross it) stays lines.
- The line type is named as a dash array's is, `PDF.lineTypeName(ofDash:)`, from the measured
  period with each length to two significant figures, and has its record in `lineTypes`. A
  writer that scales the pattern to each line gives a name for each size; the number of lengths
  in the record's `pattern` still tells a plain dash (2) from a chain line (4) and a two-dot
  chain line (6).
- A stroke of no length (`m` and `l` to one point) that follows a run in the file, on its line
  or circle, is part of the run (`zeroLengthStrokes`, `true` by default). These writers draw
  one where a dashed entity ends, whether its pattern stops there in a dash or in a gap, and
  for a dash that the page's grid rounds to nothing. On the end of the last dash it is more of
  that dash; the run's gap ahead it is a dash of no length (a `0` in the pattern, a dot, as
  `PDF.lineTypeName(ofDash:)` names one in a dash array) and the run goes on; nearer than a
  gap ahead, or on the start of the first dash, it is where the line or arc ends, the run ends
  there, and a merged `LINE` or `ARC` reaches to it. `.merged` replaces it with the other
  strokes and `.marked` gives it the line type. It starts no run and a row of such strokes is
  not a line: a run needs two strokes that have length and three strokes of the pattern (so two
  dashes and a point their gap past them are a dashed line, and two dashes with a point on the
  end of the second, or nearer than their gap past it, are not), and a circle or arc four
  dashes that have length.
- Not recovered: a dashed line of one stroke, or of two with no point their gap past them, and
  a dashed
  circle or arc of fewer than four dashes, dashes along an arc of an ellipse or along a spline,
  a dashed ellipse of fewer than six dashes or whose minor axis is under three tolerances
  (0.14 mm on a Distiller page), a dash drawn as a curve
  and not as chords, dashes with something else painted between them in the file or in more
  than one Form XObject, and a dotted line whose every dot is a stroke of no length.
- `PDF.DashRecovery()` with no mode is `.off`: giving a bound alone turns nothing on.
- **Upgrading from 0.6.0**, a caller that already sets `.marked` or `.merged` gets the circles
  and arcs too, since `arcs` is `true` by default. Three things change for it. `.merged` now
  puts `CIRCLE` and `ARC` entities in the drawing, and `.marked` writes a line type on strokes
  that 0.6.0 left `Continuous`. A line that 0.6.0 recovered from three or four dashes of what
  is in fact an arc is no longer in `dashedLines`: its strokes are part of the arc, and take
  the arc's line type, which can be another name than the line gave them (615 lines of
  1,856 strokes on the paired corpus). And a dashed entity can now have its report in
  `dashedArcs` and not in `dashedLines`, so a reader that keeps only `[PDF.DashedLine]` sees
  dashed entities with no report: read `dashedArcs` as well. `PDF.DashRecovery(mode: .marked,
  arcs: false)` (or `.merged`) gives exactly what 0.6.0 gave. With the option off nothing
  changes.
- **Upgrading from 0.7.0**, a caller that sets `.marked` or `.merged` gets the strokes of no
  length too, since `zeroLengthStrokes` is `true` by default. Up to 0.7.0 such a stroke ended
  a run and stayed a `Continuous` `LINE` of no length beside it. What changes: with `.marked`
  those strokes carry the run's line type, and with `.merged` they are gone from the drawing
  with the other strokes (1,281 of the 4,314 on the paired corpus). A merged `LINE` or `ARC`
  can end later than it did, on the point. Some runs are new or longer, since a point can carry
  a run on or make its third stroke (314 strokes with length are dashed that were
  `Continuous`), and a line type's name can change where a dot joins the pattern (6
  strokes). `PDF.DashedLine.strokes` can be longer than `dashes`, as it already could for an
  arc: a point on the end of a dash, or one that ends the run, is a stroke and no dash. No
  stroke that 0.7.0 gave a line type loses it. `PDF.DashRecovery(mode: .marked,
  zeroLengthStrokes: false)` (or `.merged`) gives exactly what 0.7.0 gave. With the option off
  nothing changes.

- **Upgrading from 0.8.0**, a caller that sets `.marked` or `.merged` gets the ellipses too,
  since `ellipses` is `true` by default. What changes: `.merged` puts `ELLIPSE` entities in the
  drawing (56 on the paired corpus, from 837 strokes) and `.marked` writes a line type on their
  strokes, 517 of which were `Continuous`; the circles, arcs and lines that 0.8.0 made of
  pieces of those ellipses are gone from `dashedArcs` and `dashedLines` (44 circles and arcs
  and 23 lines), their strokes now part of the ellipse and carrying its line type, which is
  another name (320 strokes); and 11 more runs that 0.8.0 reported as a circle or arc are no longer in
  `dashedArcs`, an ellipse fitting them markedly better: with `.merged` their strokes are back
  in the drawing in place of the `CIRCLE` or `ARC`, each with the line type it had. A dashed
  entity can now have its report in `dashedEllipses` alone, or up to 0.10.1 none (those 11,
  which are in `dashedStrokes` since). No stroke that
  0.8.0 gave a line type loses it. `PDF.DashRecovery(mode: .marked, ellipses: false)` (or
  `.merged`) gives exactly what 0.8.0 gave. With the option off nothing changes.

- **Upgrading from 0.10.1**, nothing in the drawing changes: no entity, identity, count or
  line type, in either mode. `FittedDrawing.dashedStrokes` is new, and lists the runs that
  0.9.0 to 0.10.1 gave a line type and no report (11 on the paired corpus, of 74 strokes, on 8 sheets).
  A caller that
  took a `PDF_` name on an entity in no list for one the file states should read
  `dashedStrokes` as well as the other three; with it that rule has no exception.

It is off by default; the experiment page ("Dashed lines drawn as strokes") has what it gains
on the paired corpus and every case it takes that the reference draws solid.

## Traced drawings

A scan made into lines and curves by a tracer is a vector PDF, and is read as one, but its
coordinates are off by about a pixel where a CAD writer's are off by a rounding. The default
tolerances are set for the rounding: on a traced page they find no arc in chords and take the
wobble of traced Bezier curves for arcs. `PDF.ArcFitting.traced(pixel:)` gives options for such a
page, from the size of a pixel of the picture in millimetres on the paper:

```swift
let fitted = page.fittedDrawing(.traced(pixel: 25.4 / 125))   // a scan at 125 pixels to the inch
```

- A point may lie a pixel off its circle (`tolerance`, `lineTolerance`), and the noise of a
  coordinate is a pixel over the square root of 12 (`coordinateNoise`).
- An arc has a radius of at least five pixels (`minimumRadius`) and bows at least three and a half
  pixels from the chord between its ends (`minimumSagitta`, a limit of its own, 0 and off by
  default). A flatter bow is not told from a line at that noise. The limit holds for every arc,
  circle and ellipse of the typed read, whichever rule found it; the parts of one circle in
  different dash patterns are asked as the whole they make.
- The sweep floor is 15 degrees for chords and curves, a chord may subtend 60 degrees, three
  chords are enough, and their steps need not be alike: a tracer cuts a curve where it likes.
- The rules that read how a CAD writer or a printer driver rounds and cuts a circle are off. A
  whole turn of long chords on a coarse grid is not taken for a polygon (`gridMaximumChord` is
  `.infinity`): a tracer that writes whole pixels at 300 or 600 to the inch puts its points on
  such a grid, and with the default 3 most circles of such a trace were lost. `closedCurveCircles`,
  `gridGapCircles` and `bridgedCircles` are off too.
- The allowance for a writer's coordinate grid is off, and ellipses are not looked for (not
  measured on traced input). `dashedLines` is off, as by default, and was not measured on it either.

What it can not do. The radius of a traced arc is known to a few per cent at best, and
`PDF.ArcFit.radiusSigma` understates the error, since a tracer's errors along a line are not
independent. Two arcs that run into each other with one tangent, whose radii the picture's
pixels do not tell apart, come back as one arc of a radius between them. A long arc that bows
under three and a half pixels over its whole length is not found at all. Small round shapes that
pass the limits (the loop of a large letter) are arcs like any other: the reader does not know
text from geometry in a trace. A regular polygon of six sides or more, a hex head among them, can
come back as the circle through its corners, since the middle of a chord is not counted in a run
of chords and a chord may span 60 degrees: an octagon of 40 pixels in circumradius does, though
its sides lie 3 pixels inside that circle. With corners rounded as a PDF rounds them, a hexagon
may come back as a circle, a part arc or lines. A dimension should be taken from the drawing's
figures, not from a traced radius. The
experiment page ("Traced input" and the section after it) has what this was measured on.

## Layers

Content in no optional content group is on layer `0`, and each group the file declares
(`/OCProperties /OCGs`) is a layer of its own. A group's layer is its name in the file, unless that
name is already in use. Then the group is numbered, so that groups the file keeps apart stay apart:

- Names are compared as a DXF compares them: without regard to case, or to spaces, line breaks and
  control characters at their ends. `0` is always in use, so a group named `0` is `0_2`.
- The first group listed with a name keeps it; the next is `<name>_2`, then `_3`, passing over any
  number that makes another group's own name.
- A numbered name drops the spaces, line breaks and control characters at its ends, has `_` for
  each other character a DXF layer name cannot hold (`` < > / \ " : ; ? * | , = ` `` and control
  characters), and is cut to 255 characters. A name that needs no number is kept as the file writes
  it, whatever it holds.
- A group with a blank name, or none, is `unnamed`, or `unnamed_2` and so on.

`drawing()`, `fittedDrawing()`, `PDF.Path.layer`, `PDF.TextRun.layer`, `PDF.Page.layers`,
`Document.layers` and `Document.layersOff` all use these names. A declared group's name comes from
the catalog's list alone, so it is the same on every page, from one read to the next, whichever
pages are read, and from a file or from its bytes. A program that saves the file again can reorder
the list, and so move a number from one group to another.

A membership dictionary puts content on the layer of its first group. A group dictionary that the
list does not hold, or one written into the content stream, is outside the PDF specification and
goes by its name alone: it shares the layer of the first listed group of that name, if there is one.
Otherwise its layer is its name, or `<name>_unlisted` where the name is blank, is in use by a
declared group's layer or by `0`, or has `_unlisted` in it. `<name>` is cleaned as in a numbered
name, so a blank one gives `_unlisted`, and where a declared group's layer already has the result it
is `<name>_unlisted_2` and so on. That follows from the name and the declared groups only, so it too
is the same whichever pages are read. Two such names share a marked layer only if they clean to the
same text; two that a DXF would take as one, such as `dim` and `DIM`, can be two layers.

## Command line

```bash
swift run pdfprobe [--detail] <file-or-folder>...   # what each PDF is made of
swift run pdfprobe compare <pdf> <dxf-or-zip>         # a PDF against the DXF of the same drawing
swift run pdfprobe pairs <folder>                     # every <name>.pdf beside <name>_dxf.zip, or _jww.zip
swift run pdfprobe debug-text <pdf> <text>            # where this reader and PDFKit put a text
swift run pdfprobe arcs [--detail] <file-or-folder>... # circles and arcs recovered, by producer
swift run pdfprobe arc-pairs [--detail] <folder>      # the same against each PDF's DXF, by coordinates
swift run pdfprobe arc-misses [--bound <mm>] [--on-circle <mm>] [--misses <f>] [--fits <f>] <folder>
                                                      # which reference arcs went unrecovered, and why
swift run pdfprobe arc-misses --look <pdf> --refs <n,...> <folder>  # the geometry round those arcs
Scripts/arc-misses-summary.py misses <tsv> [<tsv>]    # the tables of arc-misses --misses, summed, and without
                                                      # the misses a fit already covers (the `shadowed` column)
Scripts/arc-misses-summary.py bands <tsv>             # fits by sweep: how many a reference arc confirms
swift run pdfprobe curve-study [<file>]               # the synthetic study: a circle against an ellipse
swift run pdfprobe ellipse-study [<file>]             # how often an ellipse, a circle and a squarer shape are taken for one
swift run pdfprobe curve-census <folder>              # the curves the references hold, by producer
swift run pdfprobe ellipse-census <folder>            # the references' ellipses, and every ellipse recovered, against them
swift run pdfprobe smooth-census <folder>             # each chord run made a spline, and whether the reference has a corner in it
Scripts/curve-summary.py study|runs|fits <tsv>        # the tables of the curve spike
swift run pdfprobe digest <file-or-folder>...         # a hash of each page's drawing(), to compare runs
swift run pdfprobe line-types <file-or-folder>...     # entities and length by line type, and solid strokes that look like dashes
swift run pdfprobe line-type-pairs [--detail] [--dashes off|marked|merged] <folder>  # each entity's line type against the reference entity it lies along
swift run pdfprobe ocr [--compare] [--detail] [--pages N] <pdf>...   # text drawn as shapes, by OCR
swift run pdfprobe raster [--page N] [--dpi D] <pdf> <png>   # a page's pixels as a PNG, and the transform from a pixel to the sheet
swift run pdfprobe dimensions [flags] <file-or-folder>...   # dimensions, scale and evidence of each PDF
swift run pdfprobe dimension-pairs [flags] <folder>   # the same, against the DXF or JWW beside each PDF
swift run -c release pdfprobe typed [--tsv <dir>] <folder>   # kinds of fittedDrawing() against synthetic pairs
```

`arcs`, `arc-pairs` and `arc-misses` take the options of `PDF.ArcFitting` as `--tolerance`,
`--relative`, `--line-tolerance`, `--min-sweep`, `--min-curve-sweep`, `--max-step`, `--min-lines`
(the fewest chords of an arc of chords, 7 by default), `--min-sagitta`, `--traced <pixel mm>` (the
preset of "Traced drawings", taken before every other flag, wherever it stands),
`--max-ratio`, `--min-radius`, `--max-radius`, `--grid-line-tolerance`, `--grid-min-step`,
`--grid-max-step`, `--grid-radius`, `--grid-chord`, `--grid-max-chord` and `--grid-end-chords 0|1`
(the allowance for a writer's coordinate grid, `--grid-line-tolerance 0` is off), and the
typed readings of curves as `--noise <mm>` (a value replaces the noise the reader takes from the file: the grid the subpath's
coordinates lie on, else the page's, else the writer's, else exact; `--noise producer` is the same
as leaving it out), `--corner <deg>`, `--single-curve <noises>` (hold a single Bezier curve
to the error of a drawn arc and that many noises; off by default), `--continuation never|changing|always`
(give a run of curves that one circle fits back to the longer curve that carries it on; `never` by
default) with `--continuation-curvature <fraction>`, and `--no-spline-chains`, `--no-chain-circles`,
`--no-closed-curve-circles`, `--no-ellipses` and `--no-smooth-chords` (each is on by
default); `arc-pairs` also `--bound <mm>` (how near the centre and the radius of a reference circle must be, on the paper, to
match; 0.5), `--on-circle <mm>` (how near that circle every point of the fit must also be; 0.2,
`PDF.onCircleTolerance`, to be widened for a reference placed worse than that; `arc-misses` takes both
too; `--bound` is the reach of the search and not a measure: a fit no wider than 0.2 mm is within
`--on-circle` of every circle through any of its points, and one up to 0.4 mm wide of every circle
through its middle, so a wider reach matches such fits with circles of several
times their radius (issue 121), and 0.5 is kept for that. A fitted circle is on a reference `POINT` where its
centre is within `--on-circle` of the point, whatever the reach) and `--table <file>` (one row per fit), and `PDFPROBE_PLACEMENTS=<file>` keeps the reference
placements between runs. A fit is paired with a reference arc only where it lies along it as seen
from the arc's centre (half of the shorter of the two in both, or all of the fit but 0.05 mm and
the fit no more than 0.05 mm from the arc, or, for a fitted arc and not a fitted circle,
the fit within `--on-circle` of the arc along its circle and half of the shorter in both by the
fit's own angles, which is the arc itself where the reference is placed off by more than the
fit's radius), and no longer where the two share an angle as each has it about its own centre
(issue 126). Reference arcs laid end to end are one arc to a fit that covers more than half
of each, which is asked from each arc's centre too (issue 134). Of the references a fit may have, the choice is first among the arcs whose two
ends the fit's two ends are within 0.05 mm of, where there are any (an arc on the circle the
fit's points are nearest, within 0.01 mm, with more than half of each along the other), and then by the length
the fit lies along, the nearest circle and the angles (issue 122). Two different fits that are given the same stretch of one reference are parted
where one of them may have another reference that no fit has (nor a copy of it, where the
reference draws it twice) and is no more than 0.05 mm worse
on it, by its end error or, where it has none, by its distance off the circle. Of all such moves
on a sheet the least worse is made first, and of two as much worse the one with the smaller
end error, so the result does not depend on the order of the
fits; no fit loses its reference by it, and the copies of a stroke drawn twice move together or
stay (issue 127). "Matched" says that a fit is on the circle of a reference within
`--on-circle`, which a polygon drawn round a small circle is and which says little of a fit
no wider than that, so the summary of `arc-pairs` also counts the matched fits that are
doubtful (issues 115 and 121): those that still share a stretch of their reference with another
fit, those under half along their reference as seen from its centre (a fit that covers half of
a shorter arc, a piece past an end by under 0.05 mm, or a reference placed off), those of a radius over
twice or under half the reference's, and the fits from chords that have a polygon of the
reference's `LINE`s on them; and it gives the fit's radius over the reference's by the width
of the fit. None of these counts changes which fits are matched; the parting above goes by the same sharing of a stretch, and the count is of what shares after it. The table has them as columns added
after `grid`, at the end, so the columns it had are where they were: `radiusRatio`, `sharing`,
`sides`, `sideShare`, `width`, `reference` (the position of the reference entity), `centreX`,
`centreY`, `along` and `doubt` (a letter for each flag: `s`, `r`, `a`, `p`). In the library
they are `ArcMatch.radiusRatio`, `sharing` and `along`, `ArcComparison.sides` and
`ArcFit.width`. Four more follow `doubt`, for a sheet a driver laid out in whole device
units (issue 140): `step` (the page's device step in mm on the paper, `PDF.Page.deviceStep`,
empty where the page shows none), `layoutRule` (`truncated`, `nearest` or `either`: what
the driver made of a reference radius in units, read from the sheet's own whole turns of
curves; empty where they show no layout), `radiusSteps` (the radius error in steps, for a
fitted circle on a whole reference circle) and `layout` (1 for a whole turn of curves drawn
as the layout draws its reference, which is `k - 1/2` units for a reference of `k` units
and a fraction, 0 for one that is not, empty for any other fit). On such a sheet a whole
turn is paired with the reference circle the layout gives, of those about one centre, and
the flag `r` is not raised for a turn that follows the layout; the summary counts those
turns (on the 326 pairs with the reader of 0.20.0: a layout on 85 sheets, 26,324 of 26,416
whole turns there follow it, 6,127 of them the driver's circle of one unit, and the flag `r`
is on 585 matched fits where it was on 6,695). In the library these are `compareArcs(_:with:placedBy:within:onCircle:deviceStep:)`,
`ArcMatch.radiusErrorSteps` and `followsLayout`, and `ArcComparison.layout`. `arc-misses` gives
the comparison the step too, so the two pair alike. A fit with no reference is not always the
reader's (issue 149), so `arc-pairs` also says how much of each sheet its reference has and what
each unmatched fit is. The line of a sheet ends with the share of the PDF's length that the
reference has within 0.2 mm and the share of the reference's that the PDF has
(`PDF.coveredShare(of:with:placedBy:tolerance:)`, the `pdfCovered` and `referenceCovered` of
`PDF.compare` for a reference already placed), and the summary gives the unmatched fits and the
reference circles and arcs with no fit on the sheets whose reference has under 90 % of the PDF
and on the others, beside the totals, which stay. An unmatched fit is of the class
`referenceLacks` where the file strokes it as one closed subpath of curves (a circle from curves
alone, drawn by one operator whose stroked path is one subpath of just those curves and ends with
`h` or at the point it starts at: `PDF.Page.strokesAsOneClosedSubpath`) and the reference has
nothing round within reach (no `CIRCLE` or `ARC` with centre and radius both within `--bound` of
the fit's, `ArcComparison.inReach`, and no `ELLIPSE` of equal axes or bulged polyline segment,
`otherRoundsInReach`); `referenceLacksUnclosed` where the same holds of a subpath that does not
close in the file, which is a circle the reader closed (a driver's turn that starts half a device
unit along; `PDF.Page.strokesAsOneSubpath` does not ask the closing); and `undecided`
otherwise (`ArcComparison.unmatchedClasses(of:on:)`). The summary counts the three, and `--detail`
marks the first two. The table has `pdfCovered`, `referenceCovered`, `inReach` and `unmatchedClass`
after `layout`. On the 326 pairs with the placements of 0.21.0: 13 sheets under 90 % hold 2,940
of the 3,961 unmatched fits and 9,528 of the 112,502 reference circles and arcs with no fit, and
977 unmatched fits are of the class. The class is as good as the placement: 314 of the 977 are on
two sheets that are placed wrongly (`okf/experiments/option-1-spike.md`, "Sheets whose reference
has less than the PDF"). One of the two is placed rightly since (issue 142): where the placement
that the most texts agree with leaves uncovered shares of the two drawings that add to a tenth or
more (5 per cent of each is enough), `PDF.compare` also
refines up to five other agreements of the texts and takes one that covers more of each drawing
and a tenth more of the two shares added (`Comparison.placementsTried`, `placementTaken`). On the 326
pairs that changes `dd20-1.pdf` alone (7 of its 360 fits matched before, 357 now), which leaves
12 sheets under 90 % with 2,587 of 3,611 unmatched fits, and 804 of the two classes: 141 of
closed strokes, all on `dt71.pdf`, which is placed wrongly (issue 161), and 663 of strokes the
reader closed, on nine sheets; none of the 804 has an `ELLIPSE` or a bulged polyline in reach. On a sheet with a
layout a whole turn of curves is also on the reference circle the layout gives for it where no
point of it is more than 2.5 device units from that circle (its centre and its radius no more
than 2.5 units off together, and no more than `--bound`), which with the default `--on-circle` of
0.2 mm is more than it only on a grid coarser than 0.08 mm, of the pairs' three only that of 300
to the inch (issue 151; 13 fits on 6 sheets, which leaves 254,506 matched and 3,600
unmatched fits and 112,140 reference circles and arcs with no fit on the reader of 0.22.0, and
the same on that of 0.23.0). A kept placement is the one a fresh run makes, to the bit, as long as the
reader's `drawing()`, `PDF.compare` and the two files are what they were when it was kept: the file
is keyed by the folder, the two files' names and sizes and the layers left out, so it sees no
change to `drawing()`, none to `PDF.compare` and none to a file that keeps its size: after any of
those it is stale and is to be deleted. `--exclude-layer` changes what
`arc-pairs` counts as well as what it compares with: the reference is placed by the geometry that
is left, so two runs that differ in it are two measurements (on the 326 pairs and the readers of
0.13.0 and 0.15.0, one matched fit and one unmatched fit more with `ADD_LINE` left out;
`okf/experiments/option-1-spike.md`, "Two sets of counts one fit apart").

`typed` walks a folder of synthetic pairs (each a folder with a `manifest.json`, `drawing.pdf` and
`drawing.dxf`) and reports, by truth kind and producer, how much of each length
comes back as the same kind, another, or not at all, how much recovered length is false, and how far
the conics are off. It moves the page by the manifest's transform and fits nothing. It also takes
`--jobs N`, `--producer`, `--solid`, `--sheet` and `--no-sensitivity`, and the options of `arcs`
(`--single-curve 3.5`, say) for `fittedDrawing()`; `--tsv <dir>` writes a row per truth entity,
conic and fit. The report and the three tables are the same bytes each time it is run on the same
pairs: the times of the run (the wall time, the sum over the pairs and the slowest pair of each
producer) go to standard error. The results are in `okf/experiments/typed-pairs.md`.

`dimensions` and `dimension-pairs` take `--detail`, `--numbers thousands|decimal|plain`, `--scale N`,
`--scale-range LOW HIGH`, `--tolerance MM`, `--view-gap MM`, `--no-views` and `--no-arrowheads`; they
stop on a flag they do not understand.

`line-type-pairs` reads the pairs `pairs` reads in the folder (placed by the comparison's fit,
kept by `PDFPROBE_PLACEMENTS`) and every synthetic pair under it (placed by its manifest), takes
the first page's `fittedDrawing()`, and reports by producer how many entities lie along reference
geometry of one line type and whether the two agree on solid or dashed (with the entities the
reference does not settle counted apart: ambiguous, reference line type unknown, partial);
`--detail` prints `--examples <n>` (3) of
each kind for each pair, and `--bound <mm>` (0.2) is how near the reference must be.
`--dashes off|marked|merged` (also on `arcs`, `arc-pairs` and `typed`) turns on the recovery of
dashed lines, circles and arcs drawn as strokes; `line-type-pairs` then counts the lines and the
circles and arcs recovered and, under `--detail`, prints each one that has an entity on solid
reference geometry. With it `arc-pairs` also compares the circles and arcs recovered from dashes
with the reference's, counted apart from the fits (how many match one by the rule of the fits, which is centre and
radius within `--bound` and every point within `--on-circle` of the reference's circle, and
how many of those in shape and ends as well), and `--dashed-table <file>` writes a row for each.
The ellipses recovered from dashes are counted with how many the reference confirms: the
references of the corpus hold a dashed ellipse as short lines, so an ellipse is confirmed by
eight or more ends of reference lines that are chords of it (both ends within 0.05 mm of it)
leaving no quarter of it bare, or by a reference `ELLIPSE` of the same centre and axes;
`--detail` prints a line for each.
The runs of dashes that have a line type and no shape (`dashedStrokes`) are counted by both
commands, `arc-pairs` printing a line for each under `--detail` and `line-type-pairs` each one
with an entity on solid reference geometry.
`--no-dashed-arcs` recovers lines only, `--no-zero-length` has a stroke of no length end a run
as it did up to 0.7.0, `--no-dashed-ellipses` leaves the dashes of an ellipse to the search for
circles as up to 0.8.0, and `--min-arc-dashes <n>`, `--min-ellipse-dashes <n>` and
`--arc-radius-error <fraction>` set the two bounds of `PDF.DashRecovery` that are for arcs.

`compare`, `pairs`, `line-type-pairs` and `dimension-pairs` take `--exclude-layer <name>` (repeatable) to leave a DXF
layer out, such as Jw_cad's auxiliary lines, which are never printed: the TECS figures in the
experiment page come from `pdfprobe pairs --exclude-layer ADD_LINE <tecs-pairs folder>`. A zip must hold exactly one
entry, a DXF or a JWW. A JWW (`<name>_jww.zip` or `.lzh`, used where the DXF is missing) is read by
SwiftJWW at full size, without Jw_cad's auxiliary lines, which are never printed.

## License

LGPL-2.1, like OCCTSwiftIO, which is meant to read PDFs through this package. The library links
SwiftDXF (MIT) and Apple's system frameworks (CoreGraphics, PDFKit, Vision) and nothing else; the `pdfprobe`
tool also links SwiftJWW (MIT). No third-party code is copied into it, and no third-party drawings
are committed.

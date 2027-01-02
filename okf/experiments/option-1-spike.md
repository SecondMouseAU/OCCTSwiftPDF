---
type: experiment
title: Option 1 spike, Apple's frameworks only
resource: https://github.com/SecondMouseAU/OCCTSwiftPDF
tags: [spike, pdf, cgpdfscanner, pdfkit, vector]
description: CoreGraphics' PDF scanner with this package's own font decoding reads CAD-exported vector PDFs into DXF.Drawing, matching 289 of 321 TECS pairs to hundredths of a millimetre; PDFium is not needed. Text drawn as shapes, which has no text to read, is recovered by opt-in OCR where it agrees with the geometry; the first piece of the raster path.
timestamp: 2026-12-26
---

# Option 1 spike: Apple's frameworks only

**Status: done, 2026-11-18. Verdict: Option 1 is enough; PDFium is not needed.**

The reader interprets each page with `CGPDFScanner`, keeps the graphics and text state itself,
decodes text with its own font decoding, and asks PDFKit for the characters in each run's box as
a check and a fallback. Dimension rebuilding, scale inference and the OCCTSwiftIO wiring were
left out on purpose; arc recovery was left out of the spike and has since been added
(`fittedDrawing()`, see Arcs below).

## The corpus

The folder `PDF_CORPUS` names, which is in no repository: 47 PDFs in `PDFs/` (the McMaster sheets,
the Fowler set, UK railway sheets, a model engineering set and eight probed files from as many CAD
programs and PDF writers), and
the TECS drawings in `tecs-pairs/`, each a PDF beside a zipped DXF of the same drawing.

## Results

### 1. Vector, raster or mixed

`PDFs/` (47 files): 43 vector; 3 mixed (`07B-18-00-A3.pdf` and `MAURICIUS-A3.pdf`, drawings over
full-page images, and the three-page `h-potty-mill-engine` file); and the four-page
`h-potty-mill-engine` file, mixed on three pages and raster on one. The images are real (2048 by
1444 pixels in `MAURICIUS-A3.pdf`); two of these files hold them as inline images, which count
towards a page's image coverage like image XObjects. The McMaster sheets carry a logo image of 3 to
6 percent of the page; the threshold for vector is images under a quarter of the page. The TECS
PDFs include scans: see the pairs below.

All 47 files read in a few seconds in a release build (the summary reads the first five pages of a
longer file).

**Bitmaps painted over with fills** (2026-12-08,
[#17](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/17)). Measured over every page of the
corpus this package is measured on (590 PDFs, one of which does not open; 2,062 pages), 125 pages
of 122 files were `mixed` with an empty drawing: images cover at least half of each, and filled
paths, which are not drawn, took it to 200 segments or more. 121 of them are one-page bitmap sheets
printed in strips, each with 71 white rectangles (284 segments). The other four are slides of one
deck, a picture of a drawing on a background filled with 20,211 segments. All 125 were looked at as
rendered thumbnails, and on each the drawing is in the images. `kind` now asks whether anything is
drawn, and those pages are `raster`:

| pages by kind | before | after |
|---|---|---|
| `vector` | 1,424 | 1,424 |
| `raster` | 192 | 317 |
| `mixed` | 446 | 321 |
| `empty` | 0 | 0 |

No other page changed, and the hash of `drawing()` over each file is the same before and after.
Two things the corpus does not show, held by tests alone: it has no page with images over a quarter
to under a half of it and nothing drawn, and none where an OCR text layer is all that is drawn over
a bitmap with 200 or more painted segments (such a page stays `mixed`, since `drawing()` keeps the
text). Counting only drawn segments towards the 200 was not taken: it would have made 178 pages
`raster`, 53 of them with visible text (38 of those with strokes too).

### 2. Text

This reader's own decoding covered every text run in the corpus except those in a Japanese font
on the Fowler sheets (a Type 0 font with no `ToUnicode` map), which PDFKit reads, except three runs
on one sheet that nothing decodes:

| Writer | Font encoding | Decoded by |
|---|---|---|
| Jw_cad through Acrobat PDFWriter 3.0J (TECS 2120) | `90ms-RKSJ-H`, not embedded | Shift-JIS, all 212 runs |
| SOLIDWORKS (McMaster) | Identity-H with `ToUnicode` | `ToUnicode` |
| DraftingCAD through Quartz (Fowler) | TrueType, `WinAnsiEncoding`; Identity-H with `ToUnicode`; one to four runs per sheet in HiraginoSans (Type 0, no `ToUnicode`) | simple encoding, `ToUnicode`; the HiraginoSans runs by PDFKit, except three on one sheet that nothing decodes |
| iText, PDFWriter (UK, model engineering) | TrueType and Type 0 with `ToUnicode` | simple encoding, `ToUnicode` |
| ODA (Shapr3D) | Identity-H; `ToUnicode` is the name `Identity-H`, not a map; embedded TrueType subset with a `CIDToGIDMap` and a `cmap` | the embedded font's own `cmap`, all 55 runs; PDFKit finds nothing |

- **PDFKit agrees.** Where both decode a run, they give the same characters (McMaster 13 of 13,
  the 2120 28 of 30, the two that differ being two `1,956` values PDFKit runs together). PDFKit's
  `characterBounds(at:)` indexes its own character list, not `PDFPage.string`, which has spaces and
  line breaks added: pairing by string index gave neighbouring characters. Pairing goes through
  `selection(for:)` with a box from the baseline to three quarters of the size, since PDFKit takes
  a character when the centre of its box is inside.
- **Positions are right.** A run's origin and width match PDFKit's selection bounds exactly
  (`CROSSHEAD` on a Fowler sheet: x 640.523, width 50.665 from both).
- **One character per operation.** The Jw_cad PDFs show each character with its own `Tj`, so
  `10,439` exists only once runs are joined along their baseline (`TextAssembly`). After joining,
  the 2120's 212 runs are 33 lines, among them every dimension value. Runs in different fonts are
  not joined, so each keeps the way it was decoded.
- **Invisible text.** MicroStation (`TS.pdf`) and one PDFWriter sheet (`repw618j.pdf`) draw their
  text as shapes and lay the same text invisibly (render mode 3) over it: 3,982 and 2,249 runs,
  every one decoded, including the dimension values. The drawing keeps invisible text, since it is
  then the only text there is.
- **ODA, read from the font.** `Wing Triple.pdf` uses an embedded TrueType subset with Identity-H
  whose `ToUnicode` entry is the name `Identity-H`, which is not a map, so neither this reader's
  maps nor PDFKit give characters. The font has a `cmap` table (platform 3, encoding 1, format 4)
  and a `CIDToGIDMap` stream, so each code is read as CID to glyph to the font's own character
  (`TextDecoding.embeddedFont`), without OCR. All 55 runs decode, dimension values (`5,1`, `0,48`)
  and title block alike. The font shows its CIDs are Unicode: all 57 CIDs it can resolve resolve to
  themselves. A space has no outline, so the subset leaves it out of its `cmap`; where the font has
  shown its CIDs are Unicode, a space CID it cannot resolve is read as that space, and any other
  code it cannot resolve is U+FFFD. Checked against `pdftotext -raw` (a development check only;
  nothing depends on it): every run has the same characters.
  CoreText was tried first: it loads this subset and maps characters to glyphs, but only that way
  round, and only for a font it accepts whole (it refuses a font that has just a `cmap`). The table
  is read directly instead, so it does not depend on the system accepting the font and can be tested
  with small hand-built ones. Only TrueType programs (`FontFile2`) are read; CFF fonts (`FontFile3`)
  are not.
- **Text drawn as shapes, with no text layer.** AutoCAD (`Pandrol`, SHX text as strokes), Acrobat
  PDFWriter (`Repw604s`, filled outlines) and Microsoft Print to PDF draw text as geometry and give
  no text at all. These need glyph recognition: OCR on the rendered area or matching stroke fonts.
  This is where the vector path meets the raster path.
- **Text drawn as shapes, recovered by OCR (opt-in, Next 6).** `PDF.Document.recoveringShapeText()`
  finds lines of small filled or stroked shapes from the geometry already read, renders the page
  (CoreGraphics) and cuts each line out upright, reads it with Apple Vision at three sizes, and
  keeps the text only where it agrees with the shapes: the recognised box overlaps theirs (at least
  0.5 intersection over union), runs along their direction (within 8 degrees) and is 0.6 to 1.8 of
  their height, the number of characters is plausible for the number of glyph pieces, the length
  fits the number of characters, the characters are plausible (a letter or digit, no replacement
  character, no Latin and Cyrillic in one word, nothing outside the blocks a drawing's text is in),
  and all three readings give the same characters. The rest is counted with its reason. Accepted
  text is a run decoded `.ocr` with the recogniser's confidence, and a drawing marks it `:ocr` in
  the entity's identity. Measured with Vision on macOS 27.2 (the output differs by OS version), page
  1 unless said, the shipped defaults:

  | Sheet | How the text is drawn | Clusters | Accepted | Rejected, and why | Checked against |
  |---|---|---|---|---|---|
  | `Repw604s` | Acrobat PDFWriter 3.02, filled outlines, no text layer | 308 | 176 | 132: no text 79, readings disagree 17, position 14, direction 6, ambiguous 6, glyph count 4, characters 4, confidence 2 | 52 accepted strings checked by eye against the page rendered by `pdftocairo`: about one in six wrong |
  | `repw618j` | same writer, strokes, invisible text layer | 1,957 | 1,114 | 843: no text 537, readings disagree 184, position 28, direction 27, confidence 26, glyph count 16, characters 14, ambiguous 11 | the text layer, below |
  | `TS.pdf`, 20 pages | MicroStation through Adobe PDF Library, outlines, invisible text layer | 3,657 | 2,313 | 1,344: no text 729, position 217, readings disagree 162, ambiguous 126, direction 63, characters 19, confidence 19, glyph count 8, height 1 | the text layer, below |
  | `a3012183-...` | Microsoft Print to PDF, outlines | 203 | 123 | 80: no text 36, readings disagree 22, position 9, ambiguous 6, direction 3, confidence 2, characters 1, glyph count 1 | no text layer; 16 of 16 sampled right |
  | `Pandrol...` | AutoCAD plot, SHX strokes | 200 | 98 | 102: no text 72, position 9, readings disagree 7, direction 7, ambiguous 3, characters 2, confidence 1, already read 1 | no text layer; 15 of 16 sampled right (`RAL` for `RAIL`) |

  A cluster is one line of at least two glyph pieces; "too small" clusters (a single piece) are
  counted apart and not looked at (556 on `repw618j`).
  - **Against the text layer** (`pdfprobe ocr --compare`, which recognises the clusters over the
    invisible text as well and compares the accepted string with it, ignoring spaces). On
    `repw618j`, 1,083 accepted clusters lie over text the page has: 691 give the same characters, 358
    are a word or part of a longer run's text, 34 (3.1 percent) differ. On `TS.pdf`, 2,208:
    1,301 the same, 868 a part, 12 the page's text is a part of the OCR, 27 (1.2 percent) differ.
    Position: the accepted cluster's centre is inside or within 0.58 mm of a text run's box in every
    case. Of the 34 on `repw618j`, 25 are `L/R` read as `LYR` or `LVR` (the slash), 5 are a
    fraction read as `½` or `¾`, one is a Cyrillic `Х-Х` for `X-X`, and 3 are other fragments; of the
    27 on `TS.pdf`, 8 are one name with its full stop lost, 11 are the centre-line sign read
    as `&`, `*` or `E` (the text layer has a replacement character there), 5 are superscripts
    (`x 10^7`) and 3 other. Where the text layer is itself wrong (mojibake for `°` and `¶`) the OCR
    is the likelier right.
  - **What three readings buy.** In an earlier build, on `repw618j` one reading (40 pixels high)
    accepted 1,247 clusters over text, 121 of them (9.7 percent) different; the three agreeing readings accepted 1,070, 31
    (2.9 percent) different, and lost about 14 percent of the accepted number, some of them right
    (of the 241 clusters recognised and rejected on this sheet, 124 were right anyway). It does not
    help against a confusion at every size, as the slash is.
  - **Where there is no text to find.** Of the 47 corpus files, 38 accept nothing from their first
    page: the McMaster and Fowler sheets, `2120`, `Wing Triple` and others, all with real text. Of the
    other nine, five are the sheets above, three are Repw sheets with real text and some of it
    outlined (`repw617d`, `repw762d` and `repw810c` accept 3, 10 and 18), and one is
    `MAURICIUS-A3.pdf`, a drawing over a full-page image, which accepts `AD` twice from shapes that
    are not text: the one case found of OCR text from shapes that are not text.
  - **Pairs.** None of the 326 TECS pairs compared has text drawn as shapes (every vector TECS sheet
    has text), so there is no DXF or JWW of a drawing like this to compare with; the text layer of
    `repw618j` and `TS.pdf` is the check, and the geometry of a paired drawing is unchanged.
  - **Cost.** `repw618j` (15,430 small shapes, 1,957 clusters) takes 60 to 130 seconds with three
    readings, `TS.pdf` (20 pages) 1 to 5 minutes, depending on the load of the machine; the first
    Vision call after a boot takes about 30 seconds more.

### 3. Layers

Read where the file has them: the AutoCAD sheet's six (`TEXT-0.25`, `LINE-0.20`, `TEXT-0.45`,
`border`, `Imprial to metric`, `Watermark`) and the ODA sheet's four, from `BDC /OC` marked
content and the catalog's `OCProperties`. The Jw_cad, SOLIDWORKS, MicroStation and other exports
have none; for those, pen colour, width and dash are what is left to group by.

A group's name does not tell it apart, so a name already in use is numbered (README, "Layers").
This happens in real files (measured 2026-12-08 over every PDF under the corpus folder, 590, of
which 589 open): 7 declare groups, and in 2 of the 7 names alone did not keep layers apart. One has
a group named `0`, which was put on the layer for content in no group, and one has three groups of
one name, which were read as one layer.

### 4. Form XObjects

Followed with their matrix and resources; the AutoCAD sheet draws inside one. Each entity's
identity names the forms it came through (`via ["Fm0#1"]`).

### 5. Geometry against the paired DXF

`pdfprobe compare` places the DXF on the paper by a similarity transform fitted to the texts that
occur once in each drawing, and measures, every 0.25 mm along each drawing, the distance to the
other. Two things were needed for the fit to hold:

- **A robust start.** Values repeat on a sheet, so some texts that occur once in each drawing are
  different texts that happen to match, and a least-squares fit over all of them can fail (one TECS
  sheet came out at 3 degrees and 1:169). The start is the transform fitted to a pair of anchors
  that the most anchors agree with, within 2 mm.
- **A refinement on the geometry.** Texts are placed by different reference points in different
  formats, which left a 0.19 mm offset. The fit is refined by matching each drawing's geometry to
  the nearest of the other's.

The DXF's Jw_cad auxiliary lines (layer `ADD_LINE` in the TECS DXFs: dotted boxes round texts and
construction lines) are left out, since Jw_cad never prints them.

**The 2120** (PDF printed from Jw_cad, against the DXF written from its JWW by SwiftJWW): scale
1.00003, rotation 0.00 degrees, geometry residual 0.025 mm. The PDF's geometry is all within 0.2 mm
of the DXF's. The DXF's is too, except a box of seven lines on JWW layer 15 that was not printed
(336 mm of line, 2 percent of the drawing): 98.0 percent covered in all, 99.96 percent without that
box. Median distance 0.019 mm, 90th percentile 0.039 mm, on the paper; at 1:80 that is about 1.5 and
3 mm at full size. 31 of the 34 texts match within 2 mm. Through the TECS JWW of the same drawing
(`pdfprobe compare` on `2120_jww.zip`, full size, without Jw_cad's auxiliary lines, which also drops
that unprinted box), the fit is 1:80 and both sides are 100 percent covered, with the 99th
percentile at 0.049 mm.

**The TECS pairs.** The TECS site lists 556 drawings, 457 of them published as PDF, DXF and JWW
and 3 as PDF and JWW only. A crawl of its pages found 204 pairs the corpus did not have, and
`tecs-pairs/` now holds 461 PDFs. Some of the site's links are dead (its 404 page is what the 13
broken zips held): where a drawing's DXF link is dead, its JWW is the reference instead, read by
SwiftJWW at full size without Jw_cad's auxiliary lines and colours (`pdfprobe` only). On `ec01`,
which has both, the JWW route gives the same result as Jw_cad's own DXF export (99.1 and 100
percent covered, median 0.007 mm, 107 of 107 texts), so either is a sound reference.

`pdfprobe pairs --exclude-layer ADD_LINE` over the whole folder:

- 131 not compared, all for want of text in common: the 118 Hankyu sheets (`hk*`), which are
  bitmaps (the drawing printed as strips of 1-bit images at 850 dots per inch, through the Windows
  PostScript driver and Acrobat Distiller), 12 other scanned sheets, and 1 PDF that does not open.
  The Hankyu sheets with their exact DXFs are ready-made raster ground truth for Phase 5.
- 326 compared (311 against a DXF, 15 against a JWW), 321 of them single-page. For **289 of the
  321, each drawing is at least 95 percent within 0.2 mm of the other**; in those, the median
  distance is 0.010 mm and the 90th percentile 0.024 mm on the paper. 23,110 of 24,643 texts match
  within 2 mm. Through a JWW, 13 of 15 pass.
- By section: JNR electric (`cad/tu`) 133 of 140, passenger cars (`cad/pc`) 30 of 31, freight
  (`cad/pf`) 66 of 77, diesels (`cad/dl`) 11 of 13, bogies, pantographs and parts (`truck/cad`) 32
  of 35, steel sections (`kouzai`) 15 of 19, markings (`hyouki`) 2 of 6.
- The fits found the sheets' scales: 1:80 (146), 1:100 (88), 1:50 (26), 1:30 (18), 1:10 (16), 1:64
  (10), 1:20 (7), down to 1:2 for parts, and 20:1 for a sheet of screw threads.
- One writer, MicroArts JWtoPDF (the steel-section and parts sheets), draws a frame on the page's
  own edge that is not in the drawing; `drawing()` now leaves it out (`skipped["PAGE BORDER"]`),
  which took those sheets from 53 to 75 percent on the PDF side to 100.
- The 32 short of 95 percent: in 15 only the DXF side is short (the DXF holds more than the sheet
  printed, as on the markings sheets); in 5 only the PDF side; in 12 both. Those 12 are the pairs
  whose files hold different extents or versions of the sheet (`c5000x`, `ec33`, `ec34`, and
  `dd20-1`, whose JWW and PDF fit only at 1:84 and 0.6 degrees), and a family of wagon drawings
  (`tm*`, `tr*`, `to20000*`) near 88 percent both ways with the fitted scale 0.08 percent off the
  nominal, not yet looked into.
- The multi-page PDFs are compared on their first page while the DXF holds every sheet, so about
  half the DXF is missing by design; their PDF side is 100 percent covered.

Nothing found points at the reader: where geometry is missing, it is missing from one file, not
lost by the interpretation.

### Arcs

**The problem.** Curves come through `drawing()` as degree-3 splines, and SwiftDXF's
`Entity.fitted(tolerance:)` turns each into arcs within the tolerance. It holds position, not
radius: a one-inch circle drawn as four curves came back as eight arcs of radius 25.29 mm against
25.4 at a tolerance of 0.01 mm. `PDF.Page.fittedDrawing()` (2026-11-23) tests the whole run
instead: that circle comes back as one circle of radius 25.403 mm (the four curves are 0.027
percent out of round themselves), with a largest residual of 0.0036 mm, tagged `FITTED`.
`drawing()` is unchanged: its hash over every page of all 590 PDFs (entities, identities,
`skipped`) is the same before and after.

**What is taken.** One circle fitted over the whole run (least squares on the geometric distance,
not a bias-prone algebraic fit) must pass within a tolerance of every vertex and of eight samples
along every curve, a run of curves only must sweep at least 25 degrees
(`ArcFitting.minimumCurveSweepDeg`) and a run with chords at least 45, and a run of chords must
have at least 8 of them, each at most 24 degrees, of near equal steps, that the polyline does not
carry on past in the same curve. Arcs that meet end to start on one circle in one layer and colour are joined across
subpaths and strokes and fitted again. The numbers came from the corpus, not from a guess:

- A first version (0.01 mm for every run, arcs from 4 chords and 20 degrees) found 54,271 arcs in
  the 47 files of `PDFs/`, and against the TECS DXFs only 625 of the 6,281 arcs it took from
  chords matched a reference arc (10 percent). The rest were locally round pieces of freehand
  curves, spirals (the SOLIDWORKS Acme thread on a McMaster sheet) and the arcs of ellipses: any
  smooth polyline is round to a hundredth of a millimetre over a few chords. Chords from the
  writers that flatten exactly (iText: 0.0002 mm median residual, a second cluster at
  0.005 to 0.009 for the rest) are why chords now need 0.003 mm, 8 segments and the rest.
- For arcs from curves, in that first run, the share a reference arc confirms rose with the
  sweep: 44 percent under 25 degrees, 62 at 25 to 30, 72 to 89 at 30 to 45, 93 at 45 to 60, 97
  at 60 to 90 and 98 from 90, which is why an arc had to sweep 45 degrees. That run still had the
  loose chord rules; with the rules above, arcs of curves only are confirmed in 91 percent at 20
  to 25 degrees, 96.5 at 25 to 30 and 96 at 30 to 45 (within 0.5 mm of a reference arc, default
  tolerances), so the floor for them is 25 degrees (2026-11-26). Arcs of chords are not: under 45
  degrees they are confirmed in 17 to 59 percent, so chords keep 45. A shorter arc stays a spline,
  and SwiftDXF's `fitted` can still turn it into arcs.
- Unit tests on hand-built runs: polygons of 3 to 14 sides, ellipses (five axis ratios, three
  chord counts), a spiral, a parabola, an S-curve and an eccentric Bezier arc are not taken; a
  rounded rectangle is four lines and four arcs of the corner radius, never one circle.
- Chords a printer driver flattened at device resolution (2026-12-18). Acrobat PDFWriter cuts a
  circle into chords of 1.5 to 3 steps of its coordinate grid and rounds every vertex to the grid:
  0.12 point (600 dpi, 0.042 mm on the paper), or 0.24 point (300 dpi, 0.085 mm) for Jw_cad's
  PDFs. A vertex is then off its circle by up to 0.71 of a step, which is 0.03 to 0.06 mm against
  the 0.003 mm that chords are held to, and that is why 2120 had none of its arcs recovered. The
  step is the greatest common divisor of a subpath's coordinate differences in thousandths of a
  point (`CoordinateGrid`, `ArcFit.gridStep`). Where it is 0.04 to 0.09 mm, the radius is at least
  10 steps and the mean chord 1.5 to 3 steps, a run of chords is held to one step instead of
  0.003 mm, and the limit on its step ratio allows for what two vertices that far off the circle
  make of a chord (`ArcFitting.gridLineTolerance` and the four options after it; 0 is off). The
  new fits have chords of 1.5 to 2.7 steps (median 2.0) and a worst residual of 0.37 to 0.52 of a
  step in the deciles. The limits are measured, not guessed: allowing Distiller's grid (1/1200
  inch, 0.021 mm, which draws arcs as curves, so its chords are a CAD's own polylines) gave 1,591
  unmatched new fits for 68 matched; a grid of 0.1 point (0.035 mm, SOLIDWORKS and macOS) has no
  reference in the corpus and cut the Acme thread of a McMaster nut, a spiral of chords, into two
  arcs (`ArcCorpusTests.threadIsNotArcs` found it); and allowing chords of one step added 52
  references and 27 unmatched fits.

**Recovered, over the corpus** (`pdfprobe arcs`; 589 of the 590 PDFs open, 435 have at least one
circle or arc; 69,777 circles and 245,202 arcs, 231,312 before the grid allowance for chords
(2026-12-18) and 206,091 before the curve floor was lowered to 25 degrees; measured 2026-12-18):

| Producer | files (with fits) | circles | arcs | from curves / lines / mixed | median residual (mm) |
|---|---|---|---|---|---|
| Acrobat Distiller | 314 (177) | 49892 | 160503 | 167164 / 0 / 43231 | 0.0020 |
| Acrobat PDFWriter | 175 (174) | 5890 | 36241 | 22896 / 13868 / 5367 | 0.0028 |
| Adobe PDF Library | 7 (4) | 2046 | 12580 | 14213 / 0 / 413 | 0.0040 |
| Aspose.PDF for .NET | 1 (1) | 1 | 0 | 0 / 1 / 0 | 0.0002 |
| GPL Ghostscript | 2 (2) | 0 | 624 | 564 / 0 / 60 | 0.0036 |
| JUST PDF | 2 (2) | 1910 | 4284 | 5797 / 0 / 397 | 0.0026 |
| MicroArts PDF Exchange Project | 35 (35) | 6844 | 21948 | 28792 / 0 / 0 | 0.0001 |
| Microsoft: Print To PDF | 1 (1) | 12 | 142 | 150 / 4 / 0 | 0.0039 |
| Microsoft PowerPoint | 3 (3) | 146 | 823 | 941 / 0 / 28 | 0.0034 |
| Nitro Pro | 1 (1) | 0 | 445 | 6 / 439 / 0 | 0.0296 |
| ODA PDF Export | 1 (1) | 3 | 4 | 7 / 0 / 0 | 0.0018 |
| Online2PDF.com | 1 (1) | 0 | 4 | 4 / 0 / 0 | 0.0012 |
| PDF-XChange Viewer [Version: | 1 (1) | 0 | 319 | 281 / 0 / 38 | 0.0031 |
| iText | 3 (3) | 1691 | 5390 | 0 / 7081 / 0 | 0.0002 |
| macOS Version | 1 (1) | 27 | 58 | 0 / 85 / 0 | 0.0002 |
| Quartz PDFContext (macOS) | 27 (27) | 1311 | 1660 | 2883 / 0 / 88 | 0.0003 |
| pdfplot12.hdi | 1 (1) | 4 | 177 | 181 / 0 / 0 | 0.0001 |

No circle or arc in the five SOLIDWORKS sheets (the McMaster sheets draw threads as spirals of
chords), nor in Acrobat Pro, Corel, doPDF, Conv2pdf and Word output. Mixed is curves and straight
segments together, usually a circle's curves and its closing line.

**Against the paired DXF or JWW, by coordinates** (`pdfprobe arc-pairs`, 326 pairs, a reference
circle or arc within 0.15 mm of the fit's centre and radius on the paper, angles overlapping; a
bound given as 0.5 mm below is `arc-pairs`' default; since 2026-12-26 a match also needs the
fit's points on the reference's circle, "A fit on the circle of its reference" below, which
no figure of this section has):

- 256,282 fits (248,028 before the grid allowance for chords of 2026-12-18, 228,665 before the
  curve floor was lowered to 25 degrees): 238,096 (92.9 percent; 92.8 and 94.4 before) match a
  reference circle or arc, 7,831 are circles centred on a reference `POINT` (Jw_cad prints each
  point as a small circle: `Igata` has 161 `POINT`s and 161 such circles, of the same 3 mm
  radius), 10,355 (4.0 percent; 4.0 and 2.2 before) are neither, and 1,531 of those (0.6 percent
  of all; 1,453 before, counted from the table `--table` writes, by its `support` under 0.1) have
  under a tenth of their length within 0.1 mm of any reference geometry. The grid allowance's
  8,254 new fits were all Acrobat PDFWriter chords, and 8,097 of them match a reference (98.1
  percent, as for arcs of curves of 45 degrees and more); the 157 that do not are in `dd20-1`
  (86, a sheet that is another version of its reference), `h15b` (31), `2120` (19) and `h15a`
  (9), and 114 of them have under half their length near any reference geometry.
  Nine files hold 90 percent of the 1,449 (`ec33`, `ec34`, `dt71`, `dd20-1`, `tr4000`, `tr1`,
  `to20000r`, `tm16000`, `to20000s`); `ec33`, `ec34` and `dd20-1` are in the pairs listed above as
  holding other versions or extents of the sheet, and the rest have not been looked into. The
  rise in "neither" is the arcs of curves from 25 to 45 degrees (5,029 of the 10,005): within 0.5
  mm of a reference arc in 96 percent, but with a centre or radius more than 0.15 mm off, as
  below.
- Radius error, fit less reference, in millimetres at full size: MicroArts JWtoPDF median 0.003,
  90th percentile 0.03, and 0.0001 mm on the paper; centre error median 0.0003 mm on the paper.
  Acrobat Distiller median 1.0, 90th percentile 3.2 (at 1:50 to 1:100): its coordinates are on a
  grid of 0.06 points (1/1200 inch, 0.021 mm on the paper, as in the `ec01` content stream), the
  median error on the paper is 0.013 mm, a little over half a step, and the fit's own residual is
  smaller. Arcs of curves
  that sweep 25 to 45 degrees are rougher on a coarse grid: for Distiller the median radius error
  is 0.073 mm on the paper (5.8 mm at full size, 90th percentile 16.9) and the centre error 0.087
  mm, against 0.014 and 0.023 at 45 to 90 degrees, and of those matched within 0.5 mm 26.5 percent
  are more than 0.15 mm off in radius or centre, against 1.5 percent. By sweep, the share within 0.15 mm: 58 percent at 25 to
  30 degrees, 70 at 30 to 35, 69 at 35 to 40, 88 at 40 to 45, 95 at 45 to 60 and 98 at 60 to 90.
  MicroArts arcs are exact at any sweep (0.001 mm at 25 to 45). The fit's own residual does not
  show it (median 0.0008 mm): the points lie on a slightly wrong circle, which a short arc cannot
  say apart. Acrobat
  PDFWriter median 3.5 before the chords and 3.1 after: its circles are 0.03 to 0.05 mm smaller on
  the paper than the CAD's, whatever the fit, so what the file draws is not what the CAD drew
  (the new chord fits have a median radius error of 0.021 mm on the paper, 90th percentile 0.057,
  centre error 0.029 and 0.071). Fitting does not beat the writer; it stops adding error to it.
- Not recovered: 131,084 of the 364,776 reference circles and arcs have no fit within 0.15 mm
  (138,912 before the grid allowance, 152,351 before the curve floor was lowered); within 0.5 mm,
  the bound the next section uses, 126,031 (134,018 and 150,833 before). The 2120 (Jw_cad through
  Acrobat PDFWriter 3.0J) had none of its 1,909 reference circles and arcs recovered (its fits
  were 42 circles on reference points); now 297 of its 358 fits match and 1,626 are still not
  recovered: its arcs are runs of 3 to 10 chords on a grid of 0.24 point (0.085 mm, not the 0.1
  point it was first taken for), on circles of 0.2 to 0.5 mm radius on the paper, which is under
  the 10 steps the allowance needs, so no circle fits them within the tolerance. Chords are
  measured against references now (8,097 new matches), where before they were measured only by
  unit tests and by the corpus's exact flatteners (iText: 1,691 circles, 5,390 arcs), which have
  no reference.
- Joining matters for DraftingCAD through Quartz (the Fowler sheets), which draws each circle as
  two half circles in two strokes with different pens. Over the 47 files of `PDFs/` the circles
  went from 3,203 (runs inside one subpath only) to 3,284 with joining and the rule that a circle
  drawn a little past its start is still a circle (Quartz 1,293 to 1,311, iText 1,631 to 1,691).
  Arcs that still meet on one circle but were not joined (698 pairs over the corpus, mostly the
  strokes of text drawn as shapes) have more than one neighbour, another layer or colour, or no
  circle that fits them all.
- A join stops at a change of dash pattern (2026-12-24, issue #36). The key was layer and colour
  alone, so a circle drawn partly solid and partly dashed, visible and hidden, came back as one
  `CIRCLE` and the hidden part could not be told from the rest. With the dash in the key
  (`StrokeStyle`), over the 507 files 67 entities in 12 files become 145: 60,635 circles and
  225,873 arcs before, 60,616 and 225,970 after, with the curves and lines replaced unchanged
  (the parts are held to the minimum sweep by the whole they make; without that, 31 parts of
  under 25 degrees went back to curves). Six of the files have a reference DXF (`tr211`, `tr23`,
  `tr41c`, `tr47`, `tr50`, `tr53`, all MicroArts at 1:30). None of their 53 joined entities is an
  entity of the reference; of the 116 parts that replace them, 115 are a reference `ARC` with the
  same centre (within 0.05 mm on the paper) and ends (within 1.5 degrees), 58 of them `DASHED1`
  where the part is dashed and 57 `CONTINUOUS` where it is solid, with none the other way round.
  The last is two solid strokes that meet, joined as before. In `tr50` the reference circle of
  radius 28 about (2371.25, 1935.00) is a `CONTINUOUS` arc from 212.39 to 327.61 degrees and a
  `DASHED1` arc from 327.61 to 212.39; the read gave one circle and now gives a solid arc from
  212.38 to 327.62 and a dashed one from 327.61 to 212.39. The other six files have no reference
  (five Fowler sheets and one iText file): each of their 13 circles is now a solid arc and a
  dashed arc, and one arc of three strokes is two solid arcs and the dashed one between them,
  which is what the pages draw. Nothing that a reference draws as one entity was split, and
  strokes of one pattern still join. The width stays out of the key: with it, 12 more circles in
  6 files come apart (the Fowler sheets' two pens). 1,046 of
  the 286,586 fits, in 41 files, are dashed (`PDF.ArcFit.dash`).

Not done here: ellipses and elliptical arcs were not recovered when this was written (see "Typed
recovery" below, which does), though an ellipse that is nearly round is cut into circular arcs where
it is round to the tolerance in pieces of 25 degrees or more (a 150 by 140 ellipse of twelve curves
gives several arcs of different radii, each within the tolerance of the curve, where the 45 degree
floor gave fewer; three to one gives none); a circle drawn as
two strokes of different layers or colours is not joined, nor, since 2026-12-24, one of
different dash patterns, which is two entities on purpose (the corpus has none: a join that ignored
layer and colour changed nothing over 589 files, so the key stays); a flattened arc with an odd
chord at an end is taken without that chord, which stays a line (not for a run the grid
allowance took, see the next section); a run that starts with many
chords and goes on to curves, or a circle of curves and finely flattened chords, is missed or cut
at the chords (1,058 misses above the noise floor, 10 of them of 25 degrees or more, so no rule is
worth it); a very large radius drawn with coarse rounding is not taken (no unrecovered reference
has a radius over 1,000 mm on the paper, and `--max-radius 20000` gains 12 references and loses 1);
tolerances were set on TECS and `PDFs/` and are options (`PDF.ArcFitting`), not measured on other
writers. What the grid allowance leaves of the chords the rules rejected is in the next section.

### Arcs not recovered, remeasured

`pdfprobe arc-misses` (2026-11-25) writes a row for each reference circle or arc no fit matched,
placed on the paper by the placement `arc-pairs` found and matched within 0.5 mm (its default
bound), with what the page draws along it and at its ends (`--look <pdf> --refs <n,...>` prints the geometry round chosen ones), and a row for each
fit. `Scripts/arc-misses-summary.py misses <before.tsv> <after.tsv>` and `bands <fits.tsv>` make the
tables below from them. Over the 326 pairs, 150,833 of the 364,776 had no fit before the curve
floor was lowered, and 134,018 after (remeasured 2026-12-11; "before" is the same build run with
`--min-curve-sweep 45`):

| What the page has along the arc | before | after | above the noise floor, after |
|---|---|---|---|
| nothing (not printed, or another version of the sheet) | 20,179 | 20,071 | 11,589 |
| curves that lie on the circle | 32,777 | 20,997 | 19,460 |
| 8 or more chords in one piece that lie on it | 12,914 | 12,912 | 10,164 |
| chords that lie on it, no 8 in one piece | 24,131 | 24,069 | 7,455 |
| curves and chords | 2,181 | 1,690 | 1,335 |
| geometry along it, not wholly on the circle | 58,651 | 54,279 | 11,423 |

The noise floor is a paper radius of 20 steps of the writer's coordinate grid: 0.71 mm for Acrobat
PDFWriter, whose grid step is 0.035 mm (it rounds to 0.1 point), and 0.42 mm for Distiller (step
0.021 mm); MicroArts and the other writers are taken to have none. At the floor one grid step is 5
percent of the radius. (2026-12-18: the grids found in the PDFWriter files are 0.042 and 0.085 mm,
not 0.035, so the floor is 0.85 and 1.7 mm for them; the script keeps its constants so that the
tables stay comparable.) What it showed:

- Under 45 degrees is 41 percent of the 150,833 (62,245), not four in five.
- More than half are below the noise floor (72,592 of the 134,018 after). The arcs Acrobat PDFWriter missed
  have a median radius of 0.3 mm on the paper, against a grid of 0.035 mm. That is a limit of the
  file, not of the method, and no rule recovers them reliably.
- 20,071 are not drawn by the page, in few files (`dt71`, `es05`, `ec23`, `rinjikus` and `c5000x`
  hold almost half of the 20,179 before), on reference layers such as `_0-5____6`, `_0-a_` and
  `_0-1_`.
- That leaves 61,426 above the floor, of which 11,589 are not drawn. The other 49,837: 19,460 are
  curves, 15,884 of them too short for the floor (7,420 at 15 to 25 degrees, 8,464 under 15) and
  3,576 of 25 degrees or more that the fitter rejects (not looked into); 10,164 are 8 or more
  chords in one piece on the circle that the fitter rejects (cause not found; a looser step ratio
  and tolerance take some of them); 7,455 are chords on the circle with no 8 in one piece; 1,335
  are curves and chords; and 11,423 are arcs the page draws as part of longer pieces or off the
  circle (not looked into).

**Some of those misses are the matching, not the reader (2026-12-18).** `compareArcs` gives each
fit to the one nearest reference arc, so a reference drawn twice, or concentric ones, leave all but
one of them unmatched though the page has them and a fit lies on each. `arc-misses` now counts, for
each unmatched reference arc, the fits that meet the match (centre and radius within the bound,
angles overlapping) and were taken by a nearer one (the `shadowed` column of `--misses`; the
`misses` summary gives the table without them). Of the 134,018, 14,578 are shadowed (6,845 of the
61,426 above the noise floor), and the table without them is (counted with the pairing as it was
before issue 68, "The pairing of a fit with a reference arc" below, which moves which of the
arcs of one circle has the fit):

| What the page has along the arc | after, not shadowed | above the noise floor |
|---|---|---|
| nothing | 19,818 | 11,387 |
| curves that lie on the circle | 15,105 | 14,669 |
| 8 or more chords in one piece that lie on it | 12,611 | 10,129 |
| chords that lie on it, no 8 in one piece | 22,374 | 7,026 |
| curves and chords | 1,081 | 1,058 |
| geometry along it, not wholly on the circle | 48,451 | 10,312 |
| total | 119,440 | 54,581 |

Of the curves above the floor, 632 sweep 25 degrees or more (the 3,576 above were mostly shadowed,
and 14,037 are under 25 degrees, which the floor leaves alone), and of the curves and chords only
10 do: the rest of that row is under 15 degrees. So the rows with something to gain are the chords,
the 8 or more in one piece and the part of the last row that is chords the writer rounded.

**The open gaps, ranked and closed where the corpus paid (2026-12-18).** The gaps the Not done list
named, by the reference arcs each accounts for (326 pairs, above the noise floor, not shadowed,
54,581 in all):

| Gap | Reference arcs | What was done |
|---|---|---|
| Chords the rules reject | 10,129 with 8 or more chords in one piece on the circle (4,392 of 45 degrees or more), and part of the 10,312 not wholly on it | The grid allowance above: 7,987 more references recovered, none lost |
| A run of chords then curves | 1,058, 10 of 25 degrees or more, 750 under 15 | Nothing: below the floors, not the rule |
| A circle of two layers or colours | 0 (a join keyed on nothing changed no fit in 589 files) | Nothing to join |
| An odd chord at an end | 0 missed (the arc is found, a chord short) | Taken in for runs held to the grid, which improves the ends |
| A very large radius | 0 over 1,000 mm; 6 between 500 and 1,000 | Nothing: `--max-radius 20000` gains 12, loses 1 |

The grid allowance took 7,987 references that no fit matched (the chords class 12,912 to 7,924
before the noise floor), all but 630 of the 4,392 of 45 degrees or more, and added 8,254 fits, 98.1
percent of them matched (all Acrobat PDFWriter; the grids found were 0.042 mm for 6,674 of them and
0.085 mm for 1,580). What is left of the 5,331 above the floor with 8 or more chords in one piece:
4,920 are PDFWriter's, 4,555 of them under 45 degrees (2,529 under 25), and 411 Distiller's. The
sweep floor for chords stays at 45 degrees: `--min-sweep 30` on top gains 1,225 references and
1,464 fits, 127 of them unmatched (8.7 percent, against 1.9 for the allowance itself), and changes
Distiller's mixed arcs.

The odd chord at an end changes no match, since the arc was already found. A run held to the grid
tolerance now takes in the shorter chord next to either end (`gridAbsorbEndChords`) when it is no
longer than the run's longest, no other arc took it, it runs the same way round, and the radius
moves by no more than a step. Over the 326 pairs 1,334 of the 31,004 PDFWriter fits end one or two
chords later (1,253 by one, 81 by two); of those, 1,179 end more than 0.005 mm nearer the
reference arc's end and 12 farther, and for the 7,740 matched new chord arcs the end error falls
from a median of 0.049 mm to 0.045, a 90th percentile of 0.196 to 0.105, and a mean of 0.187 to
0.151 (paper; `pdfprobe arc-pairs --table`, `endpointError`; the pairing of issue 68 moves 1 of
today's 12,778 PDFWriter arcs on arcs, so these stand). Radius and centre error do not move
(median and 90th percentile 0.0133 and 0.0525, 0.0196 and 0.0622 mm), and no fit gains or loses a
match. Applied to every run of chords, with no grid, it touched iText's exact flatteners as well
(one sheet went from 13 to 47 joinable pairs and 32 more arcs) and has no reference there, so it is
limited to the runs the grid let through. Over the whole corpus the arcs are 245,203 and 245,202
before and after, and the joinable pairs (arcs that meet on one circle and are not joined)
698 and 800: the 102 are halves of circles in PDFWriter files whose ends now meet and whose joined
run is not taken (not looked into).

What was tried and set aside, against the reference by the same matching (bound 0.5 mm), measured
on 2026-12-17 and 18 over the 326 pairs; the fits are new fits against the 248,028 before:

| Trial | Result |
|---|---|
| Chord tolerance 0.006 mm | no reference gained, 353 new fits, all unmatched |
| Chord tolerance 0.02 mm | 39 references, 986 new fits, 941 unmatched |
| Step ratio 3 | no change; with tolerance 0.02: 714 references, 4,385 new fits, 3,464 unmatched |
| Chord tolerance 0.06 mm and step ratio 5 | 3,545 references, 6,854 new fits, 2,849 unmatched |
| Tolerance 0.02 and 0.03 mm for curves | 1,053 and 1,478 references lost (arcs merged), 197 and 215 gained |
| The grid allowance for curves | 35 references gained, 65 lost |
| The grid allowance for chords at Distiller's grid (0.021 mm) | 1,591 unmatched new fits against 68 matched |
| Grid tolerance 0.7 steps, radius 20 steps | 1,433 references, 53 unmatched new fits |
| Grid tolerance 1.0, radius 10 (taken) | 7,987 references, 157 unmatched of 8,254 new fits |
| Grid tolerance 1.2, radius 10; 0.9, radius 6 | 8,248 and 8,318 references, 158 and 179 unmatched: the gain flattens near 1.0 |
| Chords of one step allowed | 52 references more, 27 more unmatched fits |
| Joining arcs of different layer or colour | no change |
| `--min-sweep 30` on top of the allowance | 1,225 references more, 127 more unmatched fits |

Global loosening fails on precision because what it admits is mostly the locally round pieces of
polylines (small radii, Distiller's own polylines); knowing the grid is what separates a writer's
rounding from them.

What was tried and set aside earlier, against the reference by the same matching (bound 0.5 mm),
measured on 2026-11-25 and not repeated since:

| Rule | Result |
|---|---|
| Take a short arc where a line leaves its end smoothly (within 3 degrees, polyline neighbours counted) | Arcs of curves under 45 degrees: 83 percent confirmed with a tangent end, 79 without; chords 37 and 35, and only 21 chord arcs have a tangent end at both. Not a lever. |
| Tolerance 0.03 to 0.08 mm for curves and chords | Acrobat PDFWriter +78 matches; Acrobat Distiller 179,219 fits fall to 174,452 |
| Step ratio 3 and tolerance 0.05 mm | Acrobat PDFWriter 22,750 fits to 25,010, and unmatched 838 to 1,472 |
| Every floor lowered, with tolerance 0.05 and step ratio 3 (sweep 20 and 5 chords; sweep 8) | 257,564 fits, 96.5 percent matched; 271,008, 94.1 percent |
| Chords under 45 degrees (tolerance 0.05, ratio 3) | confirmed 17 percent at 8 to 12 degrees, 35 at 12 to 15, 47 at 15 to 20, 59 at 20 to 25, 58 at 25 to 30, 38 at 30 to 35, 34 at 35 to 45 |
| Curves only, by sweep | 35 percent at 8 to 12, 51 at 12 to 15, 70 at 15 to 20, 91 at 20 to 25, 96 at 25 and above |

### Curves: a B-spline fit and a test of a circle (spike, 2026-12-17)

The question was whether there is a better method than fitting arcs: fit a B-spline to a stroked
chain by sampling, tell a true circular arc from a curve that is not one, and say how well the
radius is known. The code is `Sources/OCCTSwiftPDF/Curves/` and `pdfprobe curve-study`,
`curve-census` and the run columns of `arc-misses`; `Scripts/curve-summary.py study|runs|fits`
makes the tables below. It was started on 2026-11-26 on the branch under PR #11 and brought up to
`main` (dimensions, OCR text, tvOS dropped) on 2026-12-17; every figure here is measured on that
pipeline, with the placements `arc-pairs` finds, over the 326 TECS pairs (`--exclude-layer
ADD_LINE`) and the 47 files of `PDFs/`.

What the spike holds:

- `CircleTest` fits the best circle to the points of a chain and regresses what is left over, as a
  function of arc length, on 1, t, t^2, t^3 and t^4. The cubic and quartic terms are what a circle
  cannot have: they are read as a chi square (two degrees of freedom, 9.21 the 1 percent point) and
  as the largest change of curvature along the chain as a fraction of the circle's. A chain is taken
  for a circle if the terms are not significant or the curvature varies by under 5 percent (the
  second covers a chain so well measured that a tiny real change is significant). It also gives the
  radius's standard error from the noise of the coordinates and where the vertices lie round the
  circle (`RadiusUncertainty`: the inverse of J^T J for the geometric fit).
- `BSplineFit` is a least-squares clamped cubic B-spline through ordered points, parameters
  corrected to the nearest point of the spline, a knot added where it is farthest off.
- `CurveStudy` draws arcs of ellipses of known shape the way a writer does (Bezier curves, or
  chords every 6 degrees), rounds every point to a writer's grid and runs the fit and the test over
  placements, beside the existing recovery with its floors lowered to 10 degrees.
- A defect, fixed on 2026-12-17: a vertex a writer repeats makes a step of no length (no sweep, a
  zero chord-length parameter) and counts as a measurement twice. `DistinctPoints` takes it out
  before `BSplineFit`, `CircleTest` and the run stats read a chain.

**The corpus has no non-circles to score.** `pdfprobe curve-census` over the 456 PDFs of
`tecs-pairs/` that have a paired DXF or JWW (the 326 the arc figures use are those whose reference
the placement finds): 82,766 circles, 356,352 arcs, 70 elliptical entities (23 ellipses and 47
elliptical arcs, all from Acrobat PDFWriter and Distiller, none within 2 percent of round), and no
splines. As on 2026-11-26. Recall on curves that are not circles can only be measured on the
synthetic study.

**The 865 rows with no stats were runs with a repeated vertex, and they are the harder ones.** Of
the 10,164 reference arcs the page draws as 8 or more chords in one piece on the circle, above the
noise floor, 867 had no stats before the fix (865 on 2026-11-26) and 77 have none after it (70 are
runs of 8 chords and 6 of 9 that have too few once the repeats are out, and one, in `2120.pdf`, 24
chords over 16 degrees, was not looked into). The 789 rows the fix reads are not like the rest:

| | before the fix | no repeated vertex | repeated vertex taken out | all measured |
|---|---|---|---|---|
| rows | 9,297 (9,301 on 2026-11-26) | 9,298 | 789 | 10,087 |
| residual over 0.003 mm (the gate of a run of chords) | 100% | 100% | 100% | 100% |
| step ratio over 1.5 | 99.8% (99.9) | 99.8% | 92.3% | 99.2% |
| taken for a circle by the test | 99.0% (99.0) | 99.0% | 62.2% | 96.1% |
| `|radius error|` over sigma, sigma 0.03 mm and over: median, p99 | 0.44, 2.46 | 0.44, 2.46 | 1.22, 7.38 | 0.47, 3.76 |

So the findings of 2026-11-26 hold on the rows they were made on, to the digit, and do not hold on
the rows the defect hid: there, the test takes 62 percent, and the radius's sigma is too small
(median error 1.2 sigma, where a right sigma gives 0.67). Those runs are shorter in chord
(the longest chord is 6.6 grid steps, median, against 10.6; 15 chords against 23) and 659 of the
789 are Acrobat PDFWriter's, so the rounding of a vertex may depend on its neighbours' more than
independent noise does. That is a reading, not something measured. Every one of the
10,087 trips a gate of the existing recovery (residual over 0.003 mm on all; step ratio over 1.5 on
99.2 percent; none passes all three), as before. By sigma, over all measured, |error| over sigma:
sigma under 0.003 mm median 4.5 (404 rows), 0.003 to 0.01 median 1.5, 0.01 to 0.03 median 0.58,
0.03 to 0.1 median 0.55, 0.1 and over median 0.43: below 0.01 mm the reference's own floor (about
0.017 mm, as before) dominates, and the figure does not say how good the sigma is there.

**The synthetic study** (`pdfprobe curve-study`, seed 7, 540 cells of 48 placements: radii 5, 20
and 80 mm, sweeps 20 to 300 degrees, aspect 1 to 0.6, grids 0, 0.0212 and 0.0353 mm). Share of
placements taken for a circle, test / existing recovery, at Acrobat Distiller's grid (0.0212 mm; the
other grid is in the table `Scripts/curve-summary.py study` prints), radii pooled. The test needs 8
distinct points, so a run of 4 or 5 chords (20 and 30 degrees) has none:

Drawn as curves:

| sweep (degrees) | circle | aspect 0.95 | 0.90 | 0.80 | 0.60 |
|---|---|---|---|---|---|
| 20 | 100 / 100 | 100 / 100 | 100 / 100 | 85 / 100 | 76 / 90 |
| 30 | 100 / 100 | 99 / 100 | 75 / 100 | 63 / 81 | 48 / 57 |
| 45 | 100 / 100 | 77 / 97 | 44 / 57 | 37 / 44 | 17 / 26 |
| 90 | 100 / 100 | 11 / 12 | 6 / 6 | 0 / 3 | 0 / 0 |
| 180 | 100 / 97 | 0 / 0 | 0 / 0 | 0 / 0 | 0 / 0 |
| 300 | 100 / 93 | 0 / 0 | 0 / 0 | 0 / 0 | 0 / 0 |

Drawn as chords every 6 degrees:

| sweep (degrees) | circle | aspect 0.95 | 0.90 | 0.80 | 0.60 |
|---|---|---|---|---|---|
| 45 | 99 / 0 | 71 / 0 | 48 / 1 | 28 / 0 | 15 / 0 |
| 90 | 99 / 0 | 12 / 0 | 5 / 0 | 1 / 0 | 0 / 0 |
| 180 | 100 / 0 | 0 / 0 | 0 / 0 | 0 / 0 | 0 / 0 |
| 300 | 100 / 0 | 0 / 0 | 0 / 0 | 0 / 0 | 0 / 0 |

- On curves the test and the existing recovery agree on circles (100 percent) and the test is
  stricter on ellipses (aspect 0.9 over 45 degrees: 44 against 57 percent). A short arc of an ellipse
  within about 10 percent of round cannot be told from a circle at this grid, by either; the
  radius's sigma is what says so (at 5 mm, 7 percent of the radius at 20 degrees and 0.3 percent at
  90). From 90 degrees on, an ellipse of aspect 0.8 or less is taken by under 3 percent, by either.
- On chords the existing recovery takes no circle of 45 degrees or more on a grid (its 0.003 mm
  tolerance is under the grid's rounding: 0 percent of 6-degree chord circles at 0.0212 mm), and
  the test takes 99 to 100 percent of them. That is the gain, and the cost is the false accepts at
  short sweeps above: 48 percent of aspect 0.9 at 45 degrees, 12 at 90.
- With no grid (noise 0.0005 mm) fewer ellipses pass for circles: aspect 0.95 at 45 degrees 33
  percent, at 90 none. How far a circle is told from an ellipse is set by the writer's noise.
- Radius sigma, error over sigma for circles (aspect 1) at 0.0212 mm, by radius 5, 20 and 80 mm,
  median/p90 (a right sigma: 0.67/1.64). Chords: 0.34 to 1.13 median, 1.0 to 2.0 p90 over every
  sweep and radius. Curves of 20 to 90 degrees (one curve, so sigma is from all its sampled points):
  0.13 to 0.81 median, 0.87 to 2.3 p90. Curves from 180 degrees (two or more, sigma from the
  vertices): 0.31 to 2.0 median, 1.1 to 2.7 p90, worst at the largest radius where the Bezier
  circle's own error (2.7e-4 of the radius per 90 degrees) is more than the noise. So the sigma is
  calibrated for chords and for curves up to a floor, and it is the study's, with the noise put in.

**A sampled B-spline does not beat the curves it samples.** For an ellipse of aspect 0.8 and 20 mm
radius drawn as exact curves (grid 0, tolerance 0.002 mm), the fit has 4, 4, 5, 7, 12 and 20
control points for 20, 30, 45, 90, 180 and 300 degrees, where the curves as drawn have 4, 4, 4, 4, 7
and 13. A chain of four exact curves of an ellipse (a = 90, b = 54 points) needs 22 control points
to stay within 0.008 mm of its samples, against 13 as drawn. At the grid's noise (tolerance 4
sigma, 0.024 mm) it has fewer (4, 4, 4, 5, 7, 9), at the cost of a median error of 0.011 to 0.021 mm
from 90 degrees on. So a sampled fit smooths where the tolerance lets it and does not compress exact
curves; for chains of Bezier curves the spline that is exactly the curves exists without sampling
(`BezierChain`: a double knot where two meet with one tangent, a triple knot at a corner), with
`3k + 1` control points, one fewer for each smooth joint (ten for an ellipse of four curves).
The sampled fit is for what has no curves to start from, a polyline that a writer flattened.

**The prototype** (as measured here, it was opt-in on `PDF.ArcFitting` and the defaults left every
output as it was. That is history: `splineChains` and the rest are on by default now, and
`--noise producer` is the same as no `--noise`, which reads the file's own grid first; see
`typed-pairs.md`):

- `coordinateNoise: Double?` (default `nil`): the standard deviation of a coordinate on the paper.
  With a value, each `PDF.ArcFit` has `radiusSigma`, the standard error of its radius from the
  noise and the run's vertices (not the points sampled along a curve; `nil` for a run with under
  three vertices, which is one curve). It changes no entity.
- `splineChains: Bool` (default `false`): each chain of two or more Bezier curves that no circle or
  arc took, in one subpath, is one spline (`BezierChain`), tagged `FITTED`, and listed in
  `FittedDrawing.chains` (`PDF.CurveChain`) with its circle test.
- `pdfprobe arcs` and `arc-pairs` take `--noise <mm|producer>` and `--spline-chains`.

Measured on it: with the options off, the fits table of `arc-misses` over the 326 pairs (248,028
fits), `arcs` over `PDFs/` and `digest` are identical to the build before the prototype. With
`--spline-chains` over `PDFs/`: 1,943 chains of 7,266 curves, so 7,266 splines become 1,943 (the
splines left in the drawing go from 8,690 to 3,367), control points 23,741 to 23,154, and the same
3,284 circles and 12,889 arcs. The test takes 75 chains for a circle that arc recovery left, 1,808
not, and cannot run on 60 (no circle fits them). Its chi square and sigma are not calibrated
for a chain: the samples along a Bezier are not independent measurements.

`radiusSigma` against the reference (`arc-pairs --noise producer --table`, 158,245 matched fits
with one; there is no fit from chords in TECS): from curves, Acrobat Distiller 25 to 90 degrees,
|error| over sigma has median 0.09 to 0.37 (sigma is large: one or two curves have two or three
vertices, and the control points are information the vertices leave out); 90 to 180 degrees 0.88
(p90 2.7); 180 degrees and over 1.7 (3.3), and for circles drawn as curves and chords together 5.1
(its sigma is 0.003 mm, under the reference's floor). Acrobat PDFWriter's circles have a median
error of 0.049 mm and a sigma of 0.005 mm, since its circles are 0.03 to 0.05 mm smaller than the
CAD's (see above), which no noise model of the file can know. MicroArts, whose coordinates are
exact: 0.07 to 0.17. Ghostscript and PDF-XChange, taken as exact, have a median of 22 and 7.5: their
grids are not known. So the sigma is right where the noise is right and the reference can
resolve it, and says nothing about a writer's systematic error.

**Proposal for wiring it into `fittedDrawing()`** (nothing here is decided):

1. `radiusSigma` on `ArcFit` (done in the prototype). Make the noise come from the file: a table
   by producer for the writers with a known grid (the two Acrobat ones), or the grid read off the
   content stream's own coordinates, so the caller need not supply it.
2. One SPLINE per chain that is not a circle (done for chains of curves). For a chain of chords
   that is not a circle, use `BSplineFit` with tolerance of 4 sigma and a corner test (a turn over a
   limit between two chords is a corner and ends the chain), which the prototype does not do.
3. Take a chain for a circle by `CircleTest` where the legacy gates reject it (all 10,087 above-floor
   runs of 8 or more chords trip them, and 96.1 percent pass the test), with the radius's sigma
   attached and a floor under which it does not decide (a sweep, or sigma over the radius: at 5
   mm, 7 percent of the radius at 20 degrees and 0.3 percent at 90).
4. Where it goes: `ArcFitting` (two properties, done), `ArcFit` (one, done), `Page+ArcPlan`
   (about ten lines to compute the sigma, done), `Page+Drawing.build` (the chain, done), and for
   item 3 the accept step of `ArcRecovery` and `ArcJoining`, which the prototype does not touch
   (another branch works there).

Open choices for the user:

- Whether the test replaces the gates for chords, or sits beside them. It takes the 99 percent of
  the circles the gates reject on a grid, and 48 percent of aspect 0.9 at 45 degrees, 12 at 90.
- Where the noise comes from: the caller, a table by producer, or read from the file. A wrong
  producer's noise gave a median of 7 to 22 sigma.
- Whether to give a single curve a sigma: from all its samples the study found it calibrated up to
  90 degrees (median 0.13 to 0.81), but the samples are not independent.
- A floor under the sigma for a Bezier's own error at large radii, and for the repeated-vertex runs,
  where it was too small (1.22 median).
- Chains of chords as splines: a corner rule, and a tolerance.
- A chain the test takes for a circle (75 of 1,943 on `PDFs/`): an arc, or a spline with a verdict.
- The API: two properties (as here), or one option that holds the noise and what to do.
- On by default, and the digests to show it.
- A corpus with real ellipses and splines to score recall on non-circles; TECS has 70 ellipses and
  no splines, so none of the recall figures here is on a real writer's non-circle.

### Typed recovery by default (2026-12-18)

`fittedDrawing()` with its default options now types what it recognises: a circle or arc as
`CIRCLE`/`ARC`, an ellipse or elliptical arc as `ELLIPSE`, a smooth curve as ONE spline, the rest
as lines. Before, a chain of Bezier curves was a spline each and a run of chords stayed chords
unless one circle fitted it. The motive is OCCTSwiftIO, which turns the drawing into BRep edges
one to one by entity type; conversion stays there, and this package still links only SwiftDXF and
Apple's frameworks. `drawing()` is the unrecovered read and is unchanged: `pdfprobe digest` over
the 589 files is byte for byte the one before (md5 936d3425...).

**Order and noise.** After arc recovery (the tolerances above, unchanged), `Page+CurvePlan.swift`
reads what is left, a stretch at a time, where a stretch is cut at every corner: two curves are
one stretch where the turn at the joint is under 10 degrees (`cornerDeg`) and what the rounding of
the coordinates explains (1.5 grid steps over each handle, in quadrature; the step is the noise's
grid, or the rounding the page's own smooth joints show where that is coarser, see
[typed pairs](typed-pairs.md), "Joints of curves"); two chords where the turn is under 24 degrees
and the rounding. Order: ellipse, circle or arc by the calibrated test,
one spline. The noise of a coordinate, `grid / sqrt(12)`, comes from the grid found in the
subpath, else the grid most of the page's subpaths share, else the producer's table (Acrobat
PDFWriter 0.0353 mm, Distiller 0.0212 mm), else 0.0005 mm. A grid finer than a few microns is an
exact writer's. The brief put the caller's value last; it is first here (`coordinateNoise` wins
when set) because a value set is a value meant.

**Splines.** A chain of curves with every joint smooth is ONE spline, exactly the curves (a double
knot at each joint), where the joint is smooth to within the rounding the handles are first set
along one tangent (the mean of the two weighted by the squares of the handles' lengths, so a
control point moves by at most the turn times the shorter handle, reported as
`CurveChain.adjustment`; 2,772 of 19,669 chains moved one). Over the 589 files: 19,669 chains
replacing 52,428 curves, control points 176,953 to 145,370. A run of 24 or more distinct chord
vertices that no arc or ellipse took, with no corner (read over windows of ten grid steps, so
the rounding cannot hide one), that turns 20 degrees or more from end to end, is one spline within
three noises (of 1.5 times the rounding) of every vertex: 5,370 splines replacing 263,763 chords
with 25,521 control points, the farthest 0.097 mm from a vertex. (The bound at the vertices was
later found to let a spline swing away between two of them; it is now also held between them, see
[typed pairs](typed-pairs.md), "A spline between its vertices".) False smoothing, scored by
`pdfprobe smooth-census` over the 326 TECS pairs (2,847 runs; 502 have reference line segments
along them): a vertex of the reference that turns by over 25 degrees and over three times its
neighbours' median turn lies inside 6 (0.21 per cent, all Distiller, none of 2,409 Acrobat
PDFWriter). The first version of the corner rule, which read a joint from its two chords, hid
corners under the rounding allowance, which at grid-scale chords is over 25 degrees: it smoothed
5,053 runs and 93 had a reference corner (1.84 per cent, Distiller 5 per cent); reading over
windows removed the cause. It is on by default for that reason, and `smoothChords: false` turns
it off.

**Circles by the test.** A chain of curves that `CircleTest` takes for a circle, or a run of chords
on a coarse grid (0.04 to 0.09 mm) whose chords average at least one step, becomes a circle or arc
with `decidedBy == .test`; 1,931 fits over the pairs, 1,897 (98.2 per cent) matching a reference
circle or arc (699 from curves, 687 matched; 1,232 from chords, 1,210). The chord route is limited
to coarse grids on measurement: tried on every grid it made 3,276 fits of which 1,627 matched; by
grid, 0.0212 mm (Distiller) 22 per cent, 0.042 mm 83, 0.085 mm 97; by chord over grid step, under
1 step 8 per cent, from 1 step 97 to 100. Radii are reported with `radiusSigma` from the same
noise, which is now always set.

**Ellipses.** `EllipseFit` is a direct least-squares fit (Halir and Flusser) refined on the
distance by Levenberg-Marquardt; `EllipseTest` takes a stretch for an ellipse only if (1) the fit
leaves nothing the noise does not (chords: a chi square within three standard deviations of its
degrees of freedom, and every vertex within 3.5 noises; curves: the arc recovery tolerance), (2)
the best circle leaves a lot more (the improvement, in noises squared, is 25 or more, a two
degree of freedom chi square of about one in a million; for curves the circle is over twice the
tolerance off), (3) the ratio is between 0.25 and 0.97, (4) the stretch closes or sweeps 100
degrees of the parameter in one direction, and (5) the semi-minor axis is at least
`minimumEllipseSize` (100) units of 1.5 noises. A chord run's noise is read at 1.5 times its
rounding: the corpus's reference arcs are off by 1.56 times the rounding's standard error at grids
of 0.01 to 0.03 mm, and a 140 vertex ellipse on Jw_cad's 0.085 mm grid leaves a chi square 1.64
times its degrees of freedom. The arcs the tolerances took out of an ellipse are released when each
lies wholly inside it.

The synthetic study (`pdfprobe ellipse-study`, chords on three grids, aspects 1 to 0.4): a circle
(aspect 1) was taken in none of the cells (chords and curves, three grids, three radii, five
sweeps, 48 placements each); ellipses of aspect 0.95 to 0.4 were taken from a 180 degree arc up at
94 to 100 per cent, under 90 degrees at 0 to 3 per cent (the sweep rule); aspect 0.99 never, and
aspect 0.97, at the edge of the limit, a quarter to a third. Fitted ratio and semi-major are within 0.2 per cent of the
truth. The study of shapes that are no ellipse (superellipses of exponent 2.2, 2.5 and 3, chords on
grids of 0.0212, 0.0353 and 0.0847 mm, semi-major 0.3 to 40 mm) is what set the size rule. By the
semi-minor axis in units of 1.5 noises, a true ellipse is taken 64 per cent under 25 units, 91
from 25, and every time from 50; shapes that are no ellipse are taken 62 per cent under 25 units,
36 from 50, 11 from 100 and 2 from 150. At exponent 2.5 alone: 16 per cent from 50, none from 100.
So below about 100 units an ellipse is a guess, and the prior (365,000 circles and arcs against
70 elliptical entities in the references) says to leave it as what it is. 100 is the choice where
the evidence does not settle one number: at 50 units recall is the same and false typing is three
times as much; at 150 false typing falls from 11 to 2 per cent but real ellipses of 100 to 150
units are given up.

On the corpus: over the 589 files, 3,847 ellipses (785 whole, 3,062 arcs; 715 from chains of curves
and 3,132 from runs of chords, replacing 87,362 segments). Against the 62 reference ellipses and
elliptical arcs of the pairs (`pdfprobe ellipse-census`; the 70 of the curve census less those on
layer ADD_LINE): none is found. Their semi-major axes are 0.1 to 2.6 mm on the paper (median about 0.5)
and every one is drawn by Acrobat PDFWriter as chords at 0.035 to 0.085 mm, so each is under
100 units (3.7 mm of semi-minor at 0.085 mm; 1.3 mm at 0.0353); the default says no to all of them, and before the
size rule the census found one, dd50a (a 1.88 by 1.25 mm ellipse on the 0.085 mm grid), which at
34 units is a guess the rule exists to refuse. Of the 232 ellipses recovered in the pairs, 0
coincide with a reference ellipse; 214 lie on reference lines or polylines (the writers draw the
same chords the DXF has), 4 on a reference circle or arc, 14 on neither. So recall against the
corpus is 0 of 62 (all too small to tell from other ovals) and the precision of the recovered
ellipses cannot be scored here: the corpus has no ellipse large enough to read. The synthetic
study is the evidence that a large one is taken and a circle is not.

**Against the circle recovery before it** (326 pairs, `arc-pairs`, same placements): fits 256,282
to 257,760, matched 244,370 to 246,232, unmatched fits 4,072 to 3,688, reference circles and arcs
with no fit 126,031 to 124,342; over the 589 files circles 69,777 to 70,199, arcs 245,202 to
249,366, joinable pairs 800 to 861. The 1,931 fits by the test are the gain (1,897 matched); the
unmatched fits fall (3,448 before curves were read at the tolerance for the size of an ellipse;
the difference is arcs of small ellipses of curves, which the size rule leaves to arc recovery).

**Left as it is, and why.** Arcs the test could take from chords on the finer grids (Distiller):
22 per cent matched, left as a spline or chords. Elliptical arcs under 100 degrees, and ellipses
under 100 units: left as splines or chords. A real polyline stays lines. `curve-census` counted 70
reference ellipses; the writers draw them small.

### Line types (2026-12-24)

Until now a drawing said nothing of how an entity was stroked: `entityLineTypes` was empty and the
table had no line type, so a hidden (dashed) line could not be told from a visible one except
through `PDF.ArcFit.dash`, on circles and arcs only (issue 37). `drawing()` and `fittedDrawing()`
now give every stroked entity a line type name and the drawing a record of each pattern, in the
shape a DXF read has them. The rules (the name, the period, the phase, the scale) are on the
[components page](../components/index.md), "Line types"; what follows is what was measured.

**The geometry did not move.** `pdfprobe digest` (a hash of every entity and identity of every
page's `drawing()`) is the same for all 953 files of the corpus before and after, and so is every
line of `pdfprobe arcs` over them (72,232 circles, 266,216 arcs, 9,703 ellipses, the chains and
the smoothed chords). Only the line types are new.

**What the corpus draws** (`pdfprobe line-types`, every page of the 953 PDFs that open; lengths in
millimetres on the paper): 2,858,926 stroked entities in `drawing()`, 77,589 of them dashed, in
429 files; 12.4 per cent of the stroked length. There are 130 distinct names. The commonest are
`PDF_3000_2000` (50,310 entities; the hidden line of the synthetic pairs), `PDF_8000_2000_2000_2000`
(5,568; their centre line), `PDF_993_794` (4,657), `PDF_5080_1016_1016_1016` (3,663),
`PDF_1270_635` (3,495) and `PDF_706_706` (2,150; MicroArts, Jw_cad's dashed line). By producer the
split is sharp: the two Acrobat printer drivers almost never write a dash array (Distiller 209
dashed entities of 1,402,173 in 314 files, one file; PDFWriter 133 of 767,367 in 175 files, one
file), and every other writer with a drawing in the corpus does where the sheet has a dashed line
(MicroArts 20 of 35 files, Quartz, cairo, LibreOffice, Adobe PDF Library, iText, SolidWorks).

**Against the references** (`pdfprobe line-type-pairs --exclude-layer ADD_LINE`, the 326 real
pairs, first page, `fittedDrawing()` at the defaults). Each stroked entity is matched by
coordinates with the reference geometry it lies along (points every 0.25 mm along it, reference
geometry of ONE line type within 0.2 mm of 80 per cent of them, the reference placed by the
comparison's fit, its block references expanded), and its line type is set beside the
reference's, resolved through the reference's layer table where the entity says `BYLAYER` or
nothing. "Ambiguous" is an entity with a solid and a dashed reference line type both along it
(one drawn over the other), which the reference does not settle. "Partial" has reference
geometry along 80 per cent of it but no one line type along that much. "Reference line type
unknown" would be an entity on reference geometry whose line type has no record in the
reference's table; there is none (a column of zeros, left out of the table).

| Producer | Pairs | Entities | Matched | Agree: both solid | Agree: both dashed | Disagree: solid on a dashed reference | Dashed on a solid reference | Ambiguous | Partial | Unmatched |
|---|---|---|---|---|---|---|---|---|---|---|
| Acrobat Distiller | 173 | 1,056,740 | 973,554 | 810,758 | 0 | 162,796 | 0 | 71,481 | 57 | 11,648 |
| Acrobat PDFWriter | 116 | 387,939 | 377,726 | 375,633 | 0 | 2,093 | 0 | 424 | 2 | 9,787 |
| MicroArts PDF Exchange Project | 35 | 100,097 | 99,626 | 97,629 | 1,997 | 0 | 0 | 178 | 0 | 293 |
| GPL Ghostscript | 1 | 1,805 | 1,805 | 1,805 | 0 | 0 | 0 | 0 | 0 | 0 |
| PDF-XChange Viewer | 1 | 2,076 | 2,076 | 2,076 | 0 | 0 | 0 | 0 | 0 | 0 |
| All | 326 | 1,548,657 | 1,454,787 | 1,287,901 | 1,997 | 164,889 | 0 | 72,083 | 59 | 21,728 |

The table was first taken with a looser rule (80 per cent of the points by reference geometry of
a kind, solid or dashed, summed over line types; a reference line type with no record counted as
solid). Under the rule above 439 of Distiller's entities moved from ambiguous to both solid (their
dashed cover was two line types, neither along enough of them) and 59 from unmatched to partial;
no agreement or disagreement of a dashed entity moved, and no entity lies on a reference line
type without a record.

The references are DXFs (311 pairs) and Jw_cad files read through SwiftJWW (15 pairs, all from
the Acrobat drivers); the pair set has no DWG reference. 323 of the 326 references have at least
one line type record with a pattern. The three that have none are Jw_cad files (`2120`, `h15a`,
`h15b`) whose every line type resolves to a record without a pattern, and all of the PDF's
entities there are solid too, so they add nothing to either side of the dashed count.

- **Where the file has a dash array the read is right.** All 1,997 dashed entities that match
  (MicroArts) lie on a dashed reference entity, and each has a pattern of the same shape as the
  reference's, a plain dash on a plain dash and a chain on a chain: `PDF_706_706` on `DASHED1`
  (1,775), `PDF_6350_1058_1058_1058` on `CENTER2` (109), `PDF_4939_1058_1058_1058` on `CENTER1`
  (77), `PDF_2117_2117` on `DASHED2` (36). In `Igata.pdf`, `LINE p1:op13:0`, 46 mm,
  `PDF_4939_1058_1058_1058`, lies on reference `LINE` 10, `CENTER1`. No entity of any producer
  is dashed where the reference is solid.
- **The lengths do not agree for these, and why was not looked into.** The period on the paper
  is 0.565 of the reference's at the middle (0.48 to 0.85), taking the reference's pattern times
  its `$LTSCALE` times the placement's scale. The references are the DXFs Jw_cad exported, and
  whether the lengths of their `DASHED1` and `CENTER1` records are meant to be those of the
  printed sheet is not known, so on these pairs the kind of pattern is checked and its size is
  not. On the synthetic pairs, where the DXF's pattern is what the writers were given, the ratio
  is 1.000 for every one of 44,839 ([typed pairs](typed-pairs.md), "Line types").
- **The one kind of disagreement: a dashed line drawn as solid strokes.** 164,889 entities, all
  from the two Acrobat printer drivers, are `Continuous` and lie on a dashed reference entity:
  the driver was handed each dash as a stroke of its own and wrote no dash array. They are in 273
  of the 289 Acrobat pairs (Distiller 164 of 173, PDFWriter 109 of 116) and make 245,196 mm, 5.77
  per cent of the matched length over all pairs (Distiller 8.81 per cent of its own, PDFWriter
  0.18). Per file the share has a median of 4.9 per cent and reaches 20.5; it is over 1 per cent
  in 170 files and over 10 in 48. For Distiller they lie on `2点鎖線A` (85,429), `1点鎖線A`
  (51,818), `CENTER1` (12,689), `破線B` (9,285), `DASHED2` (1,376) and `DASHED1` (1,167). In
  `au13.pdf` the lines `p1:op1168:0` (1.59 mm), `p1:op1172:0` (0.63 mm) and `p1:op1176:0`
  (3.20 mm) are dashes of reference `LINE` 215, `CENTER1`; in `c10.pdf` the polylines
  `p1:op3523:0`, `p1:op3531:0` and `p1:op3539:0` (0.08 to 0.13 mm, a few chords each) are dashes
  of reference `CIRCLE` 1017, `DASHED1`. By default each stays the short `Continuous` line it is
  in the file; "Dashed lines drawn as strokes" and "Dashed circles and arcs drawn as strokes"
  below measure the recovery that is an option (issues 41 and 44).
- **Without a reference** the same thing is counted by `DashRuns` in `pdfprobe line-types`: four
  or more `LINE` entities that follow one another along one straight line with even gaps. Over
  the corpus 271 of 953 files have such a run (12,429 runs, 112,952 mm, 1.00 per cent of the
  stroked length; Distiller 167 of 314 files and 2.88 per cent, PDFWriter 92 of 175 and 0.33, and
  outside Acrobat one Nitro Pro file, two iText files and one JUST PDF file). It is a floor: on
  the pairs it finds 50,731 of the 164,889 (31 per cent; dashes of a curve, runs of under four
  and dashes not written in order are not found), and 1,114 entities it takes lie on a solid
  reference entity (2 per cent of what it takes there).
- **Ambiguous, partial and unmatched.** The 72,083 ambiguous entities are nearly all Distiller's
  (71,481), the writer whose sheets are full of dashes drawn as strokes; they, the 59 partial and
  the 21,728 unmatched (1.4 per cent of the entities) were counted and not examined one by one,
  so what share of the ambiguous are dashes too is not known.

Not verified: a dash set through `gs` (`/ExtGState /D`) is not read (issue 40), and no file of the
corpus sets one (a census of the graphics state dictionaries of the first 20 pages of each of the
953 files found none with `/D` or `/LW`), so nothing above tests it. The dash phase is not read,
so nothing checks where along an entity the dashes fall. A page's `/UserUnit` is not read (a unit
is taken as 1/72 inch); none of the 2,426 pages of the 953 files sets one, so nothing tests that
either. One file has a dash length that lies on a half micrometre (`[12 4.5]` points, 4.5 being
1587.5 micrometres; three strokes of a PowerPoint export), which float noise named
`PDF_4233_1587`; such a length now goes up whichever side of the half arithmetic leaves it, and
the file's line type is `PDF_4233_1588`. The corpus has 130 names before and after the
canonical form (a period reduced, a start chosen and zero gaps joined on the rounded lengths) and
the counts of the 25 commonest are the same; the full list was not kept from before, so that no
other name moved is not shown. Their periods are of 2 lengths (81 names), 4 (39) and 6 (10): none
is over the 12 a name spells out. Five names are dotted lines, a dash of no length
(`PDF_0_529` on 23 entities and four more on one each), kept as the dot a DXF pattern has;
whether a dot shows depends on the line cap, which is not read. A transform that scales unevenly gives
the dash the mean of the two scales, which was not measured against a renderer. The line type of
multi-page files was compared on the first page only.

### Dashed lines drawn as strokes (2026-12-24)

(The `arc-pairs` counts of this part were run with `--exclude-layer ADD_LINE`, which it did
not say: "Two sets of counts one fit apart" below.)

`PDF.ArcFitting.dashedLines` (issue 41) takes a run of short solid strokes for the one dashed
line it is. It is off by default, for the reason the last table gives. Everything here is on the
326 pairs of "Line types" above, with the same comparison (`pdfprobe line-type-pairs`, now with
`--dashes off|marked|merged`), so an entity is counted as dashed on a dashed reference entity by
where it lies, not by how it looks.

**How the strokes are written (measured first, on all 164,889 entities).** 79 per cent are a
`LINE` and 21 per cent a `POLYLINE`. The dashes of one line are written one after another, in
order along it, with nothing between them: Distiller writes them as the subpaths of one path,
PDFWriter as a path each. The last dash of a line is often a polyline of three points, the last
doubled or a device step beside the one before, so a dash has to be a straight polyline as well as
a line. The gaps within one line are equal to a step of the page's grid. The lengths are not one
pattern per sheet: the application that drew these sheets fits ONE period of its line type to
each segment (a long dash, a short one and a long one for a chain line; a long, two short and a
long for a two-dot chain line; plain dashes cut at both ends), so most dashed lines are three or
four strokes whose lengths scale with the line, from 0.02 to 10 mm.

Two things decided the design. Taking strokes that only lie along one line with even gaps,
whatever their order in the file, found mostly solid lines broken where others cross them; the
order in the file is what tells a dashed line apart, so a run is entities one after another. And
the equal gaps and the order still leave rows of short lines that are not dashes (the rungs
between two rails, a line broken at its crossings); what separates those is that their ends are
met by other geometry and the ends of dashes are free.

**Result, in entities.**

| | off | `.marked` | `.merged` |
|---|---|---|---|
| entities | 1,548,657 | 1,548,657 | 1,443,477 |
| matched to a reference entity | 1,454,787 | 1,454,787 | 1,367,691 |
| both solid | 1,287,901 | 1,287,586 | 1,287,586 |
| both dashed | 1,997 | 120,279 | 33,433 |
| of those, the same kind of pattern | 1,997 | 113,767 | 31,640 |
| solid on a dashed reference | 164,889 | 46,607 | 46,607 |
| that, in length | 245,196 mm, 5.77 % | 79,185 mm, 1.86 % | 79,185 mm, 1.83 % |
| dashed on a solid reference | 0 | 315 (324 mm) | 65 (315 mm) |
| ambiguous | 72,083 | 72,083 | 55,265 |
| partial | 59 | 59 | 60 |
| unmatched | 21,728 | 21,728 | 20,461 |
| pairs with an entity solid on dashed | 273 | 260 | 260 |

36,401 dashed lines are recovered from 141,581 strokes: Distiller 36,114 from 140,381 (its
solid on dashed goes from 162,796 to 45,624, from 8.81 to 2.84 per cent of its matched length),
PDFWriter 283 from 1,184 (2,093 to 983), and 4 lines of 16 strokes in one MicroArts file. Of the
strokes, 118,282 lie on a dashed reference entity (72 per cent of the 164,889), 315 on a solid
one, and the other 22,984 are ambiguous, partial or unmatched there. `.merged` puts 36,401 lines
in place of the 141,581 strokes, so the drawing has 105,180 entities fewer; its "both dashed" is
smaller than `.marked`'s because one entity now stands for a whole line, as in the reference.

**Dashed on solid: every case.** 124 of the 36,401 recovered lines have a stroke on solid
reference geometry (315 strokes; 41 lines wholly). They are of four kinds, and none was looked at
as a picture: what is said of each is what the reference holds at those coordinates.

- *The reference pairs poorly with the sheet* (107 lines, 262 strokes): `ec33.pdf` (51 lines,
  100 strokes on solid), `ec34.pdf` (45, 95) and `dt71.pdf` (11, 67). In these three pairs more
  than half the entities are unmatched with the recovery off (3,542 of 6,143, 2,829 of 5,636 and
  3,086 of 4,682), so the reference is not the sheet's geometry there. The lines of `dt71.pdf`
  are chain lines of 12 to 95 strokes (1.5 mm dashes, 0.3 mm dots and gaps): of their 600
  strokes 67 lie on something solid, 96 on a dashed entity, 422 on nothing, 13 are ambiguous
  and 2 partial. Those of `ec33.pdf` and `ec34.pdf` are of 3 and 4
  strokes, a long, one or two short and a long, 0.02 to 2 mm, lying on `CONTINUOUS` reference
  lines. Whether these are wrong is not settled by these references.
- *The reference draws each dash as a line of its own* (10 lines, 37 strokes): `c5000x.pdf`
  (four lines of four 0.9 mm strokes 1.225 mm apart, `p1:op1601:0`, `p1:op1625:0`,
  `p1:op1649:0`, `p1:op1673:0`), `c6000.pdf` (`p1:op3272:0`, four strokes of 4.1 to 5.1 mm, gaps
  0.9), `c7000.pdf` (`p1:op1309:0`, `p1:op2539:0`, four strokes each), `dd13r.pdf` and
  `dd13t.pdf` (`p1:op7338:0`, `p1:op5857:0`: three strokes of 8.467 mm, gaps 2.286) and
  `en43.pdf` (`p1:op12007:3`, three of 5.78 mm, gaps 4.83). Each stroke lies on a solid
  reference `LINE` of its own length: the row was drawn as separate lines. These are the
  false positives in the sense of the reference, and the recovery cannot tell them from a line
  type: evenly spaced equal strokes with free ends are what a dashed line is.
- *One solid reference line under all the strokes* (4 lines, 13 strokes): `ohyn61-2.pdf`
  (`p1:op9389:0` and `p1:op9402:0`, four strokes of 0.5, 1.0, 1.0 and 0.55 mm with 1.0 mm gaps,
  on one `CONTINUOUS` reference `LINE`) and `dd20-1.pdf` (`p1:op7234:0`, `p1:op7294:0`, four
  strokes each, 5 on solid and 3 unmatched). The sheet shows dashes where the reference has a
  solid line.
- *One end stroke on the solid line beside a dashed one* (3 lines, 3 strokes): `tr26.pdf`
  `p1:op7454:0`, `tr29.pdf` `p1:op12470:0` and `dt44.pdf` `p1:op4441:0`. Three or two strokes
  lie on a dashed reference line and the long stroke at one end on the `CONTINUOUS` line that
  continues it.

With `.merged` these are 65 entities, since a merged line is one entity and one that lies
mostly on dashed geometry is counted there. The 315 strokes are 0.27 per cent of the strokes
the recovery places on a dashed reference, and the 53 that are not in the three poorly paired
sheets 0.04 per cent. That is not none, which is why the recovery is an option and off by
default.

**What is still solid on a dashed reference (46,607 entities, 79,185 mm).** The study model
the recovery was written from (a script over a dump of the same entities; it leaves 46,696, 89
more than the shipped code) sorts what it leaves so:

| what | on a reference | entities | length |
|---|---|---|---|
| straight stroke in no run of three | `ARC` | 12,828 | 4,808 mm |
| straight stroke in no run of three | `LINE` | 12,812 | 53,398 mm |
| straight stroke in no run of three | `CIRCLE` | 8,865 | 2,336 mm |
| straight stroke in a run that was refused | `LINE` | 6,361 | 6,815 mm |
| polyline that is not straight | `LINE` | 2,718 | 6,193 mm |
| polyline that is not straight | `ARC` or `CIRCLE` | 2,624 | 5,305 mm |
| straight stroke in a run that was refused | `ARC` or `CIRCLE` | 458 | 71 mm |
| spline or fitted arc | any | 30 | 30 mm |

So the dashes of circles and arcs are about 24,800 of what is left. The straight recovery does
not attempt them: a dash of a curve is a chord or a short polyline, and telling a dashed circle
from a ring of short lines needs its own measurements, which the next section has. The 12,812 strokes on a `LINE` that are in no run of three are most of the length (53 m, 4 mm
a stroke): a dashed line of one or two strokes, or dashes with something drawn between them. One
period fitted to a short segment can be two strokes, and two strokes with a gap show nothing
that a broken line does not; how the 12,812 divide between the two was not counted. The
refused runs were sorted on 44 of the pairs: of 241 refused runs that lie on a dashed reference,
200 (616 strokes) are refused because their ends are met (a dashed line that other lines cross
at its dashes), 33 as a short stroke each side of a long one, 7 for want of a period and 1 for
its gap.

**What the recovered lines are, and three choices measured.** By the study model (36,408
lines), 17,923 are a long dash and a short one in turn, 15,676 a long dash and two short ones,
2,805 plain dashes, 3 have two long dashes to a period and 1 a long dash and three short; 21,719
are of three strokes, 12,984 of four and 1,705 of more.

- *Two whole dashes and a cut one* (5, 5 and 2 mm) are taken as plain dashes: 80 lines, whose
  strokes lie 219 on a dashed reference entity, 18 ambiguous, 3 unmatched and none on a solid
  one. The three lines with two long dashes to a period (`L L s`) have all 20 strokes on a
  dashed one. So neither is refused, and a period is not asked to be one long dash and the
  short ones.
- *Something painted between two strokes ends the run*: another entity, and also a fill, an
  image or a text, by their operator indexes, since those are not among the entities or come
  after them. So does a change of Form XObject. Adding the three took no line away on the
  pairs: no file has fewer lines than before them, and the counts moved only by the three
  lines the next point adds, in two files. No dashed line of
  the pairs has a fill between its dashes or spans forms, then, and the rules are there for
  the row of strokes with arrowheads or figures between them that is not a dashed line.
- *A short stroke each side of a long one* is told by the same comparison as every other
  length (the tolerance and 3 per cent), where a first version went by the tolerance alone
  and refused three dashes of 10, 10.3 and 10 mm; that is the three lines and nine strokes.
- *A stroke of no length* reaches the drawing as a `LINE` of no length and, in this version,
  ended a run. This point said that none of the 1,548,657 entities of the pairs is one, and so
  that the case was not met. That was wrong: 4,300 `LINE`s of no length are among them, in 181
  of the 326 sheets, and the count missed them because it was read from `compareLineTypes`,
  which skips an entity of no length. "Strokes of no length among the dashes" below has what
  they are and what is done with them.

**Names.** The recovery names a line type from the measured period, to two significant figures.
Because the sheets fit one period to each segment, the sizes vary continuously and the names
with them: 15,187 names over the 326 pairs, counted sheet by sheet (87 a sheet for Distiller's),
for 36,401 lines. The period over the reference pattern's has a median of 0.010, for the same
reason and because of the reference lengths ("Line types" above): the size of a recovered pattern
says how long the line is, not which line type the draughtsman chose. The kind does: of the
120,279 both dashed with `.marked`, 113,767 have as many lengths in the period as the reference
pattern has.

**Reads that must not change.** With the option off nothing moves: `pdfprobe digest` over the
953 files of the corpus gives the same counts and hash for every file as before the change (it
reads `drawing()`), `line-type-pairs` the same line for each of the 326 pairs, and `arc-pairs`
the same output to the byte. With `.merged`, `arc-pairs` is still the same to the byte: 257,793
fits, 246,292 matched, 7,840 circles on a reference point, 3,661 unmatched fits, 124,323 of the
364,776 reference circles and arcs with no fit, and the same errors. No circle or arc is made or
lost by taking the strokes away, since a stroke that became part of a circle is no longer a
straight solid `LINE` when the recovery looks. On the 364 synthetic PDF and DXF pairs, whose
writers all use the dash operator, `.merged` recovers no line (0 from 0 strokes), the line
types stay 44,839 dashed on dashed and 0 disagreements either way, and `pdfprobe typed` prints
the same tables with it as without.

Not verified. The dashed-on-solid cases were read from the reference's coordinates and line
types, not looked at, so which of the 124 a draughtsman would call wrong is not known. The
bounds (three strokes, the gap between 0.12 and 1.5 of the longest stroke, half of the inner
ends free, 2.2 grid steps) were chosen on these pairs, which are one family of sheets from one
drawing application through two printer drivers: no other writer that draws its dashes as
strokes was measured, and the corpus outside the pairs has no reference to count against. The
synthetic pairs' writers use the dash operator, so they test only that nothing there is taken.
A dashed line in a form XObject or under a transform that shears was not tried. Multi-page files
were compared on the first page only.

### Dashed circles and arcs drawn as strokes (2026-12-24)

(The `arc-pairs` counts of this part were run with `--exclude-layer ADD_LINE`, which it did
not say: "Two sets of counts one fit apart" below.)

The same option now takes the dashes of a circle or an arc for the one `CIRCLE` or `ARC` they
are (issue 44). The pairs, the comparison and the reading of "dashed on solid" are those of the
section above, and the option is still off by default. `arc-pairs --dashes merged` adds the
second measure: each circle or arc recovered from dashes against the reference's circles and
arcs, by centre, radius and ends.

**How a dash of an arc is written (measured first).** Of the 46,607 entities the straight
recovery leaves solid on a dashed reference, those on a reference `ARC` or `CIRCLE` are a `LINE`
or an open `POLYLINE` of chords on the page's grid, about two in three a polyline of three to
eight vertices; 14 are a `SPLINE` and none is an `ARC` the arc recovery fitted, since a dash of
a few degrees is under what it takes for an arc. The dashes of one arc are entities one after
another, as a line's are, with equal gaps, and the pattern is again one period to a segment
(`L s L`, chains). Of the circles and arcs recovered below, the radius has a median of 2.0 mm
and a twentieth are 0.25 mm or less, so a dash is often a few grid steps long and says nothing
about its circle: the circle has to come from the run. Distiller draws a circle in pieces and cuts the dash across each seam into
two strokes that meet at one point (a gap of exactly nothing); joined, they are the dash the
pattern has (0.36 and 0.157 mm make the 0.52 mm long dash). PDFWriter's 116 pairs give no arc:
none of its strokes is recovered as one.

**What was tried and what the bounds are from.** A first version took three dashes, as a line
needs, and did not join the strokes at a seam: it recovered 3,427 circles and arcs, 294 of them
(8.6 per cent) matching no reference circle or arc, and put 31 on solid reference geometry. Of
the 480 it made of three strokes, 104 matched nothing, and 26 of the 31 on solid were of three
strokes: three chords lie on many circles. So a circle or arc needs four dashes
(`minimumArcDashes`). With four and the seams joined (2,544 circles and arcs, 160 matching
nothing), the unmatched went by how well the run says what its circle is. By the standard error
of the radius over the radius: 2 per cent unmatched under 0.005, 4 from 0.005 to 0.01, 9 from
0.01 to 0.02, 19 from 0.02 to 0.05 and 68 above. So the radius must be known to 2 per cent
(`maximumArcRadiusError`). Among the runs that pass that, 15 of the 35 that rise between two
and three tolerances off their chord match nothing and 4 of the 48 between three and four; 15
of the 31 with a radius under three tolerances and 2 of the 30 between three and four. So the
rise and the radius must each be three tolerances. Run again with three dashes under these
bounds, the recovery makes 181 more arcs, of which 63 match nothing and 26 are on solid
reference geometry, so four stays.

Three things were changed after review, and the tables below are with them. A run that is no
circle's whole is tried again without a dash or two at its ends that are off the circle of its
middle (a stroke is taken on a looser test than the run must pass, so the first dashes of a
line an arc runs into could spoil the run). A segment counts as lying along a run's circle, and
so as not meeting a dash's end, only where its middle is on the circle as well as its ends,
which a flat between two lands of a round is not. Together they add 38 circles and arcs, 25 of
them matching a reference circle or arc and 13 not, and take 7 away, 6 of which matched
nothing; which of the two took each away was not separated then, and is below ("The retry
without the end dashes, by itself"). And the bound for a whole circle was
measured: with what may be left open after the last dash set to 1, 1.5, 2 and 3 gaps, 1.5 and 2
give the same result, at 1 six circles of the reference (25 or 26 dashes each in `es15.pdf`,
left 1.57 gaps open) become arcs, and at 3 seven arcs of the reference (in `el06.pdf`,
`en24.pdf`, `en26.pdf` and `en52.pdf`, the nearest left 2.44 gaps open) become circles. It
stays at two; an arc truly open by between one and two gaps would be taken for a circle, and
the pairs have none.

**Result, in entities** (`line-type-pairs`; "before" is the straight recovery alone, which
`--no-dashed-arcs` still gives to the byte).

| | `.marked` before | `.marked` | `.merged` before | `.merged` |
|---|---|---|---|---|
| entities | 1,548,657 | 1,548,657 | 1,443,477 | 1,425,440 |
| matched to a reference entity | 1,454,787 | 1,454,787 | 1,367,691 | 1,351,751 |
| both solid | 1,287,586 | 1,287,584 | 1,287,586 | 1,287,584 |
| both dashed | 120,279 | 137,698 | 33,433 | 34,914 |
| of those, the same kind of pattern | 113,767 | 131,190 | 31,640 | 33,424 |
| solid on a dashed reference | 46,607 | 29,188 | 46,607 | 29,188 |
| that, in length | 79,185 mm, 1.86 % | 71,744 mm, 1.69 % | 79,185 mm, 1.83 % | 71,744 mm, 1.66 % |
| dashed on a solid reference | 315 (324 mm) | 317 (325 mm) | 65 (315 mm) | 65 (315 mm) |
| ambiguous | 72,083 | 72,083 | 55,265 | 53,235 |
| partial | 59 | 59 | 60 | 60 |
| unmatched | 21,728 | 21,728 | 20,461 | 20,394 |
| pairs with an entity solid on dashed | 260 | 260 | 260 | 260 |

2,230 circles and arcs are recovered (625 circles, 1,605 arcs) from 21,508 strokes, every one in
Distiller's sheets, whose solid on dashed goes from 45,624 to 28,205 entities (2.84 to 2.57 per
cent of its matched length). Of the strokes, 9,723 lie on a dashed reference `CIRCLE`, 7,767 on
a dashed `ARC`, 1,671 on a dashed `LINE`, 2,269 are ambiguous, 76 unmatched and 2 on a solid
`LINE`. The dashed lines are 35,786 from 139,725 strokes where they were 36,401 from 141,581:
615 lines (1,856 strokes) were pieces of an arc and are now in it, and no other line changed
(those with an entity on solid reference geometry are still 124). With the option
off, 164,889 entities were solid on a dashed reference; 135,701 of them now have a dashed line
type (82 per cent, from 72).

**Against the reference's circles and arcs** (`arc-pairs --dashes merged`, bound 0.5 mm on the
paper).

| | before | after |
|---|---|---|
| fits (circles and arcs the arc recovery makes) | 257,793 | 257,793 |
| fits matched | 246,292 | 246,292 |
| circles on a reference point | 7,840 | 7,840 |
| unmatched fits | 3,661 | 3,661 |
| circles and arcs from dashes | 0 | 2,230 |
| of those, matching a reference circle or arc in centre and radius | | 2,143 |
| of those, in shape and ends as well | | 1,959 |
| of those, matching nothing | | 87 |
| reference circles and arcs with nothing matching, of 364,776 | 124,323 | 122,295 |

"In shape and ends", the end errors and the references with nothing matching are with the
pairing as it was before issue 68 ("The pairing of a fit with a reference arc" below, which
has them with the rule as it is now).

Of the 2,143 that match, the radius is off by a median of 0.0021 mm (0.028 at nine in ten, 0.50
at most) and the centre by 0.014 mm (0.042, 0.48); 1,962 are within 0.05 mm in both and 2,081
within 0.1. 618 are a circle on a reference circle, 1,460 an arc on a reference arc, 62 an arc
on a reference circle and 3 a circle on a reference arc. Of the 1,460, both ends are within the
bound of the reference's in 1,341 (within a gap and 0.05 mm in 1,309; median 0.025 mm; an arc
stops at its last dash, so it may be a gap short); the other 119 are a piece of a longer
reference arc (31.9 mm short at most, in `rinjikus.pdf`), where the run was broken and only a
part showed a pattern. So 1,959 of 2,230 (88 per cent) are the reference's circle or arc in
centre, radius, shape and ends, 184 more are on its circle and cover a part of it or differ in
kind (the 119, the 62 and the 3), and 87 match no reference circle or arc. No fit is made or lost: the fits line of
`arc-pairs` is the same with and without the dashes.

**The 87 that match nothing, and the one on solid: every case.** None was looked at as a
picture; each is what the reference holds at those coordinates.

- *The reference holds the curve as dashed lines* (70 arcs: 60 whose strokes lie on three or
  more reference `LINE`s, 3 on two and 7 on one). The strokes are dashed in the reference too,
  so the line type agrees and the shape is not confirmed: the reference has no circle there.
  15 are in `el38.pdf` (one mark repeated: four or five strokes sweeping 185 to 208 degrees of a
  radius of 0.12 to 0.13 mm) and 16 in `es18.pdf` (four to eight strokes sweeping 35 to 103
  degrees of radii of 1.3 to 6.4 mm); the rest are one to six a sheet in 19 others. A curve the
  reference draws as lines may be an ellipse or a spline in the original, and a short piece of
  either fits a circle within the tolerance. These are the false positives in the sense of
  shape, 3.1 per cent of the 2,230, and the recovery cannot tell them from an arc. What the
  reference's dashes lie on was read later: an ellipse for at least 32 of the 70 ("The 70 arcs
  on dashed reference lines" below).
- *Every stroke ambiguous* (3): `en27.pdf` `p1:op8157:20` and `et06.pdf` `p1:op1667:10` and
  `p1:op1797:10`, five or six strokes sweeping 109 to 122 degrees of radii of 0.39 to 0.50 mm.
  Each stroke lies along more than one reference entity, so the reference settles neither the
  line type nor the shape.
- *On a reference arc, but not its circle within 0.5 mm* (7): six wide flat arcs
  (`en02.pdf` `p1:op6146:4`, `en09.pdf` `p1:op18573:41`, `en10.pdf` `p1:op14055:34`, `en11.pdf`
  `p1:op19163:37`, `rinjikus.pdf` `p1:op10339:0` and `p1:op14986:0`: four to nine strokes
  sweeping 12 to 24 degrees of radii of 11 to 107 mm, with a radius error of 0.2 to 0.7 mm by
  their own account, inside the 2 per cent allowed) and a circle of seven strokes in `et05.pdf`
  (`p1:op2794:7`, radius 0.15 mm). For the six the arc is right and its radius is loose;
  `radiusSigma` says by how much.
- *The reference pairs poorly with the sheet* (7): four in `ec33.pdf` and three in `ec34.pdf`,
  with no reference geometry along them at all. One of them is the only circle or arc with a
  stroke on solid reference geometry: `ec33.pdf` `p1:op2605:44`, a circle of 27 strokes of
  radius 2.647 mm, 2 of them on a `CONTINUOUS` reference `LINE` and 25 on nothing. Those two
  strokes are the whole of the change in "dashed on a solid reference" (315 to 317).

**What is still solid on a dashed reference (29,188 entities, 71,744 mm).** 20,822 lie on a
reference `LINE`, 7,517 on an `ARC` and 849 on a `CIRCLE`. Of the 8,366 on arcs and circles,
4,797 are on a reference arc with one, two or three such strokes left (2,702 arcs: fewer dashes
than a run needs, or what is left of an arc whose run was broken), 2,720 on an arc with four or
more (425 arcs), and 849 on 159 circles. 914 of the 3,286 reference arcs and circles that still hold a
solid stroke also hold dashed ones, so they were recovered in part. Why each of the others was
refused was sorted only on the first version, of the 7,793 strokes it left on arcs and
circles: the pattern or the free ends for about a third (most of those in three-stroke runs
such as a cut dash, a short one and a long one), unequal gaps or a gap of nothing for nearly
half (the seams, which are now joined), and the fit for under a tenth.

**Guards, and what stands against each thing that is not a dashed arc.** Marks that stand
across a circle (the centre marks of a ring of holes, the lines of a knurl or a hatch) are not
within the tolerance of one circle, vertex and chord middle; marks along a pitch circle, one to
a hole, are further apart than 1.5 of their length; the sides of a polygon end on its circle
and their middles do not; the lands of a round with flats have their ends met by the flats,
which are chords of their circle; the tips of gear teeth have their ends met by the flanks; a
row of strokes of no length is no run, since a run needs dashes that have length (below); text
is not strokes. Each has a test on
a hand-built PDF. None of them was found on the pairs, which is not evidence that the guards
are enough: the pairs are one family of sheets.

**Reads that must not change.** With the option off, `pdfprobe digest` over the 953 files gives
the same output to the byte as before the change, and so do `line-type-pairs` and `arc-pairs`
over the 326 pairs. With the option on and `--no-dashed-arcs`, `line-type-pairs` (`.marked` and
`.merged`) and `arc-pairs --dashes merged` are the same to the byte as before, so the straight
recovery is what it was. On the 364 synthetic PDF and DXF pairs, whose writers use the dash
operator, `line-type-pairs` is the same to the byte with and without `--dashes merged` as
before (no line, circle or arc recovered; 44,839 dashed on dashed, no disagreement), and
`pdfprobe typed` prints the same tables apart from its timings.

Not verified. No case was looked at as a picture. The bounds (four dashes, a rise and a radius
of three tolerances, the radius known to 2 per cent, two dashes at most left out at a run's
ends, a circle where two gaps or less are left)
were chosen on these pairs: one family of sheets, one drawing application, and in effect one
writer, since every recovered arc is Distiller's. The corpus outside the pairs has no reference.
Over the first three pages of each of its 953 files that can be read (one cannot) the recovery
makes 2,763 circles and arcs: 2,701 in Distiller's files, 17 in PDFWriter's, 40 in two files written by iText and 5 in one from an
AutoCAD plot driver. Those of the three other writers were not checked against anything. In
one of the iText files 24 arcs lie on one radius in two sets, the dashes of each as long as
the gaps of the other (2.09 and 2.47 mm), which is what a band drawn in two alternating colours
would give as well as two dashed arcs; which it is was not looked at.
The synthetic pairs' writers use the dash operator, so they show only that nothing there is
taken. Not tried: a dashed arc in a form XObject or under a transform that shears (a sheared
circle is an ellipse and is not attempted) and a writer that draws a dash as a Bezier curve.
Against a reference only the first page of each pair was compared; the count over three pages
above has no reference. The search is greedy, so a stroke that happens to precede a dashed arc
on its circle, in its style and at its gap is taken with it; no case was looked for. Where a
line run and an arc run share strokes and the line reaches past the arc, the arc is dropped
whole, where dropping one stroke might have kept it; how often that happens was not counted.

### Dashed ellipses drawn as strokes (2026-12-25)

Issue 57. Of the 2,240 circles and arcs that 0.8.0 recovers from dashes on the 326 pairs, 87
match no reference circle or arc, and most of those lie on dashed reference lines that are
themselves the dashes of an ellipse ("Strokes of no length among the dashes", below). Read
again by coordinates on 0.8.0's 87: 74 have dashed reference lines under their strokes and 13
have none (the issue counts 70 by the line-type match of each stroke, on 0.7.0's 87; that
count was not reproduced to the number). The references hold such an ellipse as 36 short
lines with a dashed line type, each a chord of 10 degrees of it, and never as an `ELLIPSE`:
all 62 of their `ELLIPSE` entities are solid.

**What the writer draws.** A dashed circle seen at an angle, dashed BEFORE it is squashed:
the dashes and gaps are even round the circle of the major axis and shorten along the curve
towards the ends of that axis by the axis ratio. On `es18.pdf` `p1:op1282:16` (semi-axes 3.78
and 2.09 mm, 25 dashes) the long dashes measure 1.31 to 1.33 mm, the short ones 0.26 to 0.30
and the gaps 0.35 to 0.41 as the parameter swept times the semi-major axis; along the strokes
the same long dashes are 0.75 to 1.32 mm and the gaps 0.21 to 0.38. So a test of equal gaps
along the curve refuses the run, and three or four dashes where it is flattest pass for an
arc of a circle.

**What is recovered** (`DashRecovery.ellipses`, on by default with the recovery; the rules
are in the components page). Dashes that go all the way round one ellipse, which no circle
fits within the tolerance, with a line type read in the parameter or, failing that, along the
strokes. On the pairs, `arc-pairs --dashes merged`:

| | without ellipses | with ellipses |
| --- | --- | --- |
| circles and arcs from dashes | 2,240 (632 circles), 22,160 strokes | 2,185 (630 circles), 21,837 strokes |
| matching a reference circle or arc | 2,153 | 2,150 |
| of those, in shape and ends | 1,971 | 1,970 |
| matching none | 87 | 35 |
| ellipses from dashes | 0 | 56, 837 strokes |
| of those, with the reference's chords round them | | 56 |
| lines from dashes (`line-type-pairs`) | 35,899, 140,650 strokes | 35,876, 140,579 strokes |

"In shape and ends" is with the pairing as it was before issue 68: with the rule as it is
now the 1,970 are 1,992 ("The pairing of a fit with a reference arc" below), and 1,999 with
reference arcs that meet end to end taken together ("Reference arcs laid end to end" below).

The figures are with the repeated-point fixes in (issues 56, 61 and 62, "A point written
twice inside a run"); without ellipses they are 0.8.0's but for the lines, which were 35,905
from 140,668 strokes. As first measured, before the rules on where a run ends (below), the
ellipses were 48 from 763 strokes and 36 circles and arcs matched nothing.

The 56 ellipses are in 16 sheets, all Distiller's. Each has 36 distinct ends of reference
chords on it (lines of the reference with both ends within 0.05 mm of the ellipse and no
longer than its semi-minor axis), leaving no more than 12 degrees of it bare; those ends are
0.010 mm from the recovered ellipse at the median of the medians and 0.039 mm at most. The
semi-axes agree with the conic through the reference's ends to 0.005 mm (3.780 and 2.092
against 3.779 and 2.091 on `es18.pdf`). Axis ratios are 0.44 to 0.63, semi-major axes 0.29 to
4.55 mm, 7 to 25 dashes; the largest distance of a vertex from its ellipse is 0.016 mm, and
the best circle through the same vertices is 0.07 mm or more from one of them (the tolerance
is 0.047). 47 show their line type in the parameter and 9 only along the strokes (small ones
of 8 to 10 strokes in `et05.pdf` and `et06.pdf`, where a step of the grid is a quarter of a
gap). 18 of the 837 strokes are the stroke of no length a writer draws where the ellipse
ends, on the start of its first dash.

**What the ellipses replace.** 44 of 0.8.0's circles and arcs, none of which matched a
reference circle or arc, and 23 of its lines (71 strokes), are pieces of the 56 and are gone;
no recovered circle or arc that matched shares a stroke with an ellipse. Of the 837 strokes,
517 have no line type without the ellipses (500 with length and 17 of no length) and 320 have
another name, that of the piece they were taken for. Outside the ellipses no stroke's line
type changes, none that has a line type without the ellipses is without one with them, and
no stroke is in two reports (each entity of each first page read `.marked` with `ellipses`
on and off, and counted).

**Where a run ends** (the rules are in the components page, "Where a run starts and ends").
A stroke joins a run by the gap before it alone, so as first written the search lost an
ellipse whose run went on into the strokes that follow it in the file: 8 ellipses of
`et06.pdf` (semi-axes 0.33 by 0.17 mm, 9 or 10 strokes each), which the rule that a run
which has come round ends where the next dash leads away now gives. All 8 have 36 reference
chord ends on them, 0.020 mm away at most. One was an arc of 6 strokes that matched nothing
(`p1:op2483:37`) and one a run refused for a circle (`p1:op1667:10`); the other 48 ellipses
are the same to the digit, and so is every other circle, arc and line from dashes. With
that one rule off the read is again the earlier one to the byte, so the other rules of the
review change nothing on these sheets: the retry from the last stroke of a run that was not
kept, the bound of three dashes on what a cut-back run is fitted to, the dashes a cut-back
run leaves to the next, and the settling of an ellipse against a line that lies under two
arcs (no stroke was in two reports before it either, on the first pages of the 460 PDFs
beside the references). Those four are shown by hand-built PDFs only.

**Where a run starts** (second review, 2026-12-25). Four more rules, again shown by
hand-built cases only: on the 326 pairs every output is the same to the byte as before them
(`arc-pairs` and `line-type-pairs`, off, `.marked` and `.merged`, the two tables, and the
digest), so the 56 ellipses and every other figure of this section stand.

- A run that is no ellipse's is cut where the next shape begins: an ellipse drawn after a
  dashed circle a matching gap away, or after three or more dashes of a line, was lost with
  the run it had joined (after the circle at gaps of 5 and 7 points of the five tried, after
  the line at four of the five headings tried). It is now found by the dash its last dash comes back to,
  of two that are asked: the first of the last turn of the directions, and the dash after the
  first corner.
- "Come round" was judged by the distance to the start alone. Over 14,080 ellipses built by
  rule (semi-major axis 0.3 to 20, axis ratio 0.25 to 0.97, 6 to 60 dashes filling 0.3 to
  0.8 of their share, five places for the first dash, even in the parameter and along the
  curve, with the tolerance of these sheets, 0.047), the search before this review returned
  8,689 whole and 188 cut short or in two (a flat ellipse of 16 dashes comes within a gap of
  its start after 7); with four dashes asked for and 12 dashes at most (7,680 ellipses),
  3,985 whole and 611 cut. Now 8,690 and 4,000 are whole and none is cut: a run has come round only where the
  directions have turned 1.1 half turns (the least over the whole ellipses of the sweep is
  1.17), and a dash leads away only where its direction says so as well as its distance.
- A run that was not kept leaves its last dash to the next, all its strokes, where it left
  the last stroke.
- A run that gave way to a run which then gave way itself keeps its strokes.

Not covered, and pinned by a test: an ellipse between the dashes of two lines of its style,
the first of which runs straight into its first dash (within 0.5 radians of its direction).

**A circle refused for an ellipse** (`ArcDashRun.isBetterAnEllipse`). The other unmatched arcs
are pieces of ellipses whose run does not go round, and for them the question is only whether
the circle should be claimed. The measure is the one the solid curves have: an ellipse fitted
to the run's vertices against the circle, as a chi square at 1.5 standard deviations of the
page's noise. On 0.8.0's 2,240, counting the improvement alone: 49 of the 2,153 that match
reach 25 and 2,064 stay under 5; of the 87 that match nothing, 45 reach 25. Nearly all of the
49 are on the five sheets with a fine grid (`el38.pdf`, `el21.pdf`, `en43.pdf`, `el03.pdf`,
`el02.pdf`), where the noise is the floor of 0.0005 mm and the vertices are 50 to 200 times
further than that from circle and ellipse alike: flattening, not noise. So the ellipse must
also leave no more than the noise does, and with that the rule refuses 11 runs that 0.8.0
took for a circle or arc and that are not inside a recovered ellipse:

- 8 that matched nothing: the circles `et03.pdf` `p1:op2176:45` and `et05.pdf`
  `p1:op2794:7` (radius 0.17 and 0.15 mm; the reference ends under them lie on ellipses of
  axis ratio 0.68 and 0.57, too small for the ellipse search), `es08.pdf` `p1:op3050:11` and
  `et06.pdf` `p1:op1797:10` and `p1:op1797:23` (pieces of ellipses that are
  not recovered whole), `ec10.pdf` `p1:op2062:44` and `p1:op2320:12`, and `ec20.pdf`
  `p1:op2604:19`.
- 3 that matched a reference arc, each badly: `el18.pdf` `p1:op5139:2` (radius 21.68 against
  22.03, the end 1.85 mm off, a vertex 0.090 mm off the reference arc), `es11.pdf`
  `p1:op3306:26` (8.45 against 8.54, the end 0.61 mm off, 0.065) and `p1:op3523:23` (0.219
  against 0.200, 215 degrees against 180, 0.088). Each runs past the end of its reference arc
  into the next curve, so the circle through all of it is neither.

Their strokes keep the line type and stay strokes: they are dashes of something, and the
reader no longer says of what. From 0.9.0 to 0.10.1 they had no report; each is a `PDF.DashedStrokes` in
`FittedDrawing.dashedStrokes` since ("The refused runs are reported", below). That costs 3 arcs that matched, with their
ends 0.2 to 1.8 mm off, for 8 circles and arcs that are not in the drawing.

**What is left: 35 that match nothing.** 15 marks in `el38.pdf` (radius 0.12 mm, four or five
strokes, a fine grid; the reference ends under them lie on no one conic within 0.025 mm); 7
in `ec33.pdf` and `ec34.pdf` with no reference geometry along them; 6 wide flat arcs
(`en02.pdf`, `en09.pdf`, `en10.pdf`, `en11.pdf`, `rinjikus.pdf` twice: 12 to 24 degrees of a
radius of 11 to 107 mm, no reference dash ends under them); 5 that are pieces of a reference
ellipse and are still given as arcs of a circle, their own vertices not telling at the page's
noise (`ec08.pdf` `p1:op5976:16`, `ec16.pdf` `p1:op2310:4`, `es05.pdf` `p1:op5702:26`,
with axis ratios within 0.43 to 0.59 in the reference; `ec14.pdf`
`p1:op2289:9` and `ec39.pdf` `p1:op4598:8`, with 0.93 and 0.91); and `ec39.pdf` `p1:op4727:7`
and `en01.pdf` `p1:op2767:10`, undecided. A lower bound on the improvement would take more of
the five and more of the 40 matching arcs that lie between 5 and 25, so 25 stays.

**Arcs of ellipses are not recovered.** With them let in (a run that sweeps 100 degrees of the
parameter or more) the search as first measured found 83 runs on one ellipse: 53 that go
round, of which 48 were taken, 3 have dash ends that other geometry meets and 2 show no line type
(`ec08.pdf` `p1:op5976:13`, `es08.pdf` `p1:op3050:11`: their gaps spread by more than the
tolerance), and 30 arcs of 101 to 293 degrees, 9 of them with a line type. Of those 9, 4 are
wrong (`en55.pdf` `p1:op1694:4` is a circular arc that matches its reference; `es03.pdf`
`p1:op10238:17` and `es04.pdf` `p1:op10707:28` are a line running into a small arc;
`ec13.pdf` `p1:op1729:44` is a polygon of lines), 2 in `ec27.pdf` are a quarter of a real
ellipse with axes of 1.04 and 0.38 mm where the reference has 1.23 and 0.43, and 3 in
`ec20.pdf` have five reference ends each, too few to say. So only the whole ellipse is taken,
which the dashes fix all round.

**Small ellipses are not recovered.** The minor axis must be three tolerances, as a circle's
radius must: 0.14 mm on these sheets. At two tolerances 30 more are found, all in `et05.pdf`,
of 6 and 7 dashes with semi-axes near 0.18 by 0.10 and 0.23 by 0.10 mm, each with 36
reference ends within 0.05 mm of it. That bound is half their semi-minor axis, so it confirms
little, and the floor was left where the circles have it. Their strokes stay dashed lines and
arcs as in 0.8.0, or plain strokes.

**The refused runs are reported (issue 72, 2026-12-25).** From 0.9.0 to 0.10.1 the 11 runs were the one
case of a line type that the recovery wrote on an entity that was in no report, so a caller
could not tell it from a line type the file states, nor which strokes were one run. Each is
now a `PDF.DashedStrokes` in `FittedDrawing.dashedStrokes`: the strokes, the pattern, the
circle that was refused and the reason, with no shape claimed. No entity, identity, count or
line type changes, in either mode. On the folder of the pairs (460 first pages, the 326 with
a reference among them), read with the option off, `.marked` and `.merged`: 163,327
entities have a line type in `.marked` that the read with the option off does not give the
entity of that identity, and 38,191 in `.merged`. Without the new list 74 of them, in each
mode, are in no report. With it none is, none is in two reports, no entity in a report has
the line type the file states, and each of the 11 runs names the strokes at its `entities`
(35,876 lines, 2,185 circles and arcs, 56 ellipses and the 11 runs).

The 11 are on 8 sheets and hold 74 strokes. Three things were weighed.

- *Recovering each as an arc of an ellipse* was measured and left: the reference does not
  bear it out. For each run an ellipse was fitted to its distinct vertices, and the ends of
  the reference's lines within 0.1 mm of its strokes were measured from that ellipse and
  from the circle refused (the reference holds a dashed ellipse as short lines):

  | sheet | run | strokes | degrees round the circle | axis ratio of the ellipse | reference ends | within 0.05 mm of the ellipse | of the circle |
  |---|---|---|---|---|---|---|---|
  | `ec10.pdf` | `p1:op2062:44` | 10 | 137 | 0.38 | 4 | 4 | 4 |
  | `ec10.pdf` | `p1:op2320:12` | 10 | 137 | 0.38 | 4 | 4 | 4 |
  | `ec20.pdf` | `p1:op2604:19` | 10 | 142 | 0.32 | 4 | 4 | 4 |
  | `el18.pdf` | `p1:op5139:2` | 4 | 45 | 0.62 | 0 | | |
  | `es08.pdf` | `p1:op3050:11` | 6 | 67 | 0.51 | 9 | 9 | 9 |
  | `es11.pdf` | `p1:op3306:26` | 5 | 55 | 0.61 | 1 | 1 | 1 |
  | `es11.pdf` | `p1:op3523:23` | 4 | 215 | 0.76 | 3 | 2 | 2 |
  | `et03.pdf` | `p1:op2176:45` | 7 | 360 | 0.67 | 36 | 36 | 33 |
  | `et05.pdf` | `p1:op2794:7` | 7 | 360 | 0.56 | 36 | 36 | 31 |
  | `et06.pdf` | `p1:op1797:10` | 5 | 109 | 0.51 | 25 | 24 | 20 |
  | `et06.pdf` | `p1:op1797:23` | 6 | 132 | 0.52 | 28 | 26 | 24 |

  Six runs have four reference ends or fewer, which confirm nothing, and three of those are
  the runs that go past the end of a reference arc into the next curve. Where there are
  nine or more, most of the ends lie within the same bound of the circle too, each run of
  `et06.pdf` has an end 0.06 to 0.07 mm off its ellipse, and the two that go all the way
  round are ellipses with a semi-minor axis of 0.13 and 0.10 mm, under the floor the search
  has, where 0.05 mm is a third to a half of that axis. So of the runs that are a piece of an ellipse only `es08.pdf` `p1:op3050:11` has every
  end near its ellipse and enough of them, and there the circle has them all as well: no
  run is confirmed as an arc of one ellipse.
- *Leaving the strokes `Continuous`* would take a line type from 74 strokes that 0.8.0 and
  every release since gave one, and they are dashes: `line-type-pairs` finds none of the 11 with
  an entity on solid reference geometry.
- *A report with no shape* changes no entity and gives the caller the list that was
  missing, so that is what was done.

Reads that did not change, by `pdfprobe` built from the commit before and from this one,
over the 326 pairs: `digest`, and `line-type-pairs` and `arc-pairs --detail` with the option
off, are the same to the byte; `arc-pairs --detail --dashes merged` and `line-type-pairs
--detail` with `--dashes marked` and `--dashes merged` are the same to the byte once the new
counts and lines are taken out (`dashes with no shape`, which both commands now print: 11
runs in 8 files from 74 strokes). One writer and one family of sheets, as for the rest of
this section; the hand-built PDFs of the tests are the only other case.

**Reads that must not change.** With the option off, `pdfprobe digest` over the corpus,
`line-type-pairs` and `arc-pairs` with its table over the 326 pairs give the same output to
the byte as 0.8.0. With the option on, the table of the fits from solid geometry is the same
to the byte: no fit is made or lost. With the option on and `--no-dashed-ellipses`,
`line-type-pairs` (`.marked` and `.merged`) and `arc-pairs --dashes merged` with both tables
are the same to the byte as 0.8.0, so `ellipses: false` is 0.8.0. All of that was measured
again with the repeated-point fixes merged in (issues 56, 61 and 62), against that branch
without the ellipses, and holds to the byte; the figures that follow are from then. In
`line-type-pairs` with the ellipses, `.marked`: 447 more entities are dashed on a dashed reference (137,951 to
138,398), as many fewer are solid on one (28,935 to 28,488, 71,727 mm to 71,647), and those
dashed on solid reference geometry stay 319; no ellipse has an entity on solid reference
geometry. On the 364 synthetic PDF and DXF pairs, whose writers use the dash operator,
`line-type-pairs` with and without `--dashes` and `pdfprobe typed` print what they printed
before, apart from timings. The typed read of the two largest sheets with `--dashes merged`
takes a tenth longer (0.92 to 1.01 s and 0.74 to 0.83 s of processor time): the strokes are
gathered a third time and each run that ends is fitted with an ellipse.

Not verified. No case was looked at as a picture. All 56 ellipses are on one family of
sheets through one printer driver (Distiller), in effect one writer and one way of dashing an
ellipse; whether another writer dashes along the curve, which the second measure is there
for, is shown only by a hand-built PDF. The reference confirms an ellipse by the ends of its
chords and not by an entity, and says nothing of the line type's period on an ellipse. The
refusal of a circle was measured on the same sheets, where the noise is one grid's; on a page
of another grid the bound of 25 was not measured. The corpus outside the pairs has no
reference. The first page of each pair was compared.

### Strokes of no length among the dashes (2026-12-24)

(The `arc-pairs` counts of this part were run with `--exclude-layer ADD_LINE`, which it did
not say: "Two sets of counts one fit apart" below.)

Issue 50. The two sections above say that no entity of the pairs is a `LINE` of no length.
4,300 are, in 181 of the 326 sheets (4,129 from Distiller, 168 from PDFWriter, 3 from
MicroArts), and 14 more are polylines of one repeated vertex, 4,314 in 183 sheets. The count of
none was read from `compareLineTypes`, which skips an entity of no length; what was concluded
from it (that a chain line with drawn dots "was not met") is withdrawn. Up to 0.7.0 such a
stroke ended a run, and with `.merged` it stayed in the drawing as a `LINE` of no length beside
the merged entity.

**What they are (measured first, on all 4,314).** By where each sits among the entities drawn
around it:

| Where | Count | What it is |
|---|---|---|
| On the end of the stroke before it | 785 | The end point of the entity, drawn again after its last dash |
| Within 10 mm past the stroke before, on its line or circle | 2,918 | The end point of a dashed entity whose pattern stopped in a gap or whose last dash was cut to nothing; for PDFWriter (145) also a dash that the grid rounded to nothing |
| On an end of the stroke after it, or before it | 101 | The start point of an entity, drawn first |
| Beside an arc or curve the typed read made of its own path | 492 | Mostly the same end points, the dashes there being fitted arcs; 154 are no stroke of the file's (139 by the first count; "Points a subpath repeats" below) |
| Apart from anything | 18 | Not sorted |

So nearly all of them are one thing: the writer draws the END POINT of a dashed entity as a
stroke of no length (`m` and `l` to one point), whether the pattern stops there in a dash, in a
gap or exactly at a dash's end. A dot of a chain line drawn so, which is what the issue
expected, was not found: 69 strokes stand a gap from a dash on each side, all PDFWriter's, 56
of them on small circles where the grid rounds a dash to nothing (the `c10.pdf` family) and
13 on lines, which were not told from dots. At the point itself the reference holds dashed geometry for
3,492 (2,374 dashed only, 1,118 dashed and solid both), solid only for 795 and nothing for 27.

**The rule.** A stroke of no length that follows a run in the file, in its style and on its
line or circle, is an entity of the run (`DashRecovery.zeroLengthStrokes`, on by default):

- on the end of the run's last stroke, it is more of that dash, and no dash of its own;
- the run's gap ahead, it is a dash of length 0 and the run goes on (a dash rounded or cut to
  nothing, or a dot; the pattern is read with it, so a period with a dot is named with its `0`
  as `PDF.lineTypeName(ofDash:)` names one);
- nearer than a gap ahead, or on the start of the run's first stroke, it is where the line or
  arc ends: the run ends there, and the merged `LINE` or `ARC` reaches to it.

It starts no run. A line needs two strokes that have length, a circle or arc four dashes that
have length, and whether dashes go all the way round is measured from the last one that has
length. The recovery searches twice, without such strokes and with them, and takes a run of the
second search only where every run of the first that shares an entity with it lies within it,
so no stroke that 0.7.0 gave a line type loses it. Three things were measured on the way:

- *Points simply let into the search* (a first version) lost 128 strokes that 0.7.0 had dashed,
  took 22 matched arcs away and added 22 that match nothing (in `el38.pdf`, three dashes and
  a point taken for a four-dash arc). Hence the two searches, and four dashes with length.
- *Three dashes with length and a point as an arc*: 4 of these matched a reference circle or
  arc and about 23 matched nothing, so an arc keeps its four.
- *Two dashes with length and a point as a line* (121 runs): of their 242 strokes 209 lie on
  dashed reference geometry, 30 are ambiguous, 1 matches nothing and 2 are on a solid
  reference line (one run in `ec34.pdf`, below). That is kept.

**Result, in entities** (`line-type-pairs` on the 326 pairs; it does not count entities of no
length, so the strokes of no length are counted apart below).

| `.marked` | 0.7.0 | Now |
|---|---|---|
| Dashed on a dashed reference | 137,698 | 137,963 |
| ... of the same shape | 131,190 | 131,246 |
| Solid on a dashed reference | 29,188 (71,744 mm) | 28,923 (71,719 mm) |
| Dashed on a solid reference | 317 (325 mm) | 319 (325 mm) |
| Ambiguous | 72,083 | 72,083 |
| Lines recovered, strokes | 35,786 from 139,725 | 35,905 from 140,668 |
| Line type names | 14,751 | 14,839 |
| Lines with an entity on solid (wholly) | 124 (41) | 125 (40) |
| Circles and arcs recovered (circles), strokes | 2,230 (625) from 21,508 | 2,240 (632) from 22,160 |
| Circles and arcs with an entity on solid | 1 | 1 |

| `.merged` | 0.7.0 | Now |
|---|---|---|
| Entities that have length | 1,425,440 | 1,425,255 |
| Matched | 1,351,751 | 1,351,601 |
| Dashed on a dashed reference (same shape) | 34,914 (33,424) | 35,030 (33,447) |
| Solid on a dashed reference | 29,188 | 28,923 |
| Dashed on a solid reference | 65 (315 mm) | 66 (315 mm) |
| Ambiguous | 53,235 | 53,200 |

The stroke counts include the strokes of no length. 1,281 of the 4,314 are now part of a run
(1,206 of Distiller's and 75 of PDFWriter's): 707 with lines and 574 with circles and arcs.
With `.marked` they carry the line type and with `.merged` they are gone with the other
strokes; 3,033 stay as they were. By what each is to its run:

| | Lines | Circles and arcs |
|---|---|---|
| On the end of the last dash | 551 | 13 |
| A gap ahead, the last of the run (a dash cut to nothing) | 115 | 110 |
| A gap ahead, the run goes on (a dash rounded to nothing) | 13 | 56 |
| Nearer than a gap ahead: the end, in a gap | 14 | 284 |
| On the start of the run: the end of a closed one | 14 | 111 |

1,269 of the 1,281 have dashed reference geometry at the point, 2 solid only and 10 nothing
(those 12 are in `ec33.pdf` and `ec34.pdf`, whose reference pairs poorly with the sheet). Of
the strokes that have length, 314 are dashed that 0.7.0 left `Continuous` (265 on a dashed
reference, 46 ambiguous, 1 matching nothing, 2 on a solid reference), 6 have another line type
name, a dot having joined their pattern, and none lost its line type.

**Against the reference's circles and arcs** (`arc-pairs --dashes merged`).

| | 0.7.0 | Now |
|---|---|---|
| Circles and arcs from dashes (circles) | 2,230 (625) | 2,240 (632) |
| Matching a reference circle or arc | 2,143 | 2,153 |
| ... in shape and ends as well | 1,959 | 1,971 |
| Matching nothing | 87 | 87 |
| Arc on arc, arc on circle, circle on arc, circle on circle | 1,460, 62, 3, 618 | 1,463, 62, 3, 625 |
| End error of an arc on an arc, mm: median, p90, max | 0.0253, 0.3954, 31.87 | 0.0176, 0.3070, 31.87 |
| Reference circles and arcs with no fit and none from dashes | 122,295 | 122,287 |

"In shape and ends", the end errors and the references with nothing matching are with the
pairing as it was before issue 68 ("The pairing of a fit with a reference arc" below, which
has them with the rule as it is now).

The fits themselves do not move (257,793, 246,292 matched, 7,840 on a reference point, 3,661
unmatched). All ten new ones match: seven circles of 17 strokes, one in each of seven
PDFWriter sheets of the `c10.pdf` family, whose dashes the grid rounds to nothing in places,
and three arcs (`ec05.pdf` `p1:op4042:3`, `en51.pdf` `p1:op2764:8`, `es07.pdf`
`p1:op3876:43`). The 87 that match nothing are the same 87. An arc that ends on its point
ends nearer the reference's end for 359 arcs and further from it for 11, four of them by more
than half a millimetre (`en31.pdf` `p1:op2975:22`, 0.15 to 2.90 mm; `en32.pdf`
`p1:op3057:48`, 0.13 to 2.21 mm; `en43.pdf` `p1:op2895:8`, 0.26 to 0.97 mm; `rinjikus.pdf`
`p1:op2382:0`, 4.43 to 7.39 mm): there the point lies on the circle past the last dash and
the reference arc does not reach it.

**Dashed on solid: every new case.** Two strokes, one run: `ec34.pdf` `p1:op2661:1` and
`p1:op2661:2`, two strokes of 0.06 mm with 0.045 mm between them and the point `p1:op2661:3`
that ends them, on the `CONTINUOUS` reference `LINE` 2955. Two dashes and a point are a line
by the rule above. `ec34.pdf` is one of the two sheets whose reference pairs poorly (three of
its recovered arcs have no reference geometry along them at all), so whether these two are
dashed in the drawing is not known. They are the whole of 317 to 319, of 65 to 66 merged and
of 124 to 125 lines with an entity on solid; "wholly" falls from 41 to 40 because one of those
lines now holds its point, which no reference entity is compared with.

**A row of real points.** The pairs hold none to speak of: strokes of no length follow one
another in the file 38 times, 36 times as two and twice as three, and never as more. None of
those rows is a run or part of one beyond its first point (in two of them the first point is
the end of a line, and the second stays). So the rule that keeps a dotted grid or a row of
point markers out (two strokes with length to a line, four dashes with length to an arc, no
run started on a point) is shown by its tests on hand-built PDFs and is not contradicted by
the pairs, which do not hold the case.

**What is left.** 3,033 strokes of no length are still plain: 793 with only solid reference
geometry at the point, 17 with none, and 2,223 with dashed geometry there whose neighbours are
no recovered run (too few dashes, dashes that are fitted arcs or curves, or a run that was
refused) or that are not the next entity after one.

**The retry without the end dashes, by itself** (issue 54; measured on 0.7.0's behaviour,
`--no-zero-length`). The test of a chord's middle in the free-ends check changes nothing on
the pairs: with it and without it the same 2,230 circles and arcs are recovered, and without
the retry the same 2,178 either way. The retry alone takes 2,178 (2,103 matching, 75 not) to
2,230 (2,143, 87): it adds 56, of which 40 match and 16 do not, and takes away 4, none of
which matched (`en02.pdf` `p1:op7564:3`, `en27.pdf` `p1:op8157:25`, `es08.pdf` `p1:op3050:26`
and `p1:op3238:11`). Of the 16 that match nothing, 11 have every stroke on a dashed reference
`LINE` of its own (the reference holds the curve dash by dash), 3 are wholly ambiguous
(`en27.pdf` `p1:op8157:20`, `et06.pdf` `p1:op1667:10` and `p1:op1797:10`), 1 is mixed
(`en27.pdf` `p1:op8157:26`) and 1 is in `ec34.pdf` with no reference along it. So their line
type is right or not contradicted, and it is the shape that is not confirmed. No stricter
bound on a retried run tells the 16 from the 40: the 16 have 4 to 8 dashes and the 40 have 4
to 23; the standard error of the radius is 0.6 to 2.0 per cent against 0.06 to 1.8; neither
the sweep nor how far the dashes left out lie off the circle (1.06 to 9 tolerances against
1.29 to 32) separates them. The largest distance of the kept dashes from the circle of the
run's middle does in part: at half a tolerance it keeps 33 of the 40 and drops 11 of 14 (two
of the 16 gave no value). That is seven right arcs for eleven whose strokes are rightly
dashed either way, so nothing was changed. With the strokes of no length let in, the retry was
not measured again by itself.

**The arcs whose end got worse when it reached a stroke of no length** (issue 59; 0.8.0,
`arc-pairs --dashes merged` against `--no-zero-length`, row by row of the two
`--dashed-table`s). Of the arcs that match a reference arc both ways, the end error is the same
for 1,090, smaller with the strokes of no length for 359 and larger for 11. Read one by one,
none of the 11 is an arc that was taken past its end:

- 5 are larger only because the comparison pairs the arc with ANOTHER reference arc
  afterwards. The reference has two arcs of one centre and radius that meet at the point; the
  recovered arc, now reaching the point, touches the second, the two score the same by centre
  and radius, and the first in the file is taken. Against the reference arc it was paired
  with before, the end error falls or stays: `en31.pdf` `p1:op2975:22` 0.148 to 0.007 mm (the
  table says 0.15 to 2.90), `en32.pdf` `p1:op3057:48` 0.133 to 0.004 (0.13 to 2.21),
  `en43.pdf` `p1:op2895:8` 0.262 and 0.262, its moved end from 0.049 to 0.022 (0.26 to 0.97),
  `rinjikus.pdf` `p1:op2382:0` 4.434 and 4.434, its moved end from 0.456 to 0.015 (4.43 to
  7.39), and `en32.pdf` `p1:op3133:9`, which is paired with a longer arc of its circle either
  way (3.295 and 3.297). In each the point is 0.006 to 0.027 mm from an end of a reference
  arc.
- 4 (`el13.pdf` and `tr26.pdf`, two each) are a piece of a longer reference arc (76 to 80
  degrees of one of 280, and 149 to 159 of one of 201): their errors are 3.6 and 2.0 mm with
  and without, and move by 0.01 to 0.04 mm.
- 2 move by 0.005 mm, under a step of the grid (`el05.pdf` 0.037 to 0.042, `el38.pdf`
  `p1:op9942:6` 0.019 to 0.025).

With each arc held to the reference arc it had before, the end is nearer for 361, further for
6 and the same for 3. Over all 391 arcs whose end moved to a stroke of no length, 378 have a
reference arc on their circle: the point is 0.014 mm from the nearest end of one at the median
(0.024 at the 90th percentile, 0.182 at most, 376 within 0.05 mm), where the end of the last
dash was 0.161 mm from it at the median (44 within 0.05 mm); the point is the nearer of the
two for 375 and the further for 3, none by more than 0.05 mm. The other 13 have no reference
arc on their circle. So the stroke of no length is the arc's own end as the reference has it,
no condition on it (how far past the last dash it lies against the dash and the gap, or
whether it also ends another run) was needed to tell a wrong one, and nothing was changed.
For lines the same was read for the first time: 15 merged lines end on such a point and 9 of
them have an end of a collinear reference line in reach, 7 within 0.05 mm of the point and 2
not (`en02.pdf` `p1:op6383:13`, 2.59 mm from it at the last dash and 3.06 at the point;
`ec05.pdf` `p1:op4042:20`, 0.239 and 0.319). Two of nine is too few to set a rule by.

What this shows of the tooling: `PDF.compareArcs` pairs a fit with the first reference arc
that has its centre and radius and shares an angle with it, so a fit that only touches the
next arc of the same circle can be paired with that one, and its end error is then the
length of the wrong arc. The end errors over 0.5 mm in the tables above include such pairs.
It is the measure that is off and not the arc; it is not changed here. It was changed
afterwards (issue 68): "The pairing of a fit with a reference arc" below has the rule and
the figures with it, and the four arcs of `el13.pdf` and `tr26.pdf` above turn out to be
the same artefact.

**The 70 arcs on dashed reference lines: is a circle the wrong shape?** (0.7.0's 70, with the
reference `LINE`s under each arc's strokes read by coordinates.) For 60 every such line is a
dash itself (1 mm or less); for 10 the arc lies on a longer reference line. Of the 60, 34
have seven or more distinct reference dash ends under them, enough to tell a conic: 33 lie on
ONE ellipse within 0.002 mm, 29 with an axis ratio of 0.44 to 0.59, 3 of 0.85 to 0.91 and 1
over 0.95, which is a circle; 1 lies on none. Of the other 26, 17 have four to six ends (7
on a circle of their own within 0.002 mm, 10 off it by up to 0.026 mm) and 9 have three or
fewer. So for at least 32 of the 70 the reference curve is an ellipse flattened into dashes
and a circle is the wrong shape, and for 1 a circle is right. The recovered arc's own
residual tells them only in part: the largest distance of a vertex from the circle is 0.015 mm
or less for 1,988 of the 2,143 arcs that match and for 13 of these 70 (with the circle in
`ec33.pdf`, 71), and over 0.025 mm for 23 that match and for 30 of the 71. A bound there would
be in millimetres on one writer's grid and would cost 23 right arcs for 30 wrong shapes, so
none was set: no behaviour changes for these.

**A separate defect, fixed since (issue 56).** 139 of the 4,300 `LINE`s of no length (120
Distiller, 19 PDFWriter) come from a path that draws no subpath of no length: `fittedDrawing`
left them, where a path repeats a point and the rest of it became an arc or a curve
(`2120.pdf` `p1:op19261:0`, `ec05.pdf` `p1:op9615:39`). They were told by the path having no
such subpath, which misses 15 more. "Points a subpath repeats" below has the cause and what
was done; the counts of this section are as they were measured, before it.

**Reads that must not change.** With the option off, `pdfprobe digest` over the corpus,
`line-type-pairs` and `arc-pairs` over the 326 pairs give the same output to the byte as
0.7.0. With the option on and `--no-zero-length`, `line-type-pairs` (`.marked` and `.merged`)
and `arc-pairs --dashes merged` with its table are the same to the byte as 0.7.0, so
`zeroLengthStrokes: false` is 0.7.0. On the 364 synthetic PDF and DXF pairs, whose writers use
the dash operator, `line-type-pairs` with and without `--dashes` and `pdfprobe typed` print
what they printed before, apart from timings.

Not verified. No case was looked at as a picture. The rule was read from one family of
sheets through two printer drivers, in effect one writer (1,206 of the 1,281 strokes taken
are Distiller's); whether another writer that draws its dashes as strokes marks an entity's
end this way was not measured, and the corpus outside the pairs has no reference. That a
point nearer than a gap ahead is the entity's end was checked against the reference only
through the arcs' end errors, not for lines. A dotted line whose dots are strokes of no length
with dashes between them (a chain line drawn so) was not found in the pairs: the rule takes
it by the same test as a dash rounded to nothing, and only a hand-built PDF shows that. Rows
of real points were not found either. The first page of each pair was compared.

### Points a subpath repeats (2026-12-25)

Issue 56: `fittedDrawing()` left `LINE`s of no length that are no stroke of the file's.

**Measured first** (the first page of each of the 326 pairs; an entity of no length is a `LINE`
whose ends are one point or a polyline of one repeated vertex; each was traced to its subpath).

| | `drawing()` | `fittedDrawing()` before | after |
|---|---|---|---|
| A subpath that is only the point (`m` and `l` to one place) | 4,160 | 4,160 | 4,160 |
| A `lineto` to where the pen is, in a subpath that draws more | 40,205 | 154 | 0 |
| All | 44,365 | 4,314 | 4,160 |
| Sheets with any | 185 | 183 | 181 |

So the unrecovered read has them too, and far more of them: 40,115 from Distiller, 48 from
PDF-XChange Viewer and 42 from Ghostscript. The file does write them. Distiller puts a `lineto`
to the current point between the two halves of a circle (two curves, the point, two curves:
38,444 of the 40,205 are in a subpath of that shape) and before a curve (`m`, `l` to the same
place, `c`); PDFWriter writes the first and the last vertex of a flattened circle twice. In
`drawing()` a curve ends the run of vertices before it, so a point beside a curve is a run of
two equal vertices and becomes a `LINE` of no length; a vertex doubled among chords stays in
its polyline and is no entity. The typed read had 154 and not 40,205 because the arc that
takes a run usually takes the point with it, as a chord of no length. The 154 (135 Distiller,
19 PDFWriter) are 139 in a path with no subpath of no length, which is how the issue counted,
and 15 in a path that also draws such a subpath elsewhere. The 19 from PDFWriter are not among
the 40,205: each is a vertex doubled among chords, no entity in `drawing()`, and became one only
in the typed read, where the arc took the chords and left the doubled vertex behind.

**Where the 154 arose**, each shown on a hand-built PDF (`RepeatedPointTests`):

| The point is | Count | Why nothing owned it |
|---|---|---|
| Before a curve that stays one spline | 74 | Nothing is fitted there; `drawing()` has the same `LINE` |
| Beside one or two curves that became an arc alone | 44 | A run with a chord in it needs `minimumSweepDeg` (45 degrees); under it the run gives up its chords and the curves are an arc alone |
| Between two spline chains | 17 | A line ends a stretch of curves, so the two halves are typed apart |
| Before a flattened circle or arc, PDFWriter's doubled first vertex | 19 | The search from the doubled vertex fails and goes on from the next segment |

The last is a property of the arc search: the first eight segments from the doubled vertex are
seven chords with that vertex in the fit twice, their circle comes out under the ten grid
steps the grid's tolerance asks for (`gridMinimumRadius`), the run is held to 0.003 mm and
fails, and a run that fails is taken to fail at every greater length too. In `2120.pdf`
`p1:op19261` the first eleven chords fit a circle of 10.08 steps without the doubled vertex and
of 9.95 with it. For the 44 beside an arc of curves alone, only the case of the sweep under 45
degrees was built by hand; how many of them the circle test took instead was not counted.

**What was done.** Where `Page+Drawing.swift` puts a run of vertices in the drawing, the typed
read leaves out a run that is one point repeated in a subpath that has length (a curve, or a
line that ends somewhere else). That is one rule in the one place every case passes through;
the arc plan and the searches are as they were. A subpath that is only the point stays a
`LINE` of no length, which is what the dash recovery reads, and `drawing()` is unchanged.

**Result.** All 154 are gone and nothing else is: the typed read of the first page of each of
the folder's 456 PDFs that have a reference (the 326 are those the placement finds), hashed
without its entities of no length (every other entity, its line type and the line type
table, with `dashedLines` off, `.marked` and `.merged`), is the same before and after, as are
the numbers of fits, chains, ellipses, dashed lines and dashed arcs and of curves and lines
replaced. The entities of no length are 4,160 where they were 4,314, and 2,879 for 3,033
with `.merged`. Against the baseline (`main` before the change):

- `pdfprobe digest` over the corpus (954 files, one of which does not open): the same to the
  byte, so `drawing()` did not move.
- `arc-pairs` with `--dashes` off, `marked` and `merged`, its tables and the table of dashed
  circles and arcs: the same to the byte.
- `line-type-pairs --detail` with `--dashes` off, `marked` and `merged`: the same to the byte.
  It counts no entity of no length, no run gained or lost a stroke, and none of the 154 was
  part of a run. So the 1,281 strokes of no length that are part of a run are the same 1,281,
  and those still plain are 2,879 where they were 3,033.
- `pdfprobe typed` on the 364 synthetic pairs: every score the same. LibreOffice's PDFs
  repeat points in the same way (`m`, `l` to the same place, `c`): the typed read of their 42
  pairs had 2,916 `LINE`s of no length and 259 polylines of one vertex and has none now, and
  the lines found on their views are 5,919 where they were 9,353, which is the number the
  truth has. The entity numbers in the tables written with `--tsv` move with that, for
  LibreOffice's rows only.

What a caller sees: 154 fewer `LINE`s on these sheets, and in a path that had one the pieces
after it are numbered one lower (`p1:op9615:39` was the point; the arc after it was `:40` and
is `:39`), so an identity kept from an earlier read of such a path names another piece.

**Found on the way, not changed.**

- `drawing()` has the 40,205 above. It is the unrecovered read and its identities are what
  the digest holds still, so it was left; whether it should drop them is a separate question.
- The arc search can start an arc one segment late, or miss it, where a vertex is written
  twice, and a point repeated between two halves splits what would be one entity. Both were
  issues 61 and 62 and are changed: "A repeated point inside a run" below.

Not verified. No case was looked at as a picture. The rule was measured on one family of
sheets, in effect one writer (135 of the 154 are Distiller's), and on LibreOffice's synthetic
PDFs; a writer that means a visible dot by a `lineto` of no length inside a longer subpath
would lose it in the typed read, and none was looked for. Only the first page of each pair
was read. The corpus outside the pairs was checked through `digest` alone, which reads
`drawing()`; its typed read was not compared before and after.

### A repeated point inside a run (2026-12-25)

Issues 61 and 62: what a point a subpath repeats does to the runs the typed read fits. The
section above took the points out of the drawing; here they are taken out of the fits.

**Measured first** (the first page of each of the folder's 456 PDFs that have a reference).
They hold 304,749 repeated points: 264,524 among chords, nearly all PDFWriter's, and 38,484
between two curves, nearly all Distiller's. PDFWriter does not only double the first and last
vertex of a flattened circle: it writes a vertex again wherever two vertices round to one
place on its grid. The typed read of each page was compared with the typed read of the same
page with the repeated points taken out of its subpaths, entity by entity:

| | As written | Points taken out |
|---|---|---|
| Sheets where the two reads differ | 253 of 456 | |
| Arcs | 202,455 | 203,435 |
| Circles | 55,338 | 55,337 |
| Spline chains | 16,119 | 16,103 |
| Fits of curves and chords together (`ArcFit.Input.mixed`) | 43,293 | 3,243 |
| Chords replaced | 341,716 | 321,341 |
| `LINE`s only in this read | 19 | 42 |

So: 39,365 circles had the point in the fit as a chord of no length (Distiller's two curves,
the point, two curves), which is why 40,050 fits said `mixed` for a run of curves alone. The
19 `LINE`s are the 19 arcs and circles of issue 61, each starting one chord late. The chains
are 16 more as written (17 split in three sheets, and one sheet has one fewer by the chord
length below; 17 is what issue 62 counted and what the change joins). No
ellipse on these sheets is split: 261 in both reads. The arcs are about 1,000 more with the
points out, which is not the fault of issue 61; see the chord length below.

**Cause.** `ArcRecovery.evaluate` took every segment of a run as a sample and a segment, so a
point was two equal samples and one segment more: the circle is pulled toward the doubled
vertex, `ArcFit.segments` counts it, and the least number of chords is met one early. In
`CurveRuns` a line ends a stretch of curves, and the point is a line. A search that fails at
one length is taken to fail at every greater length; that is how the search is made and was
left, and with the points out a doubled vertex no longer sets it off.

**What was done.** The searches read the elements that have length and put what they find
back among all of them (`DrawnElements`): `ArcRecovery.recover` for circles and arcs,
`CurveRuns` for chains, runs of chords and smooth stretches. Every consumer of a run then
sees the vertex once, and a first try that taught each step of the search about the points
one by one still left 92 sheets differing from the read with the points out, since what the
search probes depends on what it probed before. Two checks still count the points between
chords: whether a driver's chords are long enough against the grid for the grid's tolerance
(`gridMinimumChord`) and for the calibrated test (one grid step in `chordRuns`). A vertex
written twice is a chord the rounding left no length, and the vertices that remain are never
under a step apart, so without the points those checks pass everything. Leaving them out was
measured: PDFWriter's fits on the 116 pairs went from 32,236 to 33,216, matched 135 more and
unmatched 845 more. Those are the 1,000 arcs above, and they stay polylines.

**Result on the pairs** (`arc-pairs`, 326 pairs, release binary of the commit against the
baseline).

| | Fits before | after | Matched before | after | Unmatched before | after |
|---|---|---|---|---|---|---|
| All | 257,793 | 257,745 | 246,291 | 246,241 | 3,660 | 3,662 |
| Distiller (173) | 196,577 | 196,576 | 190,699 | 190,698 | 2,075 | 2,075 |
| PDFWriter (116) | 32,236 | 32,189 | 28,770 | 28,721 | 1,017 | 1,019 |
| MicroArts (35) | 28,385 | 28,385 | 26,278 | 26,278 | 517 | 517 |

- Distiller: 39,406 circles and 584 arcs are fitted without the doubled sample and say
  `curves` where they said `mixed`, a circle with four segments where it had five. The
  radius moves by a median of 0.00008 mm (99 per cent under 0.0003, at most 0.056) and the
  centre by 0.00015 mm (at most 0.059). Against the reference the radius is nearer for 36,013 of the 39,949 matched
  and farther for 3,759, the centre nearer for 12,133 and farther for 27,317, with the medians
  0.01547 to 0.01535 mm and 0.01484 to 0.01490 mm: the change is a hundredth of what the
  pairing can tell. The one fit fewer is two arcs of 115 and 155 degrees with the point
  between them in `en46.pdf`, now one arc of 267 degrees.
- PDFWriter, refitted: 781 matched arcs and circles are the same fit with the vertex once.
  The median error of the radius goes from 0.0228 to 0.0212 mm, of the centre from 0.0337 to
  0.0321, of an arc's ends from 0.0349 to 0.0344; nearer for 426 and farther for 354 by
  radius. One by one they move either way, by up to 0.2 mm.
- PDFWriter, the 19 of issue 61: none leaves its first chord behind now. Of the 13 with a
  matched fit, the ends are nearer the reference in 8 of the 10 that the pairing gives ends
  for and farther in one (0.19 to 0.03 mm in `2120.pdf` `p1:op20915`), an arc of 358 degrees
  is the circle it is, the radius is nearer in 7 and farther in 6, and two paths that had two
  matched arcs have one. The worst is `2120.pdf` `p1:op13743`, an arc of ten chords whose
  radius was 0.07 mm off and is 0.41 mm off. One unmatched arc of the six is gone.
- PDFWriter, lost: 55 matched arcs (and 5 unmatched) in three sheets, `2120.pdf` 37,
  `h15b.pdf` 14 and `h15a.pdf` 9. 50 of the 55 had 8 or 9 segments, the doubled vertices
  counted: six or seven chords that met `minimumLineSegments` (8) only because the point was
  counted as one. That is what "no segment of the run" asks, and it is a loss against the
  reference all the same. 6 matched and 7 unmatched arcs are new.
- With `--min-lines 7` the same binary has 261,716 fits, 250,137 matched and 3,737
  unmatched (3,896 matched more, 75 unmatched more), and with 6, 262,195, 250,619 and
  3,734. So the lost arcs come back with many others at a lower minimum; the default was not
  changed here.

**Chains and ellipses** (issue 62). On the 456 first pages the chains are 16,102 where they
were 16,119 and the splines 84,490 for 84,507: 17 pairs of chains are one chain each, in
`el06.pdf` (10), `el07.pdf` (5) and `en01.pdf` (2). No ellipse on these sheets changes
(261). On the synthetic pairs LibreOffice's PDFs repeat points between curves, and its
recall of elliptical arcs as the same kind goes from 47.2 to 59.8 per cent of the truth
length (435 found to 708), with the arcs that lie on an elliptical arc of the truth 3,493 to
2,780 and the share of recovered length that is false 5.4 to 4.3 per cent. Every other
producer's scores are the same.

**Everything else measured.**

- `pdfprobe digest` over the corpus (954 files): the same to the byte, so `drawing()` did
  not move.
- `arc-pairs` with `--dashes marked` and `merged`: the same counts as with it off, and the
  table of dashed circles and arcs is the same to the byte.
- `line-type-pairs` with `--dashes` off: 11 sheets differ, by the fits above (30 entities
  fewer of 1,548,657; no line type differs).
- `line-type-pairs` with `--dashes marked` and `merged`: the dashed lines recovered are
  35,899 from 140,650 strokes where they were 35,905 from 140,668. Three sheets: `el14.pdf`
  has 8 fewer, `en52.pdf` one fewer and `el05.pdf` three more, each a centre mark of three
  dashes through a small circle. In the one traced (`el14.pdf` `p1:op941:19` to `:21`) the
  only entity near the dashes that changed is the circle of 0.33 mm they cross, refitted
  0.0003 mm away: the inner ends of the dashes lie 0.021 and 0.037 mm from it, and the rule
  that a run's inner ends are free (`endsFree`) is at its limit there. 16 of the 24 strokes
  lost in `el14.pdf` are paired with dashed reference lines, so those are losses.
- `smooth-census`: the same 2,844 stretches with the same fits; 341 count fewer chords.
- `curve-census` and `ellipse-census`: the same to the byte.

What a caller sees: `ArcFit.segments`, `EllipseFit.segments`, `curvesReplaced` and
`linesReplaced` no longer count a repeated point; `ArcFit.input` is `curves` for Distiller's
circles where it was `mixed`; fitted radii and centres of those move by under a micron; a
chain or an ellipse with a point between its curves is one entity, so the pieces after it in
that path are numbered lower; and an arc of six or seven chords with a doubled end vertex is
a polyline.

Not verified. No case was looked at as a picture. Only the first page of each file was read,
and the pairs are one family of sheets from, in effect, two drivers. The comparison of the
read with the read of the page without its points was made on the first version of the
change, where it was the same on all 456 sheets; with the two chord length checks restored
103 sheets differ, by those checks as far as was looked (the 1,000 arcs), not sheet by sheet.
The tables of single fits come from a binary of the same library sources with a dump command
that is not in the repository. Why each of the nine centre marks flips was traced for one.
No whole ellipse across a point was found outside the hand-built tests and LibreOffice's
synthetic PDFs. `SubpathEnds` looks past a repeated point at the start or end of a subpath
(the review of this change made it so, `RepeatedPointTests.acrossStrokes`), and
`CoordinateGrid.step`, which counted repeated points among the points it needs, was changed
for issue 66: "A repeated point among the points of a grid" below.

### A repeated point at a joint (2026-12-25)

Issue 67: in the typed read a run of lines that meets a curve or a recovered entity at a point
the subpath repeats had that point twice, as the first or the last two vertices of its
polyline. The section above took the point out of the fits; the run of lines beside a fit
still had it.

**Measured first** (the first page of each of the folder's 456 PDFs that have a reference;
a polyline of the typed read that has a vertex equal to the one before it and is not one
point throughout).

| | Polylines | Sheets |
|---|---|---|
| With a doubled vertex anywhere | 18,370 | 277 |
| At the start | 4,806 | |
| At the end | 12,367 | |
| Between two lines | 4,607 (240,090 copies) | |

Most are no joint. 11,522 of those at the end are Distiller's with no entity of their path
going on from that end: in the ones traced, a subpath of lines that writes its last point
twice (`m`, `l`, `l` to the same place). 3,993 of those at the start are PDFWriter's with
nothing before them, its doubled first vertex of a run of chords that stayed a polyline. The
polylines with copies between two lines are 2,613 of Distiller's and 1,994 of PDFWriter's. The joints this issue is about are 61 in 53
polylines on 33 sheets: 30 at the start of a run and 31 at its end, 41 of the polylines
PDFWriter's (each beside the spline of a smooth run of chords) and 12 Distiller's (beside a
chain, or a curve that stays one spline). The hand-built cases (`JointVertexTests`) show
where it arises.

**Where it arises.** A path of the shape, a `lineto` to its end, and two lines; and the same
with the lines first:

| The lines meet | Typed read before | after |
|---|---|---|
| An arc of two curves, or of 24 chords | 3 vertices | 3 |
| An ellipse of three curves, or of 60 chords | 4, the joint twice | 3 |
| A chain of four curves (one spline) | 4, the joint twice | 3 |
| One curve that stays a spline | 4, the joint twice | 3 |

An arc or a circle never had it: its range takes the points next to it
(`ArcRecovery.recover`), so the run after it starts on a vertex written once. An ellipse and
a spline take only the points between their segments, and a curve that stays as it is takes
none, so the point was left to the lines. With one line where the table has two, the typed
read had a polyline of three vertices and has a `LINE`: three vertices of which two are the
joint are two, and a run of two vertices is a `LINE`, which is what the same path gives where
it writes the joint once. `counts` has a line more and a polyline fewer for it.

**What was done.** Where `Page+Drawing.swift` puts a run of vertices in the drawing
(`flush`), the typed read drops the copies of the run's first vertex where the run starts on
the end of a curve or a recovered entity, and those of its last where one starts on its end
(`joined`), in a subpath that has length. It is the rule of issue 56 for a run with more in
it than the point: there the run that is one point beside a curve is no entity, here the
point beside a curve is no second vertex. In each case of the table, and with the point
written twice over, the typed read is entity for entity that of the path with the joint
written once, with the same piece numbers. `drawing()` has the joint twice, as before.

**Result** (release binaries of `main` before the change and of the change; the 326 pairs
for `arc-pairs` and `line-type-pairs`, the 456 first pages for the typed read).

- The typed read differs on 33 of the 456 sheets, in those 53 polylines and nothing else:
  61 vertices fewer, and 6 polylines of three vertices are `LINE`s (Distiller's line, point
  and curve), so `counts` has 6 lines more and 6 polylines fewer. Every other entity, its
  identity and its line type are the same, with `dashedLines` off, `.marked` and `.merged`.
  18,364 polylines still have a doubled vertex, as the rule leaves them.
- `arc-pairs` with `--dashes` off, `marked` and `merged`, its tables of fits and of dashed
  circles and arcs: the same to the byte. No fit and no match moves.
- `line-type-pairs --detail` with `--dashes` off, `marked` and `merged`: the same to the
  byte, so no dashed line is gained or lost (35,899 from 140,650 strokes in both).
- `pdfprobe digest` over the corpus (954 files): the same to the byte, so `drawing()` did not
  move.
- `pdfprobe typed` on the 364 synthetic pairs: every score and every table the same.

**The wider rule, tried and not adopted.** A build of the same commit that drops every
doubled vertex of a run in a subpath that has length (between two lines and at the ends of a
subpath too) was measured the same way. All 18,364 polylines lose their doubled vertices, on
277 of the 456 sheets, and 9,751 of them are then two vertices and so `LINE`s (5,334 with
`.merged`, where the dashes among them are already one entity). Nothing else in the typed
read moves. `arc-pairs` in the three modes, the tables of dashed circles and arcs, `digest`
and the synthetic pairs are the same to the byte, and so is every count of
`line-type-pairs`: the dashed lines recovered are 35,899 from 140,650 strokes in both. One
figure of its report moves, the census of solid strokes on a dashed reference line that
stand in a row (`DashRuns`), from 50,738 to 56,803 with the recovery off and from 511 to 617
with it on: that census reads `LINE`s only, and counts the dashes that were polylines of
three vertices before. So the trial lost nothing that is measured here. It is not in the
change because the page above and `RepeatedPointTests.polylineUnchanged` say such a vertex
stays, and it rewrites a polyline on six sheets in ten: that is a decision of its own.

Not verified. No case was looked at as a picture. The count is of the first page of each
file with a reference, and the references are one family of sheets from, in effect, two
drivers. Where each of the 53 polylines lies was read from the entity beside it in the
drawing, not traced to its subpath one by one; two of the polylines left with a doubled end
before a spline were traced, and are the end of a subpath of their own. The typed read of
the corpus outside the pairs was not compared.

### A repeated point among the points of a grid (2026-12-25)

Issue 66: `CoordinateGrid.step` reads a subpath's grid from 8 points or more, and counted a
point the subpath repeats as one of them. (`SubpathEnds`, which the section before last names
beside it, has looked past such a point since the review of that change:
`RepeatedPointTests.acrossStrokes`.)

**Whether it can matter.** A repeated point adds nothing to the step: its difference from
the first point is that of the vertex before it, which the greatest common divisor already
has. It can only make up the number. A run of chords never needed it, since an arc is 8
chords at least and so nine points. A subpath of curves can: two curves are seven points
(the controls count), and with one `lineto` to where the pen is they were eight. Such a
subpath then had a grid of its own, where without the point it has none and takes its noise
from the grid most subpaths of the page share, the producer's, or the least (0.0005 mm).

**Shown by hand** (`GridPointCountTests`). Two curves of an ellipse with semi-axes 20 and 18
units, every point rounded to 0.24 units, alone on a page of no known producer: seven points,
no grid, the least noise, and the typed read has an `ELLIPSE`. With a point repeated before,
between or after the curves the subpath showed a grid of 0.24 units (0.0847 mm, a noise of
0.024 mm) and the typed read had one `SPLINE`. Other sizes went other ways on the same
grid: semi-axes 8 and 7.5 were an `ELLIPSE` without the point and two `ARC`s with it, and 20
and 19.5 a `SPLINE` and an `ARC` without it and two `ARC`s with it. So the read of a subpath
depended on a point that draws nothing. Which of the two reads is the better one is not the
question here and was not judged: the page has one subpath, so nothing says what its grid is.

**What was done.** `CoordinateGrid.step` does not count a `lineto` to where the pen is. A
vertex the path comes back to later is still a point of it. In the cases above the typed
read is now the same, entity for entity, with the point and without.

**Result on the pairs** (release binaries of the commit before and of the change).

- The typed read of the 456 first pages is the same entity for entity, identities and line
  types included, in the three dash modes. `arc-pairs` in the three modes is the same to the
  byte, as are `line-type-pairs --detail` in the three modes, the table of dashed circles
  and arcs, `digest` (954 files) and `pdfprobe typed` on the 364 synthetic pairs.
- What moves is what 1,236 fits report, all Distiller's, on 135 of the 326 pairs: 947
  circles of four curves, 272 arcs of two curves, 14 of one and 3 of four. Each lies in a
  subpath that has eight points only with its repeated points counted. `ArcFit.gridStep` is 0 for them where it was 0.0212 mm (943, Distiller's
  grid) or 0.00035 mm (293, a thousandth of a point, which is no grid). `ArcFit.radiusSigma`
  moves for 1,202 of them: by a median of 0.016 per cent, since the page's grid is the one
  the subpath showed, and by up to 11 times for the 293, which were read as exact (the
  least noise) and now have the noise of the page. No fit is gained, lost, matched otherwise
  or decided otherwise (`decidedBy` is `gates` for all 1,236 before and after).

So on these sheets the count decided nothing but those two reported values. Where a
difference in what is fitted could show, and did not here: a subpath of under 8 distinct
points whose own step is not the page's (a few coordinates share a coarser step more easily
than many), and the page's grid itself, which is the step most subpaths show and has such a
subpath's vote no longer. `drawing()` reads no grid and cannot move.

Not verified. No case was looked at as a picture, only the first page of each file was read,
and the pairs are one family of sheets. None of the 1,236 subpaths was read operator by
operator.

### The least number of chords (2026-12-25)

Issue 65: `PDF.ArcFitting.minimumLineSegments` was 8, and a lower least matched some 3,900
more reference arcs on the chord writer's sheets. This is the measurement, and the change it
led to: the default is 7, and the search for a run was changed so that 7 costs nothing that
8 found.

**8, 7 and 6 with the search as it was** (`arc-pairs --min-lines`, 326 pairs, a release
binary of the commit before this change; fits, matched, unmatched, and the reference's
circles and arcs with no fit).

| | Fits | Matched | Unmatched | Reference with no fit |
|---|---|---|---|---|
| All, 8 | 257,745 | 246,241 | 3,662 | 124,366 |
| All, 7 | 261,714 | 250,137 | 3,735 | 120,518 |
| All, 6 | 262,182 | 250,608 | 3,732 | 120,120 |
| PDFWriter (116), 8 | 32,189 | 28,721 | 1,019 | 71,386 |
| PDFWriter, 7 | 36,158 | 32,617 | 1,092 | 67,538 |
| PDFWriter, 6 | 36,626 | 33,088 | 1,089 | 67,140 |
| Distiller (173), 8, 7 and 6 | 196,576 | 190,698 | 2,075 | 46,527 |
| MicroArts (35), 8, 7 and 6 | 28,385 | 26,278 | 517 | 6,402 |

Only PDFWriter's sheets move: every fit of the other writers is the same row for row, since
they draw arcs as curves. What 7 adds is one thing, a quarter circle cut into seven chords:
of the fits of seven chords, 3,192 in 4,005 sweep 90 degrees, the median radius is 0.298 mm
(three and a half steps of the 300 dpi grid; a tenth are 0.597 mm, seven steps). Against
the reference their radius is off
by a median of 0.005 mm, where PDFWriter's matched arcs of eight or nine chords are off by
0.039.

**The fits 7 adds that the reference does not have**, read one by one (79 new and 6 gone
with the search as it was, 74 and none with the search as changed; what follows is the 74).

| Sheet | Fits | What they are |
|---|---|---|
| `dd20-1.pdf` | 71 | 63 are quarter circles of seven chords and 0.597 mm in the four quadrants, each a stroke of its own (`689.52 255.84 m` and seven `l`, the cut of a radius of seven steps); 8 are arcs of seven chords of 50 to 102 degrees and 0.61 to 0.88 mm. The reference cannot judge them: at 8 this sheet has 288 fits of which 23 match, so its reference is not this drawing as placed, and it holds 53 unmatched arcs of 0.596 mm |
| `tm19000z.pdf` | 2 | Quarter circles of seven chords and 0.298 mm, each a stroke of its own; the reference has round geometry along part of each and no arc within the bound |
| `ohyn61-2.pdf` | 1 | The same, with a reference arc of 0.300 mm whose centre is 0.71 mm away, past the bound of 0.5 |

None is plainly false: each is the seven chords a driver cuts a quarter circle into, and no
polygon corner, hexagon or text outline is among them. 71 of the 74 are on the one sheet
whose reference does not fit it, so for those the reference says nothing either way.

**What 7 cost with the search as it was.** 25 arcs that matched at 8 were not found at 7:
11 arcs of 29 chords in `dd11a.pdf`, `dd11b.pdf`, `dd13r.pdf` and `dd16.pdf`, which became
splines of smooth chords (12 more in `smooth-census`), and 14 of 8 to 64 chords in seven
other sheets. 127 paths more had the same references matched by other fits, among them arcs
cut shorter. And `RepeatedPointTests.chordCircle`, a hand-built circle of forty
chords ten grid steps in radius, was no circle. The cause is one property of the search
(`ArcRecovery.longest`): it tries a run of the least number of chords first, grows it, and
takes a run that does not fit not to fit at any greater length. The circle of the first
seven chords of a small circle on a coarse grid comes out under the ten steps the grid's
tolerance asks for, so the run fails where the first eight pass. The least number of chords
was also the first run tried; those are two things.

**What was done.**

- `minimumLineSegments` is 7 by default.
- The first run tried from a start is of eight chords where there are eight
  (`ArcRecovery.firstRun`), as it was. Only where those eight do not fit is a run of seven
  tried (of the least, down from eight).
- A run of under eight chords found so gives way to a longer arc that starts on one of its
  chords, if the search from there finds one: the seven may be the end of something else
  and the first chords of an arc. (Issue 78 took this rule out again: the arcs of eight
  chords or more are now found first. See "A longer arc before a run of seven".)
- `ArcMisses.runStats`, which measures the run of chords along a reference arc no fit
  matched, read runs of eight chords or more. It reads seven, the fewest an arc has and the
  fewest points the circle test takes.

With `--min-lines 8` the binary of the change gives the table of fits of the commit before
it to the byte, so nothing moves for a caller that asks for 8.

**Result** (`arc-pairs`, 326 pairs, a release binary of the change against the commit
before it).

| | Fits | Matched | Unmatched | Reference with no fit |
|---|---|---|---|---|
| All, before (8) | 257,745 | 246,241 | 3,662 | 124,366 |
| All, after (7) | 261,729 | 250,151 | 3,736 | 120,503 |
| PDFWriter, before | 32,189 | 28,721 | 1,019 | 71,386 |
| PDFWriter, after | 36,173 | 32,631 | 1,093 | 67,523 |
| The same binary with `--min-lines 6`, all | 262,196 | 250,613 | 3,741 | 120,117 |

- 3,910 matched fits more and 74 unmatched more, on 115 of PDFWriter's 116 sheets; no
  sheet has fewer fits. 3,931 of the 4,005 fits of seven chords match.
- Path by path against the run at 8: 3,912 references are matched that were not, and two
  are no longer. In `h15b.pdf` `p1:op17308` two arcs of 8 and 9 chords on one reference
  circle are one arc of 11, which is the better read and counts one match fewer. In
  `2120.pdf` `p1:op28653` arcs of 9 and 12 chords are two of 7, one of them matched to
  another reference with the radius 0.24 mm off: that one is worse. 19 paths have the same
  references matched by other fits, where the search as it was had 127.
- `smooth-census`: the same 2,844 stretches, so no run of chords moved between an arc and a
  spline.
- `arc-pairs` with `--dashes marked` and `merged`: the same counts as with it off, and the
  tables of dashed circles and arcs are the same to the byte (2,240 from 22,160 strokes).
- `line-type-pairs` with `--dashes` off, `marked` and `merged`: 39 entities more
  (1,548,666 with it off, 1,425,276 merged), since an arc out of the middle of a polyline
  leaves two pieces, and 42 more matched, all solid on solid. The dashed lines recovered
  are the same 35,899 from 140,650 strokes, and no line type differs.
- `pdfprobe digest` over the corpus (954 files): the same to the byte.
- The typed read of the 456 first pages differs on the 115 sheets and no other: 3,984 arcs
  more, 3,952 polylines fewer and 7 lines more, with `linesReplaced` up by 27,811.
- `arc-misses`: 120,503 references with no fit where 8 has 124,366. Some 12,130 of them
  have the measures of a run of chords; with the limit of eight chords they were 9,760 of
  the 120,518 that `--min-lines 7` left before the change. The count is not exact: two runs
  of one binary gave 12,131 and 12,133, and differ in the measures of 190 rows, as two runs
  of main before these changes do on one sheet (`dt18.pdf`, 1 row in 108). Which run is
  measured where several are as near depends on the order of a set (fixed since, issue 73:
  "The same rows from two runs" below).
- `pdfprobe typed` on the 364 synthetic pairs, 7 against 8: the recall of arcs as arcs goes
  from 92.3 to 93.4 per cent of the truth length for the generator's PDFs at a chord
  tolerance of 0.1 mm and from 98.3 to 98.4 at 0.01, and from 97.1 to 97.3 over all
  producers. The length recovered as arcs from the PDFs at 0.1 mm is 4,752 mm where it was
  4,651, with 97.2 per cent of it on an arc of the truth where it was 97.1. One thing goes the other way: of the
  truth's splines that are ellipses, the share that arrives as arcs is 0.5 per cent where
  it was 0.2, for the PDFs at 0.1 mm only. With 6 every score is that of 7.

**6 was not taken.** It adds 462 matched and 5 unmatched to 7 and was not read fit by fit.
Two things change at six chords that do not at seven: a stroke of six chords is seven
points, which is one short of what shows a subpath's grid (`CoordinateGrid.step`), so it is
held to the tolerance without the grid's; and the circle test reads eight points or more
(`CircleTest.run`), so it says nothing of such a run. On the synthetic pairs 6 adds nothing.

What a caller sees: on a sheet from a driver that cuts curves into chords, small fillets of
seven chords are `ARC`s where they were polylines (about 34 a sheet here), so the pieces
after one in its path are numbered otherwise; `PDF.ArcFitting(minimumLineSegments: 8)` is
the read as it was.

Not verified. No case was looked at as a picture. The pairs are one family of sheets, and
seven chords are, in effect, one driver at one resolution drawing one radius or two: nothing
here says what another writer's seven chords are. A hand-built quarter circle of seven steps
whose vertices are those of equal angles rounded to the grid, which is not how the driver
cuts it, is read as an arc of 68 degrees and 0.77 mm where it is 90 degrees and 0.59 mm: at
three to seven steps of radius the grid leaves little of the circle, and a chamfer drawn as
five collinear pieces between two short lines would be taken the same way. None was looked
for. The 3,931 matched were not read one by one, only the 74 unmatched. Why the search as
it was lost each of the 25 was not traced: the cause given is what the hand-built circle and
the half circle of thirteen chords in `LeastChordsTests` show, and what bringing the first
run of eight back undid. The typed read of
the corpus outside the pairs was not compared. `gridMinimumChord`, `gridMaximumChord` and
the sweep minimum take the count as it is given and hold no number of chords; they were read
and not varied.

### A longer arc before a run of seven (2026-12-25)

Issue 78: with seven as the least number of chords, 27 arcs that the read with eight fits
over 8 to 17 chords were a shorter arc of another radius, on three of PDFWriter's sheets
(`2120.pdf` 5, `h15a.pdf` 8, `h15b.pdf` 14). The pair totals did not show it, since a
shorter arc on the reference's circle still counts as matched.

**The check.** Every circle and arc of `fittedDrawing()` with `minimumLineSegments: 8`
must have, in the read with 7, a circle or arc in the same path whose centre and radius are
within a tenth of its radius and which covers its sweep to 2 degrees. On the 326 pairs the
release of issue 65 fails it for 26 arcs (the 27 of the issue, of which one, an arc of
8 chords in `h15b.pdf` `p1:op17308`, has an arc of 11 chords at 7 that this check lets
through).

**The cause**, traced arc by arc. The arcs come from two searches, one after the other: the
tolerances (`ArcRecovery`, with the grid's tolerance and the limit on unlike chords), and
then the calibrated test on the runs of chords those left (`CurveClassifier.chordRuns`,
a wider tolerance and no limit on unlike chords). Each of the 26 is an arc or a piece of a
circle some ten grid steps in radius (0.70 to 0.93 mm); where the stroke is a whole circle
of about thirty chords, no search takes it whole.

- 25 of the 26 are arcs the test takes at 8, of chords the tolerances left. At 7 the
  tolerances take seven of those chords first, as an arc a tenth larger (`h15b.pdf`
  `p1:op7030`: ten chords the test reads as 114 degrees at 0.779 mm, of which the first
  seven are 69 degrees at 0.941 mm within the grid's tolerance). The test is then asked of
  what is left, under seven chords or a shorter run, and finds a shorter arc or none.
- For 20 of the 25 that was a run of seven taken where the eight chords from its first do
  not fit, or are not there. For 5
  it was the rule that let such a run give way to a longer arc from one of its chords: the
  search made again from there has no hint from the start before it, and finds arcs of
  eight chords that the search at 8 does not (`h15b.pdf` `p1:op10459`, chords 5 to 12,
  which the search at 8 reaches with a hint and never tries as eight).
- The last one is an arc the tolerances take at 8 (`2120.pdf` `p1:op36294`, ten chords
  from the fifteenth) that the same rule displaced by one of eight chords from the eighth.

**What was done.** The whole read with 8 comes first, and the short runs last.

- `arcPlan` finds the arcs as if eight were the least, whatever the options say, and joins
  them, drops them and has them give up chords as it always did. `curvePlan` then finds,
  in every subpath, the ellipses and the circles and arcs of the test, with eight as the
  least too. That is all the read with 8 has of circles, arcs and ellipses, found the way
  that read finds it.
- Only then, where an arc may have fewer chords, the short runs are looked for in the
  chords none of those took (`ArcRecovery.shortRuns`): by the tolerances
  (`planShortRuns`), and then by the test, off the chords of a longer run it refused,
  which would otherwise put a piece of a refused run to the test (one unmatched arc on
  `2120.pdf` where this was left out). The splines come after.
- A short run is tried from a chord only where the eight chords from there do not fit one
  circle evenly, or fewer than eight are left in the stretch. The rule that a short run
  gives way to a longer arc is gone, and with it the fall back to seven inside the search
  for the longest run.
- Short runs that meet on one circle are joined with one another first, and what they
  make is then joined to an arc the tolerances took that it carries on, which is fitted
  again over both. Two arcs of the read with 8 are joined only through a short run between
  them: a join that would put two of them end to end is left out. Nothing else that was
  found is looked at again.
- Where the least is six or under, a short run of fewer than seven chords gives way to a
  run of more chords that starts on one of its chords, as a run under eight did to a
  longer arc before this change (a second review found the rule gone with nothing in its
  place: five chords stood where seven from the second of them are an arc).

So every circle, arc and ellipse of the read with 8 is in the read with 7 as it is there,
by construction, but for an arc that a short run is joined to, which is a longer arc on
its circle. `ArcRecovery.recover`, for a caller with one run of elements and no page, does
the same in small: the arcs as if eight were the least, then the short runs in the
stretches those left.

**A first form did not hold**, and the pairs did not show it. It asked the test early, for
each subpath as its arcs were searched, kept what the test took for its turn, and let the
short runs of the tolerances be joined and judged in one pass with the longer arcs. That
is before the ellipses are found and before `arcPlan` has a run with a curve give up its
chords, so the test was asked of other stretches than it is with 8. A review by reading
found it, and each case was then built by hand (`LongerArcTests`), read with 8 and with 7:

- Half an ellipse of 48 chords, a corner and an arc of ten chords eight steps in radius,
  in one stroke. With 8 the ellipse takes its chords and the test the ten (0.660 mm, 125.5
  degrees). Asked early, the test had the ellipse's chords in its stretch, started a run in
  them, and took nine of the ten (0.634 mm, 115.6 degrees).
- A curve of some forty degrees and the ten chords of `h15b.pdf` `p1:op7030`, in one
  stroke. The tolerances take the curve with the first chords as one run, which sweeps
  under the minimum and gives its chords up. With 8 the test is asked after that and
  takes all ten (0.779 mm, 114.1 degrees); asked early it had the chords that run left,
  and took nine (0.756 mm, 104.7 degrees).
- A short run joined in the same pass as the longer arcs could change what those were
  beyond making one longer: a second way on from an arc's end makes its join ambiguous,
  an ellipse is refused for an arc that lies only partly in its stretch, and a run with a
  curve that a short run carries past the minimum sweep keeps the chords it gives up with
  8. None of the three was built as a case; the join that remains was (a stroke of ten
  chords and one of seven on its circle are one arc of seventeen, with the centre, radius
  and start of the ten).

A search over such strokes, on the grid of 300 to the inch, was run on both forms: 1,536
of the half ellipse and an arc of 10 to 14 chords leaving it at twelve angles (80 of them
with an ellipse and an arc of the test at 8), and 1,008 of a curve before or after one of
the four shapes of `LongerArcTests`. The first form lost an arc of the read with 8 in 8 of
the first 373 and in 12 of the first 44; this one in none of the 2,544. On the 326 pairs
the two forms give the same circles and arcs to the byte, at 7 and at 8.

**Result** (326 pairs, release binaries of the commit before and of the change; dash
recovery off).

| | Fits | Matched | Unmatched | Reference with no fit |
|---|---|---|---|---|
| All, before | 261,729 | 250,151 | 3,736 | 120,503 |
| All, after | 261,728 | 250,150 | 3,736 | 120,502 |
| PDFWriter (116), before | 36,173 | 32,631 | 1,093 | 67,523 |
| PDFWriter, after | 36,172 | 32,630 | 1,093 | 67,522 |
| Distiller (173), before and after | 196,576 | 190,698 | 2,075 | 46,527 |
| MicroArts (35), before and after | 28,385 | 26,278 | 517 | 6,402 |
| Ghostscript (1), before and after | 276 | 255 | 21 | 21 |
| PDF-XChange (1), before and after | 319 | 289 | 30 | 30 |

- The check: 0 arcs of the read with 8 are without their arc at 7, where 26 were. Held to
  more than the check asks, all 258,006 fits and ellipses of the read with 8 (257,745
  circles and arcs, 261 ellipses) are in the read with 7 with the same strokes, number of
  segments, centre, radius or axes, and angles, to 0.00001 mm and 0.001 degree: no short
  run is joined to a longer arc on these sheets.
- With `--min-lines 8` the table of fits is that of the commit before to the byte, and so
  are the arcs of all 326 first pages.
- At 7 the table differs on `2120.pdf`, `h15a.pdf` and `h15b.pdf` and on no other sheet:
  30 fits are gone and 29 are new, all 59 matched. The 30 are arcs of 7 to 11 chords (221
  chords, 2,477 degrees between them) with a median radius error of 0.063 mm on the paper
  and 8 over 0.1; the 29 are arcs of 7 to 17 chords (291 chords, 3,497 degrees) with a
  median of 0.026 and 4 over 0.1. One reference arc more is matched.
- The one matched fit fewer is two arcs made one. `h15a.pdf` `p1:op9595` had arcs of 7
  and 8 chords on one reference circle that are the arc of 17 chords the read with 8 has;
  `2120.pdf` `p1:op36294` three that are two again and `h15b.pdf` `p1:op8915` two that
  are one again. Against that, `h15b.pdf` `p1:op17308` is the arcs of 9 and 8 chords of
  the read with 8, where it was one of 11 that left six chords as lines, and `2120.pdf`
  `p1:op36339` has an arc of seven chords it had not. No matched arc is lost without a
  longer one on its chords.
- The other 113 sheets of PDFWriter's have the same fits row for row, so the fits of
  seven chords that issue 65 added are kept: 3,983 of its 4,005, of which 3,909 match
  where 3,931 did. 23 that stood on the chords of a longer arc are gone. Two more differ
  because a short run is now tried from every chord, where the search as it was went on
  from where the start before had reached: the new one in `p1:op36339`, and one in
  `2120.pdf` `p1:op25944` that starts 36 degrees earlier on its circle (radius 0.008 mm
  off the reference where it was 0.020).
- By kind, the typed read of the 326 first pages differs on the three sheets only (21
  polylines and 5 lines fewer, one arc fewer, 70 more chords replaced); the ellipses and
  splines are the same on every sheet.
- `pdfprobe typed` on the 364 synthetic pairs: the report and its tables are the same to
  the byte, so no recall moved.
- Time: `fittedDrawing()` of PDFWriter's 116 sheets runs 16 per cent more instructions
  (140.2 to 162.5 thousand million for the 116 reads, the parsing with them; 10.2 s of
  processor time to 11.3 on a machine busy with other work). It is the two searches for
  short runs, by the tolerances and by the test, at one circle fit a chord each. On the
  other 210 sheets nothing is added (320.1 and 319.9 thousand million), nor with 8 as the
  least (136.1 and 135.8 on the 116).

Issue 74 (a run that does not fit is taken not to fit at any greater length) is not fixed
by this. What is gone of it: the give way rule it names, and its remaining case
(`2120.pdf` `p1:op28653`, arcs of 9 and 12 chords that were two of 7). What remains is in
the search for the arcs of eight chords or more, which this change leaves as it is so that
the read with 8 does not move: a first run of eight that does not fit still rules out the
longer runs from that start, and a start reached with a hint from the one before never
tries its first eight chords at all (the arc of chords 5 to 12 above). None of these small
circles is read as one circle: `h15b.pdf` `p1:op10459` is thirty chords read as arcs of
153, 91 and 109 degrees.

Not verified. No case was looked at as a picture. The check was run on the first page of
each pair, not on the corpus outside the pairs. `arc-pairs` with dash recovery on,
`line-type-pairs`, `smooth-census` and `arc-misses` were not run again. No sheet of the
pairs has a short run joined to a longer arc, so that join is shown by the hand-built
strokes alone, and by four of the synthetic pairs, where an arc of 276 degrees and a run
of seven chords that carries it on are one arc of 356 degrees, as before the change. The
splines were compared between the two forms only by their number on each sheet, and not
between 7 and 8. The joins left out for putting two arcs of the read with 8 end to end
have no case built for them.

**With 6 as the least** (`--min-lines 6`, the same binary): fits 262,205, matched 250,622,
unmatched 3,741, references with no fit 120,102, where the release of issue 65 had
262,196, 250,613, 3,741 and 120,117. The check holds against 8: 0 of the 257,745 circles
and arcs of the read with 8 are without their arc at 6. It does not hold against 7: 7 of
the 261,728 arcs of the read with 7 are a shorter arc of another radius at 6 (`2120.pdf`
4, `h15b.pdf` 3; `2120.pdf` `p1:op19261`, 88.2 degrees at 0.774 mm, is 66.5 degrees at
0.878 mm). That is the defect of this issue one chord down, among the short runs
themselves, and it was not traced: the tolerances' short runs are all found before the
test's, so a run of six by the tolerances may stand on the chords of a run of seven the
test would take. The rule that a short run gives way to a longer one from one of its
chords changes no arc on the pairs at 6, and none at 7, where no run is under the most a
short run has. A least under 6 was not measured.

### A closed run of chords, asked whole (2026-12-25)

Issue 80: a small circle of about thirty chords on a coarse grid is read as two or three arcs
of different radii, and not as one `CIRCLE`. Issue 74 is the search behind it: a run that does
not fit is taken not to fit at any greater length.

**The count** (326 pairs, the commit before; 7 as the least number of chords).

- By the reference: 225 of its circles are read as two or more arcs that together cover 330
  degrees or more of the circle. 165 are on Acrobat PDFWriter's sheets, 28 on the one of
  Ghostscript and 32 on the one of PDF-XChange. Only 8 of them are one stroke of chords, which
  is this issue (`2120.pdf` 7, `h15b.pdf` 1), and one more is a circle that `2120.pdf` draws
  twice, each stroke an arc of 339 degrees. Another 23, on 16 sheets of PDFWriter's, are two
  strokes of chords that each draw half a circle and are not joined (below, "Not this
  issue"). The other 193 are arcs of curves, or of curves and chords, in several strokes, and
  were not looked into.
- By the strokes: the pairs hold 541 subpaths of seven chords or more, and nothing else, that
  end where they start, on a grid of 0.04 to 0.09 mm; 532 of them are on five sheets
  (`2120.pdf`, `h15a.pdf`, `h15b.pdf`, `dd12.pdf`, `ws1.pdf`). 85 are read as one circle. 22
  more pass, whole, everything the calibrated test asks of a run of chords, and are not one
  circle: 14 of 8.9 to 9.9 grid steps in radius are two or three arcs (4 and 10), and 8 of
  10 steps or more are one arc of 339 to 359 degrees with a chord or two left over. A
  further 44 fail one thing only, the largest step of a chord: circles of 15 to 21 chords
  (one of 25) and 4.6 to 7.1 steps in radius, of which 12 are one arc, 6 are two arcs and 26
  are not found at all. The count by the reference above sees 10 of these 66 strokes, since
  it asks for two arcs that cover the circle.

**The cause**, shown on `h15b.pdf` `p1:op10459` (thirty chords, 9.41 steps in radius; the
best circle of all thirty is within 0.59 of a step of every vertex).

- The tolerances cut it. The grid's tolerance of one step applies from a radius of ten steps
  (`gridMinimumRadius`); under that a run of chords is held to 0.003 mm, which no chord run
  on this grid meets. So the circle of 9.41 steps is no run for the tolerances, but eight of
  its chords (the fourteenth to the twenty-first) fit a circle of 10.22 steps, which gets the
  whole step, and are taken as an arc of 91 degrees. All 14 circles have one to three such
  arcs, of 0.85 to 0.97 mm where the circle is 0.76 to 0.84.
- The test then has two stretches and not the circle: it takes thirteen chords as 153
  degrees at 0.827 mm and nine as 109 at 0.753. Put to it whole, the thirty are a circle
  (chi square 0.27 where 9.21 is the limit).
- For the 8 of ten steps or more it is issue 74 as it stands. The whole run passes the
  tolerances as a circle, but the eight chords from its first vertex do not: their best
  circle is under ten steps (9.07 to 9.94) or, for chords in a line, has no radius, so
  there is no grid tolerance for them and the search gives the start up. On four of the
  eight the next start goes the same way. The arc found starts a chord or two later and
  runs to the end of the subpath, 339 to 359 degrees, with those chords left as lines.
- For the 44 the search is the test's own, which holds every chord to
  `maximumLineStepDeg` (24 degrees) and has no allowance for the grid there, since it is
  made with the grid's tolerance off. A circle of 6.5 steps cut into twenty chords of 18
  degrees has chords of up to 24.7 once they are rounded; one of 5.15 steps and sixteen
  chords, up to 31.3. The run stops at the first such chord.
- Joining (`ArcJoining`) is not what fails here: the pieces are in one subpath with chords
  between them, their radii differ by a tenth, and an arc of the tolerances and an arc of
  the test are not put to it together.

**What was done.** A subpath of chords that ends where it starts is asked whole, after the
tolerances' arcs and the ellipses, before the test's search and with no search
(`CurveClassifier.closedChordCircle`, called from `curvePlan`). It is one circle where the
whole passes what a run of the test's search passes (one circle within 3.5 noises of every
vertex, once round one way, chords that average a grid step, the test), and where a whole
turn allows two things:

- The largest step. The mean step of a whole turn is the turn over the number of chords,
  which the rounding does not change, so the mean is held to 24 degrees (15 chords or
  more) and each chord to 24 degrees and what two ends moved by the tolerance add to its
  angle, as the tolerances read a chord under the grid's tolerance. That allowance is every
  chord's and not one chord's, and it is wide on a small circle: 22 degrees more at 5.3
  steps of radius and 29 more at 4.
- What a whole turn shows (`CircleTest.WholeTurn`). With the step that wide, a closed stroke
  that is no circle passes all of the above (the study below), so three statistics of the
  vertices are asked, each a chi square under the noise the test assumes and each held to
  its 1 per cent point. (1) The second, third and fourth harmonics of what the vertices
  leave over, together: six degrees of freedom. An oval leaves its best circle twice a
  turn, a rounded triangle three times and a rounded square four, and the cubic and
  quartic terms of the test see little of any over a whole turn. (2) The sum of the squares
  of what they leave over: the vertices less three degrees. (3) What the vertices are off an
  even division of the turn, along the circle, the phase and the first harmonic taken out:
  the vertices less three degrees. The third says more than "a circle": it says a driver
  cut it evenly, and it is what the rule costs (below).

The circle is fitted to the vertices once each. The last vertex of a closed stroke is its
first again, and the search's fit, the test and the radius's sigma counted it twice; the
tolerances' own circles did not. The arcs the tolerances took of the
subpath are released, as an ellipse releases them, where each lies wholly in it. This is
in the read with eight as the least, so the reads with 7 and with 8 both have it.

**Strokes that are no circle** (the pre-PR review's finding). Hand-built closed strokes,
rounded to the grid of 300 to the inch at 40 random placements each (the square once
upright and once turned at random), put to the rule. "Before" is the rule with the second
harmonic alone, as first written; the last column is the test's own search on the same
stroke, which this change does not touch.

| Stroke (grid steps) | Chords | Before | After | The search |
|---|---|---|---|---|
| Square, half-side 5, corners 3.0 | 18 to 20 | 15 and 4 | 0 and 0 | 0 |
| Square, half-side 5, corners 3.5 | 20 | 40 and 40 | 0 and 0 | 0 |
| Square, half-side 6, corners 3.0 | 24 to 28 | 18 and 9 | 0 and 0 | 0 |
| Square, half-side 6, corners 4.0 | 23 to 24 | 37 and 33 | 0 and 0 | 0 |
| Square, half-side 7, corners 5.0 | 27 to 28 | 40 and 31 | 0 and 0 | 0 |
| Square, half-side 8, corners 6.0 | 36 | 31 and 34 | 0 and 0 | 31 and 31 |
| Square, half-side 10, corners 7.0 | 44 | 32 and 11 | 0 and 0 | 30 and 10 |
| Square, half-side 3, sharp, 4 chords a side | 16 | 40 | 0 | 0 |
| Triangle, corners 4.0 about a circumradius of 2 | 18 | 26 | 0 | 0 |
| Triangle, corners 6.0 about 3 | 21 | 2 | 0 | 0 |
| Hexagon, corners 4.0 about 2 | 24 | 39 | 34 | 25 |
| Hexagon, corners 4.0 about 3 | 24 | 39 | 0 | 0 |
| Hexagon, corners 4.0 about 4 | 24 | 38 | 0 | 0 |
| Hexagon, corners 6.0 about 4 | 30 | 40 | 0 | 1 |
| Hexagon, corners 6.0 about 6 | 36 | 36 | 0 | 34 |
| Hexagon, corners 2.0 about 6 | 23 to 24 | 32 | 0 | 0 |
| Hexagon, sharp, circumradius 8, 3 chords a side | 18 | 21 | 0 | 2 |
| Circle, radius 5.0 | 16 | 37 | 40 | 0 |
| Circle, radius 6.5 | 20 | 39 | 39 | 15 |
| Circle, radius 8.0 | 25 | 40 | 40 | 40 |
| Circle, radius 9.4 | 30 | 38 | 39 | 40 |
| Circle, radius 12.0 | 38 | 40 | 39 | 40 |
| Circle, radius 20.0 | 63 | 40 | 40 | 40 |

- The finding is confirmed with the reader's own code: a square of half-side 5 with
  corners of 3.5 was a circle 40 times in 40, and a square of three steps a side in
  sixteen chords 40 in 40.
- The harmonics and the sum of squares are not enough. A square of half-side 5 with
  corners of 3.5 is 0.31 of a step off its best circle, the rounding being half a step
  either way: with those two alone it still passed 40 in 40 (79 of 80 with the turned
  ones), and half-side 6 with corners of 4 passed 26 and 27 in 40. The sharp square is
  what the sum of squares takes out (40 to 0). What tells the rest is along the circle: a
  side is one long chord between runs of short ones (26 to 41 degrees between 7 to 23 for
  half-side 5 with corners of 3.5), and the evenness of the rounded squares is 1.7 to 8
  times its limit. The margin is not wide: the circles of the pairs that fail it are at 1.0
  to 1.8 times, and one at 3.3 (below).
- One shape still passes: a hexagon whose corners of 4 steps stand about a circumradius of
  2 is 0.13 of a step off a circle, with steps of 13 to 17 degrees. The grid does not
  tell it from a circle, and the search took 25 of the 40 before this change.
- The search after the rule still takes the larger rounded squares and hexagons, whose
  chords are all under 24 degrees (the last column). That is the read as it was, and is
  issue 89 with more shapes than its oval.
- On closed ellipses at twenty placements each, the whole of one of 6 steps by 5.4 is a
  circle in 11 of 20 and of 6 by 5.1 in none (8 by 7.2: 1; 10 by 9: none); circles of 6 to
  20 steps pass 20 in 20.

**Result** (326 pairs, release binaries of the commit before the rule and of the change,
dash recovery off; `arc-pairs --exclude-layer ADD_LINE`).

| | Fits | Matched | Unmatched | Reference with no fit |
|---|---|---|---|---|
| All, before | 261,728 | 250,151 | 3,737 | 120,500 |
| All, after | 261,723 | 250,146 | 3,737 | 120,475 |
| PDFWriter (116), before | 36,172 | 32,630 | 1,093 | 67,522 |
| PDFWriter, after | 36,167 | 32,625 | 1,093 | 67,497 |
| Distiller (173), before and after | 196,576 | 190,701 | 2,074 | 46,526 |
| MicroArts (35), before and after | 28,385 | 26,275 | 520 | 6,402 |
| Ghostscript (1), before and after | 276 | 255 | 21 | 21 |
| PDF-XChange (1), before and after | 319 | 290 | 29 | 29 |
| All with `--min-lines 8`, before | 257,745 | 246,242 | 3,663 | 124,364 |
| All with `--min-lines 8`, after | 257,747 | 246,244 | 3,663 | 124,336 |

The fits and the matched are fewer because two or three arcs on one reference circle are one
circle; the references with a fit are 25 more (28 with 8 as the least). The rows before are
this run's, of the commit before: they differ by one to three from the table of the section
above in the matched and the unmatched, which was not traced.

- Three sheets differ, all PDFWriter's: `2120.pdf` (39 circles), `h15a.pdf` (10) and
  `h15b.pdf` (15). The other 323 have the same fits row for row.
- 64 circles are new, of 15 to 224 chords and 0.38 to 6.0 mm (4.5 to 71 steps). 63 match
  a reference circle, with a median radius error of 0.003 mm and none over 0.012.
- 69 arcs are gone, in 39 of those 64 strokes, and each is replaced by the circle of its
  stroke. 68 matched: 67 the reference circle the new circle matches, and one, eight
  chords of `h15a.pdf` `p1:op17239` fitted at 0.970 mm, the circle beside it (centre 0.17
  mm off), which its own stroke `p1:op17206` still matches. Their median radius error was
  0.026 mm, 17 were over 0.05 and the worst 0.150. The other was an unmatched arc of 348
  degrees (`h15b.pdf` `p1:op18915`) and is an unmatched circle: the reference has nothing
  there.
- 11 circles that the test's search already found whole are fitted again with the closing
  vertex once (`2120.pdf` 6, `h15a.pdf` 3, `h15b.pdf` 2; 18 to 24 chords). Their radii move
  by 0.05 to 1.4 micrometres and each matches the reference circle it matched. The 64 new
  circles moved as little against the first form of the rule, which counted the vertex
  twice: their median radius error is 0.0031 mm and the largest 0.0118, as it was.
- 25 circles of the reference have a fit that had none. No fit that matched is without a
  fit on the same reference circle, and no fit is newly unmatched.
- What the evenness costs: of the closed strokes on the six sheets that hold them, the
  first form of the rule would take 150 if asked, and this one 131. The harmonics and the
  sum of squares refuse none of the 150; the evenness does. 17 of the 19 are circles of
  ten steps or more that the tolerances or the search read anyway, as before, many
  closed by one chord of half the step of the others. Two were circles of the first form of the rule and are again what
  they were before it: `oh60.pdf` `p1:op20122` (25 chords at 0.30 mm on the grid of 600
  to the inch, cut in steps of 7 to 32 degrees; the reference has it, as an `ARC` of 359.8
  degrees, and the read has no fit for it), and `h15a.pdf` `p1:op19421` (557 chords at
  15.0 mm, an unmatched arc of 358.7 degrees again).
- With `--min-lines 8` the same 64 circles are new and the same 11 fitted again, row for
  row, and 62 arcs are gone (the 7 others were short runs). Every row of the table of fits
  with 8 is a row of the table with 7.
- `pdfprobe typed` on the 364 synthetic pairs: the three tables (`truth.tsv`,
  `conics.tsv`, `fits.tsv`) are the same to the byte as the commit before the rule gives,
  and the report but for its lines of times: no fit of a synthetic pair moved.
- Time: `pdfprobe arcs` over PDFWriter's 116 sheets ran 163.5 and 163.7 thousand million
  instructions before the rule and 163.5 and 163.6 with it (two runs each; 16.3 and 16.6 s
  of processor time before, 16.5 and 16.7 after), and over the other 210 sheets 335.2
  before and 334.4 and 335.5 after. The rule costs two circle fits and a few passes over a
  closed subpath of chords, of which the pairs have 541, and is not seen in the totals.

**Issue 74** is closed for a subpath that closes and not for an open run. What remains was
measured on the change: in the chords the search for eight or more leaves, every start and
every length of 8 to 120 chords was put to the tolerances. 180 runs pass that the search
does not find, all on PDFWriter's sheets. 150 are chords the read already has as one arc
(the test, or a short run, took them). 30 are in no arc: 25 are one shape on 17 sheets,
eight chords of 45.3 degrees and 22.2 steps in radius, whose radius is 0.17 to 0.37 mm (a
fifth) off the nearest reference arc, and 6 match nothing. So on these pairs a search
without the flaw adds no arc the reference confirms to a tenth of a millimetre, and the
search was left as it is.

**Limits.** The rule is measured on three sheets of one writer and one family of drawings;
the 15 chords and the 3.5 noises are not tuned on them (they are the largest step and the
test's tolerance, which were there), and the three statistics have no number of their own
but the 1 per cent point. Nothing else has been tried against them.

- A circle whose centre is anywhere between the grid's points fails one of the three at 1
  per cent 1 to 3 times in 100, and is then read as it was before the rule. One that the
  driver did not cut evenly fails the third always (`oh60.pdf` above).
- A circle centred on a point of the grid, or half a step from one, is refused far more
  often. The statistics take the errors of rounding as independent, and there they repeat
  with the grid's symmetry, which is a harmonic of the turn. Circles cut evenly, the first
  vertex at a random angle, 400 each, with the reader's own code (per cent the statistics
  refuse; the rule as a whole refuses up to 7 more, at the tolerance or the step):

  | Radius (steps), chords | On a grid point | Half a step off in x and y | Half a step off in x | Anywhere |
  |---|---|---|---|---|
  | 5.0, 16 | 12.0 | 26.8 | 5.8 | 0.5 |
  | 6.5, 20 | 18.2 | 0.5 | 15.8 | 1.0 |
  | 9.0, 24 | 0.0 | 34.0 | 39.0 | 1.0 |
  | 9.4, 30 | 12.2 | 22.8 | 20.8 | 2.2 |
  | 12.0, 32 | 17.0 | 42.0 | 30.5 | 3.2 |
  | 20.0, 64 | 27.5 | 37.5 | 32.5 | 1.2 |

  Most of it is the harmonics (up to 42 in 100), then the evenness (up to 27) and the
  residual (up to 15). A refused circle is read as before the rule, so none is lost
  against it; from ten steps of radius the tolerances read the circle first and the rule
  is not asked. How many circles of real sheets sit so was not counted. The statistics
  were left as they are in that change, and were replaced in the next (the section below,
  issue 94).
- A shape within a fifth of a step of a circle whose vertices divide the turn evenly is
  read as that circle (the hexagon above).

- A closed oval within a grid step of a circle is still read as a circle by the test's
  search that comes after, where its chords are all under 24 degrees, as before this
  change: on the same placements, 17 of 20 for 8 steps by 7.6, 7 for 8 by 7.2 and 2 for 8 by
  6.8. The three statistics are in the new rule only (issue 89).
- A circle of under 15 chords is not asked whole: 361 closed strokes of 7 to 14 chords and
  2.1 to 4.6 steps in radius on `2120.pdf`, `h15a.pdf` and `h15b.pdf` would pass with the
  step read this way, and for 12 of them (nine chords, steps of up to 55 degrees) the
  reference has an arc and no circle. They stay as they were (no fit; issue 90). Since
  read, where they are a turn the driver cut: "Closed strokes of 7 to 14 chords" below.
- An arc of the subpath that is also drawn in another subpath (joined across strokes)
  keeps the subpath as it was read. No sheet of the pairs has one; a test builds one.
- A subpath an ellipse took chords of is left as read, and no case was built for a test:
  the ellipse test took none of 1,055 closed strokes of chords within three steps of a
  circle (semi-axes of 6 to 40 steps), so no stroke was found that both would take.

**Not this issue** (issue 88). 23 circles of the reference on 16 sheets of PDFWriter's (`mn60-1.pdf`
to `mn60-4.pdf`, `ohf60.pdf`, `ohf61.pdf`, `ohn36.pdf` with five, `ohn61-1.pdf`,
`ohn61-2.pdf`, `ohy61.pdf`, `ohyn61-1.pdf`, `ohyn61-2.pdf` with two, `ohyn63.pdf`,
`syn60.pdf`, `syn61-1.pdf` and `syn61-2.pdf`) are two strokes that each draw half: 21 of 29
chords, 182.8 and 177.7 degrees, at 0.956 mm on the grid of 600 to the inch, and 2 of 69
chords at 2.185 mm. Each half is an arc of the tolerances, and the two are not joined into
a circle. `ArcJoining` fits the two again as one
run and refuses it for chords too unlike (10.91 where the limit for 58 chords is 9.91),
though each half has the same 10.92 against a limit of 9.27 and 10.65. The halves were not
traced further; taking in an end chord (`gridAbsorbEndChords`) does not ask the limit
again, which would explain a half that stands over it. Traced and joined since ("Two half
circles of chords", below).

Not verified. No case was looked at as a picture. Only the first page of each pair was
read, and the corpus outside the pairs not at all. `arc-pairs` with dash recovery on,
`line-type-pairs`, `ellipse-census`, `smooth-census` and `arc-misses` were not run again.
The reads with 6 as the least were not compared.

### A whole turn as a circle a driver cut (2026-12-26)

Issue 94: the closed-stroke rule of the section above refuses a true circle whose centre is on
a point of the grid, or half a step from one, up to 4 times in 10. Its three statistics are
chi squares, which take the errors of rounding as independent, and round such a circle the
errors repeat with the grid's symmetry.

**The measurement again**, with the reader's own code at the commit before. Circles cut
evenly and rounded to the grid of 300 to the inch, the first vertex at a random angle, 400 to
a cell, one seed (not the issue's, so the cells differ from its table by a few). Per cent
refused: by the three statistics, and by the rule as a whole.

| Radius (steps), chords | On a grid point | Half a step off in x and y | Half a step off in x | Anywhere |
|---|---|---|---|---|
| 5.0, 16 | 15.0 and 15.0 | 26.0 and 26.0 | 6.5 and 11.0 | 1.2 and 1.2 |
| 6.5, 20 | 22.0 and 22.0 | 1.2 and 1.2 | 15.5 and 18.5 | 2.0 and 2.2 |
| 9.0, 24 | 0.0 and 0.0 | 30.2 and 30.2 | 38.8 and 39.2 | 0.2 and 0.5 |
| 9.4, 30 | 13.8 and 18.8 | 16.0 and 16.0 | 20.8 and 20.8 | 0.8 and 1.2 |
| 12.0, 32 | 21.2 and 21.2 | 39.8 and 39.8 | 28.8 and 29.0 | 3.8 and 3.8 |
| 20.0, 64 | 26.5 and 26.5 | 37.8 and 37.8 | 35.0 and 36.0 | 2.2 and 2.2 |

- What the rule refuses over the statistics is the calibrated test's own chi square (the
  cubic and quartic terms of what the vertices leave over), which makes the same assumption.
  With the statistics out of the way it alone refused 0 to 16.8 in 100 of the same circles:
  16.8 at 9.0 steps half a step off in x, 11.0 at 12.0, 8.8 at 20.0, 6.5 at 9.4 on a grid
  point, and 1.0 or less with the centre anywhere. The tolerance and the step refused none.

**What the strokes of the pairs say of the cut.** 79 closed strokes of the 326 pairs reach
the statistics (`2120.pdf` 47, `h15a.pdf` 14, `h15b.pdf` 17, `oh60.pdf` 1), and they take
75. Each was asked whether some circle, cut into as many equal parts as the stroke has
chords, has a vertex within half a grid step, in x and in y, of each of the stroke's.

- 37 of the 75 are such a circle. The other 38 have a vertex 0.50 to 0.78 of a step off
  the best even cut, which rounding does not do.
- The driver does not always divide the turn. It steps round by one angle and closes the
  stroke, and the chord that closes it is what is left: `2120.pdf` `p1:op32099` is fifteen
  steps of 22.5 degrees and two chords of 11, and the 224 chords of `p1:op24986` are steps
  of 1.6 degrees closed by one of 0.8. With the step free between the turn over the number
  of chords and the turn over one fewer, 74 of the 75 are a circle so cut (the farthest
  vertex 0.36 to 0.499 of a step off).
- The last, `2120.pdf` `p1:op32289` (16 chords at 5.1 steps), is one only with a step of
  the turn over 16.5 and a seventeenth vertex that rounds onto the first: the driver made a
  vertex the rounding put on its neighbour.

**What was done.** The three statistics are gone, and one question is asked in their place
(`CircleTest.SteppedCut`): whether some circle, stepped round by one angle from some first
angle, has a place within half a grid step, in x and in y, of each vertex in turn. Half a
step is what rounding to the grid moves a coordinate by, and no more, so this is a bound and
not a statistic, and nothing in it was fitted to a sheet.

- For one step the place of vertex `i` is linear in the centre and in the radius times the
  cosine and the sine of the first angle, so the least of the largest error is a linear
  programme of four unknowns (`MinimaxFit`: the simplex method on the dual, which has five
  rows).
- The step is searched from the turn over the number of vertices to the turn over one fewer
  (the closing chord is more than nothing and no more than a step), and then, where that
  finds none, down to the turn over one more with a further place that must round onto the
  first vertex. A change of the step moves no place by more than the radius times the number
  of steps times the change, so a stretch of steps whose middle is further over half a step
  than that holds none that meets it; the others are halved, down to a ten-thousandth of a
  grid step. The even cut is tried first.
- The test's chi square is not asked of a stroke that passes. Its radius, its sigma and the
  rest of what the test reports are as before.
- The 15 chords, the 3.5 noises and the step of each chord are as they were.

**Result on the circles of the table**: none of the 9,600 is refused, by the question or by
the rule as a whole, at any centre.

**Strokes that are no circle.** The strokes of the section above, 40 placements each (one
seed; a square upright and turned at random, the rest turned at random). "Reach" is how many
pass all that comes before the question; the next two are how many the rule takes, with the
statistics and with the cut.

| Stroke (grid steps) | Chords | Reach | Statistics | Cut |
|---|---|---|---|---|
| Square, half-side 5, corners 3.0 | 19 to 20 | 8 and 7 | 0 and 0 | 0 and 0 |
| Square, half-side 5, corners 3.5 | 20 | 39 and 40 | 0 and 0 | 0 and 0 |
| Square, half-side 6, corners 3.0 | 24 to 28 | 26 and 11 | 0 and 0 | 0 and 0 |
| Square, half-side 6, corners 4.0 | 23 to 24 | 40 and 33 | 0 and 0 | 0 and 0 |
| Square, half-side 7, corners 5.0 | 28 | 40 and 39 | 0 and 0 | 0 and 0 |
| Square, half-side 8, corners 6.0 | 35 to 36 | 32 and 34 | 0 and 0 | 0 and 0 |
| Square, half-side 10, corners 7.0 | 44 | 15 and 9 | 0 and 0 | 0 and 0 |
| Square, half-side 3, sharp, 4 chords a side | 16 | 40 | 0 | 0 |
| Triangle, corners 4.0 about a circumradius of 2 | 18 | 27 | 0 | 0 |
| Triangle, corners 6.0 about 3 | 21 | 2 | 0 | 0 |
| Hexagon, corners 4.0 about 2 | 28 to 30 | 40 | 22 | 1 |
| Hexagon, corners 4.0 about 3 | 24 to 30 | 40 and 40 | 0 and 0 | 0 and 0 |
| Hexagon, corners 4.0 about 4 | 27 to 30 | 40 | 0 | 0 |
| Hexagon, corners 6.0 about 4 | 30 to 36 | 40 and 40 | 0 and 0 | 0 and 0 |
| Hexagon, corners 6.0 about 6 | 36 to 42 | 31 and 40 | 0 and 0 | 0 and 0 |
| Hexagon, corners 2.0 about 6 | 22 to 24 | 36 | 0 | 0 |
| Hexagon, sharp, circumradius 8, 3 chords a side | 18 | 23 | 0 | 0 |
| Oval, 8 by 7.6 | 25 | 40 | 31 | 6 |
| Oval, 8 by 7.2 | 25 | 39 | 1 | 0 |
| Oval, 6 by 5.4 | 20 | 40 | 21 | 1 |
| Oval, 12 by 11.4 | 38 | 40 | 2 | 0 |
| Oval, 6 by 5.1, 6.5 by 5.5, 8 by 6.8, 10 by 9, 20 by 19.5, 20 by 19 | 20 to 63 | 20 to 40 | 0 | 0 |
| Circle, radius 5.0 to 20.0, cut evenly | 16 to 63 | 40 each | 40 each | 40 each |
| Circle, radius 5.0, 15.4 steps to the turn | 15 to 16 | 40 | 35 | 40 |
| Circle, radius 6.5, 19.5 steps to the turn | 19 to 20 | 40 | 32 | 40 |
| Circle, radius 9.4, 29.3 steps to the turn | 29 to 30 | 40 | 31 | 40 |
| Circle, radius 12.0, 37.7 steps to the turn | 38 | 40 | 37 | 40 |

- The cut takes no more of any of these strokes than the statistics did.
- The hexagon that the statistics could not tell (corners of 4 steps about a circumradius of
  2, which is 0.13 of a step off a circle) is taken once in 40 where it was taken 22 times,
  and the oval of 8 steps by 7.6 six times where it was 31. Those that are still taken have
  the vertices of a circle stepped evenly, each to the grid point: on this grid they are
  that circle.
- A circle stepped by an angle that does not divide the turn, which the statistics refused
  3 to 9 times in 40 for its uneven last chord, is taken every time.

**Result** (326 pairs, release binaries of the commit before and of the change, dash
recovery off; `arc-pairs --exclude-layer ADD_LINE`).

| | Fits | Matched | Unmatched | Reference with no fit |
|---|---|---|---|---|
| All, before and after | 261,723 | 250,146 | 3,737 | 119,121 |
| PDFWriter (116), before and after | 36,167 | 32,625 | 1,093 | 67,497 |

- One row of the table of fits differs, and the other 325 sheets have the same rows.
  `h15a.pdf` `p1:op19421`, 557 chords at 15.0 mm (177 steps), was an unmatched arc of 358.7
  degrees of the tolerances over 555 of its chords and is an unmatched circle of the test
  over all 557, with its radius 0.07 micrometres less. The reference has nothing there. The
  statistics refused it (its evenness 881 against a limit of some 635: it is stepped by the
  turn over 556.3); the farthest vertex is 0.498 of a step off the circle so cut.
- So of the closed strokes of the pairs, the rule now takes one that it refused, which the
  reference does not confirm, and none of the 75 it took is lost: the 64 circles of the
  section above and the 11 fitted again are the same rows. Three are refused as before:
  `2120.pdf` `p1:op35718` and `p1:op35922` (15 chords at 4.3 steps, closed by a chord of one
  step that runs across the circle; no fit before or after) and `oh60.pdf` `p1:op20122`.
- The recall the issue is about is not seen on these pairs: no circle of theirs that the
  statistics refused sits on a grid point or half step and is confirmed by the reference.
- With `--min-lines 8` the same one row differs (257,747 fits, 246,244 matched and 3,663
  unmatched before and after).
- `pdfprobe typed` on the 364 synthetic pairs: the three tables (`truth.tsv`, `conics.tsv`,
  `fits.tsv`) are the same to the byte, and `pdfprobe digest` of the 326 sheets is the same.
- Time: `pdfprobe arcs` over the 326 sheets ran 501.2 and 501.9 thousand million instructions
  before and 502.9 and 502.1 after (two runs each; 46.5 and 50.0 s of processor time before,
  48.9 and 50.3 after), which is the spread between runs. The question solves 1 to 58 linear
  programmes for a closed stroke of the pairs, 5 on average (up to 298 for a stroke of the
  table above, an oval of 6 steps by 5.4), and all 79 strokes together take under 18 ms, 3.4
  of them the 224 chords of `2120.pdf` `p1:op24986`. A search is given up at 20,000
  programmes and the stroke refused; none came near.

**Limits.** The cut is read off three sheets of one writer (`2120.pdf`, `h15a.pdf`,
`h15b.pdf`, Acrobat PDFWriter's, one family of drawings): that a driver steps by one angle and
closes with what is left, and that it can make one vertex more that lands on the first, are
what those 75 strokes show, and nothing else has been tried against them. The bound of half a
step is the grid's and was not fitted.

- A circle a driver cut otherwise is refused, and read as before the rule: one whose chords
  are not equal steps (`oh60.pdf` `p1:op20122`, steps of 7 to 32 degrees), one a writer
  rounded twice (to its own units and then to the grid, which can move a vertex by more than
  half a step), or one with a vertex lost in the middle of the turn and not at its end.
- A stroke whose vertices are those of a circle so cut is that circle, whatever drew it: the
  hexagon and the oval above, once and six times in 40.
- The step of the grid is the one the reader takes from the subpath's coordinates. A grid
  read too fine refuses circles, and one read too coarse lets more through; neither was
  measured.
- The search over the step stops at a ten-thousandth of a grid step, so a circle that only
  a narrower range of steps explains is refused. None of 9,600 was.

Not verified. No case was looked at as a picture. Only the first page of each pair was read,
and the corpus outside the pairs not at all. Grids other than 300 to the inch were not
simulated (`oh60.pdf` is the one stroke on 600). `arc-pairs` with dash recovery on,
`line-type-pairs`, `ellipse-census`, `smooth-census` and `arc-misses` were not run again.

### The test's search, asked the same of a whole turn (2026-12-26)

(The `arc-pairs` counts of this part were run with `--exclude-layer ADD_LINE`, which it did
not say: "Two sets of counts one fit apart" below.)

Issue 89: the calibrated test's own search over chords, which comes after the closed-stroke
rule, reads a closed oval, or a square or a hexagon with rounded corners, as a `CIRCLE` where
every chord is under 24 degrees and one circle is within the tolerance of every vertex. It
asked nothing of a whole turn but the test's chi square, whose cubic and quartic terms see
little of such a shape once round.

**What was done.** A run of the search that goes all the way round (it ends where it
started, or within a degree of a whole turn) is asked what a closed stroke is asked, whether
its vertices are those of a circle a driver cut (`CurveClassifier.isCut`, the question of the
section above), and is no circle where they are not. Where they are, the chi square is not
asked of it, as it is not of a closed stroke. A run that stops short of a whole turn, and a
circle the tolerances find, are read as before.

It is asked only where the run's circle has the square root of two grid steps or more of its
circumference to a chord. Two places of a cut nearer than the diagonal of a grid square can
round to one vertex, and a driver that writes that vertex once leaves a run that is not the
places of the cut in turn: the question would refuse it, and the test read it before. The
first form of this change asked every whole turn, and of 40 circles of 8 steps cut into 50
and so thinned it read 3 where 0.12.1 read 40. Thinned circles measured 0.78 to 1.35 steps
to a chord (16 sizes of 5 to 12 steps in radius cut into 24 to 400, 40 placements each), so
none is asked, and the read gives 618 of the 640 as a `CIRCLE`, the same number at each size
as the commit before. The number is the diagonal of the grid's square and was not fitted.

**The strokes again**, 40 placements each on the grid of 300 to the inch (one seed, not the
issue's; a square upright and turned, the rest turned at random). "The search" is the search
alone on the stroke, and "the read" is how many `fittedDrawing()` gives as a `CIRCLE` that
the test decided, by the closed-stroke rule or the search: each before (0.12.1) and after
(this change and the one above).

| Stroke (grid steps) | Chords | The search | The read |
|---|---|---|---|
| Square, half-side 8, corners 6.0 | 35 to 36 | 27 and 28 to 0 and 0 | 4 and 4 to 0 and 0 |
| Square, half-side 10, corners 7.0 | 44 | 15 and 6 to 0 and 0 | 0 before and after |
| Hexagon, corners 4.0 about a circumradius of 2 | 28 to 30 | 29 before and after | 33 to 29 |
| Hexagon, corners 6.0 about 6, two chords a side | 36 | 29 to 0 | 0 before and after |
| Hexagon, sharp, circumradius 8, 3 chords a side | 18 | 2 to 0 | 2 to 0 |
| Oval, 8 by 7.6 | 25 | 35 to 6 | 36 to 6 |
| Oval, 8 by 7.2 | 25 | 7 to 0 | 7 to 0 |
| Oval, 8 by 6.8 | 25 | 0 before and after | 0 before and after |
| Oval, 6 by 5.4 | 20 | 15 to 1 | 25 to 1 |
| Oval, 6 by 5.1 | 20 | 1 to 0 | 1 to 0 |
| Oval, 6.5 by 5.5 | 20 | 1 to 0 | 1 to 0 |
| Oval, 12 by 11.4 | 38 | 12 to 0 | 0 before and after |
| Oval, 20 by 19.5 | 63 | 9 to 0 | 0 before and after |
| Circle, radius 6.5, 20 chords | 20 | 16 before and after | 40 before and after |
| Circle, radius 8.0 and 9.4, 25 and 30 chords | 25, 30 | 40 before and after | 40 before and after |
| Circle, radius 9.4, 29.3 steps to the turn | 29 to 30 | 40 before and after | 32 to 40 |

- The issue's rows are confirmed in kind with the reader's own code: its counts (17 of 20
  for the oval of 8 by 7.6, 31 of 40 for the square of half-side 8) are of other placements.
- The two ovals still read as a circle, 6 times and once, have the vertices of a circle
  stepped evenly, to the grid point, and on this grid are that circle.
- The hexagon with corners of 4 about 2 is not asked: its 28 to 30 chords are 1.3 steps of
  its circle each, under the square root of two. The closed-stroke rule takes it once in 40
  and the search 29 times as before. It is the one shape of this table still read as a
  circle that is none, and the table after this one has more.
- The other squares, triangles and hexagons of the section above were never taken by the
  search, having a chord over 24 degrees, and are not: 0 of 40 each, before and after.

**The same shapes in finer chords, which are not asked.** 40 placements each (another seed,
all turned at random), the read as a `CIRCLE` the test decided, 0.13.0 against this change.
"Steps to a chord" is the circumference of the run's circle over its chords, the number
held to the square root of two (1.41).

| Stroke (grid steps) | Chords | Steps to a chord | 0.13.0 | Now |
|---|---|---|---|---|
| Oval, 8 by 7.6 | 25 | 1.96 | 33 | 7 |
| Oval, 8 by 7.6 | 32 | 1.53 | 32 | 2 |
| Oval, 8 by 7.6 | 36 | 1.36 | 33 | 31 |
| Oval, 8 by 7.6 | 39 to 40 | 1.23 | 28 | 26 |
| Oval, 8 by 7.2 | 25 | 1.91 | 9 | 0 |
| Oval, 8 by 7.2 | 39 to 40 | 1.20 | 1 | 1 |
| Oval, 8 by 6.8 | 37 to 40 | 1.17 | 0 | 0 |
| Oval, 6 by 5.4 | 20 | 1.79 | 17 | 2 |
| Oval, 6 by 5.4 | 29 to 30 | 1.20 | 16 | 14 |
| Oval, 9.5 by 9 | 46 to 48 | 1.22 | 21 | 21 |
| Square, half-side 8, corners 6, 7 chords a corner and 2 a side | 36 | 1.5 | 6 | 0 |
| The same, 9 a corner and 2 a side | 41 to 44 | 1.2 | 30 | 30 |
| The same, 9 a corner and 3 a side | 45 to 48 | 1.1 | 31 | 31 |
| Square, half-side 9, corners 6.5, 10 a corner and 3 a side | 48 to 52 | 1.2 | 19 | 19 |
| Hexagon, corners 4 about 2 | 27 to 30 | 1.3 | 30 | 26 |
| Hexagon, corners 6 about 3, 6 a corner and 2 a side | 45 to 48 | 1.2 | 39 | 39 |
| Oval, 8 by 7.6, 25 chords, every second vertex written twice | 25 | 1.96 | 33 | 7 |
| Oval, 8 by 7.2, the same | 25 | 1.91 | 9 | 0 |
| Square of 36 chords above, every third vertex written twice | 36 | 1.5 | 32 | 0 |
| Circle, radius 8, 25 chords, every second vertex written twice | 25 | 2.0 | 40 | 40 |
| Circle, radius 8, 40 places | 39 to 40 | 1.26 | 39 | 40 |

- Under 1.41 steps to a chord the rows are as 0.13.0 read them, to a few placements that
  the closed-stroke rule now refuses: an oval of 8 by 7.6 in 40 chords is a `CIRCLE` at 26
  placements of 40, and the square of half-side 8 in 41 to 44 chords at 30. This is the
  limit of the change, and it is where the issue's shapes are drawn finely.
- The steps are counted over the vertices once each. Counted over the chords as written, a
  vertex a writer repeats would bring a coarse stroke under the number and out of the
  question: the three rows with repeated vertices are read as the same strokes without.
- What would ask the finer runs. Where a driver writes a vertex twice for two places that
  rounded together, the places are all there and the question could be put to them with
  the repeats kept, with no search; no row above is of that kind, and it was not built.
  Where the vertex is written once the places left out have to be found, which is the
  search not written. A weaker question needs neither, whether a circle passes within half
  a step of every vertex with nothing said of the steps, but it lets through what is
  within a step of a circle across, which is most of the table.

- Not this issue, and not changed: the tolerances read some of these as a `CIRCLE` before
  the test is asked, from ten grid steps of radius, where the grid's tolerance of a whole
  step applies (`decidedBy == .gates`). The hexagon with corners of 6 about 6 is one at 31
  placements of 40 (with one chord a side and with two), the oval of 12 by 11.4 at 40, of
  20 by 19.5 at 40 and of 20 by 19 at 32. The same counts before and after.
- Not changed either: a square of half-side 5 with corners of 3.5 (20 chords) is no circle
  at any of 80 placements, and at 10 of the 40 turned ones the test reads 7 to 12 of its
  chords as one `ARC` of 78 to 200 degrees and 5.6 to 8.1 steps in radius, which runs over
  a side. That is a run short of a whole turn, and nothing here asks more of one.

**Result** (326 pairs, release binaries of the commit before and of this change).

- No row of the table of fits differs from the commit before, at the default or with
  `--min-lines 8`: 261,723 fits, 250,146 matched and 3,737 unmatched, and 119,121
  references with no fit, as they were. The search finds a run all the way round on five
  sheets (`tr55000s.pdf`, `to1.pdf`, `ohyn61-2.pdf`, `ohyn61-1.pdf`, `mn60-2.pdf`), one
  each, and the test refused all five before; the question refuses them too. So the pairs
  hold no circle this change could lose, and none it refuses that was read.
- `pdfprobe digest` of the 326 sheets and the three tables of `pdfprobe typed` on the 364
  synthetic pairs are the same to the byte.
- Time: `pdfprobe arcs` over the 326 sheets ran 502.2 and 502.1 thousand million
  instructions, against 502.9 and 502.1 the commit before and 501.2 and 501.9 before both.

**On 0.13.0.** The figures above were measured before 0.13.0 (the join of two half
circles of chords, and the scoring of reference arcs laid end to end) was merged into the
change; "0.12.1" in this section and the one above is the reader of that measurement. Both
changes together, measured again on the merged tree against a release binary of 0.13.0:

| | Fits | Matched | Unmatched | Reference with no fit |
|---|---|---|---|---|
| All, 0.13.0 and now | 261,699 | 250,122 | 3,737 | 118,617 |
| PDFWriter (116), 0.13.0 and now | 36,143 | 32,601 | 1,093 | 67,496 |
| All with `--min-lines 8`, 0.13.0 and now | 257,723 | 246,220 | 3,663 | 122,478 |

- One row differs, in both tables, the one of the section above: `h15a.pdf` `p1:op19421`,
  an unmatched arc of 358.7 degrees that is an unmatched circle. The other 325 sheets have
  the same rows.
- The 23 circles 0.13.0 joins of two half strokes are the same rows. Neither question is
  asked of them: each half is a run short of a whole turn, and the join comes after the
  test and does not go through it.
- `pdfprobe digest` and the three tables of `pdfprobe typed` are the same to the byte.
- Time: `pdfprobe arcs` ran 503.3 and 502.6 thousand million instructions on 0.13.0 and
  502.9 and 502.3 now (two runs each).
- The time of one refused stroke, which the pairs do not show: a circle cut into 500, 2,000
  and 8,000 chords of 1.7 grid steps with one vertex moved a step, two moved, or the whole
  squeezed by 0.8 of a step, in even steps and in steps that do not divide the turn (six of
  each size). The slowest refusal took 3.6 ms, 22 ms and 133 ms of processor time in 12, 20
  and 28 programmes, and taking the circle itself as long (5.0, 23 and 132 ms in 18, 19
  and 28). A programme is some tens of steps over a table as wide as the stroke, so the
  time grows a little faster than the chords and the number of programmes hardly at all.
  These six are not shown to be the slowest there are; the limit of 20,000 programmes is
  what bounds a stroke.

**Limits.** As the section above: the cut is read off three sheets of one writer.

- A true circle that a driver did not cut in equal steps, on a coarse grid, under ten grid
  steps in radius, with every chord under 24 degrees and 1.41 grid steps or more of its
  circumference to a chord, was a `CIRCLE` of the search and is now its chords. No sheet of the pairs has one, so what this costs on real drawings is
  not known. A writer that flattens a circle of Bezier curves, whose steps are not quite
  equal, would be the case to look at.
- A run that goes all the way round and is drawn on past its start by more than a degree
  was never a circle, and is not asked.
- A whole turn of finer chords is read as before, the shapes that are no circle with it
  (the second table above). To ask it the question needs the cut with places left out, which is a search
  over which were, and was not written.

Not verified. As the section above; and no sheet was found on which the search takes a whole
turn, so every figure of what the change refuses is of hand-built strokes.

### Closed strokes of 7 to 14 chords (2026-12-26)

Issue 90: the closed-stroke rule asks a stroke whole only where its mean step is at most
`maximumLineStepDeg`, which is 15 chords at the default, and the circles of fewer stay
their chords. The question the rule asks changed after the issue was filed (the stepped cut
above: a bound, not a statistic), so this is the study of whether it is sound for fewer
chords, and the change it led to. The difficulty is not the rounding: a regular polygon of n
sides is exactly a circle stepped by one angle, so by its vertices a hexagon, an octagon or
a twelve-sided symbol is a circle cut into as many chords, and the cut takes it at any size.

**The census** (a scratch build of `main` before this change, the 326 pairs, layer
`ADD_LINE` left out of the reference). Every subpath of straight segments only, of three
chords or more with a length, that ends where it starts: 2,433, of which 662 are on a grid
of 0.04 to 0.09 mm (all of Acrobat PDFWriter, 300 and 600 to the inch) and 1,771 on finer
grids (all of Acrobat Distiller). What the reference has there is its `CIRCLE` with centre
and radius within 0.1 mm of the circle fitted to the vertices, or failing that its arcs
there, its ellipse, or the `LINE`s and polylines on the vertices. On the coarse grid, by
number of chords (radius in grid steps; the reference's radius where it has a circle):

| Chords | Strokes | Reference `CIRCLE` | Radius, steps | Reference has other | Read before |
|---|---|---|---|---|---|
| 3 | 29 | 25 | 0.74 to 0.89 | 4 nothing | chords |
| 4 | 9 | 4 | 1.18 | 5 squares of `LINE`s, 5 to 27 steps | chords |
| 5 | 54 | 54 | 1.48 | | chords |
| 6 | 29 | 29 | 1.77 to 2.07 | | chords |
| 7 | 30 | 30 | 2.07 to 2.36 | | chords |
| 8 | 70 | 70 | 2.36 to 2.66 | | chords |
| 9 | 106 | 91 | 2.66 to 2.95 | 15, an arc of 313 degrees (below) | chords |
| 10 | 103 | 103 | 2.95 to 3.25 | | chords |
| 11 | 39 | 39 | 3.54 | | chords |
| 12 | 10 | 10 | 3.54 to 3.69 | | chords |
| 13 | 14 | 14 | 3.99 to 4.21 | | chords |
| 14 | 3 | 3 | 4.43 | | chords |
| 15 and more | 166 | 136 | 4.7 and more | 6 ellipses, 15 nothing, 9 arcs that close | 150 circles, 16 not |

Of 7 to 14 chords: 375 strokes on seven sheets, 360 of them a `CIRCLE` of the reference
(`2120.pdf` 225, `h15a.pdf` 81, `h15b.pdf` 54; fourteen radii from 0.175 to 0.375 mm, 173
of them 0.25 mm) and 15 one symbol (`dd12.pdf` 12, `dd50a.pdf`, `dd50b.pdf` and `ter1.pdf`
one each). No stroke of 7 to 14 chords on the coarse grid is a polygon in the reference.
The issue counted 361 with 12 of them the arc: this census has 360 and 15, with the 15 on
other sheets than the three it names, and the difference was not traced. For all seven
sheets the reference is the JWW, the DXF of the pair being absent.

On the finer grids there are nine strokes of 7 to 14 chords, all polygons of `LINE`s in the
reference (`el17.pdf` eight twelve-sided shapes that are not regular, `en43.pdf` one of
eight), and 1,762 of 3 to 6 chords (the reference has a `CIRCLE` at 1,429, all of six
chords, 0.085 to 0.44 mm in radius; `LINE`s at 311; nothing at 22). The rule does not ask
on those grids and they were not looked into further here. They were later: the 1,429 are
hexagons, each drawn round a circle that the read has from its curves ("Closed strokes of
six chords on the finer grids" below).

**The question put to them**, with the floors lowered in the scratch build. All 360
reference circles of 7 to 14 chords pass each condition before the cut and the cut itself
(the worst vertex 0.26 to 0.50 of a step from its place); only the calibrated test's floor
of eight points stood in the way, at seven chords. The 29 reference circles of six chords
pass the cut too; under six it has more unknowns than it can be asked with. And the 15
strokes that are no circle pass everything as well (worst 0.35 of a step, nine parts to
the turn). That shape is the same nine chords at each place, in grid steps (0,0), (1,0),
(2,1), (2,3), (1,4), (-1,4), (-2,3), (-2,1), (-1,0): the reference draws there an arc of
0.25 mm from 293.6 to 246.4 degrees with a second arc of 0.10 mm and two lines (a hook),
and the stroke's vertices fit a circle of 0.188 mm. So the cut alone does not tell the two
classes, on the sheets as on paper.

**What does**, measured on the 662 strokes of the coarse grid:

| | Reference circles, 7 to 14 chords (360) | The symbol (15) |
|---|---|---|
| First vertex written twice (`m P`, `l P`) | 360 | 0 |
| Last vertex written twice as well | 135 | 0 |
| Chord of the turn over n, on the fitted circle, in steps | 1.64 to 2.24 | 1.51 to 1.52 |
| Arc to a chord, on the reference's radius, in steps | 1.86 to 2.12 | none |
| Chords less pi times the fitted radius in steps | -1.10 to 1.41 | 2.04 |
| Angle of the first vertex, to 15 degrees | 0 (274), 180 (70), other (16) | 270 (12), 90 (2), 180 (1) |
| Stroke width | 0.0847 mm | 0.0847 mm |
| Vertices on grid points | all | all |

- **The cut law.** The driver steps round a circle by an arc of about two device units,
  whatever the radius: over the 496 reference circles of seven chords or more on the coarse
  grid the arc to a chord is 1.86 to 2.12 steps, and the number of chords less pi times the
  reference's radius in steps is -0.42 to 0.92. So the number of chords follows from the
  radius (7 to 14 chords is 2.1 to 4.6 steps), and a circle of 40 steps has some 125
  chords, never twelve. That is the reason for the first mark: the chord of the turn over
  the number of chords, on the stroke's circle, must be `gridMinimumChord` to
  `gridMaximumChord` grid steps (1.5 to 3, the options the tolerances already use for what
  a driver at device resolution draws; not a number fitted to these strokes, and the symbol
  is inside it by 0.01). It refuses a polygon of the size of a symbol and nothing on these
  sheets.
- **The first vertex.** 633 strokes of the coarse grid begin with a segment of no length
  (`m P`, `l P`). The reference has a `CIRCLE` at 608 of them (3 to 148 chords) and an
  ellipse at 6. At the other 19 it has nothing, so what those were drawn as is not known:
  14 of them are circles by the rule for fifteen chords and more, one is two arcs and
  chords, and four are of three chords. The 29 that begin with a chord of length are the
  5 squares, the 15 symbols, and 9 circles of 25 chords that the reference has as arcs
  and that are not cut in equal steps. So every stroke that the reference has as lines
  begins once, and every one it has as a whole circle or an ellipse begins twice. The
  reading of it is an inference from this one driver's output, not from its code or any
  description of it: a routine that steps round a turn and draws to the place of each
  step from the place it moved to, the step of no angle included, would write this, and
  a polygon written vertex by vertex would not. That is the second mark, and the one
  that refuses the symbol. It is the mark of a turn and not of a circle: the six
  ellipses carry it too. No vertex inside a stroke is written twice on these sheets.
- What does not separate: the width, the grid points, collinear vertices (both classes
  have them), and the angle of the first vertex (16 of the circles start elsewhere than
  at 0 or 180 degrees).

**The change.** A closed stroke of chords whose mean step is over `maximumLineStepDeg` is
asked whole where it has seven chords or more (and `minimumLineSegments`), its first
vertex is written twice, and its chords are of a driver's length
(`CurveClassifier.isDriverTurn`); each chord is then held to the stroke's own mean step
and the allowance for the tolerance, and all that the rule asks of a longer stroke is
asked: every vertex within three and a half sigma of one circle, once round one way, and
the cut. Seven is the floor because at six the cut has six vertices for its five
unknowns (centre, radius, first angle, step) and a hexagon, the commonest polygon of a
drawing, has the same vertices; the 29 reference circles of six chords are left. The
test's read of the stroke is given that floor in place of its eight distinct points, for
a closed stroke only. A stroke of seven chords has no run
of eight, so it is read in the first phase only where the options allow seven
(`--min-lines 8` leaves it).

It was made the default and not an option. The evidence for: the length of the chords
has a reason in how a driver cuts and is not a number chosen on these strokes, the first
vertex has a plausible one, and on the pairs the rule takes 360 reference circles and
nothing else. The evidence it lacks is said under the limits: the first vertex's mark was
read off the strokes it is then shown on.

A larger `maximumLineStepDeg` reads no less: a turn of the driver's is asked from seven
chords whatever the step is set to (at 55 degrees a stroke of seven chords, of 51.4 each,
is no longer over the largest step, and is asked all the same). A stroke without the
marks needs eight chords and a mean step within the largest, as before.

**Before and after** (`arc-pairs --detail --table`, release binaries of `main` and of the
change, 326 pairs). Matched and unmatched are by the match of that day: "A fit on the circle
of its reference" below (issue 99) asks more of one, and on the reader of the "after" rows
has 249,985 matched and 4,225 unmatched, with each of the 360 circles this part adds still
matched.

| | Fits | Matched | Circles on a point | Unmatched | Reference with no fit |
|---|---|---|---|---|---|
| All, default, before | 261,699 | 250,122 | 7,840 | 3,737 | 118,617 |
| All, default, after | 262,059 | 250,482 | 7,840 | 3,737 | 118,257 |
| PDFWriter (116), before | 36,143 | 32,601 | 2,449 | 1,093 | 67,496 |
| PDFWriter, after | 36,503 | 32,961 | 2,449 | 1,093 | 67,136 |
| All, `--min-lines 8`, before | 257,723 | 246,220 | 7,840 | 3,663 | |
| All, `--min-lines 8`, after | 258,053 | 246,550 | 7,840 | 3,663 | |

Distiller (173 pairs), MicroArts (35), Ghostscript and PDF-XChange (one each) are the same
row for row. By the rows of the two tables: no fit is gone and none changed; 360 are new
at the default (330 with 8, the 30 of seven chords left), on `2120.pdf` (225), `h15a.pdf`
(81) and `h15b.pdf` (54), every one a circle paired with a `CIRCLE` of the reference
(radius error median 0.007 mm, largest 0.023; centre error median 0.017, largest 0.045,
on a grid of 0.085), by chords 7: 30, 8: 70, 9: 91, 10: 103, 11: 39, 12: 10, 13: 14,
14: 3. The fifteen symbols are their chords, as before. The synthetic pairs' `typed`
tables (`truth`, `conics`, `fits`; 364 pairs) and `digest` over the 326 sheets are the
same bytes before and after. The cost of the read (`pdfprobe arcs` over the 326 sheets,
instructions retired, two runs each): 498.4 and 498.9 thousand million before, 498.1 and
498.2 after, which is no difference that two runs show.

**Hand-built strokes**, each at 40 placements on the grid (`FewChordCircleTests`), radius
or circumradius in grid steps; "marked" is with the first vertex written twice:

| Shape | As a CAD draws it | Marked |
|---|---|---|
| Circle the driver cut, radius 2.4 to 4.3 (7 to 14 chords) | 0 | 40 at each of seven radii |
| The same at 2.1 (six or seven chords), 1.8 (six) | 0 | 39, 0 |
| Hexagon, 1.9 to 40 | 0 | 0 |
| Octagon, 2.0, 2.6, 3.2, 3.9 | 0 | 31, 40, 40, 20 |
| Octagon, 4.5, 6, 10, 20, 40 | 0 | 0 |
| Twelve sides, 3.0, 3.8, 4.5, 5.7 | 0 | 36, 40, 40, 35 |
| Twelve sides, 6.5, 10, 20, 40 | 0 | 0 |
| Seven sides, 2.0, 2.5, 3.0, 3.4; 4.0, 10 | 0 | 40, 40, 40, 26; 0, 0 |
| Rounded square, half-side 2.5 corner 1.5, one chord a corner | 0 | 40 |
| Rounded square, 3 and 2, 3.5 and 2.5, 4 and 3, two chords a corner | 0 | 22, 36, 33 |
| Rounded square, 3 and 1.5; 6 and 2; 8 and 3; 12 and 4 | 0 | 0 |
| Oval, 3.0 by 2.6, 3.5 by 3.0, 4.0 by 3.4, 4.5 by 4.0 | 0 | 33, 30, 14, 22 |

The cut alone takes every regular polygon of the table at 40 of 40, the twelve sides of
40 steps included. With the first vertex's mark taken out of the code the tests of the
symbol, of the unmarked strokes and of each shape as a CAD draws it fail; with the
length of the chords taken out, the test of the symbol sizes; with the floor at six, the
test of the six chords.

The shortest chord (1.5 steps) holds back a polygon in finer chords than a driver cuts.
Marked, ten sides of 2 steps of circumradius, twelve of 2.4 and 2.6 and fourteen of 3.0
and 3.2 are a circle at none of the 40 placements, and with that bound taken out of the
code at 38 to 40. The bound is on the circle fitted to the rounded vertices, which can
be larger than the polygon drawn, so just under it some pass: twelve sides of 2.8 at 7
of 40, eight of 1.9 at 22, seven of 1.7 at 20.

**Fifteen sides and more** are outside this change and outside its marks: such a stroke
has a mean step within 24 degrees and is asked as it was in 0.14.0, by the cut, which a
regular polygon passes. As a CAD draws them (first vertex once), on `main` before this
change and with it alike:

| Shape, circumradius in steps | `main` | With the change |
|---|---|---|
| Sixteen sides, 4, 5, 6, 8, 10, 20, 40 | 40 of 40 at each | 40 of 40 at each |
| Twenty sides, 5, 6, 8, 10, 20, 40 | 40 of 40 at each | 40 of 40 at each |
| Fifteen sides, 6, 10, 40; twenty-four, 10, 40 | 40 of 40 at each | 40 of 40 at each |
| Fourteen sides, 10 | 0 | 0 |

So a regular polygon of fifteen sides or more on a coarse grid is a `CIRCLE` at any size,
which is issue 108 and is not changed here. Asking the first vertex of those strokes too
was measured for that issue, in a scratch build: over the 326 pairs the table of
`arc-pairs` is the same bytes with it and without, nothing lost and nothing gained. Each
of the 150 strokes of fifteen chords or more that the rule reads as a circle on these
sheets begins twice, and the 16 it does not read are the ellipses, the 9 circles not cut
in equal steps and one other. So the pairs neither cost that question anything nor hold a
polygon it would refuse.

**Limits.**

- The paired sheets are in effect one family of drawings from one application (Jw_cad)
  through one driver. The 360 circles are on three sheets and the one shape that is no
  circle on four. The first vertex's mark was found by looking for what separated those
  two, so the pairs do not test it: they are what it was read from. What would is a sheet
  from another application through a driver of this kind, with small circles and small
  closed polygons both, and a reference.
- A polygon in a driver's chords that does begin twice is read as a circle: the marked
  column of the table. The largest is fourteen sides of three steps, 6.74 steps in
  circumradius: 13.5 grid steps across, which is 1.14 mm at 300 to the inch and 0.57 mm
  at 600. It stands off the circle through its corners by 0.35 of a grid step at most
  (seven sides of three steps), which is under the rounding.
- The first vertex does not tell an ellipse from a circle. The driver's ellipses begin
  twice as its circles do (the 6 of the census, all of fifteen chords or more and refused
  by the cut), and a small oval that begins so is a circle at many placements: 3.0 by 2.6
  steps at 33 of 40, 3.5 by 3.0 at 30, 4.0 by 3.4 at 14, 4.5 by 4.0 at 22. No ellipse of
  7 to 14 chords is on the paired sheets, so this is of hand-built strokes only. Such an
  oval is within half a grid step of the circle it is read as.
- A polygon of fifteen sides or more is a circle however it starts (above, issue 108).
  Since changed: "A polygon of many sides is not a circle" below.
- A circle of 3 to 6 chords is not read: 112 of the reference's on the coarse grid, 0.06
  to 0.18 mm in radius. Under six chords the cut cannot be asked, and at six a hexagon is
  the same vertices.
- The 9 circles of 25 chords that the reference has as arcs (`wm80000r.pdf`,
  `wm80000s.pdf`, `wm89000.pdf`, `ws1.pdf`, `oh60.pdf`) are not cut in equal steps (the
  worst vertex 1.0 to 2.0 steps from its place) and stay as they were.
  What they are is in "A circle cut in unequal steps, and the stepped cut" below.
- The 1,429 closed strokes of six chords on Distiller's sheets where the reference has a
  `CIRCLE` are on fine grids, in paths with other subpaths, and were only counted. The
  part below looks at them: no circle is unread there.

Not verified. No sheet outside the 326 pairs was read with the change. Another driver's
routine may not begin a turn twice, and its circles of few chords would then stay chords,
as before this change. The reference's class for a stroke was taken by the nearest
`CIRCLE` within 0.1 mm in centre and radius, and the fifteen symbols were looked at in
the JWW at one of their places (`dd12.pdf`) and matched to the others by their vertices.

### Closed strokes of six chords on the finer grids (2026-12-26)

Issue 106: the census of the part above counted 1,429 closed strokes of six chords on
Acrobat Distiller's sheets where the reference has a `CIRCLE`, and took them for circles
left as chords. They are not. Each is a hexagon that the drawing draws round a small
circle, the reference has the hexagon's six `LINE`s there as well as the `CIRCLE`, the PDF
draws the circle beside the hexagon in four Bezier curves, and the read has it from those.
Nothing was unread, and the read is not changed. This part is the study.

**How the count went wrong.** A stroke was counted against a reference `CIRCLE` where one
lay within 0.1 mm in centre and radius of the circle fitted to the stroke's vertices. A
hexagon about a circle has the circle's centre, and its corners are 2 over the square root
of 3 of the circle's radius out: 15.5 per cent more. At these sizes that is 0.01 to 0.06 mm,
inside the 0.1 mm the census allowed. The radius the issue gives (0.085 to 0.44 mm) is that
of the corners; the reference's circles are 0.070 to 0.375 mm on the paper.

**The census again** (the reader of `main` at 0.16.0, the 326 pairs, layer `ADD_LINE` left
out of the reference; a scratch command wrote each page's subpaths and its placed reference,
and the classes were counted from those). Closed subpaths of straight chords only, of 3 to
14 chords, on the 173 sheets of Acrobat Distiller: 1,771, as before. What the reference has
on the vertices and at the centre, within 0.1 mm:

| Chords | Strokes | The reference has | Sheets |
|---|---|---|---|
| 3 | 1 | three `LINE`s | 1 |
| 4 | 298 | `LINE`s on the corners: 277 oblongs, 20 squares, one other; 0.10 to 7.2 mm to a corner | 73 |
| 6 | 1,429 | six `LINE`s on the corners and a `CIRCLE` inside them | 73 |
| 6 | 16 | the same symbol 0.10 to 0.15 mm off, where the placement is poor (`ec33.pdf`) | 1 |
| 6 | 14 | the hexagon's `LINE`s and no circle or arc within 1 mm (`el15.pdf`) | 1 |
| 6 | 4 | `LINE`s of a shape that is not regular (`el12.pdf` 2, `en05.pdf`, `en08.pdf`) | 3 |
| 8, 12 | 9 | polygons of `LINE`s that are not regular (`en43.pdf`, `el17.pdf`) | 2 |

The issue counted 311 strokes "where the reference has `LINE`s" and 22 where it has
nothing: 333, which is the 299 of three and four chords and the 34 of six chords with no
`CIRCLE` within 0.1 mm. This census divides the 333 otherwise: 317 where the reference
has, for a stroke of n chords, n - 1 `LINE`s or more with both ends on its vertices (the
299, the 14 of `el15.pdf` and the 4 shapes that are not regular) and 16 where it has
fewer or none (`ec33.pdf`). The six
strokes that make the difference were not identified: the rule the earlier census took a
`LINE` by was not kept. Either way the two classes the issue set against each other, a
circle of six chords and a hexagon of six lines, are not on these sheets: the strokes
with a `CIRCLE` are hexagons too, and most of those without one are oblongs. The 1,429
are on 73 sheets: `el` 493, `ec` 448, `en` 301, `es` 128,
`et` 59 (`el06.pdf` 128, `el07.pdf` 71, `en28.pdf` 61, `el19.pdf` 50, `en60.pdf` 48, and
2 to 33 on each of the others). No other writer of the pairs has a closed stroke of six
chords on a finer grid.

**The 1,429 in the reference.** At 1,418 of them exactly six `LINE`s end on the stroke's
vertices (at the other 11, seven to twelve, where two symbols touch). Their ends are a
regular hexagon about the centre of the `CIRCLE`: the corners are 1.117 to 1.194 times
the circle's radius out, 1.15 at 1,391 of the 1,418 and 1.12 at 27 (the median is 1.1544,
and 2 over the square root of 3 is 1.1547), and each side is 0.97 to 1.04 of that
distance. Circle and lines are on one layer at 1,427. The hexagons do not stand one way:
a corner is at 30 degrees at 512, at 15 at 387, at 45 at 386, at 0 at 14, and at another
angle at 119. At full size the circles are 6.5 to 30 units in radius, on sheets at 1:100
(760), 1:80 (635) and 1:64 (34). It is a symbol the application places and turns: a
circle with a hexagon round it.

Over the 173 sheets the reference has 5,463 such symbols on 133 sheets (a `CIRCLE` of at
most 0.6 mm on the paper with exactly six ends of `LINE`s 1.14 to 1.17 radii from its
centre and 60 degrees apart). The PDF draws the hexagon of 1,402 of them as one closed
stroke and of the other 4,061 in open pieces (`m`, three `l`; `m`, `l`; `m`, two `l` is
one of `ec05.pdf`). So the hexagon is six lines in the source, chained into subpaths by
whatever wrote the PostScript, and whether it closes is the order the lines came in.

**The 1,429 in the PDF.** Each is `m` and six `l`, the sixth back to the first point: no
`h`, no vertex written twice, seven points. All are stroked, black, solid, in no optional
content group; 1,428 are one subpath among several of a path (35 at the median, 55 at
most) and one is a path of its own. The width is 0.18 point (0.063 mm) at 1,287 of them, 0.24
point at 105, 0.30 point at 33 and 0.54 point at 4. The coordinates are multiples of 0.06 point (0.0212 mm,
1,200 to the inch), to a thousandth of a point on 41 sheets where a translation was
rounded. The corners are 4.0 to 20.7 grid steps from their centre, and on the grid they
are a regular hexagon only roughly: the corners differ in distance from the centre by up
to 1.1 steps (0.45 at the median), the sides by up to 1.8, and the worst angle between
two corners is 4.4 degrees off 60 at the median. They go round clockwise at 694 and the
other way at 735, and the first vertex is at any of the corners (330 degrees at 269,
210 at 256, 285 at 168, 255 at 165, 105 at 150, 75 at 143, to the nearest 15).

The circle is there too. At 1,399 of them one subpath with curves has the middle of its
box within 0.05 mm of the reference's centre: it is in the same path as the hexagon at
1,345, and written `m c c l c c` at 1,393: two curves, a segment of no
length, two curves. From `ec05.pdf` `p1:op10445`, the circle and then its hexagon:

```
634.32 323.008 m
634.08 323.008 633.96 322.828 633.96 322.588 c
633.96 322.348 634.08 322.228 634.32 322.228 c
634.32 322.228 l
634.56 322.228 634.74 322.348 634.74 322.588 c
634.74 322.828 634.56 323.008 634.32 323.008 c
634.86 322.528 m
634.5 322.168 l
634.02 322.288 l
633.9 322.768 l
634.26 323.128 l
634.74 323.008 l
634.86 322.528 l
```

The read takes that circle as a `CIRCLE` of four curves. At 1,420 of the 1,429 a circle
it recovered from curves is within 0.05 mm in centre and 0.03 mm in radius of the
reference's (radius error at most 0.022 mm, which is a grid step). That is 21 more than
the 1,399, and the two counts measure different things: the 1,399 is of one subpath whose
box is centred there, the 1,420 of the circle the read made. At those 21 no single
subpath is centred on the circle and the read has a circle of four curves all the same,
so the curves are in more than one subpath; they were not looked at one by one. The
other nine are on `ec34.pdf`, where the placement of the reference is 0.05 to 0.1 mm off
and a circle of four curves is read at each. In `arc-pairs` of `main` a matched circle of curves of the
reference's radius is among the fits of the hexagon's own path at 1,406.

**Does this writer cut circles into chords at all.** No. On the 173 sheets the read
recovers 45,803 whole circles, every one from curves and none from lines, down to 0.051
mm in radius, which is smaller than the smallest of these hexagons. A flattener's number
of chords grows with the radius; here the count is six from 4 to 20.7 grid steps of
radius, and at 20 steps a driver that cuts to the device, as Acrobat PDFWriter's does
("Closed strokes of 7 to 14 chords" above), would write some 60 chords, not six. So the
first mark of that part alone, the length of the chords, refuses each of these: their
sides are 4 to 20.7 grid steps where a driver's chords are 1.5 to 3.

**What a rule for six chords would have done.** Measured, in a scratch build with the
closed-stroke rule forced open for these strokes (the floor at six chords, both marks of
a driver's turn taken out, the grids widened to Distiller's, and a grid read from seven
points): 1,093 hexagons on Distiller's sheets become a `CIRCLE` of six chords, and
`arc-pairs` counts 1,086 of them as matched to a reference circle, since the on-circle
match allows what the census allowed. Their radii are 7.7 to 22.9 per cent over the
reference's (15.6 at the median), and each lies about a circle the read already has. So
the table of `arc-pairs` would have shown 1,086 more matched fits for 1,093 circles that
are wrong, with nothing lost by its count (issue 115; the comparison now marks each of
them, see "What "matched" does not say", below). A gain in matched fits is no
evidence for a rule on closed strokes of few chords unless the reference's `LINE`s at the
same place are looked at too.

**Nothing separates two classes, since there is one.** The questions the issue asked,
answered: the strokes are regular hexagons to the grid; the first vertex is written once
and stands at no fixed angle; the stroke closes with a chord; the size does not follow a
flatness rule; the sheets draw every circle as curves; and the reference draws the same
six lines. The closed strokes of six chords that the reference has no circle at (34) are
the same hexagon where the reference is misplaced or has no circle, and four other
shapes.

**What was changed.** The read: nothing. Four things each keep a hexagon from the
closed-stroke rule: six chords are under its floor (`fewestCoarseChords`, and
`minimumLineSegments` at its default of seven); seven points show no grid of their own
(`CoordinateGrid` asks eight), so the stroke is on none of the grids the rule and the
test for chords apply to; the sides of these hexagons, 4 steps and more, are longer than
a driver's chords; and the first vertex is written once. Were the grid read from the
page, Distiller's 0.021 mm is under those grids as well.

`HexagonSymbolTests` has four tests, and what each guards was found by making the change
in the code and running them:

| Test | What it gives | Fails with |
|---|---|---|
| `floor` | 160 hexagons of 1.6 to 2.9 steps on the coarse grid, the first vertex twice, the grid handed to the rule, a caller that allows six chords | `fewestCoarseChords` at six, alone: 151 of the 160 are taken |
| `page` | the same hexagons, 40 to a page, read by `fittedDrawing` with `minimumLineSegments` at six | the floor at six and a grid read from seven points, together; passes with either alone |
| `hexagons` | 40 to a page at 4, 6.5, 10, 20.7, 40 and 120 steps, a corner at 0, 15 and 30 degrees, the first vertex once and twice, on both grids, at the defaults | only with every question gone (the floor, the grid, the length of the chords, the first vertex), as in the scratch build above |
| `sheet` | the symbol of `ec05.pdf` above: one `CIRCLE` of four curves and one polyline of six chords | the same as `hexagons` |

So `floor` is the test that a lowered floor meets first: a regular hexagon in a
driver's chords that begins twice passes everything else the rule asks, the cut
included, at 151 of 160 placements. `hexagons` and `sheet` pin what the pages of the
sheets read as, and no one loosening reaches them.

**Limits.**

- The paired sheets are in effect one family of drawings from one application. That this
  symbol is a hexagon round a circle is read from the reference, which is the same
  drawing; it says nothing of how another application's small circles reach a PDF through
  Distiller. A printer driver that did cut a circle into six chords would look the same
  by its vertices, and such a circle stays chords.
- The 29 circles of six chords on Acrobat PDFWriter's coarse grid (issue 107) are another
  matter: there the reference has a `CIRCLE` and no `LINE`s on the vertices, and the first
  vertex is written twice, at each of the 112 circles of 3 to 6 chords. They were only
  checked for that here.
- On `el15.pdf` 14 hexagons have a circle of curves inside in the PDF, which the read
  takes, and no circle in the reference within 1 mm. Why the DXF has none there was not
  looked into.

Not verified. The census placed the reference by the cached placement of `arc-pairs` and
took classes at 0.1 mm, so where a placement is off by more (as on `ec33.pdf`) a symbol
is counted as having no circle. The 4,061 symbols whose hexagon is drawn in pieces were
counted from the reference and not looked at in the PDF one by one; 104 of their circles
have no recovered circle within 0.06 mm in centre and 0.03 mm in radius, and those were
not traced (issue 116). No sheet outside the 326 pairs was looked at.

### The closed-stroke circles of the coarse grid, checked as the hexagons were (2026-12-26)

The part above shows that a fit matched with a reference `CIRCLE` can be a polygon drawn
round that circle. The closed strokes the rule reads on Acrobat PDFWriter's coarse grid
were shown by that same match, so they were checked the way the hexagons were: the 360 of
7 to 14 chords read since 0.15.0 (issue 90; `2120.pdf` 225, `h15a.pdf` 81, `h15b.pdf` 54),
the 150 of 15 chords and more read since 0.12.0 (the same three sheets: 75, 32 and 43),
and the 112 of 3 to 6 chords that are not read (issue 107, all on `2120.pdf`). None is a
polygon by the reference's lines or by what else is drawn there; by where the vertices
lie the strokes of up to 11 chords are on the circle, and the 27 of 12 to 14 chords
cannot be told by that, the two cases being within the rounding of each other. Same dump, same reader (`main` at 0.16.0).

| | 3 to 6 chords (112, unread) | 7 to 14 (360, read) | 15 and more (150, read) |
|---|---|---|---|
| Reference `CIRCLE` within 0.1 mm in centre and radius | 112 | 360 | 143 |
| Reference `LINE`s with both ends on vertices, within 0.05 mm | 0 | 0 | 1 stroke, 2 lines |
| The same within 0.1 mm | 0 | 1 stroke, 1 line | 5 strokes, 8 lines |
| Reference polyline with a vertex on one | 0 | 0 | 0 |
| Another fit within 0.05 mm in centre and 0.03 in radius | none is read | 0 | 2 |
| Another subpath of the PDF of that size at that centre | 0 | 0 | 2 |
| First vertex written twice | 112 | 360 | 150 |

- **Lines.** The lines found are no sides: one of 0.115 mm at a stroke of 13 chords
  (`h15b.pdf`), seven of 0.06 mm at four strokes of 19 chords of half a millimetre in radius
  (two at three of them and one at the fourth; `h15a.pdf`, `h15b.pdf`), whose chords are
  some 0.16 mm, and one of 0.05 mm at a circle of 88 chords on `2120.pdf`: eight lines at
  five strokes. The hexagons had six lines each, of the length of a side.
- **Duplicates.** The two fits with another beside them are two circles of 35 chords on
  `2120.pdf` (`p1:op14114`, `p1:op30530`) drawn at one place, and the reference has two
  `CIRCLE`s there. No stroke has a circle of curves or a second stroke at its centre that
  the reference does not have, so no `CIRCLE` the rule adds is a copy of one already read.
- **Where the vertices lie.** The mean distance of a stroke's vertices from the
  reference's centre, over the reference's radius, is 1 for a circle cut into chords and
  1 over the cosine of pi over n for a polygon drawn round it:

| Chords | Strokes | Least | Median | Mean | Most | Polygon round the circle | Nearer 1 |
|---|---|---|---|---|---|---|---|
| 3 | 25 | 0.916 | 1.049 | 1.163 | 1.567 | 2.000 | 21 |
| 4 | 4 | 0.927 | 0.999 | 1.022 | 1.164 | 1.414 | 4 |
| 5 | 54 | 0.843 | 0.997 | 1.018 | 1.154 | 1.236 | 44 |
| 6 | 29 | 0.938 | 1.032 | 1.028 | 1.121 | 1.155 | 24 |
| 7 | 30 | 0.940 | 1.012 | 1.017 | 1.098 | 1.110 | 26 |
| 8 | 70 | 0.916 | 1.009 | 1.012 | 1.115 | 1.082 | 49 |
| 9 | 91 | 0.950 | 1.020 | 1.008 | 1.083 | 1.064 | 83 |
| 10 | 103 | 0.924 | 1.010 | 1.003 | 1.065 | 1.051 | 70 |
| 11 | 39 | 0.955 | 0.997 | 1.003 | 1.047 | 1.042 | 30 |
| 12 | 10 | 0.987 | 1.006 | 1.011 | 1.036 | 1.035 | 6 |
| 13 | 14 | 0.965 | 0.993 | 0.989 | 1.015 | 1.030 | 14 |
| 14 | 3 | 1.025 | 1.029 | 1.028 | 1.030 | 1.026 | 0 |
| 15 and more | 143 | 0.980 | 1.001 | 1.002 | 1.027 | under 1.023 | |

  One stroke says little: the circles are 2 to 4.6 grid steps in radius and each vertex
  is rounded by up to 0.71 of a step, so the ratio of one stroke is spread by several per
  cent, as wide as the gap to the polygon from eight chords up. Together they say it. Put
  on a scale where 0 is the circle and 1 the polygon, the 360 have a mean of 0.10 with a
  standard error of 0.03 (the 112 of 3 to 6 chords 0.12 with 0.03), and the mean ratio of
  the 360 is 1.007. Rounding alone moves the mean distance out by about the variance of a
  coordinate over twice the radius, which at 3 steps is 0.5 per cent. So the vertices
  are on the reference's circle, as a driver's cut leaves them, and not outside it by a
  polygon's factor. The three strokes of 14 chords are too few to say alone (their two
  values differ by 0.2 per cent); they have no line, and begin twice.
- **A JWW circle is a circle.** For the three sheets the reference is the JWW. Its
  records, as SwiftJWW reads them, are a line, an arc (a whole circle is one marked full,
  with a ratio of its axes for an ellipse), a point, a text, a block reference, a
  dimension and a solid. The solid (`CDataSolid`) is a filled shape of four corners, not
  an outline; SwiftJWW counts it and skips its coordinates, so it is not in the reference
  at all, and it could hide a filled polygon. The three files have none: the count of
  solids skipped is 0 for `2120`, `h15a` and `h15b`, at the top level and in blocks. No
  record is an outlined polygon, so a polygon in Jw_cad is its lines, and those come
  through as `LINE`s. A `CIRCLE` of the reference here is a circle someone drew. The 15
  symbols of nine chords that the rule refuses, on four other sheets whose reference is
  a JWW too (`dd12.pdf` 12, `dd50a.pdf`, `dd50b.pdf` and `ter1.pdf` one each), are in
  their files as two arcs and two lines, which is that at work.

So the evidence of the part "Closed strokes of 7 to 14 chords" stands with this added to
it: the 360 are matched with a `CIRCLE`, the reference has no line on their vertices, the
vertices are on the circle, and nothing else is drawn there.

Not verified. The scale of 0 to 1 pools strokes of different chord counts, and at 12 to
14 chords (27 strokes) the two cases are within the rounding of each other, so for those
the lines and the first vertex carry the conclusion, not the distances. Of the 166 closed
strokes of 15 chords and more this census has a reference `CIRCLE` at 143, each within
0.03 mm in centre and in radius, and all 143 are read; the table of "Closed
strokes of 7 to 14 chords" has 136, with 14 of the 150 read where the reference has
nothing. The seven that differ were not traced: the earlier census's code was not kept,
and it took the same 0.1 mm. The 7 read here with no reference circle within 0.1 mm are
one of 557 chords on `h15a.pdf` (15 mm in radius) and six on `h15b.pdf` (0.86 to 1.37
mm); what the reference has there was not looked at. How SwiftJWW's reader maps Jw_cad's records
was read from its source, not checked against Jw_cad.

### The pairing of a fit with a reference arc (2026-12-25)

The figures of this part were measured on the reader as it was before the part above ("A
closed run of chords, asked whole"), so their totals are those of 0.11.0: the 64 circles and
69 arcs of that part are not in them.

Issue 68: `PDF.compareArcs` gave a fit to the reference circle or arc nearest in centre and
radius, and of several that were as near, to the first in the file. Arcs of one circle are as
near to the last bit, so where a reference draws a circle in pieces a fit that reached the end
of its own arc, and so touched the next, could be paired with that one, and its end error was
then about the length of the wrong arc. This is a defect of the measure, not of the reader.

**The rule now.** The nearest circle is found as before. Of the reference's circles and arcs
of that circle that the fit may match, the fit is paired:

1. with the one it lies along for the greatest length, in millimetres on the paper;
2. of those within 0.1 mm of the greatest, with the one whose angles correspond best to its
   own: the degrees in both over the degrees in either, with a circle as 360 degrees;
3. of those that correspond alike, with the first in the file, as before.

The length comes first so that a fit that lies on a long arc and runs a little onto a short
neighbour keeps the long one (18 of its 20 degrees on an arc of 280 and 2 on an arc of 5:
by the angles alone the short arc scores 0.087 and the long one 0.064). The 0.1 mm is two
ends at 0.05 mm each, about the end error of nine in ten arcs that have their own reference
arc: without it an arc whose ends run a little past its reference arc is given to a circle,
or a longer arc, under it. Two reference circles or arcs are of one circle when their
centres and their radii are within 0.0001 mm on the paper ("How near", below). A reference
`ARC` whose two angles are equal is a whole turn, as `missedArcs` reads it, here and in the
test of whether a fit's angles overlap its; the 326 references hold no such arc, so that
changes no figure.

A fit has one reference. A reference arc that several fits lie on is matched by each of
them, and each one's end error is measured against the whole reference arc, so a fit that is
a piece of a longer arc reports what it leaves uncovered. Which fits match, and so the
counts of matched and unmatched fits, cannot change: only which reference a matched fit is
paired with, and from that its end error and the count of references with no fit.

**Result** (`arc-pairs --detail --table`, 326 pairs, release binaries of the commit before
and of the change, the same placements; dash recovery off). The "after" column is with each
fit paired with one reference arc: issue 91, "Reference arcs laid end to end" below, takes
it to 2,213 end errors over 0.5 mm and 118,619 references with no fit on the reader of
0.14.0, and issue 99, "A fit on the circle of its reference", to 1,843 and 118,322 there
(1,843 and 117,962 on the reader of 0.15.0, which has 118,259 before it), and issue 110,
"A fit on two circles of the reference", to 1,696 and 117,629 on main at `d6055c1`.

| | Before | After |
|---|---|---|
| Fits, matched, on a reference point, unmatched | 261,728, 250,150, 7,842, 3,736 | the same |
| Reference circles and arcs with no fit, of 364,776 | 120,502 | 119,148 |
| ... Distiller (173 pairs) | 46,527 | 45,261 |
| ... MicroArts (35) | 6,402 | 6,314 |
| ... PDFWriter (116), Ghostscript (1), PDF-XChange (1) | 67,522, 21, 30 | the same |
| Arcs paired with a reference arc | 182,795 | 182,798 |
| End error of those, mm on the paper: median | 0.0261 | 0.0259 |
| ... mean | 0.0744 | 0.0567 |
| ... 90th percentile | 0.0571 | 0.0540 |
| ... 99th percentile | 1.1612 | 0.6950 |
| ... largest | 29.00 | 29.00 |
| End error over 0.05 mm | 22,346 | 20,793 |
| ... over 0.1 mm | 10,820 | 9,230 |
| ... over 0.5 mm (the bound) | 3,757 | 2,542 |
| ... over 1 mm | 2,062 | 1,265 |
| ... over 5 mm | 330 | 165 |

- 2,288 fits on 171 sheets have other figures in the table, so another reference (396 of
  them in `es06.pdf`). The end error is smaller for 2,101, larger for 94 and the same for
  16; 3 arcs that were paired with a circle are paired with an arc of it; the other 74 have
  no end error either way (a circle, or an arc on a circle). Of the 2,211 with an end error
  both ways it was over 0.5 mm for 1,414 before and is for 199 now, and its median goes
  from 0.796 mm to 0.031.
- The 94 that are larger lie along the new arc for more of their length than along the
  old, or for as much and with angles nearer its own: `en62.pdf` `p1:op16888`, an arc of 36
  degrees, was paired with a reference arc of 8.6 degrees inside it (3.46 mm) and is now
  paired with the longer arc it is a piece of (9.50 mm).
- By writer, the 2,198 whose end error moved: Distiller 2,075 of its 148,639 arcs on arcs
  (over 0.5 mm 2,929 to 1,780, the mean 0.0766 to 0.0560), MicroArts 122 of 21,017 (156 to
  90), PDFWriter 1 of 12,778 (633 both ways). By what the arc was made of: curves 2,187,
  chords 1, both 10. So the figures for arcs of chords, which are PDFWriter's, stand as
  they were measured.
- The references with no fit: 2,127 that had none have one, and 773 that had one have
  none, 1,354 fewer in all. Every one of the 2,900 has a fit that meets its match (the
  `shadowed` column of `arc-misses`): a fit lay on it and was counted on its neighbour, or
  lies on its neighbour and was counted on it. 132 sheets have fewer and 4 have one more.
- Radius and centre error move in 239 rows, by at most 0.0000016 and 0.000047 mm: the arcs
  are of one circle.
- With `--dashes merged` the fits are the same, and of the 2,185 circles and arcs from
  dashes 23 are paired with another reference arc, each with a smaller end error. "In shape
  and ends" goes from 1,970 to 1,992 of the 2,150 that match, the end error of the 1,460
  arcs on arcs from a median of 0.0175 mm to 0.0174 and a 90th percentile of 0.3044 to
  0.2327 (the largest is 31.87 both ways; over 0.5 mm 115 to 93), and the references with
  no fit and none from dashes from 118,469 to 117,065.
- The five arcs issue 68 names: `en31.pdf` `p1:op2975:22` 2.902 to 0.007 mm, `en32.pdf`
  `p1:op3057:48` 2.209 to 0.004, `en43.pdf` `p1:op2895:8` 0.967 to 0.262, `rinjikus.pdf`
  `p1:op2382:0` 7.392 to 4.432, and `en32.pdf` `p1:op3133:9` 3.297 to 0.002. The four of
  `el13.pdf` and `tr26.pdf` that "Strokes of no length among the dashes" reads as pieces
  of a longer reference arc are not: they were paired with the wrong arc of their circle
  as well (`el13.pdf` `p1:op3000:35` 3.629 to 0.010, `tr26.pdf` `p1:op8972:0` 2.003 to
  0.045).

**The rule in its first form** paired by the angles alone (step 2 with no step 1) and took
two arcs for one circle within 0.000001 mm. Measured the same way it moved 2,290 fits,
2,113 to a smaller end error and 106 to a larger, and left 2,544 over 0.5 mm and 119,144
references with no fit. Against it the rule as it is moves 86 fits: 44 of the 2,290 go back
to the reference they had before the change (18 of the 106 that were larger among them, so
88 of the 106 stay and 6 are new), and 42 move that had not. The end error is smaller for
32 of the 86, larger for 32, the same for 4, and 18 have none.

**The 0.1 mm of step 2** was tried at 0.05 as well: 11 fits differ. At 0.05 four arcs of 187
degrees in `es08.pdf`, each 0.015 to 0.027 mm from the ends of a reference arc of 180, are
given to the circle under it, about 0.05 mm more of them being on the circle; at 0.1 they
have the arc. Six arcs of `ec31.pdf`, `ec32.pdf` and `ec40.pdf` end 0.02 to 0.03 mm from their
reference arc's ends where they were 0.25 to 0.27, and one of `dt44.pdf` goes from 0.039 to
0.133.

**How near two reference arcs must be to be of one circle.** The references write their
numbers to 17 digits, so nothing is lost in the file; some hold them in single precision
all the same: in `tr50.pdf` two arcs of one circle differ in radius by 0.000049 at full
size, 3.6 parts in ten million. Seven digits of coordinates in the thousands, at a scale of
1:20 to 1:100, is up to about 0.0001 mm on the paper, and that is the bound. For 81 fits
the nearest circle has another candidate between 0.000001 and 0.001 mm from it: 64 within
0.0001 mm and 17 beyond.

- From 0.000001 to 0.0001 mm (the length of step 2 at 0.05 mm for both) 25 fits change
  their reference: 7 with an end error, each to a smaller one (`tr50.pdf`, two arcs, 7.07
  to 0.0003 mm, which is the defect of issue 68 left over; `yo5000.pdf` and `yo6000.pdf`,
  five, under 0.001 mm either way), and 18 with none. The circles put together differ by
  0.0000016 mm in radius at most and 0.00007 mm in centre (0.0056 at full size).
- At 0.001 mm 9 more change: 8 arcs of `dmh17.pdf` to an end error 0.0002 mm larger, where
  two reference arcs have radii 0.0041 apart at full size, 1.5 parts in ten thousand, which
  is two circles and not rounding; and one of `et08.pdf`, 0.19 to 0.04 mm, whose two
  centres are 0.096 apart at full size. So 0.001 mm puts different circles together and
  0.0001 does not on these sheets.

**What an end error over 0.5 mm still holds** (read from the comparison itself with a build
that prints it, on the rule in its first form, which left 2,544 where there are now 2,542;
not looked at one by one). 2,097 have one reference arc of their circle to be paired with,
and 1,371 of those lie on it for 98 per cent of their sweep or more while it is longer: a
piece of a longer arc, which is the reader's. 447 overlap two or more reference arcs of
their circle, and 381 of them have each end within 0.5 mm of an end of one of those arcs:
the fit is one arc where the reference has two or more end to end (`dmh17.pdf` holds arcs
cut at 0 degrees), and the end error is the length of the pieces it is not paired with.
The measure does not join reference arcs that meet, so those 381 are still counted against
the reader (issue 91); measured against the nearest end of any arc of the circle the count
over 0.5 mm would be 2,163. They are joined now, and the 2,542 are 2,213: "Reference arcs
laid end to end" below.

**Figures in this page measured with the pairing as it was.** Every count of reference
circles and arcs with no fit, of circles and arcs from dashes "in shape and ends", and every
end error dated before this section: they are left as measured, each beside the reader it
was measured on. The tables of the circles and arcs from dashes and the arcs not recovered
are marked where they stand; the other counts of references with no fit ("The least number
of chords", "A longer arc before a run of seven" and earlier) are not. On today's reader
the pairing takes 1.1 per cent off the references with no fit and a third off the end
errors over 0.5 mm. The counts of fits, of matched and unmatched fits and of circles on a
reference point do not depend on it, nor do the radius and centre errors beyond 0.00005 mm.

**Reads that must not change.** `pdfprobe digest` over the 461 PDFs of the pairs folder is
the same to the byte before and after; the fits of `arc-pairs --detail` (253,886 lines,
with and without `--dashes merged`) and every column of its table but the three errors are
the same row for row; the fits table of `arc-misses` is the same to the byte.

Not verified. The pairs moved were not looked at one by one beyond those named. No sheet
outside the 326 pairs has a reference. Figures of earlier sections were not measured again
on the readers they describe. That a reference holds its numbers in single precision is
read from one pair of arcs, not from the files' history.

### The same rows from two runs (2026-12-25)

Issue 73: two runs of `pdfprobe arc-misses` on the same sheets wrote different run measures.
`PDF.missedArcs` measures, for a reference arc no fit matched, the longest run of chords on
its circle, and took the pieces of the page near the arc from a set. A set gives its members
in an order that differs from one run of the program to the next, and of runs of one length
the first met was the one measured, so where two pieces hold a run as long (a shape drawn
twice, or two arcs of one circle) the measures were those of either. It is a defect of the
measure: the reader's drawing was the same each time.

The pieces are now taken in the order of the page's drawing, so of runs of one length the
first drawn is measured.

| Two runs of one binary | Before | After |
|---|---|---|
| The 326 pairs: rows of `--misses` that differ | 187 of 120,502 | 0 of 119,148 |
| ... rows with run measures | 12,130 and 12,132 | 12,188 and 12,188 |
| ... the `--fits` table | the same | the same |
| 13 of the pairs: rows of `--misses` that differ | 11 of 2,928 | 0 of 2,894 |

The rows that differed did so in the run columns alone (`runMax` to `runRadSigma`, and
`runDup` in 9), and in no other. The counts of the two columns are not for the same rows:
"after" has the pairing of issue 68 as well, which changes which references are missed.

**The other subcommands, run twice** on 13 of the pairs (`dt18.pdf`, `en31.pdf` and eleven
more), a release binary of main: `arc-pairs --detail --dashes merged` with both tables,
`line-type-pairs --detail --dashes marked`, `digest`, `arcs --detail`, `line-types`,
`dimensions`, `dimension-pairs`, `curve-census`, `ellipse-census` and `smooth-census` wrote
the same bytes both times. Two did not:

- `pairs` ends with the scales found, the most frequent first, and gave those found as often
  in the order of a dictionary (`1:50 2, 1:100 2, 1:30 2` and `1:30 2, 1:100 2, 1:50 2`).
  They are now in the order of their names, as `dimensions` had them. The lists of `compare`
  (the uncovered geometry by layer and type) and of `typed` (the wrong landings and
  outcomes by length) were ordered by value alone in the same way and are ordered by name
  within a value as well, and so is the "most uncovered" layer of each line of `pairs`,
  which was the largest by value alone; no difference was seen in them.
- `typed` on the 364 synthetic pairs writes the same three tables both times, and its report
  differs in the seconds it prints (the wall time and the slowest pair of each producer),
  which are times and not measures.

With the change every one of them, `arc-misses` and `pairs` included, wrote the same bytes
twice, `typed` but for its seconds.

Not verified. Two runs show a difference and do not show there is none: a sum of lengths
taken in the order of a dictionary (`PairScore`'s totals in `typed`) can differ in its last
digit from run to run and was not seen to, and `ocr` orders its reasons by count alone and
was not run. The 326 pairs were run twice for `arc-misses` only; the other subcommands on
the 13. (The sums and the seconds of `typed` are dealt with in "Sums and times in the report
of `typed`" below, issue 92; `ocr` is as it was.)

### Two half circles of chords (2026-12-26)

Issue 88: a circle a driver drew as two strokes of chords, each a half, is read as two `ARC`s
where the reference has one `CIRCLE`: 23 circles of the reference on 16 of Acrobat PDFWriter's
sheets. One writer and one family of sheets (`mn60`, `ohf`, `ohn`, `ohy`, `ohyn`, `syn`), which
share a symbol: 21 of the 23 are the same circle of 58 chords.

**The cause**, on `mn60-1.pdf` `p1:op12677` and `p1:op12708` (29 chords each, 182.8 and 177.7
degrees, 22.6 grid steps in radius). The chords are a driver's runs of pixels, not equal steps:
they subtend 2.08 to 22.67 degrees, a step ratio of 10.92 in each half and 10.91 in the two
together. What differs between the runs is the limit, not the ratio. On the grid the limit is
what two points a step off the circle make of the average chord, `(c + 2g) / (c - 2g)` for a
chord `c` and a grid step `g`, which falls steeply as the chord grows: none at 2 steps, 11.1 at
2.40, 9.3 at 2.48.

| Run | Chords | Sweep | Average chord, steps | Step ratio | Limit | |
|---|---|---|---|---|---|---|
| First half, whole | 29 | 182.8 | 2.48 | 10.92 | 9.27 | uneven |
| ... without its last chord | 28 | 170.1 | 2.40 | 10.92 | 11.12 | taken |
| Second half, whole | 29 | 177.7 | 2.41 | 10.92 | 10.65 | uneven |
| ... without its last chord | 28 | 167.6 | 2.36 | 10.92 | 12.13 | taken |
| The two joined | 58 | 360.0 | 2.45 | 10.91 | 9.91 | refused |
| ... asked of the 56 | 56 | 337.4 | 2.38 | 10.91 | 11.61 | joined |

The end chord of each stroke is a long one (5 and 4 steps, 12.6 and 10.0 degrees), so the half
with it has a longer average chord and a lower limit, and the search takes the half without it.
`gridAbsorbEndChords` then takes the chord in, as it is made to: it does not ask the ratio
again. So each half stands at 29 chords over the limit of 29, and the join, which asked the
ratio of all 58 against the limit of all 58, refused what the halves were let through with.
The end chord is neither the longest nor the shortest step of its half: leaving it out moves
the limit alone.

**The rule.** A chord taken in at an end is marked (`RecoveredArc.endChords`). A join asks the
step ratio of all its chords against their limit, as before, and where that fails asks it of
the chords it was asked of in the members, against the limit of those chords (their number and
their sweep), the marked chords left out of both. Either will do. Where no member took a chord
in, the join asks what it asked before. No number is new. The largest step a chord may subtend
is still asked of every chord.

The second question alone, which the first commit of this change asked, could refuse a join
that the first lets through: a marked chord shorter than the average, and neither the least
nor the most of the steps, leaves the ratio as it is and raises the average of the rest, which
lowers their limit. A test builds it (two runs of 28 chords that average 2.5 steps with a
ratio of 9.1, each with a chord of 2.1 steps taken in: the limit is 9.24 for the 58 and 9.01
for the 56). No join of the pairs is such a one: the figures below are the same, byte for
byte, with either form of the rule.

**Before and after** (326 pairs; `pdfprobe arc-pairs --detail --table`, 7 as the least number
of chords and `--min-lines 8`). Matched and unmatched are by the match of that day: "A fit on
the circle of its reference" below (issue 99) asks more of one, and has 249,625 matched and
4,225 unmatched on the reader of the "After" column.

| | Before | After | Before, 8 | After, 8 |
|---|---|---|---|---|
| Fits | 261,723 | 261,699 | 257,747 | 257,723 |
| ... circles | 55,401 | 55,424 | 55,401 | 55,424 |
| ... arcs | 206,322 | 206,275 | 202,346 | 202,299 |
| Matched | 250,145 | 250,121 | 246,243 | 246,219 |
| Unmatched fits | 3,736 | 3,736 | 3,662 | 3,662 |
| Reference with no fit | 119,123 | 119,124 | 122,984 | 122,985 |

The rows of the table differ on 16 sheets and are the same on the other 310, in both reads: 48
rows gone and 24 new, every one of them matched before and after.

- 42 arcs of 29 chords are 21 circles of 58, and 4 arcs of 69 chords (`syn60.pdf`,
  `syn61-1.pdf`) are 2 circles of 138 (2.186 mm; step ratio 19.03 against 12.41 for the 138 and
  21.21 for the 134 asked). Each of the 23 is paired with a circle of the reference, as its two
  halves were: 22 within 0.05 mm of its radius (0.98, 1.00 and 2.23 mm there) and one, on
  `ohyn61-2.pdf`, with a circle of 0.70 mm about the same centre (0.027 mm off) where the fit
  has 0.96, which the pairing's bound lets through before and after alike (and no longer:
  issue 99, "A fit on the circle of its reference"). The radius of a
  half and of the circle differ by 0.0015 mm at most.
- 2 arcs of 19 chords and 89.4 degrees on `syn60.pdf` (`p1:op20628`, `p1:op21042`, 1.278 mm)
  are one arc of 38 chords and 180.0 degrees (1.271 mm; step ratio 13.51 against 9.33 for the
  38 and 22.14 for the 34 asked: each took a chord in at both ends). The reference draws that
  half circle as two arcs of 90 degrees laid end to end (180 to 270 and 270 to 0 at one centre,
  radius 130 at full size), so the one arc is paired with one of them and the other is counted
  as having no fit, and the arc is charged an end error of 1.80 mm where the two had 0.026 and
  0.046. This is the measure of issue 91 (a reference arc split end to end), not geometry
  lost: the 38 chords are replaced as before, by an arc of the circle both reference arcs are
  on. It is the one row the reference's count goes down by.

Those 24 are every join of chords in the pairs that has a marked chord in it; the 177 other
joins of chords only that reach the step ratio have none and pass as they did, and with the
rule no join of chords in the pairs is refused for its step ratio (counted with a build that
printed each, not committed).

**The other guards.** `pdfprobe digest` of the 326 pairs (`drawing()`, which fits nothing) is
the same bytes. `pdfprobe typed` on the 364 synthetic pairs writes the same three tables, byte
for byte. `pdfprobe arcs` over all 460 PDFs of that folder,
the 134 without a reference included, differs on the same 16 sheets and no other: 57,018
circles and 214,569 arcs before, 57,041 and 214,522 after.

**Cost.** The join does a pass more over the steps of a joined run. `pdfprobe arcs` over the
460 PDFs took 49.4 and 46.6 s of processor time before and 48.2 and 50.1 s after, two runs
each, in turn, on a loaded machine: no difference that those runs show.

**Not gained, not looked at.** The 193 circles of the reference that are read as two or more
arcs of curves, or of curves and chords ("A closed run of chords, asked whole", above). The
limit itself was left as it is: on these sheets a half passes at 28 chords by 2 per cent (10.92
against 11.12), and a run of the same pixels with an average chord of 2.5 steps would not, so
which of a driver's arcs the tolerances take near that length rests on little.

Not verified. No case was looked at as a picture. Only the first page of each pair was read,
and the corpus outside that folder not at all. `arc-pairs` with dash recovery on,
`line-type-pairs`, `arc-misses` and the census subcommands were not run. The times are
processor seconds of whole runs, not of the join.

### Reference arcs laid end to end (2026-12-26)

The figures of this part were measured on the reader of 0.12.1, before the join of two half
circles above went in; they were not measured again after it.

Issue 91: the end error of a fitted arc was measured against one reference arc. A reference
may draw one arc as two or more arcs of one circle laid end to end (`dmh17.pdf` cuts its arcs
where they cross 0 degrees; `es06.pdf` draws 392 small circles as two halves each), and the PDF
of the same sheet may draw it as one. A fit that spans them was charged the length of the
pieces it was not paired with, though its ends sit on ends of reference arcs. This is a defect
of the measure: the reader's output is the same before and after.

**The rule now.** Before any fit is paired, the reference's arcs are looked at for those that
meet end to end (`PDF.ArcChains`): the end of one within 0.001 mm on the paper of the start of
another whose centre and radius are within 0.0001 mm of its own ("How near", above), where no
third arc of that circle ends or starts at the point (an arc drawn twice is no third arc since
issue 120: "A reference arc drawn twice where two meet", below). A fit *covers* a reference arc when it
lies along more than half of it. (By the fit's own angles here; as seen from the arc's
centre since "Arcs laid end to end, covered as seen from their centre", below.) Arcs that meet end to end and that the fit covers, one after
another, are one arc for the fit to be paired with; an arc of the chain that it does not cover
is on its own, as before. The steps of "The pairing of a fit with a reference arc" then choose
among these as they did among single arcs.

- The end error against several arcs is from the start of the first and the end of the last.
  Half an arc is where an end of the fit is nearer the far end of that arc than the near end,
  so each end of a fit is measured against the nearer end of the reference arc it stops in.
- Arcs that together close a circle (the last ends where the first starts, and their sweeps
  add to 360 degrees give or take 0.001 mm for each joint) and are all covered are a whole
  circle: a fitted `CIRCLE` matches them in shape.
- **An arc that covers every piece of such a circle is an arc on a circle: a mismatch in
  shape, with no end error, however much of the circle it does not draw.** A circle in two
  halves under an arc of 181 degrees that has over 90 on each is the least case, with 179
  degrees not drawn. That is how an arc on a reference `CIRCLE` has always been scored
  (19,986 of them before this change), and the pieces of a circle are the reference's
  circle; to measure an end the circle would have to be opened at a joint, and where the
  arc's gap lies inside a piece the geometry names none. So such an arc leaves the end
  errors and is counted under "arc on circle", never under "in shape and ends". 224 arcs do
  so here, and 192 of them are 90 degrees short of a turn ("The 224" below).
- Three kinds of arc are in no chain. An arc of a whole turn has no end to meet at. An arc
  no longer than the 0.001 mm has both its ends at one point as far as meeting can tell, so
  two of them would each follow the other and close a circle of no sweep. Arcs that meet end
  to end and together pass a whole turn (four of 130 degrees), or come back to their start
  without making one, lie over one another, which an arc drawn in pieces does not, and where
  to cut them is not in the geometry: none of them is joined. The 326 references have 18
  arcs no longer than 0.001 mm, on seven sheets, and 11 pairs of arcs on ten sheets
  (`mn60-1.pdf` to `mn60-4.pdf`, `oh60.pdf`, `oh61.pdf`, `ohf60.pdf`, `ohf61.pdf`,
  `syn60.pdf`, `syn61-1.pdf`) that are no chain by the turn; no fit was paired with one of
  those pairs, and they were not looked at. With the 18 in chains, as this change first
  had them, 4 more references had a fit (3 arcs whose two angles print alike, in
  `ec16.pdf` and `en54.pdf`, and one of 0.2 degrees at r 0.30 in `ps11.pdf` that closes an
  arc of 359.8 degrees, under a fitted circle that is a circle on an arc without it), and
  one end error in `en54.pdf` was 0.00008 mm smaller.
- Arcs of one circle with a gap between them are never one, since they do not meet. A fit on
  one piece of an arc drawn in pieces (the PDF draws the pieces as the reference does) keeps
  that piece: it covers no other.
- Where three arcs meet at a point (an arc in the file twice), the geometry does not say
  which two belong together and none is joined, so the result does not depend on the order
  of the file. 27 of the arcs that have an end error overlap two arcs that meet so and are
  not joined. What does follow the file is what did before: of references that a fit
  corresponds to alike, the first is taken, and a closed run is listed from its first arc.
- The arcs of a chain are of one circle pair by pair, each within 0.0001 mm of the next, so
  the first and last of a long chain could be further apart than that. In the 326 references
  the arcs of one chain are at most 0.00007 mm apart in centre and 0.0000016 in radius
  (7,298 chains, 676 of them closed, the longest of 10 arcs).
- The cost for a fit is the length of the chains it meets: the runs of a chain are found
  once for each fit, in one pass. A test measures it on an arc in 600 and in 9,600 pieces.
- A reference arc *has a fit* where a fit is paired with it alone, as before, or covers it as
  one of several. The count of references with no fit can only fall by this, and falls by the
  arcs that had no fit of their own under a fit that covers them.

Joining the arcs under a fit was chosen over joining every chain whole before pairing: a
whole chain would charge a fit that is one piece of it, drawn as the reference draws it, the
length of the other pieces, where today it is paired with its own piece. Scoring a fit
against the union of every arc it overlaps would take in a neighbour the fit only touches,
which is the defect of issue 68 again.

**The 0.001 mm.** Over the 326 references, for each end of an arc the starts of other arcs of
its circle within 1 mm (28,440 pairs): 8,573 are under 0.000000001 mm apart, 85 more under
0.0001 mm, 2 from 0.0001 to 0.001, 7 from 0.001 to 0.003, 13 from 0.003 to 0.01, and they
rise from there (86 to 0.03, 828 to 0.1, 18,846 to 1 mm, which are the gaps of dashes and
arcs that overlap). So ends that meet are apart by what single precision leaves, and 0.001
mm takes all of them and stops a factor of three or more short of the first that do not:
0.0001 from the centre, as much from the radius, and seven digits of an angle on a radius
of a few hundred millimetres.

**Result** (`arc-pairs --detail --table`, 326 pairs, release binaries of main at `2659d0c`
and of the change, the same placements; dash recovery off). Matched and unmatched, and the
errors, are by the match of that day: "A fit on the circle of its reference" below (issue
99) asks more of one, and takes the end errors over 0.5 mm from 2,213 to 1,843 on the
readers of 0.14.0 and of 0.15.0 alike, and "A fit on two circles of the reference" (issue
110) takes them to 1,696.

| | Before | After |
|---|---|---|
| Fits, matched, on a reference point, unmatched | 261,723, 250,145, 7,842, 3,736 | the same |
| Reference circles and arcs with no fit, of 364,776 | 119,123 | 118,619 |
| ... Distiller (173 pairs) | 45,261 | 44,788 |
| ... MicroArts (35) | 6,314 | 6,284 |
| ... PDFWriter (116) | 67,497 | 67,496 |
| ... Ghostscript (1), PDF-XChange (1) | 21, 30 | the same |
| Arc on arc, arc on circle | 182,798, 19,986 | 182,574, 20,210 |
| Circle on arc, circle on circle | 91, 47,270 | 44, 47,317 |
| End error of arcs on arcs, mm on the paper: median | 0.0259 | 0.0259 |
| ... mean | 0.0567 | 0.0545 |
| ... 90th percentile | 0.0540 | 0.0529 |
| ... 99th percentile | 0.6950 | 0.5899 |
| ... largest | 29.00 | 29.00 |
| End error over 0.05 mm | 20,793 | 20,183 |
| ... over 0.1 mm | 9,230 | 8,607 |
| ... over 0.5 mm (the bound) | 2,542 | 2,213 |
| ... over 1 mm | 1,265 | 1,125 |
| ... over 5 mm | 165 | 164 |

The "before" column is the "after" of "The pairing of a fit with a reference arc" on today's
reader: 5 fits fewer and 25 references with no fit fewer than there, the end errors the same.

- 664 arcs on 110 sheets have another end error, and no other column of the table differs in
  any of its 261,723 rows (the radius and centre errors are against the same reference arc as
  before). It is smaller for 436 and larger for 4, and 224 have none now: arcs paired with
  arcs that close a circle. Of the 440 with an end error both ways it was over 0.5 mm for
  307 before and is for 10 now, and its median goes from 0.679 mm to 0.026.
- 665 arcs are paired with several reference arcs, 662 with two (224 of them with two that
  close a circle) and 3 with three; 47 fitted circles are paired with two arcs that close,
  and were circles on an arc, and one with two that do not.
- The 224, which are arcs on a circle now and so have left the end errors without an end
  that agrees. 192 are far short of a turn: arcs of 270 degrees (90.4 short) at a radius of
  0.09 mm, 191 of them in `es06.pdf` and one in `el06.pdf`, on circles the reference draws as
  two halves (the PDF draws each as an arc of 270 degrees and one of 106), with end errors
  of 0.11 to 0.15 mm before. 32 on 16 sheets are 0.5 to 4.7 degrees short of a turn
  (`ec39.pdf` six), each charged about a diameter before, 0.51 to 4.56 mm. So of the falls
  in the table, the 224 are 224 of the 610 over 0.05 mm and of the 623 over 0.1 mm (192 of
  them the arcs of 270 degrees), 32 of the 329 over 0.5 mm and 30 of the 140 over 1 mm;
  the one fewer over 5 mm is not of them. Without them the count over 0.1 mm falls by 399
  and the count over 0.5 mm by 297.
- The 4 that are larger cover a little over half of a short neighbour: `es16.pdf`
  `p1:op12774` from 0.024 mm to 0.193, a fit whose centre is 0.42 mm from its reference's
  and whose angles so do not line up with it, over 51 per cent of an arc of 1.5 degrees; the
  other three by 0.004 to 0.023 mm. (Issue 99 took this fit for one paired with another
  circle. It is not: every point of it is within 0.011 mm of that reference's circle, "A fit
  on the circle of its reference" below.)
- By writer: Distiller 633, MicroArts 30, PDFWriter 1. By what the arc was made of: curves
  648, chords and curves 15, chords 1.
- The references with no fit: 504 that had none have one, on 110 sheets, and none that had
  one has none. Each is an arc under a fit that covers it and is paired with its neighbour
  as well.
- `dmh17.pdf`, the example of the issue (reference arcs from 278.1 to 360 and from 360 to
  81.8 degrees at r 0.40 under fits of 176 degrees): four arcs, 0.67 to 0.69 mm before and
  0.16 to 0.19 now. What is left is the fit's own: 176 degrees where the reference has 164.
- With `--dashes merged` the fits and their table are the same, and of the 2,185 circles and
  arcs from dashes 7 have another end error, each smaller (`ec29.pdf` `p1:op3305:2` 2.072 mm
  to 0.019, `en24.pdf` `p1:op3866:30` 2.544 to 0.010, `en52.pdf` `p1:op1938:10` 3.066 to
  0.010, `ec31.pdf` `p1:op5831:50` 1.291 to 0.329). "In shape and ends" goes from 1,992 to
  1,999 of the 2,150 that match; the end error of the 1,460 arcs on arcs keeps its median of
  0.0174 mm and its largest of 31.87, the mean goes from 0.2840 to 0.2732 and the 90th
  percentile from 0.2327 to 0.2060; over 0.05, 0.1, 0.5, 1 and 5 mm there were 272, 251, 93,
  55 and 15 and are 266, 245, 86, 48 and 15; and the references with no fit and none from
  dashes go from 117,040 to 116,529.

**The count of issue 91, again.** A build that prints it, on main: of the 2,542 end errors
over 0.5 mm, 447 fits have two or more reference arcs of their circle to be paired with and
387 of those have each end within 0.5 mm of an end of one of them (the issue has 381, on the
rule in its first form). Of the 387, 297 are within 0.5 mm now and 32 are on arcs that close
a circle. The other 58 are not this defect: in 55 no two of the arcs meet end to end (they
overlap: `en62.pdf` `p1:op16888`, an arc of 36 degrees on a longer reference arc, 9.50 mm,
has a second arc of 8.6 degrees inside it whose ends are near its own), and in 3 they meet
at a point where three do.

**What an end error over 0.5 mm holds now.** Of the 2,213, 2,095 have one reference arc of
their circle to be paired with and 118 two or more (the 58, and 60 with an end near no end of
them). The eleven largest, 29.00 mm (`tr29.pdf` `p1:op13026`, an arc of 64 degrees at r
15.04) down to 10.2, each have one reference arc: pieces of a longer arc, which are the
reader's, or a fit on an arc that is not its own. They were not looked at one by one.

**Figures in this page measured before this.** Every end error and every count of references
with no fit or of "in shape and ends" dated before this part, the tables of "The pairing of a
fit with a reference arc" included. On today's reader the change takes 13 per cent off the
end errors over 0.5 mm (12 without the 32 arcs that are arcs on a circle now) and 0.4 per
cent off the references with no fit. The counts of fits,
of matched and unmatched fits and of circles on a reference point do not depend on it, and
the radius and centre errors do not change at all.

**Reads that must not change.** `pdfprobe digest` over the 461 PDFs of the pairs folder is
the same to the byte before and after; the fit of each line of `arc-pairs --detail` (its
shape, segments, radius, input, source and width; 253,881 lines, with and without `--dashes
merged`) is the same line for line, and 711 of those lines differ in what they are paired
with; the fits table of `arc-misses` is the same to the byte, and two runs of `arc-misses`
with the change write the same bytes.

Not verified. The pairs moved were not looked at one by one beyond those named. Whether a
fit that spans two reference arcs is the PDF's one arc or two of the PDF's that the reader
joined was not counted. The half of "covers" was not tried at other values, nor a rule
that asks more of an arc before a circle in pieces is its reference. No sheet outside the
326 pairs has a reference.

### Sums and times in the report of `typed` (2026-12-26)

Issue 92, what "The same rows from two runs" left: three places where two runs of `pdfprobe`
on the same input could still write different bytes. None of them is in the reader.

- **The sums of `typed`.** A score keeps its lengths by outcome in dictionaries (`PairScore`'s
  `recall` and `precision`, and what one recovered curve lies on in `PairScorer`), and its
  totals added their values in the dictionary's order, which differs from one run of the
  program to the next. A sum of floating-point numbers depends on that order in its last
  digit: 0.1, 0.2 and 0.3 add to 0.6 or to the next number above it. Every such total is
  now added from the least to the greatest (`sumInOrder`): the truth length of a kind and
  the shares of it, the scored and the false length of a recovered kind, the "on another
  kind" column of the precision table, and the two sums a recovered curve is asked for
  (whether half of it is on view geometry, and whether half of a spline is on truth
  splines). The last two are compared with half the curve's length, so the order could have
  moved a count and not only a digit.
- **The times of `typed`.** The report's first seven lines held the wall time, the time
  summed over the pairs, and the slowest pair of each producer with its seconds. They go to
  standard error now, each line begun `pdfprobe:`, as the tool's other messages that are not
  results do (`dimensions`), and standard output holds the counts alone. No flag was added.
- **The reasons of `ocr`** (`Sources/pdfprobe/ShapeTextProbe.swift`) are still ordered by
  count alone, so reasons with equal counts come out in a dictionary's order, and its
  "recovered in" line prints seconds on standard output. Left as they are: that file is being
  changed under issue 49, and the change belongs with it.

**Measured** (`pdfprobe typed --tsv`, the 364 synthetic pairs, release binaries of main at
`acffdcb` and of the change; the rows of the change were measured again against main at
`f8a6974`, which is 0.15.0, and are the same).

| | Main | The change |
|---|---|---|
| Two runs: the report on standard output | differs in its times (7 lines of 434 hold them) | the same bytes |
| Two runs: the three tables | the same bytes | the same bytes |
| Against main: the report | | the 7 lines of times, and no other |
| Against main: the three tables | | the same bytes |

The row for main's two runs is from "The same rows from two runs": main was run once here.
So the sums, taken in another order, print the same digits on these pairs as they did, and
no count moved.

Not verified. That a sum did differ between two runs of main was never seen, here or before:
the defect was read from the code, and the test (`OrderedSumTests`) shows the two results a
sum of three lengths has by its order. It gives each total three lengths in each of their
six orders, so whichever order the dictionary keeps its keys in, a total added as its
values come is wrong for some of the six: with `sumInOrder` put back to a plain sum, six
of the seven totals fail (the truth, scored, false and wrong lengths and the two of one
curve). The seventh, `share`, is a quotient of two sums taken in one order and is not told
apart. `ocr` was not run.

### A fit on the circle of its reference (2026-12-26)

The figures of this part are of the reader of 0.15.0 (main at `f8a6974`). The part was
first measured on the reader of 0.14.0 (main at `acffdcb`), which has 360 circles fewer,
"Closed strokes of 7 to 14 chords" above; a figure that was another there is given beside
it, and "The 360 circles of 0.15.0" below says what became of them.

Issue 99: `PDF.compareArcs` took a fit and a reference circle or arc for one circle where
their centres were within 0.5 mm of one another and their radii within 0.5 mm, and paired the
fit with the nearest such (the two differences added). The 0.5 mm was the default the
function was first written with (2026-11-23), and no measure for it is in the history or on
this page; the first
comparison on this page used 0.15 mm, and from "Arcs not recovered" on, the default. This is
a matter of the measure: the reader's output is the same before and after.

**The matches as they were** (326 pairs, the reader of 0.15.0, 250,481 matched fits, where
0.14.0 had 250,121; a build that printed each match with the two circles, not committed). The *distance
off the circle* is the greatest distance from a point of the fit to the reference's circle
(`PDF.farthest(of:fromCircleAt:radius:)`): the two differences together for a whole circle,
and less for an arc, which the other centre's direction can favour.

| Matched fits whose reference is further than | | |
|---|---|---|
| in radius, of the fit's radius: 1, 2, 5, 10, 25 per cent | 178,555, 154,154, 107,880, 68,107, 44,439 | |
| in radius: 0.05, 0.1, 0.25 mm | 26,668, 7,775, 1,047 | median 0.0131, 99th percentile 0.180 |
| in centre: 0.05, 0.1, 0.25 mm | 33,915, 12,920, 1,801 | median 0.0198, 99th percentile 0.217 |
| off the circle: 0.05, 0.1, 0.15, 0.2, 0.25, 0.3, 0.5 mm | 30,848, 7,636, 2,978, 1,493, 1,057, 636, 88 | median 0.0189, 99th percentile 0.161 |

- **A radius apart by a share of itself says nothing here.** 168,491 of the fits are under
  0.5 mm in radius and 105,731 under 0.2 mm, so what a writer leaves of a radius is a large
  share of it: of the 68,107 that differ by more than a tenth, 65,160 are under 0.5 mm in
  radius, and 64,891 are within 0.1 mm of their reference's circle at every point. Acrobat
  PDFWriter draws a circle small: on its 19,283 circles and arcs of a half turn or more the
  radius is 0.044 mm under the reference's at the median, 0.100 mm for one in a hundred and
  0.122 mm for one in a thousand (`tr6000.pdf`: 0.064 mm drawn where the reference has 0.125).
  A bound relative to the radius would refuse those and pass a neighbour of a large circle.
- **The centre and the radius say little of a short arc.** Its points fix them loosely: the
  arc of the issue, `es16.pdf` `p1:op12774`, is 27.9 degrees fitted at a radius of 7.47 mm
  about a centre 0.42 mm from its reference's (7.89 mm), and every point of it is within
  0.011 mm of that reference's circle. It is its own arc, fitted with an error of radius
  that an arc that short leaves open (its end error of 0.193 mm is the short neighbour of
  "Reference arcs laid end to end", not another circle). Of the 1,047 fits over 0.25 mm
  apart in radius 884 are within 0.05 mm of the circle at every point, and of the 1,801 over
  0.25 mm apart in centre 972 are.
- **And they let another circle through.** 1,493 fits have a point more than 0.2 mm from the
  circle they were paired with: 1,033 of them arcs under 45 degrees, 21 circles. For 997 the
  reference holds another circle within the bounds that the fit is on (within 0.2 mm) and
  that was passed over as further in centre and radius: `ec10.pdf` `p1:op9987`, 26.8 degrees
  fitted at 1.543 mm, was paired with a `CIRCLE` of 1.391 mm whose centre is 0.169 mm away
  (0.32 mm off it), where every point is within 0.011 mm of an arc of 1.700 mm.
- **The same circle placed apart.** `dmh17.pdf` and `dml30.pdf` have their fits 0.15 and 0.11
  mm from the reference's (the median distance between the centres), by one offset over the
  sheet (`dmh17.pdf`: 0.148 mm in y, give or take 0.064): 2,662 of their 3,816 matched fits
  are 0.1 to 0.2 mm off the circle and 2 are beyond. That is the placement of the reference,
  and the circles are the same.

**Where the same circle ends.** Two errors add up between a fit and its own reference's
circle, and both are measured on these sheets:

- the placement of the reference: over the 270 sheets with 20 or more circles and arcs of a
  half turn, whose centres are well fixed, the median distance between the centres is
  0.017 mm for the median sheet and 0.143 mm for the worst (`dmh17.pdf`), and the distance
  nine in ten are within is 0.177 mm on the worst (`ec33.pdf`);
- the radius: Distiller's is within 0.022 mm for 999 in a thousand; PDFWriter's is the 0.122
  mm above, on sheets of which the worst placed are within 0.06 mm at the median and 0.10
  for nine in ten (`tm5000.pdf`, `dd50a.pdf`, `dd16.pdf`).

So 0.18 with 0.02, or 0.12 with 0.06 to 0.10: 0.2 mm, `PDF.onCircleTolerance`. The fits with
one reference circle within the bounds (155,949, which have nothing else to be taken for)
agree: 316 of them, 0.20 per cent, are more than 0.2 mm off it, and 4,021 more than 0.1. So
do the counts by distance, taken for each fit against the circle within the bounds that it
is nearest to and without `dmh17.pdf` and `dml30.pdf`: from 0.10 to 0.20 mm they fall in
steps of 0.01 from 1,394 to 41, they are 34, 28, 17 and 14 for each 0.01 between 0.20 and
0.28, and they rise again to 126 between 0.30 and 0.35 mm, where the arcs of another circle
are (below). MicroArts, whose coordinates are exact to a few microns, has none between 0.10
and 0.19 mm and 77 beyond.

**The rule now.** A reference circle or arc is one a fit may match where the centres and the
radii are within the bound (0.5 mm, as before), every point of the fit is within 0.2 mm of
its circle, and for two arcs the angles overlap. Of those, the fit has the nearest in centre
and radius, as before, and the steps of "The pairing of a fit with a reference arc" and
"Reference arcs laid end to end" go on from there. The bound stays as the reach of the
search; whether a fit is on the circle is asked of its points.

Taking the circle the points are nearest to, in place of the nearest in centre and radius,
was tried and set aside. It moves 949 more fits (1,946 where the rule as it is moves 997),
678 to a smaller end error and 160 to a larger, 99 of those by more than 0.05 mm: a short
arc lies within the noise of several circles, so 0.001 mm decides. `en43.pdf` `p1:op16922`,
26.4 degrees, left its own reference arc (the same radius and the same angles, an end error
of 0.020 mm) for one 0.001 mm nearer whose ends are 0.82 mm from its own, and `hk60000.pdf`
`p1:op18659` left its own (0.067 mm) for an arc of 0.63 mm where it has 0.375 (1.235 mm).
The 678 are the other side of it, and are not gained: "Not gained" below.

**Result** (`arc-pairs --detail --table`, 326 pairs, release binaries of main at `f8a6974`,
which is 0.15.0, and of the change, the same placements; dash recovery off). The last
column is the same two binaries' difference on the reader of 0.14.0, where a row differed.
The "after" column is with the nearest circle taken before the angles: issue 110, "A fit on
two circles of the reference" below, takes it to 1,696 end errors over 0.5 mm and 117,629
references with no fit, and leaves the counts of fits alone.

| | Before | After | On 0.14.0 |
|---|---|---|---|
| Fits | 262,059 | the same | 261,699 |
| Matched | 250,481 | 249,985 | 250,121 to 249,625 |
| Circles on a reference point | 7,842 | 7,849 | |
| Unmatched fits | 3,736 | 4,225 | |
| ... Distiller (173 pairs): matched, unmatched | 190,698, 2,075 | 190,336, 2,430 | |
| ... PDFWriter (116) | 32,961, 1,093 | 32,902, 1,152 | 32,601 to 32,542 matched |
| ... MicroArts (35) | 26,278, 517 | 26,203, 592 | |
| ... Ghostscript (1), PDF-XChange (1) | 255, 21 and 289, 30 | the same | |
| Reference circles and arcs with no fit, of 364,776 | 118,259 | 117,962 | 118,619 to 118,322 |
| ... Distiller, PDFWriter, MicroArts | 44,788, 67,136, 6,284 | 44,483, 67,130, 6,298 | PDFWriter 67,496 to 67,490 |
| Arc on arc, arc on circle | 182,573, 20,164 | 182,369, 19,891 | |
| Circle on arc, circle on circle | 44, 47,700 | 38, 47,687 | 47,340 to 47,327 circle on circle |
| Radius error of the matched, mm on the paper: median, 90th, 99th percentile | 0.0131, 0.0522, 0.1799 | 0.0131, 0.0524, 0.1922 | 0.0132, 0.0523, 0.1799 to 0.0131, 0.0525, 0.1924 |
| Centre error: median, 90th, 99th percentile | 0.0198, 0.0616, 0.2168 | 0.0198, 0.0608, 0.2064 | 0.0198, 0.0617, 0.2169 to 0.0198, 0.0609, 0.2064 |
| End error of arcs on arcs, mm on the paper: median | 0.0259 | 0.0258 | |
| ... mean | 0.0545 | 0.0499 | |
| ... 90th percentile | 0.0529 | 0.0514 | |
| ... 99th percentile | 0.5899 | 0.5026 | |
| ... largest | 29.00 | 29.00 | |
| End error over 0.05 mm | 20,183 | 19,210 | |
| ... over 0.1 mm | 8,607 | 7,528 | |
| ... over 0.5 mm | 2,213 | 1,843 | |
| ... over 1 mm | 1,125 | 932 | |
| ... over 5 mm | 164 | 154 | |

No column of the table that describes a fit differs in any of its 262,059 rows. The end
errors are the same on the two readers: the 360 circles have none.

- **The 360 circles of 0.15.0** (closed strokes of 7 to 14 chords on `2120.pdf`, `h15a.pdf`
  and `h15b.pdf`, each matched with a reference circle before): every one is matched after,
  with the same reference and the same errors. They are 0.023 mm off their reference's
  circle at the median and 0.055 at the most, so none is near the 0.2 mm.
- **496 fits have no reference now**, the same 496 as on 0.14.0, row for row, on 39 sheets: 489 are unmatched and 7 circles of
  `i_angle.pdf` and `i_tgata.pdf`, 0.28 to 0.49 mm from the arc of a quarter turn each was
  paired with, are circles on a reference `POINT`. 477 are arcs and 19 circles; Distiller 362, MicroArts 75,
  PDFWriter 59. What they were paired with:
  - 172 are one shape, an arc of 39.5 degrees at a radius of 0.070 mm (`en12.pdf` 46,
    `es03.pdf` 38, `es04.pdf` 38, `el12.pdf` 33, eight more sheets), each paired with an arc
    of 0.04 to 0.16 mm (five with a circle) whose centre is 0.27 to 0.50 mm away: another
    arc. 323 of that shape were matched before, 0.281 mm off their circle at the median.
  - 84 more differ from their reference by over 0.1 mm in radius (`yo5000.pdf`
    `p1:op13163`, 0.597 mm on an arc of 0.125; `ohyn61-2.pdf`, the circle of 0.96 mm that
    "Two half circles of chords" found paired with one of 0.70 about its centre).
  - 126 have their reference's radius within 0.03 mm and its sweep within 10 degrees, and
    its centre 0.19 to 0.50 mm away: the same shape, drawn elsewhere or placed badly. 65
    are in `ec33.pdf` and 42 in `dt71.pdf`, where part of the sheet is 0.2 to 0.45 mm from
    the reference; whether the drawing or the placement is off there was not looked into,
    and by coordinates the fit is not where the reference has it.
  - 114 others, a radius 0.03 to 0.1 mm apart or another sweep; not looked at one by one.
- **997 fits have another circle**, the same 997 as on 0.14.0 with the same errors before
  and after, on 149 sheets, the one they are on: 826 are arcs under 45
  degrees and 991 under 90; Distiller 905, PDFWriter 92. They were 0.278 mm off the circle
  they had, at the median. Each is further in centre and radius from the new one, which is
  why it was not taken (the radius error goes from a median of 0.110 mm to 0.205, the
  centre error from 0.194 to 0.213: the 99th percentile of the radius error in the table
  rises for these). Of the 789 with an end error both ways it is smaller for 767 and larger
  for 22, 19 of those by more than 0.05 mm; its median goes from 0.414 mm to 0.033 and the
  count over 0.5 mm from 327 to 28. 205 were arcs on a circle and are arcs on an arc.
  `ec10.pdf` `p1:op9987` above: no end error on its circle before, 0.029 mm now.
- The largest of the 22: `ec03.pdf` `p1:op20994`, 32.7 degrees, from 0.530 mm on an arc it
  was 0.41 mm off to 2.619 mm on the arc it is on. The 22 were not looked at further.
- The references with no fit fall by 297 though 496 fits fewer are matched: more of the
  fits that moved went to a reference that had none than left one with none (not counted
  one by one).
- `es16.pdf` `p1:op12774`, the arc of the issue, keeps its reference: it is on that circle.
- With `--dashes merged` the fits and their table are the same, and of the 2,185 circles and
  arcs from dashes 3 have no reference now: circles of four dashes in `el20.pdf`, 0.21 mm,
  each paired with an arc of 0.05 mm whose centre is 0.16 mm away, which were the 3 "circle
  on arc". Matched goes from 2,150 to 2,147 and unmatched from 35 to 38; "in shape and
  ends" (1,999), the 1,460 arcs on arcs and their end errors are the same; and the
  references with no fit and none from dashes go from 116,169 to 115,875 (116,529 to
  116,235 on 0.14.0).
- `arc-misses` writes 117,962 rows of misses for 118,259 (118,322 for 118,619 on 0.14.0):
  811 references that had no fit are gone from it and 514 are new. Its `shadowed` column
  asks the same of a fit as the match does, so it asks this too, and falls: 16,598 of the
  missed references had a fit that met the match and was paired elsewhere, and 6,190 have
  (16,590 and 6,187 on 0.14.0). In the 117,448 rows that are in both tables no other
  column differs.
- `typed` on the 364 synthetic pairs, which counts the arcs `arc-pairs` leaves unmatched,
  writes the same report and the same three tables: no fit there loses its reference.

**The 0.2 mm at other values** (from the matches as they were, each fit against the circle
within the bounds it is nearest to): at 0.1 mm 6,300 fits would have no reference, 2,664 of
them on `dmh17.pdf` and `dml30.pdf`; at 0.15 mm 1,781 (906); at 0.2 mm 496 (2); at 0.25 mm
347; at 0.3 mm 244. Not run as builds.

**The 0.2 mm is the caller's to change.** It is what these 326 sheets ask, and a reference
placed worse than `ec33.pdf` needs more. `PDF.compareArcs` and `PDF.compareDashedArcs` take
it as `onCircle:` beside `within:`, with `PDF.onCircleTolerance` where it is not given, and
the result says which was used; `arc-pairs` and `arc-misses` take `--on-circle <mm>` beside
`--bound`. A point of a fit is no further from a circle than the two centres and the two
radii are apart together, so with the bound at 0.5 an `--on-circle` of 1 refuses nothing the
bound lets through: `arc-pairs --detail --on-circle 1` writes the report and the table of
main, and `arc-misses --on-circle 1` its report and two tables, each to the byte.

**The bound of 0.5 mm, which stays** (issue 111, "The reach of the search" below, has what
the 312 are, and takes the bound from the test of a `POINT`). It is the reach of the search now, and a short arc can
be on its reference's circle with a centre and a radius beyond it. With `--bound 2` and the
rule, 250,297 fits are matched where 0.5 gives 249,985, 312 more (249,937 for 249,625 on
0.14.0), and 3,910 are unmatched
(3 more circles are on a reference point, whose test the bound also widens). The bound was
left at 0.5: 312 fits are 0.1 per cent, and what a fit so far from its reference in centre
and radius is was not looked at.

**Not gained** (issue 110, "A fit on two circles of the reference" below, asks the angles
across the circles, and moves 479 fits). Where the reference holds two circles that a fit is on within the noise,
the nearest in centre and radius is taken whatever its angles, as before this change, and
the arcs of the other are never asked: `en22.pdf` `p1:op9849`, 192.8 degrees at 0.095 mm,
is paired with a half circle of 0.094 mm that it overlaps at its two ends alone (0.208 mm)
where a reference of 0.101 mm gives 0.037, and `sn73.pdf` `p1:op13747`, 49.9 degrees
at 4.449 mm, with an arc of 4.454 mm that ends where it starts (3.709 mm) where one of
4.504 mm gives 0.028. The trial above moved 678 fits so to a smaller end error, 525 of
them by more than 0.05 mm. The steps of "The pairing of a fit with a reference arc"
choose among the arcs of one circle; to ask them across the circles a fit is on needs a
rule for which circles those are, and the distance off the circle alone is not one (the
160). Not tried. The circles on a reference `POINT` are found within the same 0.5 mm of
the point, which was not studied.

**Figures in this page measured before this.** Every count of matched and unmatched fits,
of circles on a reference point and of reference circles and arcs with no fit, and every
radius, centre and end error, dated before this part, here and in
[the typed pairs](typed-pairs.md) (its `arc-pairs` rows): they are left as measured, each
beside the reader it was measured on, and the tables of "The pairing of a fit with a
reference arc", "Two half circles of chords" and "Reference arcs laid end to end" are
marked where they stand. On the reader of 0.15.0 the rule takes 0.2 per cent off the matched
fits, adds 13 per cent to the unmatched, and takes 17 per cent off the end errors over 0.5
mm and 0.25 per cent off the references with no fit. "Which fits match cannot change", in
those parts, was true of their changes and is not of this one.

**Reads that must not change.** `pdfprobe digest` over the 461 PDFs of the pairs folder is
the same to the byte before and after. In the table of `arc-pairs`, with and without
`--dashes merged`, every column but `matched`, the three errors and `marker` is the same in
all 262,059 rows. The fits of `arc-pairs --detail` (shape, segments, radius, input and
source; 254,217 lines before) are the same but for the 7 circles that are on a reference
point now, which `--detail` does not list. The fits table of `arc-misses` differs in its
`matched` column alone, in the 496 rows, and two runs of `arc-misses` with the change write
the same bytes. All of it is against main at `f8a6974`, the reader of 0.15.0; against the
reader of 0.14.0 the same held on 261,699 rows and 253,857 lines.

Not verified. No case was looked at as a picture, and of the fits that lost or changed
their reference only those named were read one by one; the kinds above are counted from
their radii, sweeps and centres. Whether `ec33.pdf`, `dt71.pdf`, `dmh17.pdf` and `dml30.pdf`
are placed badly or drawn apart from their references was not looked into. The 0.2 mm was
tried at other values from the matches as they were, not as builds (`--on-circle` was run at
1 alone), and it rests on these 326 sheets: no sheet outside them has a reference. The
trial of the circle the points are nearest to, and its 949, 678 and 160, are of the reader
of 0.14.0 and were not run again. Figures of earlier parts were not
measured again on the readers they describe. `line-type-pairs` and the census subcommands
do not use the match and were not run.

### Two sets of counts one fit apart (2026-12-26)

Issue 113: two sets of runs of `arc-pairs --detail --table` on the same reader and the same
326 pairs differ by one matched fit and one unmatched fit. The cause is an option of the run:
one set was run with `--exclude-layer ADD_LINE` and the other without. It is not in the
reader, not in the comparison, and not in the placements kept between runs.

| | No layer left out | `ADD_LINE` left out |
|---|---|---|
| Reader of 0.13.0: fits | 261,699 | the same |
| ... matched, on a reference point, unmatched | 250,121, 7,842, 3,736 | 250,122, 7,840, 3,737 |
| ... reference circles and arcs with no fit, of 364,776 | 118,619 | 118,617 |
| Reader of 0.15.0: fits | 262,059 | the same |
| ... matched, on a reference point, unmatched | 250,481, 7,842, 3,736 | 250,482, 7,840, 3,737 |
| ... reference circles and arcs with no fit | 118,259 | 118,257 |
| Main at `d6055c1` (0.16.0): fits | 262,059 | the same |
| ... matched, on a reference point, unmatched | 249,985, 7,849, 4,225 | the same |
| ... reference circles and arcs with no fit | 117,962 | 117,960 |

Release binaries of `v0.13.0`, `v0.15.0` and main at `d6055c1`, each run both ways.

- **The layer moves the placement.** The 326 references hold no circle or arc on `ADD_LINE`
  (364,776 either way), but `PDF.compare` places a reference by its geometry, and without the
  layer's lines 134 of the 326 are placed elsewhere: by 0.002 mm of translation at the median
  and 0.082 mm at the most (`dt71.pdf`; `i_kyuzan.pdf` 0.068, `i_tgata.pdf` 0.056). On the
  reader of 0.15.0 the scale differs in 54,684 rows of the table, the radius and centre
  errors in 47,469, the end error in 27,514 and the support in 600.
- **Eleven fits change sides, on four sheets, and they add up to one.** Each has a centre
  or a radius 0.46 to 0.50 mm from that of the reference it has in one run, at the bound of
  0.5 mm, and is beyond it in the other. With the layer left out `c5000x.pdf` loses three matched arcs
  (187 degrees at 0.068 mm, centre errors of 0.4987 to 0.4998 mm); `dt71.pdf` gains three
  (0.490 to 0.4999 mm) and loses two (0.485 and 0.486); two circles of `i_tgata.pdf` that
  were on a reference point are matched (0.464 and 0.479 mm); and `jis_mbolt.pdf` gains
  one (0.4993). Six gained and five lost is the one matched fit more; five matched fits
  that become unmatched and four unmatched that are matched are the one unmatched fit
  more; and the two of `i_tgata.pdf` are the two fewer on a point. On main, which asks a
  fit to be on its reference's circle as well ("A fit on the circle of its reference"),
  six fits change sides, three each way on `c3000x.pdf`, `dt71.pdf` and `jis_mbolt.pdf`,
  so the three counts are the same and only the references with no fit differ, by two.
- **Nothing differs between two runs of one command.** Two fresh runs of the binary of
  0.15.0 write the same report and the same table to the byte, and so does a run that reads
  the placements one of them kept (`PDFPROBE_PLACEMENTS`). The file holds each number as
  the shortest text that reads back as the same `Double`, so nothing is lost in it, and the
  two files made here (with and without the layer) are the same to the byte as those kept
  by the work of 2026-12-24 and 25 on earlier readers: no placement had gone stale. A kept
  file can go stale all the same: its key is the folder, the two files' names and sizes and
  the layers left out, so a change to `drawing()` or to `PDF.compare` is not seen by it,
  and the README says to delete it then.

**Which figures on this page were measured which way.** A table with 7,840 circles on a
reference point, or with 3,737 unmatched fits on the default options of a reader from
0.11.0 on, was run with the layer left out. Three parts say so: "A closed run of chords,
asked whole", "A whole turn as a circle a driver cut" and "Closed strokes of 7 to 14
chords". Four did not and have a note under their titles now: "Dashed lines drawn as
strokes", "Dashed circles and arcs drawn as strokes" and "Strokes of no length among the
dashes" (7,840 on a reference point) and "The test's search, asked the same of a whole
turn" (the counts of "A closed run of chords, asked whole", and 250,122 and 3,737 for the
reader of 0.13.0, which is the run with the layer here). In
[the typed pairs](typed-pairs.md) the table of "A piece of a longer curve as an arc" says
so and is the only one: the `arc-pairs` rows before it were run without, by their counts
(246,228 matched and 3,660 unmatched of 257,730 fits where that table has 246,229 and
3,661 of the same fits). "A repeated point inside a run" has 3,737 unmatched for
`--min-lines 7` and gives no count on a reference point: not told. One with 7,842 and 3,736 was run without: "The least
number of chords", "A longer arc before a run of seven", "The pairing of a fit with a
reference arc", "Two half circles of chords", "Reference arcs laid end to end" and "A fit
on the circle of its reference". Each part's before and after were run the same way, so no
difference a part reports is touched; a count taken from one part is not to be set beside
a count of the other kind without the two fits.

Not verified. The readers between 0.13.0 and 0.15.0 and those before 0.13.0 were not run
both ways; their figures differ in the same pattern on this page. Which placement of
`dt71.pdf`, `i_tgata.pdf`, `c5000x.pdf` and `jis_mbolt.pdf` is the better one was not
looked into. That eleven fits sit within 0.04 mm of the bound is one more thing the bound
has no measure behind (issue 111, below).

### A fit on two circles of the reference (2026-12-26)

Issue 110: where a fit is on two circles of the reference within the noise, the nearest in
centre and radius was taken whatever its angles, and the steps of "The pairing of a fit with
a reference arc" chose among the arcs of that one circle alone. So a fit could be paired
with an arc elsewhere on the nearer circle, which it touched at an end, and be charged that
arc's ends, while its own arc lay on the other. This is a defect of the measure: the
reader's output is the same before and after.

**How often** (main at `d6055c1`, the 326 pairs; a build that printed each fit's candidates,
not committed). Of the 249,985 matched fits, 23,614 are on two or more circles of the
reference within 0.2 mm (20,512 on two, 2,890 on three, 212 on four or more): 20,235 arcs
and 3,379 circles. For each, the best end error an arc of another circle than the one taken
would give:

| Of the 23,614 | | Of those, by more than 0.05, 0.1, 0.5 mm |
|---|---|---|
| An arc of another circle gives a smaller end error | 1,073 | 886, 790, 209 |
| ... a larger one | 15,593 | 14,998, 14,030, 2,609 |
| ... the same | 7 | |
| The fit is an arc on a circle, and an arc of another circle would give an end error | 795 | |
| No arc of another circle gives one (a fitted circle, or circles alone) | 6,146 | |

**The rule now.** The choice of circle comes after the question of angles. Among every
reference circle and arc a fit may match, on whichever circle, with arcs laid end to end
that it covers as one ("Reference arcs laid end to end"), the fit is paired:

1. with the one it lies along for the greatest length, in millimetres measured on the fit
   (its own radius times the angles in common), so that the length says the same of two
   circles of different radii;
2. of those within 0.1 mm of the greatest, the 0.1 mm of "The pairing of a fit with a
   reference arc", with one of the circle nearest the fit's in centre and radius;
3. of the arcs of that circle, with the one whose angles correspond best to its own;
4. of those that correspond alike, with the first in the file.

Where the nearest circle's arc is somewhere else, the fit lies along it for less and has
the arc it is on, as long as "less" is more than the 0.1 mm of step 2. That is a length
and no share of the fit, so a fit shorter than it, or one between two arcs whose lengths
along it differ by less, has the nearest circle whatever the angles, as before: "A fit
shorter than the 0.1 mm" below has the counts and why a share was not taken. Where two circles have as much of the fit, the nearest decides as it did:
a fitted circle on two reference circles about one centre lies whole along both, so its
length says nothing and the nearer is taken, and that is why the length is the fit's (on
the reference's radius the larger circle would have more and always win). A fit that lies
whole under a longer arc of a neighbour keeps its own arc, give or take the 0.1 mm. Whole
circles need nothing of their own: a circle is 360 degrees to the same steps.

**Result** (`arc-pairs --detail --table`, 326 pairs, release binaries of main at `d6055c1`
and of the change, the same placements, no layer left out; dash recovery off).

| | Before | After |
|---|---|---|
| Fits, matched, on a reference point, unmatched | 262,059, 249,985, 7,849, 4,225 | the same |
| Reference circles and arcs with no fit, of 364,776 | 117,962 | 117,629 |
| ... Distiller (173 pairs) | 44,483 | 44,149 |
| ... PDFWriter (116) | 67,130 | 67,131 |
| ... MicroArts (35), Ghostscript (1), PDF-XChange (1) | 6,298, 21, 30 | the same |
| Arc on arc, arc on circle | 182,369, 19,891 | 182,362, 19,898 |
| Circle on arc, circle on circle | 38, 47,687 | 37, 47,688 |
| Radius error of the matched, mm on the paper: median, 90th, 99th percentile | 0.0131, 0.0524, 0.1922 | 0.0131, 0.0528, 0.1933 |
| Centre error: median, 90th, 99th percentile | 0.0198, 0.0608, 0.2064 | the same |
| End error of arcs on arcs, mm on the paper: median | 0.0258 | 0.0258 |
| ... mean | 0.0499 | 0.0477 |
| ... 90th percentile | 0.0514 | 0.0508 |
| ... 99th percentile | 0.5026 | 0.4546 |
| ... largest | 29.00 | 29.00 |
| End error over 0.05 mm | 19,210 | 18,801 |
| ... over 0.1 mm | 7,528 | 7,115 |
| ... over 0.5 mm | 1,843 | 1,696 |
| ... over 1 mm | 932 | 838 |
| ... over 5 mm | 154 | 148 |

Which fits match does not change, so the first row cannot move. 479 rows of the table differ,
on 77 sheets, in the three errors alone (the end error in 477, the radius error in 423, the
centre error in 379), and no column that describes a fit differs in any of the 262,059.

- **479 fits have another reference**: Distiller 418, PDFWriter 61; their median is 189
  degrees at a radius of 0.149 mm (`en22.pdf` has 124), half circles drawn beside half
  circles. 470 have an end error both ways: smaller for 466 (by more than 0.05 mm for
  465, 0.1 for 450, 0.5 for 125) and larger for 4; the median goes from 0.212 mm to 0.029
  and the count over 0.5 mm from 151 to 4. Each is further in centre and radius from its new
  reference (the radius error of the 479 goes from a median of 0.005 mm to 0.009, the centre
  error from 0.023 to 0.029), which is why it was not taken before.
- **The two of the issue.** `en22.pdf` `p1:op9849`, arcs of 193 degrees at 0.095 mm: from
  the opposite half circle of 0.094 mm, of which each had 0.02 mm (0.206 to 0.208 mm), to
  the arc of 0.101 mm each lies along for 0.22 mm (0.026 to 0.037). `sn73.pdf` `p1:op13747`,
  49.9 degrees at 4.449 mm: from an arc of 4.454 mm that ends where it starts (3.709 mm) to
  the arc of 4.504 mm with its own angles (0.028).
- **`en43.pdf` `p1:op16922`**, 26.4 degrees at 1.235 mm, which the trial of "A fit on the
  circle of its reference" took off its own arc: it keeps it (0.020 mm). The other arc, of
  the same radius about a centre 0.028 mm away, has 0.006 mm of it against 0.564.
- **The 4 that are larger.** `2120.pdf` `p1:op35700` (101.5 degrees at 0.854 mm, about
  (153.68, 111.26) on the paper) and `dml30.pdf` `p1:op29726` (53.8 degrees at 0.753 mm,
  about (71.63, 157.77)) each had 0.06 and 0.09 mm on an arc that ends where they start and
  lie whole along an arc of 225 and 239 degrees: pieces of a longer arc, 1.282 to 1.374 mm
  and 1.396 to 1.404, which are the reader's to answer for. `dmh17.pdf` `p1:op19576` (39.3
  degrees at 2.511 mm, about (101.82, 67.94)) goes from one of two arcs of 2.537 mm whose
  centres are 0.200 mm apart to the other, 0.116 to 0.146 mm, on the sheet placed 0.15 mm
  off: which is its own is not told. And `el39.pdf` `p1:op10316` (31.7 degrees at 2.517 mm,
  about (81.60, 104.77)) is wrong: it left its own arc of 2.729 mm (0.018 mm) for an arc of
  339 degrees at 2.930 mm about the same centre (3.602 mm). Its fitted centre is 0.23 mm
  from its reference's and its radius 0.21 mm less, so its 31.7 degrees are that arc's
  29.4, and by its own angles it runs 0.102 mm past it: 0.002 over the 0.1.
- **7 arcs that were arcs on an arc are arcs on a circle**, and have no end error now: they
  run 0.10 to 0.15 mm past their own arc and lie whole along a reference `CIRCLE` of
  another radius. Six are wrong: `dd50a.pdf` `p1:op16935` (146.8 degrees at 2.380 mm,
  0.069 mm on an arc of 2.376, to a circle of 2.251), `el14.pdf` `p1:op10489` (0.017 mm)
  and four of `et03.pdf` (96.7 degrees at 0.200 mm, 0.029 to 0.040 mm on an arc of 67
  degrees at 0.250, to a circle of 0.116). One of `dml30.pdf` (`p1:op2282`, 0.065 mm
  before) is not told.
- **2 fitted circles** move with no end error either way: one of `dml30.pdf` from a quarter
  arc to a `CIRCLE` of the same radius 0.12 mm away, which is how far that sheet is placed
  off, and one of `en01.pdf` from a half circle of 0.347 mm to two arcs laid end to end of
  0.407 mm about the same centre, which is not told either.
- **So of the 479**, 466 have a smaller end error, 3 are right with a larger one or none
  (the two pieces of a longer arc and the circle of `dml30.pdf`), 7 are wrong (`el39.pdf`
  and six of the arcs on a circle) and 3 are not told.
- The references with no fit: 451 that had none have one and 118 that had one have none,
  333 fewer, on 43 sheets with fewer and 3 with more. Every one of the 118 has a fit that
  meets its match (`shadowed`).
- With `--dashes merged` the fits and their table are the same, and none of the 2,185
  circles and arcs from dashes has another reference or another error; the references with
  no fit and none from dashes go from 115,875 to 115,542.
- `arc-misses` writes 117,629 rows of misses for 117,962, the 451 gone and the 118 new, and
  the 117,511 rows in both are the same in every column; `shadowed` falls from 6,190 to
  5,857. Its fits table is the same to the byte.

**What the rule leaves.** Of the 1,073 fits that an arc of another circle would give a
smaller end error, the rule moves 467 and leaves 606 (420 of them by more than 0.05 mm, 339
by 0.1, 84 by 0.5). Counted on the pairing as it is now, and to the last digit where the
table above counts to four decimals, 617 matched fits have an arc of another circle with a
smaller end error than the reference they have (423 by more than 0.05 mm, 341 by 0.1, 85
by 0.5). What they are, by the lengths the pairing works with and not by reading them:

| Of the 617 | Fits | By more than 0.05, 0.1, 0.5 mm |
|---|---|---|
| Step 1: the arc with the smaller end error has over 0.1 mm less of the fit than the reference with most | 101 | 74, 50, 30 |
| Step 2, the nearer circle taken: the fit lies whole along both | 180 | 91, 83, 28 |
| ... whole along the one taken and not the other | 62 | 62, 60, 15 |
| ... whole along the other and not the one taken | 20 | 19, 15, 0 |
| ... whole along neither | 254 | 177, 133, 12 |

So 516 are the other side of step 2 and 101 of step 1. In 99 of the 101 the reference
taken is the longer arc: `en62.pdf` `p1:op17182`, 38.3 degrees at 5.337 mm and 3.566 mm
long, lies whole under an arc of 162.9 degrees at 5.375 mm (9.245 mm) and for 3.453 mm,
0.113 less, along an arc of 5.474 mm with its own angles (0.040). `es09.pdf` `p1:op8206`,
36.1 degrees at 5.163 mm and 3.250 mm long, lies whole along neither: it is paired with an
arc of 176 degrees at 5.375 mm that has 3.152 mm of it (10.225 mm) where an arc of 5.448
mm with its own angles has 3.068 mm (0.011); it is 0.079 mm off the first and 0.009 off
the second. The length does not tell the 516 apart, and two things that would were tried
and set aside:

| Among those as long, before the nearest circle | Moved, of the 249,985 | Smaller | Larger | Larger by over 0.1 mm |
|---|---|---|---|---|
| nothing (the rule) | 479 | 466 | 4 | 1 |
| the circles the fit is least off, within 0.05 mm of the least | 805 | 714 | 25 | 22 |
| ... within 0.1 mm | 711 | 646 | 30 | 27 |
| the angles that correspond best, within 0.25 of the best | 769 | 597 | 49 | 44 |
| ... within 0.1 | 882 | 635 | 120 | 89 |

The distance off the circle gives a fit to the same arc drawn again 0.2 mm away (eight arcs
of `en01.pdf`, 57.5 degrees at 0.173 mm, 0.13 to 0.15 mm to 0.33 to 0.35), which is what it
did alone in the trial of "A fit on the circle of its reference". Each has too many larger
to be taken without reading them one by one, and they were not read.

**The 0.1 mm across circles** was tried wider for the choice of circle alone (the circle
nearest of those with an arc within the figure of the longest, then the steps within that
circle as they were). At 0.1 it moves the same 479 with the same errors. At 0.15 mm it
moves 431, 427 to a smaller end error and 2 to a larger, and none of the 7 or of
`el39.pdf`: 39 of the 466 are not gained. At 0.2 mm it moves 413, 409 and 2, and 57 are
not gained. The 0.1 mm was kept: it is the figure the same question has within one circle,
and the 7 wrong are fewer than the 39. Whoever wants none of the 7 has them at 0.15.

**Seeing the fit from the reference's centre** (its ends and three points between, as
angles about the centre of each reference, in place of its own angles about its own
centre) was tried for the lengths, the angles and the arcs covered, since the wrong move of
`el39.pdf` is a matter of two centres. It moves 683 fits from main, 527 to a smaller end
error and 13 to a larger, makes 14 arcs on an arc arcs on a circle, and gives 43 arcs an
end error that had none (in the ten read, arcs of `es06.pdf` taken off the two halves of a
circle that they covered). Set aside.

**A fit shorter than the 0.1 mm** (added on review, the same day). The 0.1 mm of step 2 is
a length. Of a fit shorter than it every reference it touches has "as much", so step 1
says nothing and the nearest circle is taken whatever the angles, which is the fault of
issue 110 as it was; and of any fit, two references whose lengths along it differ by less
than 0.1 mm are told apart by the circle alone. A quarter turn at 0.053 mm (0.083 mm
long), an arc elsewhere on a circle 0.005 mm out that runs one degree into it, and its own
arc on a circle 0.015 mm out: it has the first. No test holds that: it is a limit, filed as issue 122.

| On the 326 pairs, of the 249,985 matched fits | All | On two or more circles (23,614) |
|---|---|---|
| Shorter than 0.05 mm | 173 | 104 |
| Shorter than 0.1 mm | 2,517 | 975 |
| Shorter than 0.2 mm | 22,950 | 4,863 |
| A reference of another circle has more of the fit than the one taken | | 3,352 |
| ... by more than a tenth of the fit's length, a quarter, a half | | 1,070, 358, 29 |
| ... has twice as much or more | | 51 |

The fits shorter than 0.2 mm on two circles are all arcs. A window that follows the fit
was measured against the rule as it stands, from one dump of every reference each fit may
have with its length, circle, angles and end error (the choice of the rule worked again
from the dump is the choice of the build for all 249,985, and that of main gives the end
errors of main's table):

| "As long" is within | Moved from the rule | Smaller end error | Larger (by over 0.1 mm) | Arc on an arc to arc on a circle |
|---|---|---|---|---|
| 0.1 mm (the rule) | 0 | | | |
| the smaller of 0.1 mm and half the fit's length | 29 | 10 | 11 (10) | 8 |
| ... a quarter | 358 | 36 | 134 (124) | 188 |
| ... a fifth | 507 | 43 | 220 (207) | 244 |
| ... a tenth | 1,071 | 59 | 494 (434) | 518 |
| ... a twentieth | 1,573 | 67 | 700 (634) | 806 |
| 0.1 mm, and no less than a quarter of the greatest length | 25 | 13 | 4 (3) | 8 |
| ... than half | 51 | 27 | 16 (15) | 8 |
| ... than three quarters | 378 | 53 | 137 (125) | 188 |

Every share moves more fits to a larger end error than to a smaller, and the fits that
leave an arc for a circle are as many again. The 11 and the 8 at a half, and the 16 at
"half of the greatest", were read from the dump. Of the 16, 14 leave a reference whose
ends they are within 0.09 mm of for one 0.18 to 0.70 mm off, and two are wrong both ways
(`ec29.pdf`, 0.51 to 0.83 mm; `en59.pdf`, 0.35 to 0.37). In 13 the fit's radius is 0.26
to 0.6 of its reference's, so its angles about its own centre are up to three times the
reference's, it runs past both ends of its own arc, and a longer arc or a circle near it
has all of it; in two of `es15.pdf` it is twice the reference's. `et02.pdf` `p1:op8098`, 72.3 degrees fitted
at 0.090 mm (0.113 mm long), is on its own arc of 21.9 degrees at 0.300 mm (0.029 mm off
it, ends 0.032 mm) and would go to an arc of 96.1 degrees at 0.360 mm (0.064 off, 0.704).
The 8 are arcs of 39.5 degrees fitted at 0.070 mm in `et02.pdf` and `en31.pdf`, on arcs
of 36.1 and 46.8 degrees at 0.150 mm (0.007 to 0.022 mm off, ends 0.05 to 0.09), that
would go to circles of 0.15 to 0.17 mm about a centre 0.35 mm away (0.15 to 0.20 off). So
the sweep of a small fit is not to be held to a share of itself, for the reason its radius
is not ("The reach of the search" below), and no window that follows the fit was taken.
The 10 and the 27 that would gain were not read; none gains 0.5 mm. The limit stays, and
what would lift it is a better account of a small fit than its own angles (issue 121).

**Figures in this page measured before this.** Every end error, every count of references
with no fit and every row of the four shapes dated before this part, the "after" column of
"A fit on the circle of its reference" included: on main the rule takes 8 per cent off the
end errors over 0.5 mm (1,843 to 1,696) and 0.3 per cent off the references with no fit.
The counts of fits, of matched and unmatched fits and of circles on a reference point do
not depend on it.

**Reads that must not change.** `pdfprobe digest` over the 461 PDFs of the pairs folder is
the same to the byte before and after. In the table of `arc-pairs`, with and without
`--dashes merged`, every column but the three errors is the same in all 262,059 rows, and
the 254,210 lines of fits of `arc-pairs --detail` are the same in the fit they describe.
Two runs of `arc-misses` with the change write the same bytes.

Not verified. Of the 466 with a smaller end error only those named were read one by one; a
smaller end error is taken for a better pairing. The 617 the rule leaves are counted by
kind and were not read beyond the examples, nor were the larger of the trials; of the
windows that follow the fit only the moves named were read. The counts by circle take two reference
circles as one within 0.0001 mm, as the pairing does. No sheet outside the 326 pairs has a
reference. `typed` on the 364 synthetic pairs writes the same report and the same three
tables to the byte with main and with this change and the next. Figures of earlier parts were
not measured again on the readers they describe.

### The reach of the search (2026-12-26)

Issue 111: `PDF.compareArcs` looks for a fit's reference among the circles and arcs whose
centre and radius are within 0.5 mm of its own, and took a fitted circle for a reference
`POINT` within the same 0.5 mm. The figure was the default the function was first written
with and nothing measured it. Measured here, on main with the rule of "A fit on two circles
of the reference" (the 326 pairs, no layer left out, a build that printed each fit's
candidates and its nearest point, not committed). The reader's output is the same before
and after.

**What comes of it.** The reach stays at 0.5 mm, and what it is for is said: it is not a
measure of a match, it is all that keeps a small fit from circles of quite another radius.
A fitted circle is on a reference point where its centre is within the on-circle tolerance
(0.2 mm) of the point, and no longer within the reach: 5 circles of `dt71.pdf` are
unmatched that were on a point.

**The matches by the reach** (`--bound`; the last two columns with points as they are now).

| Reach, mm | Matched | More than at 0.5 | On a reference point | Unmatched |
|---|---|---|---|---|
| 0.5 | 249,985 | | 7,844 | 4,230 |
| 1 | 250,248 | 263 | 7,844 | 3,967 |
| 2 | 250,297 | 312 | 7,839 | 3,923 |
| 5 | 250,388 | 403 | 7,784 | 3,887 |

No fit loses its match at a wider reach. 11 fits that are matched at 0.5 have another
reference at 1 mm and 12 at 2 and at 5, ten or eleven of them with a larger end error.
Inside the reach there is no gap either: of the fits matched at 0.5 mm, 1,980 have a centre
0.2 to 0.3 mm from their reference's, 539 from 0.3 to 0.4, 129 from 0.4 to 0.45 and 90
from 0.45 to 0.5.

**What the extra matches are.** A fit is *wide* here where its chord, or for more than a half
turn its diameter, is over 0.4 mm, twice the on-circle tolerance.

| Extra matches at a reach of | 1 mm | 2 mm | 5 mm |
|---|---|---|---|
| Wide arcs on an arc, end error up to 0.1 mm | 164 | 170 | 170 |
| Wide arcs on a reference `CIRCLE` | 3 | 3 | 3 |
| Wide arcs, end error 0.1 to 0.5 mm | 13 | 14 | 14 |
| Wide arcs, end error over 0.5 mm | 4 | 8 | 10 |
| Arcs no wider than 0.4 mm | 79 | 112 | 146 |
| Fitted circles, each of 0.2 mm or less in radius, that were on a reference point | 0 | 5 | 60 |
| All | 263 | 312 | 403 |

- **The 170 are right, and are what the issue guessed.** Short arcs whose fitted centre and
  radius are loose: 28.9 degrees at 4.84 mm at the median, the reference's radius 1.13
  times theirs at the median and 1.99 at the most, its centre 0.58 mm away, and each end
  within 0.1 mm of an end of the reference arc. `en54.pdf`, 26.1 degrees fitted at 1.122
  mm: every point within 0.007 mm of an arc of 1.916 mm whose centre is 0.80 mm away, and
  its ends 0.033 mm from that arc's. 164 of the 170 are there at 1 mm. The 3 on a circle
  (`au13.pdf`, 25.4 degrees at 4.33 mm on circles of 5.06 mm, 0.012 to 0.077 mm off them)
  are of the same kind.
- **The arcs no wider than 0.4 mm are not matches.** At 2 mm: 39.5 degrees at 0.077 mm at
  the median, 0.05 mm long, each paired with a circle of 9.5 times its radius at the median
  and 31.9 at the most, about a centre 0.78 mm away. `el14.pdf`: 73.6 degrees at 0.057 mm,
  0.07 mm long, on an arc of 1.800 mm (an end error of 3.342 mm). A fit no wider than 0.2 mm
  has no point further than that from any curve through one of its points, and a fit up to
  0.4 mm wide none from any curve through its middle, so the on-circle tolerance says
  little of them, and the reach is most of what does.
- **So are the fitted circles.** A circle of 0.07 to 0.18 mm in radius that the reference
  holds as a `POINT` is taken by an arc of 1.0 to 1.25 mm that passes through it
  (`hkpc2.pdf`, `rinjikus.pdf`): 5 at 2 mm, and 60 at 5 mm, the largest of them arcs of
  4.5 to 5.0 mm (`danmen1.pdf`).
- **The wide arcs over 0.5 mm are wrong or pieces.** `ec33.pdf` and `ec34.pdf`, 92.7
  degrees at 0.289 mm on arcs of 1.11 mm (1.71 mm); `h15a.pdf`, 45.3 degrees at 7.33 mm on
  an arc of 5.80 mm, 0.19 mm off it (4.42 mm). The 14 between were not read.

So of the 312 the issue counted at 2 mm, 173 are matches the reach of 0.5 mm loses, 125
are not matches (the 112, the 5 and the 8), and 14 are not told. A wider reach lets wrong
matches in, and what would bound it is the width of the fit and not its sweep: 39.5 degrees
are 0.05 mm at a radius of 0.07 mm and 3.3 mm at 4.84.

**The reach was left at 0.5 mm.** Widened as it is, it adds about two wrong matches for
three right ones. Widened for wide fits alone (a reach of 2 mm for a fit over 0.4 mm wide
and 0.5 for the others) it would add the 173 with 8 wrong and 14 not told, which is 0.07
per cent of the matched fits for one more figure and one more condition; and 8 end errors
over 0.5 mm in 195 is four times the rate the matches have (1,696 in 182,362). Not done.
The 0.5 mm has this much behind it now: the same circle is found up to 0.2 mm apart, a
short arc can leave its centre and radius open by more than any reach worth having (0.80
mm for 26 degrees above), and below about 0.5 mm a wider reach buys little that is right.

**The reach is what a small fit is matched by, and it is loose for that.** 127,725 of the
249,985 matched fits are no wider than 0.4 mm (93,140 arcs and 34,585 circles; the width
is the chord of an arc, and the diameter of a circle or of an arc of more than a half
turn), and 70,953 no wider than 0.2 mm (44,900 and 26,053): the sheets are full of them.
The on-circle tolerance passes a fit of the first kind on every circle through its middle
and one of the second on every circle through any of its points, so it is little of a
test for them, and a centre and a radius within 0.5 mm is most of what was asked (issue
121). 1,012 of the 127,725 (999 of them no wider than 0.2 mm) are paired with a reference of more
than twice their radius or less than half of it (71 of more than three times, 30 of more
than five): 525 have an end error, 0.035 mm at the median, over 0.1 mm for 92 and over 0.5
mm for 43. `es15.pdf`: 73.6 degrees at 0.056 mm paired with an arc of 0.500 mm (0.692 mm).
So some hundreds of the matched fits are matched for being small, at the default. What
would ask more of a small fit (a bound on the radius as a share of it fails for the reason
of "A fit on the circle of its reference": PDFWriter draws a circle of 0.125 mm as 0.064)
was not studied.

**Circles on a reference point.** Jw_cad prints a point as a small circle, and a fitted
circle with no reference circle or arc was taken for one where a `POINT` lay within the
reach of its centre. Of the 8,060 such circles, 8,014 are on sheets with a point; from the
centre to the nearest point:

| Distance, mm | Circles | |
|---|---|---|
| under 0.01 | 2,498 | |
| 0.01 to 0.02 | 1,974 | |
| 0.02 to 0.05 | 2,426 | |
| 0.05 to 0.1 | 911 | |
| 0.1 to 0.15 | 23 | `dml30.pdf` 12, `dmh17.pdf` 5, `i_kyuzan.pdf` 3, `au13.pdf` 2, `dt71.pdf` 1 |
| 0.15 to 0.2 | 12 | `dmh17.pdf`, 0.152 to 0.190 |
| 0.2 to 0.3 | 0 | |
| 0.3 to 0.5 | 5 | `dt71.pdf`, 0.303 to 0.470 |
| 0.5 to 2 | 8 | `dt71.pdf`, 0.530 to 1.502 |
| 2 to 5 | 0 | |
| over 5 | 157 | circles that are no point |

Of the 7,849 within 0.5 mm the median is 0.017 mm, nine in ten are within 0.055 and 99 in
a hundred within 0.081, on 131 sheets; the circles are 0.07 to 0.30 mm in radius (0.276 at the median). The distance
is the placement of the reference and nothing else, a point having no radius to be out by:
the two sheets furthest out are the two "A fit on the circle of its reference" found placed
0.15 and 0.11 mm off (`dmh17.pdf`, nine in ten of its 24 within 0.186 mm; `dml30.pdf`,
0.139), and nothing lies between 0.190 and 0.303 mm. Beyond are 13 circles of `dt71.pdf`
alone, the sheet part of which lies 0.2 to 0.45 mm from its reference: the 0.5 mm took 5 of
them and left 8, a cut through one group.

So a circle is on a point within the on-circle tolerance, 0.2 mm, which is the same
question with the same answer (what the same thing is found apart by), and the caller's to
widen with it. The reach is not asked of a point any more: `--bound 2` took 8 more circles
for points (and lost 5 to arcs), and takes none now.

**Result** (`arc-pairs --detail --table`, 326 pairs, release binaries of the change before
and of this one, the same placements, no layer left out; dash recovery off).

| | Before | After |
|---|---|---|
| Fits, matched | 262,059, 249,985 | the same |
| Circles on a reference point | 7,849 | 7,844 |
| Unmatched fits | 4,225 | 4,230 |
| ... Distiller (173 pairs) | 2,430 | 2,435 |
| ... PDFWriter (116), MicroArts (35), Ghostscript (1), PDF-XChange (1) | 1,152, 592, 21, 30 | the same |
| Reference circles and arcs with no fit, of 364,776 | 117,629 | the same |
| Arc on arc, arc on circle, circle on arc, circle on circle | 182,362, 19,898, 37, 47,688 | the same |
| Radius, centre and end errors, every figure of the table above | | the same |

(Measured with the pairing as it was. Since "A fit along its reference arc" and "Two fits on one reference", below, on the
261,653 fits of 0.17.1: 249,849 matched, 3,960 unmatched, 116,821 references with no fit,
and 182,078 arcs on an arc, 19,625 arcs on a circle and 48,146 circles matched.)

5 rows of the table differ, in `marker` alone: five circles of `dt71.pdf`, 0.285 mm in
radius, 0.303 to 0.470 mm from a point. With `--dashes merged` the fits and their table are
the same and so is every row of the circles and arcs from dashes, none of which is on a
point. `arc-misses` writes the same rows of misses to the byte, and its fits table differs
in `matched` in the 5 rows, which counts a circle on a point as matched.

**Figures in this page measured before this.** Every count of circles on a reference point
and of unmatched fits dated before this part: 5 fewer and 5 more on main. `arc-pairs
--on-circle 1`, which "A fit on the circle of its reference" ran to show the bound alone
gives the matches of main before it, widens the points with the circles now and would take
6 circles of `dt71.pdf` more than that run.

**Reads that must not change.** `pdfprobe digest` over the 461 PDFs of the pairs folder is
the same to the byte before and after. In the table of `arc-pairs`, with and without
`--dashes merged`, every column but `marker` is the same in all 262,059 rows. Two runs of
`arc-misses` with the change write the same bytes.

Not verified. Of the extra matches only those named were read; the kinds are counted from
their radii, sweeps and end errors, and an end error up to 0.1 mm is taken for a right
match. The 1,012 small fits on a circle of another radius were not read, and how many of
them are wrong is not known (they were read since: "A small fit, and what can be asked of
it", below). Whether `dt71.pdf` is drawn or placed apart from its
reference was not looked into. Reaches under 0.5 mm were not run, nor the reach for wide
fits alone. The default of `pdfprobe` is in `main.swift`, which was not touched. No sheet
outside the 326 pairs has a reference.

### A closed stroke of curves, asked whole (2026-12-26)

Issue 98: on `es06.pdf` 191 small circles are each read as two `ARC`s that lie over one
another, one of 270 degrees from four curves and one of 106 from one, where the reference
draws each as two half arcs that close a circle. One sheet and one writer (Acrobat Distiller
5.0) in the issue; the measurement below found the same symbol on `el06.pdf` (1) and
`en01.pdf` (21), and a like defect in 16 strokes of eleven sheets of that writer.

**The strokes.** The sheet draws the symbol, a circle of 7.5 in the drawing (0.094 mm on the
paper, 4.4 steps of Distiller's grid of 0.06 point), in three ways. The coordinates below are
in grid steps from the start of the stroke; a `y` here has both its control points on its
end, so it is a straight curve of one step.

| Stroke | On the sheet | Operators | Read before |
|---|---|---|---|
| Four curves, top vertex written twice (`296.46 168.66 m`) | 225 | `c c l c c` | one `CIRCLE` of 0.0748 mm, by the tolerances |
| Six curves from the left (`296.28 338.88 m`) | 193 | `c c c c c y` | `ARC` of 165.0 degrees at 0.0778 mm (2 curves) and `ARC` of 194.6 at 0.0848 (3) |
| Six curves from the corner (`296.7 371.16 m`) | 191 | `c c c y c c` | `ARC` of 269.6 degrees at 0.0864 mm (4 curves) and `ARC` of 105.5 at 0.0560 (1) |

The two strokes of six curves are one shape, started at two of its joints. Its vertices are
(7,0), (8,1), (4,5), (0,1), (0,0) and (4,-3): a corner curve of one step, two quarters round
the top, the straight step down, and two quarters round the bottom, back to the start. The
reference has the circle as two halves of 180 degrees, and the stroke is those two halves
one after the other: 111 more strokes of the sheet are the upper part alone (`c c c y`, the
corner, the two quarters and the step) and 101 the lower (`c c`).

Each sweeps exactly one turn about its best circle and ends on the point it starts at: no
stroke is drawn past its start, which the issue guessed. The 376 degrees are of two arcs on
two circles.

**The cause** is the tolerance, and the search. The vertex (7,0) is 0.84 of a step inside
the circle through (8,1), (4,5), (0,1) and (4,-3) (centre (4,1), radius 4). The vertices are
those of a circle rounded to the grid, but not of the drawing's: a circle of 3.6 to 4.2
steps in radius passes within half a step, in x and in y, of all six, and none of 4.3 or
more does. That is 0.4 of a step, 0.009 mm, off the radius, and the whole stroke is 0.0135
mm from its best circle (0.0142 with the points taken from the left), where a run with
curves is allowed 0.01. `ArcRecovery` then searches from the left for the longest run that
does fit:

| Run, from the corner | Radius, mm | Furthest, mm | Sweep | |
|---|---|---|---|---|
| The corner curve alone | 0.0152 | 0.0011 | 142.8 | under the least radius, 0.05 |
| The first two to all six | 0.0751 to 0.0852 | 0.0119 to 0.0152 | 121.9 to 360.0 | over the tolerance |
| The second to the fifth | 0.0864 | 0.0063 | 269.6 | taken |
| The second to the sixth | 0.0846 | 0.0137 | 342.8 | over the tolerance |
| The sixth alone | 0.0560 | 0.0006 | 105.5 | taken |

From the left the first two curves are taken (165.0 degrees, 0.0046 mm off), no run from
the third fits, and the fourth to the sixth are taken (194.6, 0.0020). So the same shape is
two arcs that meet, as the reference has them, or two that overlap, by where the writer
started it. The curve no arc took (the corner, or the straight step) stayed a spline of one
step.

**The rule.** A subpath of curves alone that ends on the point it starts at, of which the
tolerances took arcs that are no whole circle, is asked whole
(`CurveClassifier.closedCurveCircle`), as a closed subpath of chords is: the run it would be
is known. It is one `CIRCLE` with `decidedBy == .test` where all of this holds, and the arcs
are then released.

- It is within the tolerance, or 3.5 noises where that is more (0.0214 mm here), of every
  vertex and of the points sampled along every curve of one circle. The points that close
  the stroke are its first again and are given once, however many they are (a curve of no
  length at the end leaves more than one).
- It goes once round, one way, with no part of the circle drawn twice: no point falls
  behind the furthest point reached by more than the noise of two points. The walk of a
  chain asks that of each point and the one before it, and a stroke of four steps that
  backs up a quarter does it in steps each smaller than that.
- Where 3.5 noises are at least the tolerance in force, which is the larger of `tolerance`
  and `relativeTolerance` times the radius, the distance of its points from the circle, by
  the angle about the centre, has no significant harmonic from the second to the sixth
  (`TurnHarmonics`): the ten coefficients together, over the covariance they would have were
  every sampled point its own measurement at the file's noise, are under 23.21, which is the
  1 per cent point of chi square with ten degrees of freedom. The level is nominal and not a
  calibrated one ("The level of the harmonics", below). The first harmonic is the circle
  moved, which the fit takes; the second is an oval, the third to the sixth a polygon of
  three to six sides with rounded corners. At the defaults the condition holds on a grid of
  0.0099 mm or coarser for a circle of up to 2,526 grid steps in radius: on Distiller's grid
  of 0.0212 mm, where 3.5 noises are 0.0214 mm, one of up to 53.5 mm on the paper. A caller's
  `tolerance` of 0.0215 mm or more takes the harmonics away on that grid.
- Otherwise (numbers finer than Distiller's, a circle of over 53.5 mm on its grid, or a
  wide tolerance of the caller's) nothing more is asked, as arc recovery asks nothing more
  of a run: the tolerance is what says how far from a circle a circle may be, and a rounded
  square that is within the tolerance of a circle all the way round is one there. The
  harmonics cannot be asked always. The five circles of the pairs that pass so (below) are
  0.0046 to 0.0066 mm from their circles in numbers of three decimals: at their own noise
  their harmonics give 1,039 to 1,479, and at the noise the tolerance stands for, a 3.5th of
  it, 31.8 to 45.3, so all five would be the arcs of 355 to 360 degrees they were.

The numbers are the tolerance and the 3.5 noises the read has, and the nominal level of the
test of chains (1 per cent) at the degrees of freedom of five harmonics. It is asked after
the ellipses and on any grid. A stroke the tolerances took no arc of is left to the test of
chains and the splines as before; so are one with a chord in it, one of which an ellipse or a
spline took a part, one that is a circle by the tolerances, one that stops short of its
start, goes twice round or backs up, and one with an arc that goes on in another subpath.
`PDF.ArcFitting.closedCurveCircles` (on by default) turns the rule off alone, and
`chainCircles` off turns it off with the rest of the test; `pdfprobe` has
`--no-closed-curve-circles`. With the option off the 326 pairs read as 0.16.0 read them,
row for row.

**How the rule came to this** (the review of the first version, the same day). The first
version asked the test of chains of the whole stroke, from each of its joints in turn: that
test reads the cubic and quartic terms of what the circle leaves against the length from
the start of a stretch, so its answer depends on the start (the six starts of this stroke
give 8.7, 0.9, 0.4, 4.6, 1.9 and 2.2, against 9.21; 12.4 with the closing point given
twice; issue 119). Three faults were found in it.

- **A rounded square was a circle.** The cubic and quartic terms over a whole turn hardly
  see a fourfold shape: a square of ten steps with corners of three, its sides straight
  curves, is 0.54 of a step from its best circle (nearer than the sheet's circle is to its
  own, 0.67) and passed from every joint, on the grid of 0.021 mm and of 0.085. 0.16.0 reads
  it as four arcs and a spline or four; with its sides written as lines it has chords and
  was never asked. Its harmonics give 99.6. Of 720 hand-built rounded squares on the 0.085
  mm grid the first version took 334 and of 720 hexagons 398; the rule as it is takes 120
  and 203 (below).
- **The cost was the square of the curves**, each joint a new fit of the same points. The
  harmonics are one fit: 1,000 and 16,000 curves grow as the size (`CostGrowth`), where the
  loop put back takes 39 s for 1,000.
- **A curve of no length at the end** left the closing point at both ends of the stretch.

No bound on the distance alone could have told the square from the circle: the sheet's
circle is further from its circle than the square is. Nor could one on the stored points:
the driver's control points are not those of a circle's quarter rounded to the grid (the
curve from (4,5) to (0,1) has handles of 3 and 2 steps, where a quarter of radius 4 has
2.2), and the stroke has two curves of one step that are straight, so "no straight curve"
and "the control points within half a step of a circle's" both refuse the 406 circles of
the symbol.

**What it takes and refuses**, on hand-built strokes on Distiller's grid (the tolerances
take arcs of each, so each is asked):

| Stroke | Furthest from its circle, steps | Chi square of the harmonics | |
|---|---|---|---|
| The stroke of the sheet, from either joint | 0.67 | 14.8 | circle |
| A circle of 65 steps from the curve of a step between its halves (`ec11.pdf`) | 0.30 | 10.1 | circle |
| The same with numbers of three decimals, a third of a per cent larger | 0.006 mm | not asked (over ten times the limit at that noise) | circle, by the tolerance |
| The sheet's stroke with numbers of three decimals | 0.014 mm | not asked | refused: over the tolerance |
| Square of 10 steps, corners of 3 | 0.54 | 99.6 | refused |
| Obround of 8 steps by 13 | 1.34 | 378 | refused, and further than 3.5 noises (1.01 steps) |
| Obround of 10 steps by 13 | 0.79 | 188 | refused |
| Circle of 5 steps with its top vertex moved two steps and one | 0.80 | 57.2 | refused |
| The sheet's stroke with one quarter drawn forwards, backwards and forwards | 0.70 | 15.7 | refused: it backs up |
| The circle of 65 steps twice round | 0.30 | under the limit | refused: two turns |

**The limit: what the harmonics do not tell from a circle.** The noise of a coordinate is
0.29 of a step, and a shape whose outline leaves harmonics no larger than a rounded
circle's is read as a circle. Hand-built strokes of exact curves, each stored point rounded
to the grid, at 40 placements on it: a circle of radius a in four curves; a square, a
hexagon or a triangle of inradius a with corners of radius 0.3, 0.6 and 0.8 of a; an
obround of two half circles of radius a, 10, 25 and 50 per cent longer than it is wide;
sides as straight curves; a from 1.5 to 12 grid steps. How many of 40 are a `CIRCLE`, with
how many 0.16.0 read as one in brackets where it read any.

On the grid of 0.085 mm (0.24 point):

| Shape | a = 1.5 steps | 2 | 3 | 4 | 5 | 6 | 8 | 12 |
|---|---|---|---|---|---|---|---|---|
| Circle | 40 | 40 (24) | 40 (8) | 40 (33) | 40 (31) | 40 (24) | 40 | 40 (4) |
| Square, corners 0.8 a | 40 | 40 (1) | 40 | 34 | 33 | 0 | 0 | 0 |
| Square, corners 0.6 a | 39 | 40 | 14 | 0 | 0 | 0 | 0 | 0 |
| Square, corners 0.3 a | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| Hexagon, corners 0.8 a | 21 | 21 | 26 | 26 | 34 | 12 | 15 | 15 |
| Hexagon, corners 0.6 a | 9 | 10 | 32 | 18 | 3 | 12 | 0 | 0 |
| Hexagon, corners 0.3 a | 12 | 11 | 8 | 0 | 0 | 0 | 0 | 0 |
| Triangle, corners 0.8 a | 32 | 22 | 6 | 0 | 0 | 0 | 0 | 0 |
| Triangle, corners 0.6 a | 5 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| Triangle, corners 0.3 a | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| Obround, 10 per cent longer | 40 | 38 (11) | 34 (9) | 24 (5) | 29 | 15 | 0 | 0 |
| Obround, 25 per cent longer | 26 | 25 | 0 | 0 | 0 | 0 | 0 | 0 |
| Obround, 50 per cent longer | 6 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |

On Distiller's grid of 0.021 mm (0.06 point), where nothing of 1.5 or 2 steps is read as a
circle, a circle included (its radius is under `minimumRadius`, 0.05 mm):

| Shape | a = 1.5 steps | 2 | 3 | 4 | 5 | 6 | 8 | 12 |
|---|---|---|---|---|---|---|---|---|
| Circle | 0 | 0 | 40 (40) | 40 (40) | 40 (40) | 40 (40) | 40 (40) | 40 (40) |
| Square, corners 0.8 a | 0 | 0 | 40 (1) | 34 | 33 | 0 | 0 | 0 |
| Square, corners 0.6 a | 0 | 0 | 40 (38) | 1 (1) | 0 | 0 | 0 | 0 |
| Square, corners 0.3 a | 0 | 0 | 10 (10) | 0 | 0 | 0 | 0 | 0 |
| Hexagon, corners 0.8 a | 0 | 0 | 25 (2) | 26 (3) | 34 | 12 | 15 | 15 |
| Hexagon, corners 0.6 a | 0 | 0 | 14 | 18 | 3 | 12 | 0 | 0 |
| Hexagon, corners 0.3 a | 0 | 0 | 8 | 0 | 0 | 0 | 0 | 0 |
| Triangle, corners 0.8 a | 0 | 0 | 6 | 0 | 0 | 0 | 0 | 0 |
| Triangle, corners 0.6 or 0.3 a | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| Obround, 10 per cent longer | 0 | 0 | 40 (40) | 40 (40) | 40 (40) | 29 (29) | 7 (7) | 0 |
| Obround, 25 per cent longer | 0 | 0 | 14 (14) | 0 | 0 | 0 | 0 | 0 |
| Obround, 50 per cent longer | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |

What the tables show, and no rule of thumb beyond them:

- **Under 3 grid steps of half-width, on a grid coarse enough for the shape to be read at
  all, nearly every rounded shape tried is a circle**: a square with corners of 0.6 a or
  more at 39 or 40 placements of 40, a triangle with corners of 0.8 a at 22 to 32, an
  obround a quarter longer than it is wide at 25 or 26, one half as long again at 6 where
  it is 1.5 steps, a hexagon at 9 to 21. Those taken are up to 0.71 of a step from their
  circle (the hexagons; the squares up to 0.42, the obrounds up to 0.42), so "within a
  quarter of a step", which an earlier form of this page gave as the limit, does not hold
  there. A shape of three or four steps across has too few distinct places on the grid for
  five harmonics to be told from the rounding. Only the square with corners of 0.3 a and
  the triangles with corners of 0.3 a are never one.
- **From 3 steps** a square is a circle only with corners of 0.6 a (at 3 steps) or 0.8 a
  (to 5 steps), but for the 10 with corners of 0.3 a at 3 steps that 0.16.0's own test
  takes on the fine grid; an obround only where it is a tenth longer than wide (to 6 steps, to 8 on
  the fine grid by the tolerances), a triangle at 6 of 40 at 3 steps with corners of 0.8 a
  and not otherwise, and **a hexagon with corners of 0.8 a at 12 to 34 of 40 at every size
  to the largest tried**, 12 steps: it departs from its circle by 1.5 per cent of a, under
  a fifth of a step at 12. A square with corners of 0.8 a departs by 4 per cent of a either
  way, a fifth of a step at a = 5 and a quarter at 6, where it is refused at all 40.
- **A read that is now wrong, and was right.** An obround of 4 grid steps by 5 on the grid
  of 0.085 mm (half circles of 2 steps, 25 per cent longer than wide; the row of 2 steps
  above) was two arcs of 199 degrees in 0.16.0 and in the first version of this rule, and
  a test (`coarserGrid`) said so. It is 0.28 of a step from its best circle and its
  harmonics give 17.0, so it is a `CIRCLE` of 0.188 mm now, and the test was taken out and
  not turned round.

Over all sizes and roundings, of 960 strokes of each shape (320 circles), and in brackets
of the 720 (240) of 3 steps or more:

| | Circles | Squares | Hexagons | Triangles | Obrounds |
|---|---|---|---|---|---|
| 0.085 mm grid, 0.16.0 | 124 (100) | 1 (0) | 0 | 0 | 25 (14) |
| 0.085 mm grid, now | 320 (240) | 280 (121) | 285 (201) | 65 (6) | 237 (102) |
| 0.085 mm grid, with the calibrated statistic (not taken up, below) | 320 (240) | 318 (145) | 511 (337) | 78 (13) | 364 (189) |
| 0.021 mm grid, 0.16.0 | 240 (240) | 50 (50) | 5 (5) | 0 | 170 (170) |
| 0.021 mm grid, now | 240 (240) | 158 (158) | 182 (182) | 6 (6) | 170 (170) |
| 0.021 mm grid, with the calibrated statistic | 240 (240) | 182 (182) | 313 (313) | 13 (13) | 189 (189) |

The first version of the rule (the test of chains from every joint) took 334 squares, 398
hexagons and 27 triangles of the 720 of 3 steps or more on the coarse grid and 333, 374 and
27 on the fine, on a set of placements that differed by one step of the sequence from this
one (on which the rule as it is took 120, 203 and 6, and 159, 181 and 6). The rule reads
every circle on the coarse grid, where 0.16.0 read 124 of 320 (the others were arcs). The
squares and obrounds 0.16.0 reads as circles on Distiller's grid are taken by the test of
chains and the tolerances, which this change does not touch. A file of exact numbers, and
a circle large enough for the relative tolerance to be the wider, are outside all of this:
there the tolerance is what is asked.

**The level of the harmonics is nominal, and it errs towards refusing.** 23.21 is the 1 per
cent point of chi square with ten degrees of freedom, but the statistic does not follow
that distribution, so "1 per cent" is the name of the number and not a rate. It is worked
out as if each of the eight points sampled along a curve were its own measurement with the
noise of a coordinate. They are not: a curve has three stored points of its own, and the
eight are weighted means of those, so along one curve they move together. The more curves a
circle is cut into, the more of them a low harmonic spans, the less the eight count for,
and the larger the statistic of a true circle. True circles, their stored points rounded to
the grid: 15 radii from 2 to 300 steps, each at 40 places between the grid's lines, from 40
angles and up to three tenths larger, so 600 for each number of curves (the statistic is
the same on either grid, since it is in steps).

| Curves | Median of the statistic (9.34 if it were chi square) | Of 600, over 23.21 | `CIRCLE` on the 0.021 mm grid: 0.16.0, now | `CIRCLE` on the 0.085 mm grid: 0.16.0, now |
|---|---|---|---|---|
| 4 | 6.9 | 0% | 534, 574 | 13, 599 |
| 6 | 11.8 | 6% | 456, 551 | 0, 564 |
| 8 | 16.0 | 22% | 380, 492 | 0, 468 |
| 12 | 22.0 | 47% | 237, 374 | 0, 319 |
| 16 | 25.1 | 56% | 142, 275 | 11, 266 |
| 32 | 29.2 | 66% | 24, 190 | 51, 228 |

So a true circle in six curves or fewer is taken nearly always (the 26 of 4 curves not read
on the fine grid are those of 2 steps, under `minimumRadius`), and one in 12 curves or more
is refused about half the time or more and stays the arcs and splines it was in 0.16.0.
Nothing is lost by it: on both grids every circle 0.16.0 read is a circle still, and the
rule adds 40 to 166 of 600 on the fine grid and 177 to 586 on the coarse. What is left
unread of 600 is 26, 49, 108, 226, 325 and 410 on the fine grid and 1, 36, 132, 281, 334
and 372 on the coarse. The pairs have none such that is known: the circles the rule takes
there are of six curves.

**A statistic that is calibrated was tried and is not taken up.** With the covariance the
stored points give (each stored coordinate its own noise, each sampled point its weighted
mean of four), the same ten coefficients have a median of 9.2 to 10.7 at every number of
curves and are over 23.21 for 0, 0, 0, 1, 2 and 11 per cent of the 600, and the rule with
it reads 574, 575, 565, 545, 513 and 442 of them on the fine grid and 600, 597, 597, 595,
588 and 518 on the coarse. But a square is eight curves and a hexagon twelve, and what
refuses half the true circles of twelve curves is what refuses the hexagons: with the
calibrated statistic the hexagons read as circles go from 285 to 511 of 960 on the coarse
grid and from 182 to 313 on the fine, the obrounds from 237 to 364, the squares from 280 to
318 and the triangles from 65 to 78 (the third and sixth rows of the table above). A true
circle left as arcs is the read of 0.16.0; a hexagon read as a circle is a wrong shape. So
the conservative statistic stays, and the price is the right-hand side of the table of
true circles.

**The pairs** (326, `arc-pairs --detail --table`, the default options; before is
`origin/main` at `d6055c1`, the reader of 0.16.0, and after is this change merged onto it,
each as five runs over a fifth of the pairs, scored with the match of 0.16.0).

| | Before | After |
|---|---|---|
| Fits | 262,059 | 261,653 |
| Circles | 55,785 | 56,207 |
| Arcs | 206,274 | 205,446 |
| Matched | 249,985 | 249,579 |
| Circles on a reference point | 7,849 | 7,849 |
| Unmatched fits | 4,225 | 4,225 |
| Reference circles and arcs | 364,776 | 364,776 |
| ... with no fit | 117,962 | 117,962 |

(Scored with the match of 0.16.0. Since "A fit along its reference arc" and "Two fits on one reference", below,
the 261,653 fits have 249,849 matched and 3,960 unmatched, and 116,821 reference circles
and arcs have no fit.)

828 arcs are gone and 422 circles are new, on 13 sheets, all Distiller's; the other 313
sheets read the same, row for row of the table (shape, input, segments, sweep, radius, what
decided, and whether it is paired). Every arc gone was paired with the reference and every
circle is, so "matched" falls by the 406 fits fewer and nothing else moves. With
`closedCurveCircles` off the table is that of 0.16.0, row for row. The first
version took 400 of the 422, on 12 of the sheets, and no circle it took is lost; the 22 more
are 21 of the symbol on `en01.pdf`, which it refused from one of their joints, and one
circle on `en49.pdf`.

**Each new circle against its reference.** "Matched" alone says little (issue 115), so for
each of the 422:

| Sheet | Circles | Radius, fit and reference (mm) | Error as a share of the radius | Reference lines that end on the circle | Another fit on it | Asked |
|---|---|---|---|---|---|---|
| `es06.pdf` | 384 | 0.0848, 0.0939 | 9.6% under | none | none | harmonics |
| `en01.pdf` | 21 | 0.0848, 0.0937 | 9.5% under | none | none | harmonics |
| `el06.pdf` | 1 | 0.0848, 0.0750 | 13.1% over | none | none | harmonics |
| `en49.pdf` | 1 | 0.2536, 0.2639 | 3.9% | 4 ends, no line across | none | tolerance |
| `el23.pdf` | 1 | 0.3184, 0.3125 | 1.9% | 2 ends, no line across | none | harmonics |
| `en01.pdf` | 1 | 0.3383, 0.3468 | 2.5% | 2 ends, no line across | an arc of 2 curves | tolerance |
| `en12.pdf` | 2 | 0.6143, 0.6237 | 1.5% | none | none | harmonics |
| `en09.pdf`, `en10.pdf`, `en14.pdf` | 6 | 0.7834, 0.7796 | 0.5% | none | none | harmonics |
| `el18.pdf` | 1 | 1.0998, 1.0939 | 0.5% | none | none | tolerance |
| `ec11.pdf` | 2 | 1.3753, 1.3775 | 0.2% | none | an arc of 3 curves | harmonics |
| `el34.pdf` | 1 | 1.6716, 1.6787 | 0.4% | 2 ends, no line across | none | tolerance |
| `el31.pdf` | 1 | 2.2854, 2.2796 | 0.3% | 12 ends, 2 lines across | none | tolerance |

- **The radius of the small symbol is a tenth out, and was** (issue 118). The stroke on
  `es06.pdf`, `en01.pdf` and `el06.pdf` is the same six curves, 4 grid steps in radius, for
  a circle of 0.094 mm on two sheets and 0.075 on the third: the writer's rounding left one
  shape for all, and the fit is to the shape. The arcs it replaces had 0.0864, 0.0560,
  0.0778 and 0.0848 mm, and the 227 circles of four curves that the tolerances find at the
  same symbol on `es06.pdf` have 0.0748 against 0.0939, a fifth under. The rule does not
  make this and does not mend it.
- **No reference line is a side of a polygon there.** A line "ends on the circle" where an
  end is within 0.03 mm of it on the paper, and is "across" where both are. On 417 of the
  422 no line ends on the circle; four have two or four ends of lines that run to the
  circle from outside; `el31.pdf` has 12 ends and 2 lines across a circle of 2.29 mm that
  the reference draws as a `CIRCLE`. Polylines of the reference were counted as their sides.
- **Another fit on the circle** (centre within 0.05 mm, radius within 0.03) is on 3 of the
  422, the 3 whose reference draws one half twice: the PDF draws that half twice too, and
  the arc was there beside the arc of 356 or 359 degrees before. No circle doubles one the
  read had.
- **Five are asked the tolerance alone.** Their numbers have three decimals (the subpath
  shows no grid of Distiller's) and they are 0.0046 to 0.0066 mm from their circles, where
  0.01 is allowed; each was an arc of 355 to 360 degrees by that same tolerance.

| Sheet | Gone | New | The reference there |
|---|---|---|---|
| `es06.pdf` | 191 arcs of 269.6 degrees (4 curves, 0.0864 mm) and 191 of 105.5 (1 curve, 0.0560 mm) | 191 circles of 0.0848 mm | a circle of 0.0939 mm in two halves |
| `es06.pdf` | 193 arcs of 165.0 degrees (2 curves, 0.0778 mm) and 193 of 194.6 (3 curves, 0.0848 mm) | 193 circles of 0.0848 mm | the same |
| `en01.pdf` | 21 arcs of 165.0 degrees (2 curves, 0.0778 mm) and 21 of 180.5 (2 curves, 0.0847 mm) | 21 circles of 0.0848 mm | a circle of 0.0937 mm in two halves |
| `el06.pdf` | one arc of 269.6 degrees and one of 105.5, the same stroke | 1 circle of 0.0848 mm | a circle of 0.0750 mm |
| `el18.pdf`, `el23.pdf`, `el31.pdf`, `el34.pdf`, `en49.pdf` (1 each), `en09.pdf`, `en10.pdf`, `en12.pdf`, `en14.pdf` (2 each) | 13 arcs of 355.3 to 359.5 degrees (5 curves, 0.25 to 2.29 mm) | 13 circles | a circle |
| `ec11.pdf` (2), `en01.pdf` (1) | 3 arcs of 356.5 and 359.1 degrees (5 curves, 0.34 and 1.37 mm) | 3 circles | a circle in two halves, one of them drawn twice |

- **The 428 arcs of 165 and 181 or 195 degrees on `es06.pdf` and `en01.pdf` were paired
  with the reference's two halves as arcs**, which is how the reference draws the symbol,
  and they are now 214 circles paired with the two halves as a circle. This is the one
  place where the read had what the reference has and no longer has it in that form. The
  stroke is the stroke that is read as 270 and 106 degrees from its other joint, and the
  rule does not tell them apart: it asks nothing of where a stroke starts. The radius is
  0.0848 mm either way, 0.009 under the reference's; the arcs had 0.0778 and 0.0848.
- The 191 arcs of 269.6 degrees were scored as arcs on a circle (a mismatch in shape) and
  the 191 of 105.5 as arcs of the reference's radius 0.038 mm out, four tenths of it.
- **The 16 arcs of 355 to 360 degrees are the same defect on a larger circle**, found by
  this measurement and not by the issue. The driver writes a circle as two halves with a
  curve of a step or two between them (`ec11.pdf`: a hook of one step, 65 steps in
  radius). Where the stroke starts on that curve the search cannot start: the curve alone
  has a radius under the least (0.05 mm), so no run from it fits, and the five curves from
  the second are an arc that stops a degree or two short. Where the same shape starts on a
  half it is a circle by the tolerances (`ec11.pdf` has two of each). 13 of the 16 were
  arcs on a reference circle and are circles on it.
- The other 3 are scored as a circle on a reference arc, a mismatch in shape, and before as
  an arc on that arc with its ends 2.74, 2.75 and 0.66 mm out. The reference has the
  circle there (`ec11.pdf` at radius 110.2: one arc from 90 to 270 degrees twice and one
  from 270 to 90), and a joint where a third arc of the circle ends is not chained
  ("Reference arcs laid end to end"), so the scoring sees a half. That is the measure's
  (issue 120).
- `pdfprobe digest` over the 461 PDFs of the folder is the same to the byte: `drawing()` is
  unchanged.
- The synthetic pairs (`typed --tsv`, 364 pairs): `truth.tsv`, `fits.tsv` and `conics.tsv`
  are the same to the byte.

**Elsewhere in the pairs.** A count of the content streams, outside the reader: 7,461
strokes of six curves alone that end where they start, on 59 sheets, and 46,123 of four on
172. The rule took 422 of the six: the others are circles by the tolerances already (they
are not asked) or were refused, and which of the two was not counted.

**Cost.** `arc-pairs` over the 326 pairs took 135 s of processor time before and 136
after, as five runs each, the ten side by side on a loaded machine. The rule fits the
stroke once and its harmonics once, and only for a closed stroke of curves that has arcs
and is no circle.

**Not verified.** One writer: all 13 sheets are Distiller's, 406 of the 422 circles are one
symbol on three sheets, and nothing is known of how the rule does on another writer's
rounding. The level of the harmonics is nominal (above): its refusal of true circles was
measured on hand-built circles of equal curves, not on a driver's, and the rounding of a
real writer need not be the independent rounding of each stored point that the measurement
and the calibrated statistic both assume. The shapes of the limit are those of the tables:
no pentagon, no ellipse (the ellipses are asked before this rule), no shape with sides
written as lines (those are never asked), 40 placements with no turning of the shape
against the grid, and no size between those tried. The calibrated statistic was run on the
hand-built strokes alone, not on the pairs. The 16 strokes on the eleven sheets were not
looked at one by one beyond
`ec11.pdf`. The guards against a part an ellipse took and an arc that goes on in another
subpath are tested on a plan made by hand, since no stroke was found that reaches them.
`--dashes marked` and `merged` and `--min-lines 8` were not run on this version (the first
version changed the same rows with `--min-lines 8` as without). The lines of the reference
were looked for by their ends alone: a line that passes through a circle and ends elsewhere
is not counted.

### A reference arc drawn twice where two meet (2026-12-26)

Issue 120: `PDF.ArcChains` joins two reference arcs where one ends and the other starts and
no third arc of the circle ends or starts at that point. A reference that draws a circle as
two halves and draws one of the halves twice has three arcs at each join, so nothing was
joined, and a fit of the whole circle was scored against one half: a circle on an arc, or an
arc charged the half it was not paired with. This is a defect of the measure. The reader's
output is the same before and after.

**The rule now.** Before the arcs are chained, each arc that is another one again is set
aside: of arcs of one circle (centres and radii within 0.0001 mm on the paper) whose starts
are within 0.001 mm of each other and whose ends are, the first in the file stands for all
of them in the chains (`ArcChains.twin`). Both run counterclockwise, so the same two ends
are the same side of the circle; the two halves of a circle have the same two points for
ends the other way about and are not taken for one arc. The others are in no chain and stay
arcs on their own. So a half drawn twice no longer stops the chain, and where three arcs
that are not copies of one another meet, none is joined, as before. "The same within a
tolerance" does not carry from one pair to the next (of three arcs whose ends are 0.0008
mm apart in turn, the first and the third are not within 0.001 mm), so the copies of an
arc are those joined to it through such pairs, the first in the file of the group stands
for it, and what starts where any of the group ends follows the group: which arcs are
copies, and the chains, do not depend on the order of the file.

The copy has no fit where the fit takes the chain, and is counted among the reference arcs
with no fit, as an arc drawn twice that meets no other already was: each fit has one
reference, and the second copy of an arc has none unless the PDF draws it twice as well.

**Measured** (the reader of `main` at 0.16.0, the 326 pairs, no layer left out, `arc-pairs`
before and after with the same placements). The counts of fits, matched fits, point markers
and unmatched fits are the same (262,059, 249,985, 7,844 and 4,230). Four rows of the table
differ, and six reference arcs fewer have no fit (117,629 to 117,623; 116,821 since
"A fit along its reference arc" and "Two fits on one reference", below, which also move the three other counts):

| Sheet | Fit | Before | After |
|---|---|---|---|
| `ec11.pdf` | arc of 359.1 degrees, radius 1.375 mm | an arc on an arc of 180 degrees, end error 2.738 mm | an arc on a circle, no end error |
| `ec11.pdf` | the same symbol at another place | end error 2.746 mm | an arc on a circle, no end error |
| `en01.pdf` | `CIRCLE`, radius 0.338 mm | a circle of 0.407 mm, radius error 0.069 mm | the circle of two halves of 0.347 mm, radius error 0.009 mm |
| `en01.pdf` | arc of 356.5 degrees, radius 0.338 mm | an arc of 0.407 mm, radius error 0.070 mm, end error 0.414 mm | the same circle of two halves, radius error 0.009 mm, no end error |

The radius of the reference's circle at those places is 110.2 units on `ec11.pdf` and 27.75
on `en01.pdf`, the three circles of the issue, which was measured on a reader with the fix
for issue 98: there the two fits of `ec11.pdf` are `CIRCLE`s, and on `main` they are arcs
a degree short of a turn. On `en01.pdf` the two fits had been paired with a larger circle
about the same centre, which had all of their length where a half had half of it; the two
halves together have all of it too and are nearer in radius. `ec11.pdf` has four reference
arcs fewer with no fit and `en01.pdf` two, one at each of six places: at two more places
on `ec11.pdf` the fit is a `CIRCLE` that was matched with one half and is matched with
both, and a circle on an arc has no end error, so its row reads the same in the columns
the table had. The list of `arc-misses` is shorter by those six arcs (halves of 180
degrees, entities 2469, 2602, 2977 and 3236 of `ec11.pdf` and 5924 and 5959 of `en01.pdf`)
and by nothing else, its file of fits is the same to the byte, and two runs of it write
the same bytes. `digest` is the same to the byte over the 462 pages of the pairs' folder.

`ArcChainTests`: `drawnTwice` (an arc of 30 degrees and one of 60 that meet, the second in
the file twice, in every order of the file, and each of them two and three times),
`halfDrawnTwice` (two halves, one twice, in every order: one chain that closes, and a
fitted circle scored as a circle on a circle) and `notTwins` (the two halves of a circle,
an arc of a circle 0.0005 mm away and an arc 0.0017 mm longer are not copies).
`threeAtAPoint` now has three arcs that are not copies. With the copies not set aside,
`drawnTwice`, `halfDrawnTwice` and `notTwins` fail. `copiesInARow` has the three arcs
0.0008 mm apart and an arc after them in every order of the file, and fails where an arc
is only compared with the first of each group.

Not verified. The reference arcs that left the list of those with no fit were counted and
not read one by one. No sheet outside the 326 pairs was looked at.

### What "matched" does not say: shared references and polygons (2026-12-26)

Issue 115: `arc-pairs` counts a fit as matched where it is on the circle of a reference
within 0.2 mm, and looks at nothing else the reference has there. A hexagon drawn round a
small circle and wrongly read as a `CIRCLE` is matched with the circle inside it ("Closed
strokes of six chords on the finer grids", above: 1,086 of 1,093). Who is matched is not
changed here. The comparison now says three more things of a match, the report counts
them, and a reader of the report can see such a match. The reader's output is the same
before and after.

**What was added.**

- `ArcMatch.radiusRatio`: the fit's radius over the reference's. The radius error is a
  length, and 0.02 mm is 15 per cent of a circle of 0.14 mm.
- `ArcMatch.sharing`: how many other fits matched with the same reference lie along the
  same stretch of it. Each fit's stretch is the angles its points are at as seen from the
  reference's centre, followed along the fit in steps of 5 degrees: a fit whose own circle
  does not hold that centre is seen under less than a half turn, whatever its own sweep,
  and a small circle beside a long arc is seen as the little it covers. Two fits share
  where more than half of the shorter stretch is in both. The pieces of one long arc are
  matched with one reference too; they lie end to end, have their ends in common and no
  more, and are not counted. A reference that draws a circle or an arc twice (the same
  circle and the same two ends, as in the part above) has a copy for a second fit that is
  the same stroke again (centre, radius and ends within 0.001 mm), so of the fits that are
  copies of this one, one fewer is counted for each further copy. A fit that is no copy is
  counted whatever the reference draws, so a hexagon beside the real circle shows where
  the reference has the circle twice.
- `ArcComparison.sides`, for each fit that came from chords (`input` is `lines`): the
  reference's `LINE`s and straight polyline sides with both ends on the fit's circle, each
  from half to one and a half chords of the fit long in angle, and the share of the fit's
  chords that have one (`ReferenceSides.count`, `share`, and `isPolygon` over a half; sides
  whose middles are less than half a chord apart in angle are at one chord, wherever the
  polygon's corners are). An
  end is on the circle within an eighth of the radius, no less than 0.02 mm and no more
  than the on-circle tolerance. The circle is taken about the fit's own centre and about
  the centre of the reference it is matched with, which leaves the placement out, and the
  greater share is kept. The fit does not carry its vertices, so the question is asked of
  its circle and its number of chords and not of the vertices themselves.

`arc-pairs --table` has them as columns after `grid`, the last it had: `radiusRatio`,
`sharing`, `sides`, `sideShare`, `width`, `reference`, `centreX`, `centreY`, `along` (the
part below) and `doubt`, which holds a letter for each flag (`s` sharing, `r` a radius over
twice or under half the reference's, `a` under half along its reference, `p` a polygon).
The 20 columns before them are where they were. The summary has a line for the matched
fits that are doubtful by each flag, and `--detail` ends the line of a match with them.

**The two known cases.**

| | Fits | Matched | Sharing | Polygon | Radius ratio |
|---|---|---|---|---|---|
| Hexagons read as `CIRCLE`s, the scratch build of issue 106 | 1,093 | 1,086 | 1,086 | 1,086, and the 7 not matched | 1.077 to 1.229, median 1.156 |
| Closed-stroke circles of 7 to 14 chords (`2120.pdf`, `h15a.pdf`, `h15b.pdf`) | 360 | 360 | 0 | 0 | 0.910 to 1.113, median 1.011 |

The scratch build was made again for this (the floor of the closed-stroke rule at six
chords, the two marks of a driver's turn not asked, the grids widened to Distiller's, a
grid read from seven points, `--min-lines 6`), and gives the 1,093 and 1,086 of that part.
Every matched hexagon has both flags: six sides at 1,080 and twelve at 6 (two symbols that
touch), on all six chords. The seven not matched are on `el15.pdf`, where the reference
has the hexagon and no circle, and have the polygon's flag too, six sides each. Their radii are 7.7 to
22.9 per cent over the reference's, as the issue has it, and a bound on the ratio alone
would not have told them all from the 360 circles, 8 of which are 7.7 per cent or more
over theirs. None of the 360 has a flag: no line of the reference is a side of one, and
none shares its reference.

**On the 326 pairs** (the reader of `main` at 0.16.0, no layer left out, 249,985 matched
fits):

| Flag | Matched fits |
|---|---|
| Sharing a stretch of their reference with another fit | 1,145 |
| Under half along their reference (the part below) | 349 |
| A radius over twice or under half the reference's (the part below) | 1,014 |
| From chords on a polygon of the reference | 0 |
| Any of them | 2,404 |

(Measured with the pairing as it was. Since "A fit along its reference arc" and "Two fits on one reference", below,
of 249,849 matched fits: 216 sharing, 501 under half along, 1,045 by the radius, 1,714 in
all. Since "A fit on the arc its two ends are at": 192 sharing, 483 under half along,
1,062 by the radius, 1,695 in all; since "Arcs laid end to end, covered as seen from
their centre": 184 sharing and 1,687 in all; since "The scoring on sheets laid out in
device units": 172 sharing and 1,675 in all.)

By writer: Acrobat Distiller 1,802, Acrobat PDFWriter 586, MicroArts 16. (As first
measured, with the stretch taken from a fit's two ends and middle alone and the copies
taken off whatever the other fit was, these were 1,147 sharing, 2,400 in all and 568
groups; a review found both wrong, and the figures here are after the two were put right.) No fit from chords
is on a polygon of the reference, matched or not: 64 of the 13,753 fits from chords have a
line of the reference that passes for a side, one or two each, on at most 18 per cent of
their chords.

Before the copies were taken off, 4,303 fits in 2,116 groups shared a reference, and
some 1,550 of the groups went with the copies: nearly all are one stroke drawn twice or
more in the PDF where the reference draws it as often. Of the 570 groups left, 29 are one
stroke drawn twice where the reference has it once, and the others are different fits:
two arcs apart from each other (397), an arc and a circle (66), two arcs about one centre
of different radii (41) or of one radius (14), groups of three (13), and 10 others. That
two fits are given one reference while another reference arc beside it has none is issue
127 ("Two fits on one reference", below, parts 489 of them). Twelve groups were read by coordinates (of the 568 of the first measure). In seven one of the two is on a neighbour's reference: on
`au13.pdf` (266 of the fits; three groups read) the reference has quarter arcs of 0.16 mm
every 0.16 mm up a column and the PDF draws them 0.148 mm apart, and two of them are
paired with one arc where the next arc is nearer one of them; on `dmh17.pdf` and
`es16.pdf` the same of two arcs 0.30 and 0.17 mm apart; on `es04.pdf` and `es05.pdf` an
arc of 0.07 mm with an end error of 0.31 and 0.62 mm is paired with the reference of a
proper arc beside it. Two are a stroke drawn twice (on `es18.pdf` the reference has two
circles there 0.003 mm apart, which is more than the 0.0001 mm that makes a copy). Three
were not resolved: an arc beside a circle on one reference circle, and two pairs of arcs
of 2 and 5 mm with end errors of 0.2 to 2 mm. So the flag marks a place where, more often
than not, one of the fits has the wrong reference or none, and it does not say which of
them.

**The headline count is not changed.** The flags are columns and a line of the summary.
A polygon on the pairs is no match to take away, there being none, and the fits that share
are not all wrong: one of each group is usually right. With this part and the next in,
the counts of `arc-pairs` are those of the part above (262,059 fits, 249,985 matched), the
20 columns the table had are the same in every row but the four of that part, `digest` is
the same to the byte, two runs of `arc-misses` write the same bytes, and the report of
`typed` on the synthetic pairs is the same to the byte.

`ArcMatchQualityTests`: `hexagonRoundACircle` (the symbol of the issue written by hand, a
circle of 0.138 mm and the hexagon round it as a second `CIRCLE` of six chords, as drawn
and with the reference 0.05 mm off: both matched, both sharing, six sides on the second
and none asked of the first), `circleOfChords` (a circle of nine chords with lines across
it, a line that ends on it, a short one and a polygon beside it: no side; nine sides as
`LINE`s, as a closed polyline and drawn twice: a polygon; four of nine: none),
`sharing` and `sharingACircle` (pieces end to end, pieces that run a degree into each
other and pieces with a gap do not share; a stroke drawn twice and a piece under the whole
do; two halves of a circle do not; two circles on one do; 34.5 of 70 degrees in both is
none and 35.5 is), `copies`, `copyOfAnother` (the hexagon and the circle where the
reference draws the circle twice: both share), `cornersAtAnyAngle` (a hexagon, a square
and a polygon of twelve sides with corners at whole and half chords from 0 degrees, the
fit's centre as placed and 0.002 mm off: every side counted, and two fewer with two gone),
`dotOnAnArc` (a circle of 0.1 mm on a reference arc drawn in two pieces shares the piece
it is on and not the other) and `costOfSharing` (4,000 and 64,000 fits end to end on one
reference, by `CostGrowth`; it fails with each fit asked of every other).

Not verified. The polygon flag was shown on one symbol, the hexagon, and on arcs the
scratch build also read on Distiller's grid (305 arcs of 7 to 43 chords, 295 of them not
matched, which were not read). A polygon with a reference circle that is not concentric with it,
on a sheet placed more than an eighth of its radius off, is not seen. A circle of chords
inside a polygon whose corners are within an eighth of its radius of it (seven sides and
more: the corners of a polygon of seven sides are 11 per cent out) would have the flag
wrongly; none is on the pairs. Where the PDF draws a half of a circle twice and the
reference does too, the fit of the whole circle and the second half count each other as
sharing, since neither is a copy of the other (the two rows of `en01.pdf` of the part
above). The groups were classed from their radii and centres by a script, and twelve were
read.

### A small fit, and what can be asked of it (2026-12-26)

Issue 121: every point of a fit is asked to be within 0.2 mm of its reference's circle. A
fit no wider than that is within it of every circle through any of its points, so for
127,725 of the 249,985 matched fits (0.4 mm wide and less) the question says little. This
part measures what a relative bound would do, and adds one measure that does not depend on
the size of the fit. Who is matched is not changed.

**The radius as a ratio, by the width of the fit** (matched fits, the fit's radius over
the reference's; the width is the chord of an arc under a half turn and the diameter of
anything else, `ArcFit.width`):

| Width (mm) | Matched | 1st | 5th | 25th | Median | 75th | 95th | 99th | Outside 0.8 to 1.25 | Outside 0.5 to 2 |
|---|---|---|---|---|---|---|---|---|---|---|
| to 0.1 | 5,103 | 0.342 | 0.411 | 0.636 | 0.700 | 0.884 | 1.535 | 1.579 | 3,594 | 673 |
| to 0.2 | 65,850 | 0.512 | 0.512 | 0.798 | 0.830 | 0.997 | 1.134 | 1.415 | 33,502 | 326 |
| to 0.4 | 56,772 | 0.680 | 0.742 | 0.928 | 0.995 | 1.047 | 1.145 | 1.321 | 7,510 | 13 |
| to 1 | 65,897 | 0.852 | 0.920 | 0.976 | 1.000 | 1.022 | 1.060 | 1.160 | 439 | 2 |
| over 1 | 56,363 | 0.929 | 0.958 | 0.989 | 1.000 | 1.005 | 1.026 | 1.064 | 9 | 0 |

**A bound on the ratio does not separate.** Under 0.2 mm the ratio is not spread about 1:
it sits where the writers put it. 16,225 whole circles of Acrobat Distiller no wider than
0.2 mm are under 0.8 of their reference's radius, 15,925 of them at 0.797 to 0.799 (a
circle of 0.094 mm read at 0.075, which is 0.019 mm small on a grid of 0.021), and 5,549
arcs of four curves of Acrobat PDFWriter of 0.064 mm are at 0.512 of a reference of 0.125
mm (0.061 mm short). Those are right matches, each a symbol drawn hundreds of times, and a bound of
0.8 to 1.25 takes 33,502 of the 65,850 fits of that width. What the rounding explains is a
length, a grid step or the writer's own error, and as a share of the radius it is 20 per
cent at five steps and 50 at two. So no factor separates wrong from right at these sizes,
and the bound that the rounding does explain is the absolute one the comparison has.

**The 1,014 beyond a factor of two** (1,012 of them no wider than 0.4 mm, the count of the
issue, and 999 no wider than 0.2) were all classed by coordinates by a script, from a dump
of each with every reference circle and arc within reach, and four of each class were
read:

| What the coordinates show | Fits |
|---|---|
| Along its reference (ends and middle inside the reference's angles from its centre), and on no other reference of a radius within a quarter of its own: a circle | 485 |
| The same, the reference an arc | 445 |
| Past an end of the reference arc it is matched with | 64 |
| Another reference of a radius within a quarter of the fit's has the fit on it too: past an end of its own (15, `en01.pdf`), along its own (5) | 20 |

So 930 of the 1,014 are right matches with a loosely fitted radius, as issue 122 found of
the short fits: the bulge of 994 of them over their own chord differs from that of the
reference's circle over the same chord by under 0.02 mm, less than a grid step. An arc of
81 degrees fitted at 0.072 mm on `en31.pdf` is a reference arc of 45 degrees at 0.150 mm,
with its ends 0.03 mm from the reference's. A ratio beyond two is a loose radius nine times
in ten, and is no ground to take a match away.

**What can be asked: where the fit is along its reference.** The pairing asks that the
angles of the fit and of the reference arc meet, each about its own centre. A small fit's
centre is loose, so its own angles are not the reference's. `ArcMatch.along` is the share
of the fit that lies within the reference's angles as seen from the reference's centre
(the stretch of the part above; 1 against a whole circle). It is a share, so it asks the
same of a fit of 0.07 mm as of one of 70.

| Width (mm) | Matched | Along under 0.9 | Under 0.5 | Under 0.25 | None |
|---|---|---|---|---|---|
| to 0.1 | 5,103 | 1,152 | 151 | 85 | 67 |
| to 0.2 | 65,850 | 6,759 | 110 | 73 | 52 |
| to 0.4 | 56,772 | 5,100 | 60 | 46 | 45 |
| to 1 | 65,897 | 1,327 | 13 | 8 | 5 |
| over 1 | 56,363 | 106 | 15 | 1 | 1 |

349 matched fits have under half of themselves along their reference (issue 126: the
pairing asks the overlap of each arc's own angles). Their end error is 0.21 mm at the
median and over 0.1 mm at 283 of the 345 that have one, which is 1.45 times the fit's own
width at the median (over half the width at 342); of the 182,014 other arcs on arcs the
end error is 0.05 of the width at the median and over half of it at 3,153. 68 of the 349
are among the 1,014, and 19 among those that share. (With the stretch taken from two ends
and a middle the count was 349 too: 347 are the same fits, two left and two came in.) Four were read: on `el36.pdf` an arc of 51 degrees at 0.077 mm
is at 145 degrees from the centre of a reference arc that runs from 0 to 90, with an end
error of 0.67 mm, ten times its width; `es14.pdf` and `ec29.pdf` have the same, with
none of the fit along the reference and end errors of 0.38 and 0.86 mm, and on
`dmh17.pdf` 0.47 of the fit is along and the end error is 0.14 mm. The first three are
paired with an arc they are not on.

**The headline count is not changed** (in this part; "A fit along its reference arc",
below, classes all 349 and changes the question the pairing asks). The 349 are 0.14 per cent of the matched fits, four
of them were read, and a fit past the end of its reference may still be a piece the
reference draws shorter. `arc-pairs` counts them in the summary beside the two flags of
the part above and marks them `a` in the `doubt` column; the ratio is `r`. For all the
pairs and for each writer the summary also has, by width, the count, the median and the
last two columns of the table of ratios.

`ArcMatchQualityTests`: `along` (a fit on its own arc, on a longer one, on one that has a
fifth of it, on a circle; and a fit of 0.13 mm at 0.1 mm radius that is matched with an
arc of 0.3 mm it lies past the end of, which has none of it along), `seenFromOutside` (a
fit of 0.1 mm whose centre is 0.2 mm from that of a reference arc of 0.25 mm, its ends on
the reference's circle: from the reference's centre it is 15 degrees wide and all of it
is along the arc, where two ends and a middle made it a whole turn; and its mirror),
`ratio` and `width`.

Not verified. Of the 349 four were read. The classes of the 1,014 were computed from the
coordinates of every one and four of each class were looked at; "right" there means along
the reference and on no other, not that a person compared the two drawings. Whether the
64 and the 15 past an end of their reference have a reference of their own that the
pairing passed over was not followed up (issue 122 has why the choice among several is
weak for a short fit). The widths of the reach (`--bound`) other than 0.5 mm were not run
with the new columns.

### A polygon of many sides is not a circle: the length of the chords (2026-12-26)

Issue 108: a regular polygon of fifteen sides or more, drawn as a closed stroke of chords
on a coarse grid, was read as a `CIRCLE`. Its vertices are exactly those of a circle cut
in equal steps, so the question the closed-stroke rule asks of the vertices (the stepped
cut) takes it at any size, and the marks that tell a polygon of 7 to 14 sides were not
asked from fifteen.

**The census** (`main` at 0.17.1, the 326 pairs, no layer left out). The pages hold 2,466
closed strokes of three chords or more. On a coarse grid 541 are of seven chords or
more: 375 of 7 to 14 and 166 of 15 or more. Of the 166 the rule reads 150 as a `CIRCLE`
(`2120.pdf` 75, `h15a.pdf` 32, `h15b.pdf` 43, all on the grid of 0.0847 mm). No closed
stroke of fifteen chords or more is on a finer grid.

| Chords | Strokes | Radius, grid steps | Chord of the turn over their number, steps | First vertex twice | Reference `CIRCLE` within 0.1 mm | Mean vertex distance over the reference's radius | 1/cos(pi/n), where a polygon about that circle would be |
|---|---|---|---|---|---|---|---|
| 15 to 16 | 21 | 4.5 to 5.2 | 1.89 to 2.05 | 21 | 21 | 0.980 to 1.028, mean 1.003 | 1.020 to 1.022 |
| 17 to 19 | 18 | 5.1 to 6.0 | 1.86 to 1.99 | 18 | 18 | 0.983 to 1.024, mean 1.004 | 1.014 to 1.017 |
| 20 to 24 | 15 | 6.5 to 7.5 | 1.92 to 2.06 | 15 | 15 | 0.990 to 1.016, mean 1.001 | 1.009 to 1.012 |
| 25 to 31 | 14 | 9.0 to 9.9 | 1.94 to 2.02 | 14 | 14 | 0.995 to 1.009, mean 1.003 | 1.005 to 1.006 |
| 32 to 47 | 34 | 10.2 to 14.8 | 1.94 to 2.01 | 34 | 29 | 0.993 to 1.006, mean 1.001 | 1.002 to 1.005 |
| 48 to 99 | 34 | 16.1 to 30.7 | 1.98 to 2.01 | 34 | 33 | 0.997 to 1.004, mean 1.000 | 1.001 to 1.002 |
| 100 to 557 | 14 | 32.0 to 177.2 | 1.99 to 2.01 | 14 | 13 | 1.000 to 1.002, mean 1.001 | 1.000 |

The three checks of "What 'matched' does not say", for these 150:

- *Lines of the reference on the vertices.* None that is a side. One stroke has two
  `LINE`s of the reference with both ends within 0.05 mm of its vertices and five have
  eight within 0.1 mm; each of those lines is 0.05 to 0.06 mm long where the chords are
  0.16 mm, and no vertex of a reference polyline is on any of them.
- *On the circle, or out by 1/cos(pi/n).* The vertices are on the reference's circle: the
  mean distance over the reference's radius is 1.0016 over the 143 (0.980 to 1.028), and
  where the two can be told at all (the 89 strokes of 40 chords or fewer) the place
  between the circle at 0 and the circumscribed polygon at 1 is 0.22 with a standard
  error of 0.09. The rounding is as large as the difference at these sizes, so this is
  what the vertices are able to say and no more.
- *Another fit there.* Two strokes of 35 chords on `2120.pdf` (`op14114`, `op30530`) are
  on a circle the reference has twice; nothing else shares.

Seven have no reference circle within 0.1 mm: one of 557 chords on `h15a.pdf` and six of
32 to 51 on `h15b.pdf`. They are in the driver's chords as the rest are, and what the
reference has in their place was not read.

The 16 not read: 7 the reference has as ellipses (`2120.pdf`, first vertex twice, refused
by the cut), and 9 of 25 chords with the first vertex once, where the reference has one
`ARC` of 359.8 to 360 degrees (`oh60.pdf`, `wm80000r.pdf` 2, `wm80000s.pdf` 2,
`wm89000.pdf`, `ws1.pdf` 3; the part on issue 105 below has what they are).

**What the sheets do not hold.** A polygon of fifteen sides or more: of the 166 strokes
the reference has 143 as circles, 7 as ellipses and 9 as whole arcs, and the other 7 are
in the same chords. And one application through one driver drew all 150, on three sheets. So no rule can be shown on the pairs to refuse a polygon, only to
cost no circle.

**What tells them.** The driver steps round a circle by a length and not by an angle:
the chord is 1.86 to 2.06 grid steps from a radius of 4.5 steps to one of 177, and over
all 510 closed strokes the rule reads (seven chords and more) it is 1.64 to 2.24. A
polygon a CAD drew has a number of sides, and its side grows with it. Before this change
the band of 1.5 to 3 steps (`gridMinimumChord`, `gridMaximumChord`) was asked by the
tolerances of a run the grid's tolerance lets through, and of a closed stroke of 7 to 14
chords; of fifteen chords or more neither the closed-stroke rule nor the test's search
asked it.

A regular polygon of n sides has sides of 2 r sin(pi/n), so it is inside the band between
0.75/sin(pi/n) and 1.5/sin(pi/n) grid steps of circumradius:

| Sides | In the band, circumradius in steps | Farthest from the circle through its corners there, steps |
|---|---|---|
| 15 | 3.6 to 7.2 | 0.158 |
| 16 | 3.8 to 7.7 | 0.148 |
| 20 | 4.8 to 9.6 | 0.118 |
| 24 | 5.7 to 11.5 | 0.098 |
| 32 | 7.7 to 15.3 | 0.074 |

Inside the band a polygon is a driver's cut of that circle, vertex for vertex, and its
sides stand off the circle by less than the rounding moves a vertex (half a step). That
is a limit of the grid and not of the rule: the largest such shape is 15.4 grid steps
across at 16 sides and 30.6 at 32 (1.3 and 2.6 mm at 300 to the inch).

**The first vertex, measured.** The issue proposed asking the first vertex twice from
fifteen chords too, as at 7 to 14. Tried in a scratch build, on hand-built regular
polygons at the 40 placements, first vertex once:

| Rule tried | 15 sides | 16 sides and more |
|---|---|---|
| The first vertex twice, in the closed-stroke rule | polyline | still a `CIRCLE`, by the test's search: 16 sides of 40 steps at 39 of 40 and of 60 at 40, 20 sides from 15 steps at 40. A cut circle with the first vertex once is arcs (20 chords at 5 steps: 37 of 40) |
| The chord's length, in the closed-stroke rule only | polyline | still a `CIRCLE` by the search |
| The chord's length, there and of the search's whole turn | polyline | no circle, and pieces: an arc of 16 sides of 8 to 30 steps at 1 to 14 placements of 40, a spline of chords of 24 sides at 60 steps at 5 and of 48 at 18 |
| The same, and the polygon keeps its chords (adopted) | polyline | polyline |

The first row is the weaker rule twice over. It rests on one driver's habit, and it does
not do what it was for: with the mark it reads every polygon as before, and without it
the search (which asks a run that goes all the way round the same stepped cut) reads the
polygon of sixteen sides or more anyway, since such a run needs only a step within 24
degrees. It would also have cost every circle of fifteen chords or more from a writer
that writes the first vertex once.

**The change.** A whole turn of chords on a coarse grid whose chord (2 r sin(pi/n), on the
circle fitted to it) is over `gridMaximumChord` grid steps is a polygon:

- in the closed-stroke rule, asked last, of a stroke that would otherwise be a circle and
  does not have the marks of a turn the driver cut (those are in the band already);
- of a run of the test's search that goes all the way round, which the plan then gives
  up;
- of a whole circle that the tolerances made of chords on a coarse grid, which is given
  up too;
- and the stretch of the turn is marked (the whole of a closed stroke; of a stroke that
  reaches the turn by a lead, the turn and not the lead), so that its chords stay as they
  are: no run of its sides is an arc of the search, a short run or a spline of chords,
  and an arc the tolerances took of the sides of a closed stroke is released.

No option is new. `gridMaximumChord` is the number, as for the two rules that asked it
already; `.infinity` there reads such a turn as a circle again.

Hand-built regular polygons of 15, 16, 20, 24 and 32 sides, 40 placements, the first
vertex once and twice alike, circumradius 4 to 60 steps of the grid:

| Grid | Sides over 3 steps | Before | After | Sides of 3 steps or under, before and after |
|---|---|---|---|---|
| 0.0847 mm | 1,400 strokes | 1,400 `CIRCLE` | 1,400 `POLYLINE` | 1,153 `CIRCLE`, 6 arcs, 41 `POLYLINE` of 1,200 |
| 0.0423 mm | 2,320 strokes | 2,320 `CIRCLE` (2 by the tolerances) | 2,320 `POLYLINE` | 280 `CIRCLE` of 280 |

Two of the 2,320 are twenty sides of 20 steps centred on a point of the grid, where every
rounded corner is within the tolerance of chords (0.003 mm) of one circle, and the
tolerances read the whole as a circle before any rule of the test is asked. Rounding to a
coarse grid moves a vertex by up to half a step, so that happens only where the grid
holds the corners; such a circle in chords over the bound is the same polygon, and is
given up as the others are.

The same polygons drawn on from a straight lead of 30 steps, so that the stroke does not
close and only the search can find the turn (20, 24, 32, 48 and 64 sides at 20, 40 and 60
steps of circumradius, sides of over 3 steps, the stroke ending at the turn or going back
along the lead; 1,040 strokes):

| | Turn a `CIRCLE` | A spline of chords of its sides | An arc of some sides | Chords only |
|---|---|---|---|---|
| 0.17.1 | 1,018 | 0 | 20 | 2 |
| The search's refusal alone | 0 | 42 | 20 | 978 |
| With the turn's stretch marked (as committed) | 0 | 0 | 20 | 1,020 |

The middle row is why the mark is put on the search's turn too: refused and left
unclaimed, 24 sides of 60 steps were a spline at 5 placements of 40 and 48 sides at 16.
The 20 arcs are the same strokes in all three rows (48 and 64 sides at 40 and 60 steps):
the tolerances take an arc of a few sides first, the search then does not see the turn
whole, and nothing here asks the arc again.

**What the rule does not reach.**

- A stroke that does not close and of which the tolerances took an arc of a few sides:
  the 20 of 1,040 above, as before the rule.
- A closed stroke one arc of which is also drawn in another subpath (the arc was joined
  across strokes): it is left as it was read and not marked. Not built.
- The finer grids. The rule is of the grids of 0.04 to 0.09 mm, and the tolerances read a
  regular polygon of sixteen sides or more written with unrounded coordinates as a
  `CIRCLE` at any size (sixteen to thirty-two sides at 2 to 60 pt, 40 of 40; fifteen and
  fewer are polylines). That is the tolerances' step of 24 degrees, filed as issue 130.

**The cost.** A true circle that a writer cut into equal chords of more than three grid
steps has the vertices of its polygon and is now read as one: there is nothing in the
stroke to tell them. One in chords of three steps or fewer is a `CIRCLE` as before,
whether its first vertex is written once or twice: hand-built, cut in steps of two grid
steps of arc at radii of 5 to 20 steps (15 to 63 chords), 40 of 40 each way. No such stroke in longer chords
is on the paired sheets.

**The pairs.** The table of `arc-pairs --detail` is the same bytes before and after, by
default and with `--min-lines 8`: 261,653 fits, 56,207 of them circles, 249,579 matched,
7,844 circles on a point of the reference, 4,230 unmatched, 117,623 of the reference
with no fit (measured on `main`, with the pairing as it was: since "A fit along its
reference arc" and "Two fits on one reference", below, the same fits have 249,849
matched, 3,960 unmatched and 116,821 of the reference with no fit). `digest` is the same, and so are the tables of `typed` on the synthetic
pairs. No circle is lost. For the 510 strokes the closed-stroke rule reads that follows
from their chords, the longest of which is 2.24 steps; for a whole turn the search finds
and for a circle of the tolerances no such census was made, and what covers them is the
tables being the same bytes.

**Not verified.** No sheet with a polygon of fifteen sides or more through such a driver
was found, so the refusal is shown on hand-built strokes only. A driver that cuts circles
into chords of over three grid steps would lose its circles to this rule; none is in the
corpus (the tolerances were measured on the same band). Polygons whose sides are not
equal were not built. On the finer grids (0.021 mm and under) the closed-stroke rules do
not run and nothing changes; there a hand-built regular polygon with rounded corners is a
polyline at most placements, with arcs and splines of chords at some (0.021 mm: 2,398
polylines, 142 splines, 52 arcs, 8 circles of 2,600), which was measured on `main` and
is filed as issue 131.

### A circle cut in unequal steps, and the stepped cut (2026-12-26)

Issue 105: since 0.14.0 a whole turn of chords on a coarse grid is asked whether its
vertices are those of a circle stepped round by one angle (the stepped cut), and a true
circle that was cut in steps that are not equal is refused. This part measures the loss,
looks for it on the paired sheets, and tries the question without the one angle. The
read is not changed.

**What was built.** The probe the issue's figures came from was not kept, so these are
not the same strokes. A true circle, cut into n chords whose steps are the mean times
1 + s u, with u drawn evenly from -1 to 1 by a seeded generator and the steps then
scaled to close; each vertex rounded to the grid; a vertex that rounds onto the one
before it written once; the first vertex written once (a copy with it written twice was
read too, and the counts are the same). The set of 480: radii of 7, 8 and 9 grid steps,
22, 24, 26 and 28 chords, spreads s of 0.2, 0.267, 0.333 and 0.4, ten placements each, on
the grid of 0.0847 mm.

| | `CIRCLE` of 480 | by spread 0.2, 0.267, 0.333, 0.4 (of 120) |
|---|---|---|
| 0.13.0 | 362 | 112, 92, 91, 67 |
| `main` (0.17.1) | 14 | 9, 3, 2, 0 |

The issue has 242 and 4 for its own 480. `main` leaves 220 of these as arcs and 246 as
polylines. By spread, over radii of 5 to 9 steps (16 to 28 chords, 160 strokes each):

| Spread of the steps | 0 | 0.05 | 0.1 | 0.2 | 0.267 | 0.333 | 0.4 |
|---|---|---|---|---|---|---|---|
| 0.13.0 | 159 | 160 | 159 | 144 | 127 | 107 | 76 |
| `main` | 160 | 139 | 76 | 16 | 7 | 8 | 0 |

From a radius of ten grid steps (12, 16 and 30 were built) every one is a `CIRCLE` on
both, at every spread, 60 of 60: the tolerances read those before the cut is asked. The
grid of 0.0423 mm gives the same counts at the same sizes in its own steps. On
Distiller's grid of 0.021 mm all are polylines on both versions at every spread, the
equal cut included: the closed-stroke rules are for the coarse grids.

**What the unequal cut does to the question.** The stepped cut asks that vertex k be
within half a grid step, in x and in y, of the place at the first angle plus k steps.
The driver's chord is two grid steps of arc, so a vertex that is a quarter of a step of
angle early or late is already half a grid step along the circle from its place, and the
errors of unequal steps add up round the turn. A spread of 0.05 loses 13 in 100 and one
of 0.1 half. The question is of the cut, and it cannot tell a circle that was cut
otherwise from a shape that is not a circle: both have vertices off the places.

**Whether a real writer does it.** On the 326 pairs, no. Of the closed strokes of chords
on a coarse grid of seven chords or more, the reference has a `CIRCLE` within 0.1 mm at
503, and `main` reads all 503 as a `CIRCLE`. The reference's circles that stay chords are
of 3 to 6 chords (166, the 112 of "Closed strokes of 7 to 14 chords" among them), where
there is no cut to ask.

Nine strokes are the nearest thing: 25 chords, the first vertex once, on five sheets
(`oh60.pdf`; `wm80000r.pdf` and `wm80000s.pdf` 2 each; `wm89000.pdf`; `ws1.pdf` 3), on
the grid of 0.0423 mm, where the reference has one `ARC` of 359.8 to 360 degrees. Their
steps round the centre are, on `wm80000r.pdf`, 7, 5, 7, 30, 7, 5, 37, 5, 7, 31 degrees
and so on, the same in each quarter, and their chords 1 to 7.07 grid steps. They are not
a circle cut in steps: they are a circle of 7 or 11 grid steps drawn from one point of
the grid to the next, with each straight run written as one chord (on the larger, six
steps along an axis and five on a diagonal). A circle does pass through the rounding square of every vertex
(inside by 0.29 to 0.31 of a step), and the stepped cut misses by 1.0 to 2.0 steps. But
0.14.0 did not lose them: 0.13.0 has no fit on any of the nine either. Their largest step
is 32 to 37 degrees, over the 24 the search allows a chord, and with the stepped cut
replaced by the weaker question (below) only the one of 7 steps becomes a circle. What
else refuses the eight of 11 steps was not followed up. The nine are filed as issue 129.

So the loss of issue 105 is of hand-built strokes, with no sheet behind it: the one
driver whose closed strokes these are steps evenly, and the one family of strokes that
does not is of another kind and was never read.

**The question without one angle.** Tried in a scratch build in place of the stepped cut,
for the closed stroke and for the search's whole turn alike: is there a circle that
passes through the rounding square of every vertex (searched from the fitted circle; a
search that fails says nothing, so the counts are a lower bound), then also that the
vertices go round in one sense, then also that every step is within 3 times, twice or
1.5 times of the mean. The negatives are those of issues 89 and 94 on the grid of 0.0847
mm, 40 placements each: 11 ovals of 5 to 12 steps whose axes differ by 5 to 15 in 100,
7 squares and 5 hexagons with rounded corners, 2 triangles.

| Read as a `CIRCLE` | Stepped cut (`main`) | Any circle through the squares | and in one sense | steps within 3 times | within twice | within 1.5 times |
|---|---|---|---|---|---|---|
| True circles in unequal steps, of 480 | 14 | 480 | 469 | 469 | 467 | 458 |
| Ovals, of 440 | 59 | 295 | 236 | 236 | 235 | 218 |
| Rounded squares, of 280 | 0 | 106 | 80 | 78 | 43 | 10 |
| Rounded hexagons, of 200 | 95 | 180 | 169 | 169 | 144 | 106 |
| Rounded triangles, of 80 | 0 | 14 | 8 | 8 | 5 | 0 |
| True circles in equal steps, of 280 | 280 | 280 | 280 | 280 | 280 | 280 |
| The 326 pairs, rows of `arc-pairs` changed | 0 | 2 new | not run | not run | not run | not run |

The two new rows on the pairs are one of the nine strokes above (`oh60.pdf`, the one of 7
grid steps, matched with its `ARC`; the eight of 11 steps stay chords) and one stroke of 15
chords on `2120.pdf` that the reference has as an ellipse, read as a `CIRCLE` with no
reference: one gained and one wrong.

(39 of the ovals and 68 of the hexagons in the first column, the largest of each, are
read by the tolerances, which no form of the question touches. Regular polygons
pass every form, as they pass the stepped cut: that is the part above.)

The question without the angle takes the unequal circles back and the ovals with them:
five times as many ovals as now, and the rounded squares and hexagons of issue 89 that
the stepped cut was written to refuse. Bounding the steps does not help with the ovals,
whose steps are as even as a circle's. An oval of 8 by 7.6 steps and a circle of 7.8
round to vertices that one circle passes within the rounding of, so once the places are
not asked there is nothing left in the vertices to tell them.

**Outcome.** Nothing is changed. The stepped cut stays as it is and stays on: what it
costs is a circle of under ten grid steps cut unevenly, which no sheet of the corpus
has, and what it keeps out was found on hand-built strokes of shapes a drawing does have
(slots, rounded squares, hexagons with rounded corners). A caller with such a writer has
`chainCircles = false` and the tolerances, which read these from ten steps. The limit is
stated with the option.

**Not verified.** All 541 closed strokes of seven chords or more on a coarse grid are
from one driver (Acrobat PDFWriter, 540 of them one version of it) and one application,
and "no real writer cuts unevenly" is of that one. Steps
that differ by a rule and not by chance (a writer that cuts by chord error, or flattens
a Bezier curve, gives longer steps where the curve is flatter, and on a true circle
equal ones) were not built. The search for a circle through the squares is local and can
miss one.

### A fit along its reference arc, seen from the arc's centre (2026-12-26)

Issue 126: the pairing asked of a fit and a reference arc only that their angles met, each
arc's about its own centre. A short fit's centre is loose, so its own angles could meet
those of an arc it lies past the end of, and miss those of the arc it is on. The question is
now asked from the reference's centre. **This changes who is matched, and so the headline
counts**: every count of matched and unmatched fits, of references with no fit and of end
errors in the parts above was measured with the old rule, and the latest table of each kind
is marked where it stands. The reader's output is the same before and after.

**The 349 read.** All 349 matched fits under half along their reference (the part above)
were classed by a script from a dump of each with every reference in reach whose circle it
is on (centre, radius, angles, the fit's distance off the circle, its angles from that
centre, the end error, the other fits on that reference). 110 were read by coordinates: 80
spread over 78 sheets and the three writers that have any (Acrobat Distiller 316 of the
349, Acrobat PDFWriter 17, MicroArts 16), and the rest by class.

| What the coordinates show | Fits |
|---|---|
| None of the fit along its reference | 170 |
| ... another reference has half of it or more along it (a wrong match with a better one under it; the better one has no fit at 56 of the 67 first classed) | 67 |
| ... another reference has under half of it | 16 |
| ... no other reference, and the fit is its reference's own arc with the reference placed off (the two correspond by their own angles, 0.64 to 0.94) | 39 |
| ... no other reference, and the fit is past the end of an arc or on another arc's circle (a wrong match with nothing better) | 28 |
| ... no other reference in reach by the old rule, and a small arc of the reference beside the fit is nearer (wrong, a better one that own angles kept out) | 16 |
| ... others: two end pieces 0.007 and 0.016 mm past the end of their arc, two pieces of an arc placed off | 4 |
| Part of the fit along its reference | 179 |
| ... another reference with no fit has more of it | 40 |
| ... another reference that has a fit has more of it | 38 |
| ... another reference has part of it too | 26 |
| ... no other reference | 75 |

Three kinds are right matches that `along` under a half does not tell from the wrong ones:

- **A reference placed off.** `along` is taken from the reference's centre, which is exact
  in the reference and on the paper only as good as the placement of the sheet. A fit of
  0.05 to 0.2 mm radius against a reference 0.15 mm off (`dmh17.pdf`) or 0.2 to 0.28 mm off
  (`dt71.pdf`, part of `ec33.pdf`) is seen from the placed centre somewhere else on the
  circle, or across it: none of it is along, and its own angles, which do not have the
  placement in them, are the reference's. Of the 39, 16 have their ends within 0.2 mm of
  the reference's and 23 within 0.20 to 0.29 mm.
- **The end piece of a small arc.** Distiller draws a reference half circle of 0.044 mm on
  `en12.pdf` as three curves that span 237 degrees; the reader fits the first two as one
  arc and the third alone, 39.5 degrees at 0.070 mm and 0.048 mm long, which overhangs the
  end of the reference arc by 0.03 mm and has under half of itself inside it.
- **A fit that covers a shorter arc.** 14 circles of 106 chords of Acrobat PDFWriter (the
  `mn`, `oh`, `oyn` and `sn` sheets) are read as an arc of 356.5 degrees over two
  reference halves of 173.4 degrees with gaps between them: 0.49 of the fit is along
  either.

**The rule** (`PDF.lies(_:along:onCircle:)`, `ArcAlong.swift`). A fit whose every point is
within 0.2 mm of the circle of a reference arc may be paired with the arc where it lies
along it, in any of three cases, the first two asked of the angles the fit's points are at
from the arc's centre (the span the `along` column has):

1. Half of the shorter of the two is in both: half of the fit is inside the arc's angles,
   or the fit covers half of the arc.
2. No more than 0.05 mm of the fit's length is outside the arc, and the fit is no more
   than 0.05 mm from the arc along its circle: the end piece, over the end or wholly past
   it. The 0.05 mm is the end error of nine in ten arcs on their own reference arc.
3. The fit as seen from the arc's centre is no more than 0.2 mm (the tolerance of the
   circle) from the arc along its circle, and half of the shorter of the two is in both by
   the fit's own angles: the reference placed off.

"Any of the fit inside" was measured first and set aside: it gains 202 fits, some 115 of
them slivers, long fits among them that touch an arc at one end (`c3000x.pdf`, `hk60000.pdf`,
`yo6000.pdf`). A share alone (case 1)
loses the end pieces (105 lost against 107 gained). Case 3 without its 0.2 mm lets a piece
through that has the angles of an arc elsewhere on the circle (1,461 such pairs on the
326 sheets, 12 of them chosen by the old rule, all wrong), and asked as "the angles
correspond" it loses the pieces of an arc placed off. Case 2 asked only of a fit with some
of itself inside the arc (46 lost, 186 gained, 97 changed) leaves out the end piece that
lies wholly past the end of its arc, by 0.001 to 0.03 mm: 16 such pieces lost a wrong
reference and got none, and some 60 of the 186 gained were on a neighbour of their arc,
0.2 mm away, with end errors of 0.18 to 0.27 mm, their own arc not being asked. With 0.1 mm
for 0.05 the same fits gain and lose, and two more of those that change get worse. A piece
longer than 0.05 mm that lies wholly past an end is not taken: with 0.1 mm there, 9 fits
of 0.07 to 0.09 mm move, each to a larger end error, and 2 gain a reference. A fitted circle is
asked the first two cases of a reference arc, which it was not asked at all: a dot on the circle of
an arc is seen from the arc's centre as the little it covers. It is not asked the third. As
first written the third was asked of it too, and a circle has every angle about its own
centre, so the case held for any circle within 0.2 mm of the end of an arc (found in
review and shown on a hand-built circle of 0.05 mm on the circle of an arc of 0.4 mm, 0.12
mm past its end, which was matched with none of itself along). On the pairs one fit
differs: a circle of 0.051 mm on `ec33.pdf`, 0.036 mm past the end of a quarter arc of
0.313 mm and 0.116 mm off its circle, which was matched and now has no reference, there
being no other in reach. Every figure below is with the case as it is now. A reference circle has every
angle. Arcs laid end to end are still joined by the fit's own angles (`ArcChains`), and the
length that ranks two references is still measured by them: neither was changed. The cost
is one walk of the fit (a point for each 5 degrees, 72 at most) for each reference whose
circle the fit is on within the reach, and a fit on the pairs is left with 1.06 references to choose among.

**Before and after** (326 pairs, `arc-pairs --detail --table`, no layer left out, the same
placements; before is `origin/main` at `0d63203`, 0.17.1):

| | Before | After |
|---|---|---|
| Fits | 261,653 | 261,653 |
| Matched | 249,579 | 249,849 |
| Circles on a reference point | 7,844 | 7,844 |
| Unmatched fits | 4,230 | 3,960 |
| Reference circles and arcs with no fit, of 364,776 | 117,623 | 117,302 |
| Arc on an arc | 181,739 | 182,010 |
| Arc on a circle | 19,693 | 19,693 |
| Circle matched | 48,147 | 48,146 |
| End error (mm): median, mean | 0.0257, 0.0476 | 0.0258, 0.0475 |
| ... 90th and 99th hundredth | 0.0506, 0.4558 | 0.0508, 0.4463 |
| ... over 0.05, 0.1, 0.5, 1, 5 mm | 18,595, 6,920, 1,694, 836, 148 | 18,821, 6,873, 1,653, 835, 148 |
| Sharing a stretch of their reference | 1,145 | 1,165 |
| Under half along their reference | 349 | 510 |
| A radius over twice or under half the reference's | 1,014 | 1,032 |
| Any flag | 2,404 | 2,630 |

The median radius and centre errors are 0.0131 and 0.0198 mm (0.0130 and 0.0198). No
column of the table that describes a fit differs in any of the 261,653 rows. 29 fits
lose their reference, 299 gain one and 113 change it; the other 261,212 have the reference
they had. By writer: Acrobat Distiller 13 lost, 297 gained, 113 changed; MicroArts 15
lost; Acrobat PDFWriter 1 lost, 2 gained. With `--dashes merged` the 2,185 circles and arcs from dashes are
scored as they were (2,147 matched, 1,999 in shape and ends, 38 unmatched, the same
errors), and the references with no fit and none from dashes go from 115,536 to 115,215.

**The 29 that lose their reference** were all read. 24 have none of themselves along the
arc they had and an end error of 0.23 to 2.2 mm: 14 on `c3000x.pdf` are arcs of a mark whose
reference draws the mirror image of what the PDF draws (the DXF has arcs from 90 to 155.6
and from 206 to 270 degrees where the PDF has them from 32 to 96 and from 262 to 339, of
the same radii and sweeps; issue 133), so the two touched at an end and were charged 0.28 to 0.70 mm;
the rest are single fits past the end of an arc (`ec31.pdf`, `ec32.pdf` and `ec40.pdf` two
each, `ec34.pdf` two, `en09.pdf`, `dd20-1.pdf`). 4 have under a third of themselves along
and an end error of 0.33 to 0.62 mm (`ec33.pdf`, two of `ec34.pdf`, `c5000x.pdf`). One is
the circle of `ec33.pdf` above. None has another reference in reach.

**The 299 that gain one.** 297 are end pieces of one curve (39.5 degrees at 0.070 mm, 0.048
mm long, or the like) on `en12.pdf` (48), `es03.pdf` (46), `es04.pdf` (46), `el12.pdf` (40)
and 36 other sheets, each on the small arc it is the end of; their own angles did not meet
the reference's, since their own centre is on the other side of them. 294 of them have an
end error of 0.05 to 0.12 mm, which is what a piece leaves of its arc. Three are on the
longer of two arcs that have them (`en31.pdf` twice, 0.31 and 0.32 mm where an arc of 14
degrees beside it is 0.10; `en47.pdf`, 0.43 for 0.09): the nearer circle again. Two on
`dd20-1.pdf` are fits of 0.056 mm radius on arcs of 0.167 and 0.358 mm, 0.14 and 0.16 mm
off the circle: doubtful, and a matter of the small fit (issue 121) and not of the angles.
The 20 more that share a stretch are 2 of the gained, 8 of those that change (the next
paragraph) and the 10 fits that were on those references already.

**The 113 that change.** 105 have a smaller end error and 8 a larger; the median of the
113 goes from 0.290 to 0.057 mm and those over 0.5 mm from 31 to 1. For 61 the new
reference is one their own angles kept out. Seven of the 105 were read (`ec29.pdf`,
`el04.pdf`, `el16.pdf` twice, `en29.pdf`, `ec02.pdf`: an end piece or a short arc that goes
from an arc 0.2 to 0.9 mm off to its own, 0.05 to 0.07 mm). The 8 were read:

- Four on `en01.pdf` and one on `en43.pdf`, 57.5 degrees fitted at 0.173 mm: each was on a
  reference arc of 0.154 mm that is another arc, 0.2 mm away (end error 0.16 to 0.23 mm),
  and is now on a half circle of 0.094 mm that came in by the new rule (0.24 to 0.29). Its
  own reference is a third, 29 degrees at 0.375 mm, with its ends 0.035 mm from the fit's:
  it has as much of the fit as the others, and loses to the nearer circle. Wrong before and
  after, by the limit of issue 122.
- `en30.pdf`, 75.9 degrees fitted at 0.100 mm, had its own arc (31.5 degrees at 0.277 mm,
  end error 0.021) and now has a half circle of 0.075 mm (0.282) that its own angles kept
  out: the half circle's centre and radius are 0.348 mm from the fit's together and its
  own arc's 0.352. This one was right and is wrong, again by the nearer circle.
- `ec29.pdf` (0.51 to 0.83 mm) and `en59.pdf` (0.35 to 0.37) are on long arcs that are not
  theirs before and after.

**What is under half along now** (510, for 349): the flag no longer says "past the end
of its reference" alone. 64 cover half of a shorter arc; 352 are end pieces, 162 over the
end of their arc and 190 wholly past it by under 0.05 mm (which have none of themselves
along it); and 94 are along by their own angles (case 3). Of the 94, 75 have an end error
within 0.3 mm, and 19 over it (`ec29.pdf` 15, and one each on `dmh17.pdf`, `el17.pdf`,
`en10.pdf` and `es15.pdf`): those are short fits just past the end of a long arc, within
0.08 mm of it, whose own angles lie inside the arc's. They are wrong matches the rule
keeps, and no reference is better for them (issue 136).

The rule was taken as the default. Of what is lost, all 29 are wrong matches on reading.
Of what changes, one right match is lost (`en30.pdf`) against 105 that come nearer, and of
what is gained 5 of 299 are doubtful. The choice among several references is as weak for a
short fit as it was (issue 122), and each of the nine wrong or doubtful changes is that
choice and not the question of this part.

`ArcAlongTests`: `pastTheEnd` (a fit of 0.14 mm whose own angles meet an arc it lies 0.06
mm past the end of has no reference, and has the arc that runs on under it),
`aShare` (5 and 49 of 100 degrees inside are not along, 51 are, and a fit over 20 of an
arc's 30 is; between an arc that has 5 and one that has 60, in both orders), `overTheEnd`
(a piece of 0.048 mm with 0.035 mm past the end of its arc, and one 0.013 mm wholly past
it, are along; 0.052 mm past is not, and nor is the same ten times the size), `theArcItIsOn` (two arcs of one circle, the fit on the one its own angles
miss, in both orders), `placedOff` (an arc of 0.15 mm with its reference 0.17 mm off, and
the same angles elsewhere on the circle), `circleBesideAnArc` (a fitted circle of 0.05 mm
on the circle of two arcs that do not meet has the one it is on, in both orders, and none
where only the other is there; nor has one 0.12 mm past the end of the only arc, which
the third case let through while it was asked of a circle), `oneReference` (`PDF.lies` against the comparison) and
`gaps`. Each but `gaps` fails with the old question put back. `ArcMatchQualityTests.along`
and `ArcComparisonTests.notMatched` held the old rule in one case each (a fit with a
fifth of itself along, matched; an arc that has 20 of the fit's 90 degrees, matched) and
now hold the new one.

**Reads that must not change.** They were run with this part and the next in, and are at
the end of the next.

Not verified. Of the 349, 110 were read and the rest classed by script; of the 299 that
gain a reference some 40 were read and the rest taken by their end error, and of the 105
that change to a smaller end error seven. Arcs
laid end to end and the ranking of two references still go by the fit's own angles; a
fitted circle over two arcs that meet end to end has both by its own angles whatever it
covers of them (issue 134). The widths of the reach other than 0.5 mm were not run with the rule. No
sheet outside the 326 pairs has a reference.

### Two fits on one reference, and a reference beside it with none (2026-12-26)

Issue 127: each fit is given one reference and nothing asks whether another fit has it
already, so two different fits are paired with one reference arc while an arc beside it,
which is one of theirs, has none. **This changes who is matched with what, and so the
counts of references with no fit, of end errors and of the shapes**: it is measured
against the part above, with that part's rule in. The number of matched fits does not
change, since no fit gains or loses a reference by it. The reader's output is the same.

**What shares, after the part above** (326 pairs). 2,289 pairs of matched fits lie along
the same stretch of one reference. 1,729 are one stroke drawn twice (the same circle and
ends within 0.001 mm), which the reference draws as often in all but 29 groups. 560 are
two different fits, 1,107 fits in all: on `au13.pdf` 133 pairs, `es04.pdf` 32, `es03.pdf`
29, `el19.pdf` 22, `en01.pdf` 20, `es09.pdf` 15, `dmh17.pdf` 14, `el17.pdf` 14. A fit of
such a pair may have another reference where the reference has a circle or an arc within
the reach whose circle the fit is on and that it lies along, as the pairing asks.

**The step** (`ArcParting`). After every fit has its reference, each fit that shares a
stretch with a different fit is offered its other references that are free and on which
it is no more than 0.05 mm worse (`PDF.partingTolerance`, the end error of nine in ten
arcs on their own reference arc): worse by the end error where the fit has one on both
references, and by how far the fit is off the circle where it has none on one of them. A
reference is free where no fit has it, nor a copy of it where the reference draws a
circle or arc twice. The offers of the whole sheet are then taken in order, the least
worse first; of two as good, the one whose fit comes first by its centre, radius and
angles as numbers, and then whose reference does. An offer is taken where its fit has not
moved, still shares its stretch with a fit that has not moved, and its reference is still
free. So a fit moves once, no fit loses its reference, and the result does not depend on
the order of the fits, nor on that of the reference's file but between two references
with the same numbers. Fits that are one stroke drawn twice are not parted from one
another: they are offered a reference together, one that each of them may have, by the
worst of them, and move together or stay, so where nothing is free for them both stay on
the one reference. A reference that a fit leaves keeps the other fit. Where the moved fit
had two arcs laid end to end and the other fit one of them, the second arc is left
without a fit, is counted among the references with no fit, and is given to no later
move: that would be a chain of moves whose end hangs on their order, and the step moves a
fit once, to a reference the first pairing left free.

In 512 of the 560 pairs one of the two fits may have a reference that is free. How much
worse the least worse of them is:

| Worse by (mm) | Pairs | By the end error | By the distance off the circle |
|---|---|---|---|
| under -0.5 (better) | 59 | 59 | 0 |
| -0.5 to -0.2 | 69 | 69 | 0 |
| -0.2 to -0.1 | 111 | 78 | 33 |
| -0.1 to -0.05 | 62 | 31 | 31 |
| -0.05 to 0 | 116 | 110 | 6 |
| 0 to 0.02 | 60 | 50 | 10 |
| 0.02 to 0.05 | 20 | 12 | 8 |
| 0.05 to 0.1 (not taken) | 9 | 8 | 1 |
| 0.1 to 0.2 (not taken) | 6 | 0 | 6 |

479 fits move, on 87 sheets (Acrobat Distiller 447, Acrobat PDFWriter 32): 417 are an arc
that shared with an arc, 60 an arc that shared with a circle and 2 a circle that shared
with a circle. 411 of the moves make the fit no worse: nearly all
are a fit that the nearer circle gave to a neighbour's reference (the rule of issue 110
for references as long, and the limit of issue 122).

**Before and after** (326 pairs, no layer left out, the same placements; before is the
part above):

| | Before | After |
|---|---|---|
| Fits, matched, on a reference point, unmatched | 261,653, 249,849, 7,844, 3,960 | the same |
| Reference circles and arcs with no fit, of 364,776 | 117,302 | 116,821 |
| Arc on an arc | 182,010 | 182,078 |
| Arc on a circle | 19,693 | 19,625 |
| Circle matched | 48,146 | 48,146 |
| End error (mm): median, mean | 0.0258, 0.0475 | 0.0258, 0.0463 |
| ... 90th and 99th hundredth | 0.0508, 0.4463 | 0.0505, 0.4034 |
| ... over 0.05, 0.1, 0.5, 1, 5 mm | 18,821, 6,873, 1,653, 835, 148 | 18,599, 6,681, 1,587, 792, 136 |
| Sharing a stretch of their reference | 1,165 | 216 |
| Under half along their reference | 510 | 501 |
| A radius over twice or under half the reference's | 1,032 | 1,045 |
| Any flag | 2,630 | 1,714 |

(The right-hand column moves with "A fit on the arc its two ends are at", below:
references with no fit 116,804, sharing 192, under half along 483, by the radius 1,062,
any flag 1,695; with "Arcs laid end to end, covered as seen from their centre":
116,802, sharing 184, any flag 1,687; and with "The scoring on sheets laid out in
device units": 116,796, sharing 172, any flag 1,675.)

Of the 479, 345 have a smaller end error, 50 a larger, 68 leave a circle for an arc and
have an end error where they had none, and 16 have none before or after. Of the 395 with
one both ways the median goes from 0.146 to 0.038 mm, and those over 0.5 mm from 66 to
none. No column of the table that describes a fit differs.

| | `au13.pdf` before | after | `dmh17.pdf` before | after |
|---|---|---|---|---|
| Fits sharing a stretch | 266 | 46 | 44 | 30 |
| Reference circles and arcs with no fit | 219 | 109 | 184 | 177 |
| Fits that change reference | | 110 | | 7 |
| ... to a smaller end error, a larger | | 71, 39 | | 4, 3 |
| End error (mm): median, 90th hundredth | 0.0747, 0.1031 | 0.0742, 0.1044 | 0.1537, 0.1861 | 0.1536, 0.1861 |
| ... over 0.1, 0.2 mm | 133, 2 | 149, 2 | 1,386, 76 | 1,386, 73 |

On `au13.pdf` the reference has quarter arcs of 0.16 mm every 0.160 mm up a column and
the PDF draws them 0.170 and 0.148 mm apart by turns, so every so often two fits land on
one arc and an arc beside them has none. Fits 85 and 87, at 153.834 and 153.982 up the
sheet, shared one arc (entity 583), and the arc before it (580) had no fit: fit 85 has it
now, with its ends 0.072 mm from the reference's where they were 0.096. The pair before
them, fits 81 and 83 on the arc 577, is left. The one free arc for either was the same
580, where fit 83 would be 0.043 mm worse and fit 85 is 0.025 better, and the six fits
from 153.347 to 154.152 have five reference arcs among them. 39 of the sheet's moves are
to a larger end error, by 0.05 mm at most, and 16 more of its end errors are over 0.1 mm:
each arc of the reference has its own fit where it can, and the end error says how far the
PDF's column is from the reference's there. On `dmh17.pdf` the same of arcs 0.25 mm apart
drawn 0.254 mm apart.

**The 50 with a larger end error** are 39 of `au13.pdf`, 4 of `en50.pdf`, 3 of
`dmh17.pdf`, 2 of `en62.pdf` and one each of `dd13t.pdf` and `es09.pdf`. The 11 outside
`au13.pdf` are moves the step made as first measured too, and eight of them were read then:
two of `dmh17.pdf` are a column as above; `en62.pdf` has two fits of
0.39 and 0.45 mm on two reference arcs of 0.375 mm whose centres are 0.015 mm apart, one
each now (0.020 to 0.041 mm); on `es09.pdf` the reference draws an arc of 90 degrees and
one of 91.3 on one circle and the PDF two, one each now (0.035 to 0.040); on `dd13t.pdf`
two arcs of chords 0.3 mm apart shared the inner of two reference arcs about one centre
and have one each (0.191 to 0.192). Two of `en50.pdf` were not resolved: an end piece of
0.048 mm leaves an arc of 72.6 degrees that it shares with a fit of the arc's first 51 (end
error 0.034 mm) for a half circle of 0.033 mm that starts where that arc ends (0.078), and
the coordinates do not say which of the two it is the end of. Of `au13.pdf` two were
read: fits 92 and 96, at 154.323 and 154.640 in the next column, each the lower of two
fits on one arc with the arc before it free, 0.009 and 0.004 mm worse there (0.093 to
0.102, 0.096 to 0.100).

**Without an end error** (84 moves by the distance off the circle, 16 of them from a
circle to a circle): ten were read, and each is a move the step still makes. On `dd16.pdf`, `dd11b.pdf` and the three `dd13`
sheets the PDF draws two rings about one centre (0.213 and 0.382 mm, or 0.128 and 0.297)
where the reference has circles of 0.313 and 0.500 (0.250 and 0.375): each ring is a tenth
of a millimetre inside a reference circle (issue 135), both were on the inner one, and the outer has
the outer now, 0.03 to 0.05 mm farther off than it was. On `tk900.pdf` two rings 0.042 mm
apart have a reference circle each. On `dd13s.pdf` an arc of chords that shared a
reference circle with the fit of the whole circle has an arc of 73.7 degrees with its own
angles on a circle 0.125 mm out.

**What still shares** (216 fits). 58 are 29 groups of one stroke drawn twice where the
reference has it once (20 of them on `es18.pdf`, below). 158 are in 79 pairs of different
fits:

| Why the pair is left | Pairs |
|---|---|
| Every other reference of either has a fit: two arcs | 27 |
| ... an arc and a circle | 12 |
| The one free reference went to a fit that is less worse on it | 16 |
| The move is over 0.05 mm worse | 15 |
| The other reference is a copy of one that has a fit | 6 |
| No other reference in reach of either | 3 |

The 27 and the 16 are mostly `au13.pdf` (11 and 12; `en01.pdf` 10 of the 27, `es09.pdf` 4
of the 16): the arc a fit would go to has a fit that would itself
have to move on, which a step that only takes a free reference does not do, or it is free
and two pairs want it. A whole
assignment along the column would do both, and was not tried. Eight of the 15 were read and are
moves that look right and are refused: six pairs of rings on the `dd13` sheets (0.551 and
0.636 mm on circles of 0.626 and 0.751, 0.105 mm worse) and two of `dmh17.pdf` (0.073).
0.11 mm would take 13 of the 15. It was left at 0.05, which is a figure the page has a
reason for, and the count of offers falls off across it (60, 20, 9, 6). The four pairs
of `es09.pdf` are each a ring and two arcs outside it, of 32.5 and 44.7 degrees: both
arcs were given the ring's circle by the nearer circle, and the reference has their two
arcs laid end to end. The shorter may have its own arc, and the longer only the two arcs
together, which is what the pairing offers a fit that covers them by its own angles
(issue 134). The two moves are as good by the measure, the distance off the circle (0.168
mm nearer each in the group that was read, alike to fifteen digits), and only one can be made, since they have an
arc in common: in two groups the shorter has its own arc (end error 0.026 and 0.031 mm)
and in two the longer has the two together (0.135 and 0.138), and the other arc of each
group stays on the ring's circle. The measure does not see that the first is the better
of the two. The six of the copies are next.

**Corrected after review.** The step as first measured took the pairs in the order of
the fits, called a reference free where its own entity had no fit, and looked at each
pair alone. A review found five faults in that, each shown on hand-built arcs first, and
the figures above are after all five were put right. Against the first measurement (489
moves, 196 sharing, 116,810 references with no fit), fit by fit: 449 moves are the same,
40 are no longer made and 30 are new; 70 fits have another reference, all of them in the
lists below, and no fit gains or loses one.

- **The order.** Two pairs that could each use one free reference gave it to the pair
  first among the fits, whatever it cost. Now the least worse has it, and a run with the
  fits in the opposite order writes the same table, row for row. On `au13.pdf` 30 fits
  that moved stay and 26 that stayed move: 110 moves for 114, 46 fits sharing for 38, and
  of the 56 fits with another reference 45 have a smaller end error and 11 a larger (their
  sum goes from 5.76 to 4.99 mm; the sheet's end errors over 0.1 mm from 173 to 149). On
  `es09.pdf` the four groups above: the two moves of each are as good, and the one that
  is made was the other one in each group before (8 fits; four end errors of 0.022 to
  0.130 mm then, of 0.026 to 0.138 now).
- **A copy of a taken reference.** A reference drawn twice counted as free where one
  copy had a fit. Six fitted circles were moved so: four on `ec11.pdf` (1.375 mm) and two
  on `en01.pdf` (0.338 mm), each one of two fits on a reference circle drawn as two half
  arcs, moved to a second copy of one of the halves, where it was a circle on a half arc
  with half of itself along and no flag. They stay with the other fit now and count as
  sharing (12 fits more), and the six copies have no fit.
- **A stroke drawn twice.** Its two copies could be parted from one another by a third
  fit. Two such strokes share with a different fit on the pairs (`en08.pdf`), and neither
  moves, then or now: no fit differs.
- **An arc left without a fit.** A fit that moved off two arcs laid end to end left the
  second counted as having a fit. No move on the pairs leaves an arc so: no count differs.
- **Two fits on the two copies of one reference** were not counted as sharing. No pair on
  the pairs is so.

The pairs of fits are counted and not kept, since strokes drawn over one another make the
square of their number in pairs: the most on one sheet is 186 (`tr-pc1.pdf`), and the
largest group of fits that are one stroke on one reference is 6 (`dt19.pdf`).

**Copies in the reference.** `PDF.copies(of:)` took two reference circles or arcs as one
within 0.0001 mm of the first of them in the file, so three in a row, each within that of
the next, were one, two or three by the order of the file. They are grouped through one
another now, as `ArcChains` groups an arc drawn twice. On the 326 pairs it changes nothing:
5,465 of the 364,776 reference circles and arcs have a copy either way, and no count
differs. The bound was measured and left. For each reference circle or arc, the nearest
other of its kind (centre, radius and, for arcs, both ends, the largest of the
differences):

| Nearest other (mm) | Reference circles and arcs | Where |
|---|---|---|
| 0 | 4,969 | |
| to 1e-11 | 420 | |
| 1e-11 to 3e-6 | 0 | |
| 3e-6 to 0.0001 | 60 | single precision: the `dd13`, `tm`, `wa` and `yo` sheets |
| 0.0001 to 0.001 | 32 | `dmh17.pdf` 16 at 0.0002, `ec02.pdf` and `ec08.pdf` 16 at 0.00075 |
| 0.001 to 0.0025 | 8 | `ec21.pdf`, `en22.pdf`, `tr217c.pdf` |
| 0.0025 to 0.004 | 24 | `es18.pdf` 22 at 0.003, `ec22.pdf` 2 |
| 0.004 to 0.01 | 8 | `ec12.pdf`, `el20.pdf`, `dt19.pdf` |
| 0.01 to 0.04 | 62 | `en45.pdf` 12 at 0.012, then twelve sheets |
| 0.04 to 0.1 | 2,203 | |
| 0.1 to 0.3 | 47,372 | |

There is one gap, between 1e-11 and 3e-6 mm, and the bound of 0.0001 mm is already above
it. Between 0.0001 mm and 0.04 mm, where the neighbours begin in number, there are 134
circles and arcs with no stretch of the scale empty for more than a factor of four, a few
sheets each: the 22 circles of `es18.pdf` 0.003 mm apart are one such group, and a bound
that took them would take the 16 of `dmh17.pdf` and the 16 of `ec02.pdf` and `ec08.pdf`
with them and stop short of `en45.pdf`'s 12 for no reason the figures give. So the bound
stays, and the 20 fits of `es18.pdf` that are a stroke drawn twice on two reference
circles 0.003 mm apart still count as sharing.

The step was taken as the default: of the 479 moves 411 are no worse, the 20 read of the
68 that are worse are right but for two not resolved, and no fit loses a reference by it.

`ArcPartingTests`: `parted` (an arc of 150 degrees and a quarter of it drawn again, the
reference with that arc and one of 80 degrees under it: the quarter has the long arc alone,
and the short one where the long one has a fit, in both orders of the fits and of the
file), `nothingElse` (both stay where the reference has the one arc, and where the other
has a fit of its own), `notWorse` (a move 0.17 mm worse is not made and one 0.042 mm worse
is), `drawnTwice` (the whole arc twice stays on the one arc and the other has no fit) and
`circles` (rings of 1.000 and 1.012 mm on reference circles of 1.000 and 1.030, in both
orders, and both on the one where the reference draws the same circle twice). `parted`,
`notWorse` and `circles` fail with the step off. Six more hold what the review found, in
every order of the fits and of the file, and each fails on the step as it was first
written: `leastWorseFirst` (two pairs of rings and one free circle between them,
0.006 mm worse for one fit and 0.010 for another), `copyOfATakenCircle` (the second copy
of a circle that has a fit is not free), `copiesTogether` (a quarter drawn twice under a
whole arc: both copies are given the free arc), `leftWithout` (a half turn on two quarter
arcs moves to a half turn of the reference and the second quarter is among the references
with no fit), `onTwoCopies` (two different fits on the two copies of an arc share) and
`alike` (two fits as much worse on one free circle: the same one has it in every order).
`ArcMatchQualityTests.copies` has three
circles in a row, each within the tolerance of the next, as one circle drawn three times
in four orders of the file, which fails with the first in the file standing for the rest.

**Reads that must not change** (this part and the one above in, against `origin/main` at
`0d63203`, 0.17.1, and against this branch with 0.18.0 merged in, whose table of
`arc-pairs` on the pairs is the first measurement's to the byte). `pdfprobe digest` over the 461 PDFs of the pairs folder is the same to the
byte. In the table of `arc-pairs` no column that describes a fit differs in any of the
261,653 rows. Two runs of `arc-misses` write the same bytes, misses and fits. Against main
its table of fits differs in `matched` alone, in the 328 rows of the part above (29 and
299), and it writes 116,821 rows of misses for 117,623: 836 references have a fit that had
none and 34 have none that had one, and the rows that stay differ in `shadowed` alone
(2,130 of them; 3,928 misses have a fit on them that is paired elsewhere, for 5,851).
`typed` on the synthetic pairs writes the same report and the same three tables to the
byte. With `--dashes merged` the 2,185 circles and arcs from dashes are scored as they
were with and without this part (2,147 matched, 1,999 in shape and ends, 38 unmatched, the
same errors), and the references with no fit and none from dashes go from 115,215 to
114,734.

Not verified. Of the 411 moves that are no worse, seven were read, and a smaller end error
is taken for a better pairing; of the 68 that are worse, 20. Of the 56 fits of `au13.pdf`
that the order of the offers gave another reference, the two columns above were read and
the rest taken by their end errors. The four moves of `en50.pdf` were not resolved.
The order of the reference's file was turned in the tests and not on the pairs. The reach other than 0.5 mm was not run. Why the PDF's rings on the `dd` sheets are a
tenth of a millimetre inside the reference's circles was not looked into (issue 135). It was
since: "Circles a driver laid out in whole device units" below.

### Circles a driver laid out in whole device units (2026-12-26)

Issue 135: on the `dd` sheets, rings are fitted about 0.1 mm inside the reference's
circles. Issue 118: a circle symbol of `es06.pdf` is read a fifth small. Both were traced
by coordinates, from the operators of the content stream to the reference's entities, and
then counted over the 326 pairs (reader of 0.18.0, no layer left out, reach 0.5 mm:
261,653 fits, 249,579 matched with the pairing of 0.18.0; where a figure is of the
pairing of 0.18.1 it says so). **Outcome: the radius and the centre of these fits are
those of the curves the PDF has. Acrobat PDFWriter 3.0J draws each whole circle smaller
than the reference has it, by half a device unit to one and a half; Distiller 5.0 by
nothing to one unit. Nothing is changed in the reader.** The outcome is of the radius
and the centre only. What was measured for it: on the whole turns of four curves of
PDFWriter's 82 sheets with a unit, the fitted radius is within 0.0013 mm of half the
box of the curves, and the largest residual of such a fit is 0.005 to 0.006 mm. Arcs
and fits from chords were not checked against a box. The same strokes are read as the
wrong entity: an `ARC` where the reference has a `CIRCLE` (issue 138), and an arc and a
spline for a circle of one unit (issue 139); both are at the end of this part. What
the scoring makes of these sheets is issue 140, and "The scoring on sheets laid out in
device units", below, has what was done about it.

**What the PDF holds.** The six sheets the issue names are written by Acrobat PDFWriter
3.0J, with no `cm` and no fill operator on the page: every path is stroked (`S`). On
each, every `m` and `l` operand is a whole number of one unit: 0.24 point (0.0847 mm,
300 to the inch) on `dd16`, `dd11b`, `dd13r`, `dd13s` and `dd13t`, and 0.12 point
(0.0423 mm, 600 to the inch) on `tk900`. A ring is one stroke of four curves for each of
its circles. On `dd16.pdf`, at (110.872, 152.443) mm on the paper:

```
0.24 w 1 J 1 j 0 0 0 RG          (in force; no cm)
315.84 432.24 m
315.84 432.9811 315.1411 433.68 314.28 433.68 c
313.4189 433.68 312.72 432.9811 312.72 432.12 c
312.72 431.2589 313.4189 430.56 314.28 430.56 c
315.1411 430.56 315.84 431.2589 315.84 432.12 c
S
```

The four curves lie in a box from 312.72 to 315.84 by 430.56 to 433.68 points: 13 units
square, a radius of 6.5 units, 0.5503 mm. `drawing()` has the four splines with those
control points, and `fittedDrawing()` one `ARC` of 0.5512 mm about (110.8723, 152.4431),
0.0050 mm from the curves at most. The second stroke is in a box of 7 units (0.2963 mm;
fitted 0.2972). The reference (a JWW) has two `CIRCLE`s there, about (110.876, 152.457),
of 0.6253 and 0.3752 mm on the paper, which is 7.39 and 4.43 units, on layer `0-6` in
colour 2, and nothing else within 0.9 mm. The reference's entities carry a layer and a
colour and no width.

| Sheet, place (mm) | Boxes of the strokes (units) | Fitted radii (mm) | Reference radii (mm) | The same in units |
|---|---|---|---|---|
| `dd16`, (110.872, 152.443) | 13, 7 | 0.5512, 0.2972 | 0.6253, 0.3752 | 7.39, 4.43 |
| `dd16`, (179.622, 51.690) | 11, 5 | 0.4665, 0.2126 | 0.5628, 0.3127 | 6.65, 3.69 |
| `dd16`, (97.664, 146.940) | 211, 205 | 8.9336, 8.6796 | 9.0050, 8.7548 | 106.36, 103.40 |
| `dd11b`, (101.051, 68.115) | 11, 3 | 0.4665, 0.1280 | 0.5315, 0.1876 | 6.28, 2.22 |
| `dd11b`, (222.548, 61.257) | 21, 15 | 0.8898, 0.6358 | 1.0005, 0.6878 | 11.82, 8.12 |
| `dd11b`, (237.872, 85.133) | 51, 43 | 2.1599, 1.8212 | 2.2511, 1.8759 | 26.59, 22.16 |
| `dd13r`, (147.533, 51.690) | 11, 5 | 0.4665, 0.2126 | 0.5630, 0.3128 | 6.65, 3.69 |
| `dd13r`, (98.342, 147.871) | 15, 7 | 0.6358, 0.2972 | 0.6881, 0.3753 | 8.13, 4.43 |
| `dd13s`, (94.955, 146.940) | 31, 15, 13 | 1.3132, 0.6358, 0.5512 | 1.3758, 0.7504, 0.6253 | 16.25, 8.86, 7.39 |
| `dd13s`, (100.120, 68.115) | 17, 9, 3 | 0.7205, 0.3818, 0.1280 | 0.8130, 0.4690, 0.1876 | 9.60, 5.54, 2.22 |
| `dd13t`, (98.342, 147.871) | 15, 7 | 0.6358, 0.2972 | 0.6881, 0.3754 | 8.13, 4.43 |
| `dd13t`, (57.448, 51.690) | 11, 5 | 0.4665, 0.2126 | 0.5630, 0.3128 | 6.65, 3.69 |
| `tk900`, (63.141, 83.122) | 21, 9 | 0.4449, 0.1909 | 0.5004, 0.2502 | 11.82, 5.91 |

At least three places were dumped on each sheet; `dd13r` at (70.656, 51.690) and
`tk900` at (97.558, 83.122) and (131.975, 83.122) repeat a row above. In every row the
box is `2k - 1` units, where `k` is the reference's radius in units with its fraction
dropped, so the radius drawn is `k - 1/2` units and is under the reference's by the
fraction and a half: 0.5 to 1.5 units, which is 0.042 to 0.127 mm at 300 to the inch.
The three pairs of radii in the issue are that rule (3.69 and 5.91 units drawn as 2.5 and
4.5; 2.95 and 4.43 as 1.5 and 3.5; 7.39 and 8.87 as 6.5 and 7.5). All the strokes of
exactly four curves on the six sheets (236, 291, 462, 405, 450 and 477) are in a square
box an odd number of units wide. That is what an application gives that hands a driver
the corners of a circle's box as whole device units, the radius cut to a whole number,
and a driver that leaves out the last row and column of the box. The cause is inferred
from the coordinates; the application was not run.

**The five readings the issue allows.**

- A filled ring, or the edge of a wide stroke: no. The pages have no fill operator, each
  reference circle has one stroke, and the shortfall does not follow the pen. On the 72
  sheets at 600 to the inch the whole turns stroked with a pen of 1, 2 and 4 units (758,
  13,985 and 2,227 of them) follow the one rule, all but two, and an edge would be under the
  reference by a constant half pen, where the shortfall here is spread over a whole unit
  by the fraction of the reference's radius.
- A biased fit: no. The fitted radius is 0.0004 to 0.0013 mm over half the box of the
  curves on all 18,394 such strokes of the 82 sheets below (the bent first curve, at the
  end of this part), and the fit's largest residual is 0.005 to 0.006 mm.
- The PDF differs from the reference: yes, as above. It is the layout in device units and
  not a rounding of control points: the ends of the curves are on the half unit exactly
  and the inner control points are written to four decimals.
- The placement: no. A scale would take a share of the radius, and the circles of 8.7
  and 8.9 mm are under by 0.075 and 0.071 mm, as the rings of 0.3 mm are. On the five
  `dd` sheets the whole circles of 2 mm and more (27) are under by 0.047 to 0.124 mm with
  their centres 0.022 to 0.082 mm off; the placement's residual on the geometry is 0.044
  to 0.076 mm (0.034 on `tk900`) and the reference's samples are 0.03 to 0.05 mm from
  the PDF at the median, 0.10 to 0.14 at the 99th percentile. The centres of all the
  whole turns are off by 0.05 to 0.06 mm at the median and 0.07 to 0.10 at the 90th
  percentile, which is the sheet's placement (issue 112
  has four sheets worse placed) and not the rings'.
- The wrong reference: for a few, and as a consequence. A circle drawn up to 1.5 units
  inside its own is sometimes nearer the next ring in. On `dd16` at (255.144, 95.547)
  the strokes of 0.3818 and 0.2126 mm are the reference's 0.5003 and 0.3127, and both
  are paired with 0.3127; at (269.791, 87.419) the stroke of 1.6518 mm is the
  reference's 1.7510 and is paired with 1.5634; on `dd13s` at (94.955, 146.940) the
  stroke of 0.6358 mm is the reference's 0.7504 and is paired with the 0.6253 it is
  0.010 mm from, so there the wrong ring is the one with the small error. Those three
  places were read. With the pairing of 0.18.0, 21 matched whole turns on PDFWriter's
  sheets have a reference the rule does not give, 19 on the sheets at 300 to the inch
  and 2 at 600. By the radii of the fit and of its reference, 16 are of the three
  kinds read: 5 as the first (4 on `dd16`, 1 on `dd11b`), 5 as the second (all on
  `dd16`) and 6 as the third (the one symbol at two places on each of `dd13r`, `dd13s`
  and `dd13t`). They are taken for wrong pairings by that likeness; 13 of the 16 were
  not read. The other 5 were not read and are not known to be wrong pairings: 3 strokes
  of 0.2972 mm paired with a reference of 0.2502 (one on each `dd13` sheet), and the 2
  at 600 to the inch, strokes of 0.0640 mm on `tm5000.pdf` paired with a reference of
  0.1501. With the pairing of 0.18.1, which parts two fits on one reference ("Two fits
  on one reference, and a reference beside it with none", merged while this was
  measured), 10 are left: the 6 of the third kind, one of each of the first two, and
  the 2 of `tm5000.pdf`.

**Issue 118 is the same kind, at a finer unit.** `es06.pdf` (Acrobat Distiller 5.0, no
`cm`, pen 0.18 point) has all its coordinates on 0.06 point (0.0212 mm, 1200 to the
inch). The circle at (59.423, 130.710) is four curves and a line of no length in a box
from 296.28 to 296.70 by 168.24 to 168.66 points: 7 units, a radius of 0.0741 mm, fitted
as a `CIRCLE` of 0.0748. The reference's `CIRCLE` is 0.0939 mm, 4.43 units: a box of
`2k - 1` again, with `k` here the whole number nearest the radius (the census below
has why it is the nearest for Distiller and not the fraction dropped). The shape of
six curves is two half circles in a box of 8 units (0.0847 mm;
fitted 0.0848), where the reference has two `ARC`s of 4.43 units on `es06.pdf` and of
3.54 units on `el06.pdf`: a half circle is drawn at the whole number of units nearest
its radius, 0.43 of a unit under on the one sheet and 0.46 over on the other, so the two
sizes are one shape in the PDF, as the issue found. (Of the 418 matched circles of six
curves on Distiller's 44 sheets with a unit, 405 are 4 units for 4.43 and one 4 for
3.54; the other 12 are 27 for 27.19, 15 for 14.76, 30 for 29.57 and 16 for 16.39, the
nearest each time.) Nothing else
in the file gives the size: there is no transform, and the pen is 3 units on both.
`radiusSigma` is no warning either. It is the error of the fit to the points the PDF has
(0.0002 to 0.003 mm on these strokes) and says nothing of how far the application moved
the circle before it was written.

**The census.** 26,793 of the 249,579 matched fits differ from their reference by more
than 0.05 mm in radius, on 282 of the 326 sheets, with the pairing of 0.18.0. (With
that of 0.18.1, which pairs 915 fits otherwise and changes no fit: 26,967 of 249,849,
of which 8,305 whole turns, 17,061 arcs of curves and 1,601 from chords. The tables
and the counts below are those of 0.18.0.) Every one is a stroke (none filled,
none filled and stroked: `drawing()` leaves fills out, so no fit comes from one).

| Kind | Fits | Sheets | Writers |
|---|---|---|---|
| A whole turn of curves (340 degrees or more) | 8,303 | 83 | Acrobat PDFWriter 8,301, Distiller 2 |
| An arc of curves under 340 degrees | 16,893 | 176 | Distiller 16,139, PDFWriter 481, PDF-XChange 137, Ghostscript with iText 136 |
| From chords, or chords and curves | 1,597 | 135 | PDFWriter 1,555, Distiller 41, PDF-XChange 1 |

By the fitted radius (mm):

| Kind | to 0.1 | to 0.2 | to 0.5 | to 1 | to 2 | to 5 | over 5 |
|---|---|---|---|---|---|---|---|
| Whole turn of curves | 5,703 | 2,019 | 387 | 94 | 63 | 19 | 18 |
| Arc of curves | 854 | 883 | 3,459 | 2,470 | 2,728 | 3,982 | 2,517 |
| From chords | 6 | 26 | 58 | 705 | 353 | 316 | 133 |

By the width of the stroke (mm): the whole turns 0.0423 (642), 0.0635 (2), 0.0847
(7,146) and 0.1693 (513); the arcs of curves 0.0635 (11,151), 0.0847 (3,924) and seven
other widths (1,818 fits); the fits from chords 0.0847 (1,306), 0.1693 (247) and four
other widths (44 fits).
The sheets with most: `ec23` 333, `ka3000` 309, `ka2000` 303, `tk900` 266, `dd16` 244,
`es04` 244. Of the named sheets: `dd16` 244 of 409 matched, `dd11b` 213 of 401, `dd13r`
190 of 585, `dd13s` 155 of 555, `dd13t` 161 of 571, `tk900` 266 of 600, `es06` 134 of
1,531 and `el06` 132 of 1,957.

- **The whole turns are the layout in device units.** A unit was looked for on each
  sheet as the largest of 300, 600, 1200 and 2400 to the inch at which four fifths of
  its whole turns of four curves have a radius of a whole number and a half. 82 sheets
  of PDFWriter 3.0J have one (72 at 600, and 10 at 300: `dd11a`, `dd11b`, `dd12`,
  `dd13r`, `dd13s`, `dd13t`, `dd16`, `dd20-1`, `dd50a`, `dd50b`), and 44 of Distiller's
  at 1200. PDFWriter's other 34 sheets have no whole turn of curves. On the 72, 16,968
  of the 16,970 matched whole turns on a reference `CIRCLE` are `k - 1/2` units for a
  reference of `k` to `k + 1`: under by 0.049 mm at the median (0.024 to 0.061 from the
  5th to the 95th percentile), and 7,725 are over 0.05. On the 10, 584 of 603: under by
  0.072 mm at the median (0.048 to 0.122), 575 over 0.05. So 8,289 of the 8,303 are the
  rule, 12 are off it (10 of the first two kinds of pairing above and the 2 of
  `tm5000.pdf`), and 2 are Distiller's, on sheets with no unit.
- **Distiller's rule is the nearest unit, not the fraction dropped.** On its 44 sheets
  27,836 whole turns are matched with a reference `CIRCLE`, all `CIRCLE`s of four
  curves. 26,731 have a radius within 0.06 of a whole number of units and a half. Of
  those, 19,764 are under their reference by up to one unit, 6,967 are its radius to
  0.06 of a unit, and none is over or more than a unit under: 0.62 of a unit under at
  the mean, 0.93 at the median (0.019 mm), none over 0.05 mm. All 26,731 are `k - 1/2`
  units with `k` the whole number nearest the reference's radius, and 16,817 with `k`
  its radius with the fraction dropped, so PDFWriter's rule does not hold of them. Put
  as a diameter it is the same rule, the largest odd number of units not over the
  reference's diameter, and the data cannot tell the two wordings apart. This is issue
  118 and the 15,925 circles at 0.797 to 0.799 of their reference in "A small fit, and
  what can be asked of it". The other 1,105 are circles of four curves with a radius
  0.06 to 0.2 of a unit from the half (6.62, 13.42, 8.59 and 10.56 units the most
  frequent), 0.010 mm from their reference at the median and 0.023 at most; they were
  not looked at further.
- **The arcs of curves are short arcs.** 10,403 sweep 45 degrees or less (of 18,720
  matched arcs of curves that short, 56 per cent), 5,777 sweep 45 to 90 (7 per cent of
  84,616), 713 sweep 90 to 180 (1.4 per cent of 52,379), and none of the 14,485 over
  180 degrees. 481 of the 713 are the smallest circles of the sheets at 300 to the inch,
  below (issue 139), each 0.82 to 1.12 units under. Of the rest, the layout in units was
  asked where it can be: 3,051 are on Distiller's 44 sheets with a unit, and their
  fitted radii fall evenly over the quarters of a unit (733, 735, 655 and 928), their
  errors are 2.5 to 13 units (5th to 95th percentile, 4.85 at the median) and 1,573
  are smaller than the reference and 1,478 larger: not a shortfall of a unit. The
  other 13,361 are on sheets where no unit was found, so the question was not asked of
  them. What was measured of all 16,886 that sweep 180 degrees or less is the bulge of
  the fit over its own chord against that of the reference's circle over the same
  chord: they differ by 0.008 mm at the median, 0.015 at the 90th percentile and 0.025
  at the 99th, and by less than a unit of 1200 to the inch (0.0212 mm) for 16,604. So
  the points are on the reference's arc to a grid step and the radius is loose, as
  issues 121 and 122 have it of short arcs.
- **The fits from chords are short arcs for the most part, and are not told apart
  further.** 1,597 of the 14,285 matched fits from chords are over 0.05 mm: all 5 that
  sweep 45 degrees or less, 690 of 1,749 from 45 to 60 (39 per cent), 685 of 7,868 from
  60 to 90 (9 per cent), 168 of 2,960 from 90 to 180, 19 of 1,003 from 180 to 340 and
  30 of 700 whole turns. 1,396 are smaller than their reference and 201 larger. In
  units: 1.04 at the median on the sheets at 300 to the inch (375 fits, 2.8 at most)
  and 1.53 at 600 (621 fits, 3.8 at the 95th percentile, 6.1 at most); 588 are on
  sheets with no unit found (559 of PDFWriter's, on its grids of 0.042 and 0.085 mm),
  0.069 mm out at the median. The bulge over the chord differs from the reference's by
  0.012 mm at the median and 0.033 at the 90th percentile for the 1,540 that sweep 180
  degrees or less. Over all its matched fits from chords PDFWriter is a third of a
  unit under at the median (0.029 mm of 1,226 at 300 to the inch, 0.014 of 6,573 at
  600), which does not explain an error of one to six units. How much of these 1,597
  is the loose radius of a short arc of chords on a grid and how much a layout in
  units was not determined.

**What the right read is.** The package's rule is that a recovered circle is the curve
the drawing means. What the drawing meant here is not in the file: two reference radii
within the same whole unit (7.1 and 7.9 units, say) are one box, and the fraction that
was dropped is gone. The circle the PDF
draws is the only one the reader can give, and it gives it. A consumer that builds
edges from these sheets has circles of the right centre to the placement and a radius
that is 0.5 to 1.5 units small, which on a sheet at 300 to the inch and 1:80 is 3 to 10
mm at full size. Over the 17,552 whole turns of PDFWriter's that follow the rule the
shortfall is 1.12 units at the mean (0.96 at 300 to the inch, 1.13 at 600). Adding a
unit to every such radius would leave 0.27 of a unit at the mean and half a unit at
most, where it is 1.5 at most now; adding half a unit would leave 0.62 at the mean and
one unit at most. Either is a guess keyed on one driver and one application, and
neither was built.

**What the scoring should do** (issue 140). The radius and the centre of these fits are
not wrong reads, so the figures that count them as such are the scoring's to change.
That was not done here: it is outside what this part set out to do.

- State the radius error of a whole turn in the sheet's own units where the sheet shows
  one, or keep these sheets apart in the summary. The radius ratio of issue 121 flags
  them by the thousand (a circle of 1.5 units for a reference of 2.95 is at 0.51).
- Where a fit has two reference circles about one centre within reach, the nearer in
  radius is the wrong one for a circle drawn inside its own. On a sheet with a unit,
  the reference of a whole turn of `k - 1/2` units is the one between `k` and `k + 1`
  where there is one: 21 fits are off the rule with the pairing of 0.18.0 and 10 with
  that of 0.18.1, 16 and 8 of them of the kinds read above.
- The centre error on these sheets is the placement's (0.05 to 0.06 mm at the median)
  and not the fit's.

(The first two are done in "The scoring on sheets laid out in device units", below. A
ratio of 0.51 is inside the bound of the doubt flag, which is a half: what counts these
fits by the thousand is the band of 0.8 to 1.25 in the summary, 18,100 of them. Of the
ten off the rule, six were a choice between two circles and are paired right now.)

**Two wrong reads the dumps showed, neither changed here** (the first is decided in
`ArcRecovery.closed`, in a file an open pull request changes). The matter is not closed
by this part: they are issues 138 and 139.

- **Every whole circle of these sheets is an `ARC`** (issue 138). The stroke begins half a unit
  from where it ends: the `m` is at 432.24 above and the last curve ends at 432.12,
  while the first control point is that of a quarter from 432.12. The centre is on a
  half unit and the first point was rounded to a whole one. So the run sweeps 341.3 to
  359.7 degrees with its ends 0.45 to 0.57 of a unit apart (0.021 mm at 600 to the
  inch, 0.042 at 300), and `closed` asks for 359 degrees and ends within twice the
  tolerance (0.02 mm). All 18,394 whole turns of curves on the 82 sheets are `ARC`s
  (17,649 and 745), and PDFWriter's 116 sheets have no `CIRCLE` from curves at all;
  17,573 of the 17,575 matched are on a reference `CIRCLE`. A rule that would read them:
  a run of curves alone is a circle where its ends are no farther apart than a step of
  the grid its vertices lie on and the sweep it lacks is no more than that gap
  subtends. Not built or measured in this part; the next part builds it.
- **A circle of one unit is an arc and a spline** (issue 139). On the sheets at 300 to the inch a
  reference circle of 1.0 to 1.9 units (0.088 to 0.163 mm) is four curves in a box of
  one unit, the first of them bent back by the same half unit. 1,907 such strokes are
  read as an `ARC` of two curves of 107 degrees at 0.056 mm and a spline of the rest;
  1,835 of the arcs are matched, 1,831 of them with a circle of those sizes.

**Not verified.** One family: every sheet with a unit is from one version of one driver
(Acrobat PDFWriter 3.0J, 82 sheets) or from Distiller 5.0 (44), with references from one
CAD program, and the ten sheets at 300 to the inch are all `dd` sheets. The rule was
checked on the matched whole turns, so a circle paired with no reference is not in it.
The 21 fits off the rule were found by the rule; three places were read, 16 of the 21
are like them by their radii, and 5 are not accounted for. Which program
printed the sheets, and whether it cuts the radius or the corners of the box, is
inferred from the coordinates. The reference's own pen widths were not read (the model
has none). `digest` and the synthetic pairs' `typed` tables were not run again: no
source file is changed.

### Whole circles a driver started half a unit along (2026-12-26)

Issue 138, which the part above left open: every whole circle that Acrobat PDFWriter 3.0J
draws from curves was an `ARC` just short of the turn. This part has the census the rule was
drawn from, the rule as built (`PDF.ArcFitting.gridGapCircles`, on by default), what it
changes on the paired sheets and what it does not reach. The baseline is 0.18.1; every figure
is with no layer left out, `--dashes` at its default unless said.

**The grid of a page.** The rule needs the device unit of the page, and takes it from the
page: the greatest step, in thousandths of a point, that the start of every stroked subpath
and the end of every straight segment is a whole number of, as differences from the first
(`PageGrid`). Curves are not asked (their inner control points keep four decimals, and the
ends of the driver's quarter circles lie on half units) and neither are paths that are only
filled. A page has a grid where it has at least 32 such positions and the step is 0.01 point
or more and 0.09 mm or less on the paper (the coarsest grid arc recovery knows). Every
position must lie on the step; it is not the step most of them share. So one stray position
leaves the page with no grid (the divisor falls to a thousandth) or, where it is off by a
fraction of the step, with a finer one: half a step off on a page of 0.12 point leaves 0.06,
of which the driver's gap is a whole step, and the rule then finds nothing on that page. A
stray position can only turn the rule off. No page has one: all 119 pages of PDFWriter's in
the paired folder have the driver's 0.12 or 0.24 point, every whole turn of curves on them
has its ends 0.50 of the step found apart, and no page with a grid has a whole turn with
its ends 0.6 to 3.1 steps apart. So the grid is left as strict as this, and a step that
most positions share, which would need a vote and a share to state, was not built. Over the
326 paired sheets:

| Writer | Sheets | Grid found | Step (points) |
| --- | --- | --- | --- |
| Acrobat PDFWriter 3.0J | 116 | 116 | 0.12 on 103, 0.24 on 13 |
| Acrobat Distiller 5.0 | 173 | 52 | 0.06 |
| MicroArts PDF Exchange | 35 | 0 | |
| PDF-XChange, Ghostscript | 2 | 0 | |

The step of the other 158 sheets is the thousandth the positions are read to, which is no
grid. The sheet with the fewest positions among the 168 has 3,223.
(Corrected 2026-12-27: the table is of the search as it was in 0.19.0 and 0.20.0. With
the rounding of an offset allowed for along one axis, issue 147, the grid of 0.06 point is
found on all 173 of Distiller's sheets; the part "The grid of a page whose offset falls on
half a thousandth" below. The 173 are not all of Distiller 5.0 either: 151 are, 20 are of
Distiller 17.0 and 2 of 10.1; and of PDFWriter's 116, 85 name version 3.0J as their
producer and 31 version 4.0, all 31 at 0.12 point.)

**The census on 0.18.1.** Every fitted `ARC` of curves alone (no chord in it) that sweeps 330
degrees or more, over the 468 pages of the paired folder: 18,519.

| Writer, and what the page shows | Arcs | Gap between the ends | Reference there |
| --- | --- | --- | --- |
| PDFWriter, grid of 0.12 pt (72 sheets) | 17,649 | 0.50 unit (0.0212 mm), every one | `CIRCLE` 16,970; none paired 679 |
| PDFWriter, grid of 0.24 pt (10 sheets) | 745 | 0.50 unit (0.0423 mm), every one | `CIRCLE` 603; `ARC` 2; none paired 140 |
| Distiller, PDF Exchange and the rest | 125 | 0.021 to 2.12 mm; 5.8 to 54 units where the page has a grid | `ARC` 115 of the 118 on paired sheets |

The 18,394 of the first two rows are the fault, and they are alike in every respect asked:
each is the whole of its subpath, of four curves, not closed by `h` or `s`, taken by the
tolerances (`decidedBy == .gates`), with a radius of 1.51 to 109.51 units (the box of the
circle is an odd number of units across: 3 units for 11,132 of them) and a sweep of 341.3 to
359.7 degrees. The start is half a unit from the end along one axis, and the sweep that is
lacking is what that gap subtends on the fitted circle: the ratio of the two is 0.983 to
1.002 over all 18,394. The fit is that of all the points, the start among them, and the
farthest point is 0.0060 mm from it at most. No circle from curves is read on any of
PDFWriter's 116 sheets before the change.

The reference by the three checks a new circle is held to: no fit lies on `LINE`s or a
polyline of the reference (a polygon); the radius of each of the 17,573 paired with a
`CIRCLE` is the one the pairing accepted before, unchanged; and 206 share their place with
another fit, each the same circle stroked twice in the file (`ka2000`, `ka3000`, `tr30000r`,
`tr30000s`, `tr4000m`, the `tr6000` sheets, `to1`, `tmf1`, `tk900`, `tm5000`), where the
reference has one.

The 125 of the last row are what the rule must not close, and the reference agrees that
they are arcs: 115 are paired, every one with a reference `ARC` (of 180 to 353.9 degrees,
94 of them of 330 or more), and 3 are not paired. Three of the reference arcs are of 350
degrees or more (two on `el23.pdf` of 353.9 degrees with ends 0.32 mm apart, one on
`en31.pdf` of 352.5 degrees with ends 0.085 mm apart); all three are on pages where
`PageGrid` finds no grid.
The nearest any of the 125 comes to the rule is `es28.pdf` (Distiller, grid of 0.06 pt),
three rings of 336 to 339 degrees whose ends are 0.12 to 0.14 mm apart, which is 5.8 units.
On pages where no grid is found the ends come as near as 0.021 mm (`el39.pdf`, a ring of
347 degrees of radius 0.09 mm that is paired with a reference arc of 180 degrees; whether it
is a whole circle read as an arc is issue 144), the gap of the driver's circles at 600 to
the inch: a length cannot be the test, and the grid is.
(Corrected 2026-12-27: "no grid is found" is not "has no grid". 121 of Distiller's 173
paired sheets, these three among them, lie on steps of 0.06 point that `PageGrid` misses,
because the grid's offset along y falls on half a thousandth of a point and the file's
three decimals split it in two; issue 147, and the part on issue 144 below. The ring of
`el39.pdf` is two arcs, not a circle.)
Reference arcs of 359.8 degrees (issue 129) are drawn from chords on these sheets, not from
curves, and are not in this census.

The unpaired folders of the corpus (961 pages) have 741 such arcs. 712 are PDFWriter's, on
ten files at 0.24 pt (`dd` sheets of the same family), with the gap of half a unit, and all
712 are circles after the change, with no other fit on those 961 pages changed. The other 29
stay arcs: 9 of Distiller's
with a gap of 16 units, and 20 on pages with no grid (macOS Quartz, cairo, Inkscape,
LibreOffice and one scanner's writer).

**The rule.** After the arcs, the curves and the closed strokes are planned
(`Page+GridGapCircle.swift`, called last in `Page+Drawing.swift`), an `ARC` is made a
`CIRCLE` where all of this holds:

- the page has a grid;
- the arc is all that its subpath draws, and every segment of it is a curve: no chord, no
  other subpath joined to it, nothing else in the stroke;
- the subpath's start and its end are within 0.51 of a step of each other, as a distance.
  The driver's start is half a step from the end along one axis in all 18,394 and in the
  712, never along both, so an opening of half a step on each axis (0.71 across) is not
  the driver's and is left an arc. The hundredth is for the thousandth of a point the grid
  is read to. One step was the first thought and half is what the file shows; half keeps a
  ring with an opening of one unit an arc;
- the sweep it lacks is no more than 1.1 times what that gap subtends on its circle, so it
  goes once round and is no short arc between two near points. The file's ratio is 0.983
  to 1.002;
- the sweep it lacks is no more than 20 degrees. The smallest circle of the driver's that
  the tolerances read whole is in a box of three units (radius 1.51, 11,132 of them), and
  lacks 18.7 degrees; none lacks more. Without this bound the one before scales with the
  gap alone, and an arc of about 305 degrees at the smallest radius read (0.05 mm), its ends
  under half a step apart, would close.

The circle is the arc's own fit, so its centre and radius are the ones 0.18.1 had, and so
are its identity (`p1:op67:0:FITTED`), `decidedBy` (`.gates`), residuals, layer and line
type. The fit already passed the tolerance over all its points, the rounded start among
them; nothing is fitted again. No entity is added or dropped: the arc had replaced the four
curves, the circle replaces them, and the stroke has no operator for the gap. A page with no
grid is read as before, and the closing test of arc recovery (359 degrees, ends within
0.02 mm) stands there. The rule is keyed on what the file shows, a grid and a gap of half a
step, and not on the writer's name.

A stroke closed by `h` or `s` needs no rule and is outside this one. Its closing line of
half a unit is a segment of the subpath, so the run of four curves and that chord ends where
it starts and is a `CIRCLE` by the closing test already, with the option on or off;
`drawing()` has a `LINE` of half a unit there and the typed read has none. None of the
18,394 is closed so.

**Before and after, the 326 pairs.**

| | 0.18.1 | With the rule |
| --- | --- | --- |
| Fits | 261,653 | 261,653 |
| Circles | 56,207 | 74,601 |
| Arcs | 205,446 | 187,052 |
| Matched | 249,849 | 249,849 |
| Circles on a reference point | 7,844 | 7,844 |
| Unmatched fits | 3,960 | 3,960 |
| Reference circles and arcs with no fit | 116,821 | 116,821 |
| Arc on a reference arc | 182,078 | 182,076 |
| Arc on a reference circle | 19,625 | 2,052 |
| Circle on a reference circle | 48,113 | 65,686 |
| Circle on a reference arc | 33 | 35 |

(References with no fit: 116,804 since "A fit on the arc its two ends are at", below,
116,802 since "Arcs laid end to end, covered as seen from their centre", and 116,796
since "The scoring on sheets laid out in device units".)

Every row of the table that changes is one of the 18,394, on 82 sheets, and changes in its
kind alone; the pairing is the same row for row. 17,575 are paired: 17,573 with a reference
`CIRCLE` and 2 with a reference `ARC`. 819 were paired with nothing as arcs and are paired
with nothing as circles. No fit that the reference confirms is lost, and the reference
circles and arcs with no fit are the same. The end errors of the arcs that are still arcs
are the same (median 0.026 mm, ninetieth percentile 0.051 mm).

The 2 on a reference `ARC` are both on `dd20-1.pdf`, whose placement is turned by 0.63
degrees, so that 119 of its 121 whole turns are paired with nothing and these two with a
neighbour. One, of radius 0.297 mm, is paired with an arc of 72.5 degrees and has a
reference `CIRCLE` of radius 0.334 mm 0.26 mm away; the other, of radius 0.128 mm, is
paired with a half circle of radius 0.119 mm where the PDF draws a whole circle that
touches two lines. Both are whole circles in the file, read by their coordinates. The
second now counts among the doubtful of the report (under half along its reference: a
whole circle on a half), which go from 1,714 to 1,715. The placement is issue 142.

The 819 paired with nothing, on 16 sheets:

- 119 on `dd20-1.pdf`, by the placement above.
- 21 on `dd12`, `dd13r`, `dd13t`, `dd16`, `dd50a` and `dd50b` have a reference `CIRCLE`
  0.08 to 0.13 mm off: the circles the driver cut to whole units, of the part above
  (issues 135 and 140).
- 679 on nine sheets (`tr1` 123, `tm16000` 99, `tr4000` 79, `to20000r` 73, `tm19000z` 65,
  `to20000s` 65, `tm19000y` 64, `tm5000` 64, `tm50000` 47) are dots of radius 0.064, 0.106
  and 0.149 mm in rows and columns 0.85 and about 1.37 mm apart, where the reference has
  `LINE`s and no circle, arc or point within 2.5 mm. They are whole circles in the file.
  What they are in the drawing was not established (issue 143).

With `--dashes merged` the table of fits is the one of the default, byte for byte, before
and after, so every figure above holds there too; the sheets with dashed circles and
arcs score them as they did.

The synthetic pairs' `typed` report and its three tables are the same before and after, and
so is `digest` over the paired and the synthetic folders (`drawing()` is not touched).

**What does not change, hand-built.** Each case at 40 placements, on grids of 0.24 and 0.12
point, with the option off and on.

- *Rings.* A ring of four curves with an opening of 0.5, 1, 1.5, 2, 3 and 5 units, at radii
  of 1.5, 3, 6, 12, 50 and 200 units, its `m` on the grid. An opening of half a unit is a
  `CIRCLE` at every radius (40 of 40, from none): it is the driver's stroke. An opening of
  one unit or more is an `ARC` at every radius and placement, before and after. Openings
  given in degrees follow the same line: of 1, 2, 5, 10 and 20 degrees, those that are half
  a unit or less across are circles, 40 of 40 (10 degrees at 1.5 units is 0.26 of a unit
  across, 2 degrees at 12 units 0.42), and the others are arcs, 40 of 40 (20 degrees at 1.5
  units and 5 degrees at 6 units are 0.52 of a unit across; 1 degree at 50 units is 0.87).
  The same rings written at full precision, on a page that shows no grid, read the same
  before and after in every cell. Two more, as tests: a ring whose end is 0.45 of a step
  from its start on each axis (0.64 across) is left an arc, and so is an arc of 315 degrees
  at 0.053 mm whose ends are under half a step apart, by the bound of 20 degrees.
- *Rounded shapes of curves* (the sets of `ClosedCurveCircleTests`: squares and hexagons
  with corners of 0.8, 0.6 and 0.3 of the half width, obrounds 10, 25 and 50 per cent longer
  than wide, at 1.5 to 12 units). Where the stroke ends where it starts the counts are the
  same in every cell (560 circles of the 2,880 shapes at 0.24 point, and 1,198 at 0.06;
  those are the closed curve circles of 0.17.0). Written as the driver would write them,
  with the start half a unit along, none was a circle before; after, the shape is a circle
  only in cells where the stroke that closes is one already, and in fewer of them (240 at
  0.24 point, 920 at 0.06). So the rule makes a circle of no shape that 0.17.0 does not
  make one of. With the start moved to the nearest point of the grid instead (which the
  driver does not do), 58 are circles at 0.24 point from 16 and 409 at 0.06 from 171, and
  one cell goes past the closed stroke: 2 of 40 squares with corners of 0.3 at 2 units of
  0.06 point (0.085 mm across) are circles where the closed stroke is not.
- *One turn of a spiral*, the radius growing by 0.1 to 2 units over the turn, at radii of 3
  to 800 units: the same before and after in every cell. Where the growth is over a quarter
  of a unit the tolerances take no arc of the whole turn, so there is nothing to promote;
  where it is less the turn was a circle by the closing test already.

**Limits.**

- One driver and one family of sheets: every one of the 18,394, and of the 712 on the
  unpaired files, is from Acrobat PDFWriter 3.0J, with references from one CAD program. No
  other writer's stroke was found that the rule reads.
- A real ring with an opening of half a device unit or less across, and of 20 degrees or
  less, on a page with a grid is read as a circle. None was found: the nearest real ring on
  a page with a grid is open by 5.8 units.
- A small rounded shape that the tolerances read as one arc is a circle by this rule where
  its ends are so placed. Hand-built with the driver's start, that is only at sizes where
  the same shape closing on itself is a circle already; with the start moved to the nearest
  grid point it is also 2 of 40 squares with corners of 0.3 at 2 units of 0.06 point
  (0.085 mm across), where the closed stroke is no circle.
- One stray pen position off the page's grid turns the rule off for that page, without a
  word: the page is read as 0.18.1 read it. No page of the corpus has one.
- On a page where no grid is found nothing is read by this rule, and whole turns there end
  as near as 0.021 mm to their start (issue 144 is one, and is two arcs). 121 of
  Distiller's sheets had a grid that the search did not find (issue 147; corrected
  2026-12-27, and found since: the part on that issue below).
- The stroke must be the subpath. A circle with something else in its subpath, one of whose
  curves another fit took, or one joined from two strokes is left as it was. None of the
  18,394 is such.
- The circle of one device unit (issue 139) is not read by this rule: the tolerances take
  two of its four curves as an arc and the rest is a spline, so no arc is the whole of its
  subpath. It is as it was.
- A page needs 32 pen positions for a grid. A page of circles alone, each stroke giving one
  position, has a grid from 32 circles on; a page with fewer is read as before.
- `pdfprobe` has no flag for the option (its `main.swift` is under change in other open
  pull requests; issue 145); the baseline here is the binary of 0.18.1.

**Not verified.** What the 679 dots are (issue 143). Whether a later version of the driver, or the same
at another resolution, writes the same stroke. The OCCTSwiftIO side (a closed edge from
each such circle) was not run.

### Small whole circles that the reference has none of (2026-12-27)

Issue 143, a study and no change to the reader. Since 0.19.0 closed the driver's circles,
679 whole circles on nine paired sheets are fits with no reference circle or arc: `tr1` 123,
`tm16000` 99, `tr4000` 79, `to20000r` 73, `tm19000z` 65, `to20000s` 65, `tm19000y` 64,
`tm5000` 64 and `tm50000` 47. The nine sheets have 692 of the 3,960 unmatched fits of the
326 pairs in 0.19.0.
The question was what they are, and whether the reader or the reference is at fault.

**What the file has.** Each is one stroke: an `m`, four `c` and an `S`, pen 0.24 point, from
Acrobat PDFWriter 3.0J at 600 to the inch, in a square box of 3, 5 or 7 device units of 0.12
point (radii of 0.0635 mm, 455 of them; 0.106, 29; 0.149, 195). The stroke of `tr1.pdf` that
starts `354.6 391.44 m` has its box from 354.24 to 354.6. They are stroked and not filled:
the content stream of `tr1.pdf` has 10,328 `l`, 3,592 `m`, 3,592 `S` and 2,144 `c`, and text;
no `f`, no `B`, no `h`. They stand in rows and columns along the gusset plates and frame
members of wagon underframes, where a rivet or a bolt would be drawn: that they are rivets
is read from where they stand, and no legend says so. They are no shape text
(strokes, not glyphs), no dots of a hatch or of a dotted line type (each is four curves
round a centre, and the rows follow the plates), and no filled dots.

**What the reference has there.** The nine DXFs (AC1009) hold `LINE`, `ARC`, `CIRCLE`, `TEXT`
and `POINT` and nothing else: no block, no `INSERT`, no hatch. `PDF.readReference` skips
nothing on them (its count of skipped entities is empty), so the reference reader drops
nothing. Their `POINT`s are 33 or 35 a sheet, all on the dimension layer. Their `LINE`s of
line type `DOT` (147 to 173 a sheet) are all on the layer `ADD_LINE`, small boxes elsewhere on
the sheet, and none is at a dot. One row was dumped on each of three sheets with every
reference entity within 3 mm:

| sheet | place of the row (mm) | the reference within 3 mm |
|---|---|---|
| `tr1` | (125.03, 138.07) | 14 `LINE`s on four layers of the body and its outline (colours 18 and 7, all `CONTINUOUS`, none from a block) and 2 `CIRCLE`s of r 0.100 at (123.87, 137.36) and (126.00, 137.36), which are not at the dots |
| `tm16000` | (123.47, 139.26) | `LINE`s of the same layers; no circle, arc or point at a dot |
| `to20000r` | (115.51, 141.25) | 3 `LINE`s on the layer of inner outlines |

Over the 679: none has a small reference circle within 0.32 mm of its centre, and the
nearest small reference circle is 4.65 mm away at the median. The nearest reference geometry
of any kind is within 0.05 mm for 166 of them, within 0.1 mm for 213 and within 0.2 mm for
276 (median 0.354 mm), and those near are `LINE`s that pass through the dot's centre: the
edge or the centre line the rivets sit on, not the sides of a polygon. The reference does
draw small circles, 2,814 of r 0.2 mm or less on the nine sheets, at other places.

**The reference looks to be another revision of the drawing.** That is inferred from the
shares below, not from a revision mark on either side. The PDFs were printed on 23 January
2000 from `.jwc` files (`tr1y.jwc`, `tm16000y.jwc` and so on); the DXFs are a later
conversion, and the two differ in content well beyond the dots. `pdfprobe pairs` has the
share of each side's lines the other covers within 0.2 mm:

| | PDF covered by the reference | reference covered by the PDF |
|---|---|---|
| the nine sheets | 84.7 to 88.9 % | 69.0 to 75.0 % |
| the 326 pairs, median | 100.0 % | |

Ranked by the share of the PDF that the reference covers, the nine are the fifth to the
thirteenth lowest of the 325 single-page pairs; only `dd20-1` (35.5 %), `dt71` (50.5), `ec33`
(54.2) and `ec34` (63.5) are lower, and those four are the four sheets with the most
unmatched fits (352, 578, 731 and 586). 304 of the pairs are at 95 % or more. On the nine,
the `LINE`s of the layer `ADD_LINE` are 16 to 22 % of the reference and not in the PDF, and 10
to 13 % of the PDF's lines are not in the reference.

**So the reader is right.** The file has 679 whole stroked circles and the typed read has
679 `CIRCLE`s, each with the radius of its box (the driver's truncation leaves the file's
circle half a unit to a unit and a half under the drawing's, as the part on the driver's
circles above has it). The reference has no circle at any of them, and the likeliest
reason is that it holds another revision. No change to the reader follows.

**What the scoring should do** (issue 149; described here, not built: the scoring is under
change in another branch; built since, in "Sheets whose reference has less than the PDF, and
circles it has none of" below, which has 663 of these 679 in the class and why 16 are not).
"Unmatched fit" counts these as if the reader had invented them. Two
things would say what they are:

- A class of its own for a fit that is a whole circle the file strokes as one subpath of
  curves that closes (or closes by the grid rules), with no reference circle or arc within
  reach: "the file has a circle, the reference has none". Nothing about such a fit is in
  doubt on the reader's side, and it should not be added to the fits the reader may have
  got wrong. `support` does not tell them apart: a circle of 0.06 mm on a reference line has
  the line's support.
- The sheet's share of the PDF that the reference covers, printed beside its unmatched
  fits. The thirteen sheets under 90 % hold 2,939 of the 3,960 unmatched fits.

**Limits.** One family of sheets and one writer. What the dots are is read from where they
stand on the drawing and from what the reference lacks, not from a legend; the original
`.jwc` files are not in the corpus, so that they hold circles there is inferred from the PDF.
The dump lists a reference `ARC` where its circle, not its span, passes within reach, so two
arcs listed near the row of `tm16000` are not at the place.

### The driver's circle of one device unit, read from where its stroke ends (2026-12-27)

Issue 139, which the two parts on the driver's circles left open: Acrobat PDFWriter's
circle in a box of one device unit was an `ARC` of two curves and a `SPLINE` at 300 to the
inch. This part has the trace of two real strokes, what the smallest radius does and does
not protect, the rule as built (behind `PDF.ArcFitting.gridGapCircles`, which was on
already) and what it changes. The baseline is 0.19.0; every figure is with no layer left
out.

**Two strokes traced.** `dd16.pdf`, the stroke that starts `731.52 200.16 m`, and
`dd13r.pdf`, the one that starts `192.72 201.36 m`; both pages show a grid of 0.24 point.
The first, as the file has it:

```
731.52 200.16 m
731.52 200.1062 731.4662 200.16 731.4 200.16 c
731.3338 200.16 731.28 200.1062 731.28 200.04 c
731.28 199.9738 731.3338 199.92 731.4 199.92 c
731.4662 199.92 731.52 199.9738 731.52 200.04 c
S
```

The box is 731.28 to 731.52 by 199.92 to 200.16: one unit. The second, third and fourth
curves are quarters of a circle of r 0.04233 mm about the centre of the box, to 0.00001 mm.
The last ends at (731.52, 200.04), the right of the circle. The `m` is (731.52, 200.16), the
corner of the box: the driver rounded the start to a whole unit, half a unit up, and on a
circle of half a unit in radius that is a whole radius off the circle. The first curve keeps
the control points of the true quarter and only its start is moved. Each stage of the reader
then refuses the whole stroke:

| stage | what it finds |
|---|---|
| arc recovery, the four curves | r 0.0439, the worst point 0.0129 mm off, over the 0.01 allowed; 311.9 degrees. Refused by the tolerance, and it would be with no smallest radius |
| arc recovery, the search | curves one and two: r 0.0557, 107.8 degrees, worst 0.0082. Taken (the `ARC` of the issue). Curves three and four alone: r 0.0423, 180 degrees, exact, and under the smallest radius of 0.05 |
| closed curve circle (0.17.0) | refused at its first question: the stroke does not end on its start (0.0423 mm apart). Its other questions would refuse too: the worst point is over the tolerance, and the radius is under the smallest |
| grid gap (0.19.0) | needs an arc that is the whole of its subpath; there is none |

So no one stage is the cause, and the smallest radius is not what stops the read: with
`minimumRadius` at 0 the stroke is two arcs (107.8 degrees at 0.0557 and 180 degrees at
0.0423), still no circle. The cause is the rounded start. With the start put where the last
curve ends, the four curves are four quarters of 90 degrees within 0.00001 mm of one circle.

**The same stroke at 600 to the inch, which the issue did not have.** On the pages with a
grid of 0.12 point the driver's circle of one unit has r 0.0212 mm. Nothing of it is over
the smallest radius, so the reader took no arc and the four curves were one `SPLINE`: no fit
at all, and so no row in any table of fits. Census of the first pages of the paired folder,
strokes of four curves and nothing else that end more than nothing and at most 0.51 of the
page's step from their start:

| grid | box | strokes | sheets | the read in 0.19.0 |
|---|---|---|---|---|
| 0.12 point | 3 units and up | 17,649 | | `CIRCLE` (grid gap rule) |
| 0.24 point | 3 units and up | 745 | | `CIRCLE` (grid gap rule) |
| 0.24 point | 1.000 unit | 1,907 | 10 | `ARC` of two curves, and a `SPLINE` |
| 0.12 point | 1.000 unit | 4,297 | 31 | `SPLINE` |

All 6,204 in a box of one unit, read from the end, are within 0.031 per cent of their
radius of one circle (0.00001 mm).

**What the smallest radius protects.** `minimumRadius` is 0.05 mm by default and is asked of
every fit. Lowering it reads no circle here and changes much else. The baseline reader over
the 326 pairs at four values:

| `minimumRadius` | fits | circles | arcs | matched | unmatched | reference with no fit |
|---|---|---|---|---|---|---|
| 0.05 (the default) | 261,653 | 74,601 | 187,052 | 249,849 | 3,960 | 116,821 |
| 0.04 | 264,442 | 74,603 | 189,839 | 252,555 | 4,043 | 116,095 |
| 0.02 | 269,835 | 74,634 | 195,201 | 257,794 | 4,197 | 110,858 |
| 0 | 276,284 | 74,634 | 201,650 | 264,236 | 4,204 | 110,422 |

At 0.04 the 1,907 strokes gain a second arc (the half circle of curves three and four) and
stay two arcs; at 0.02 the 4,297 become arcs too; in neither is one a circle. The rest of
what a lower value lets in is on the other writers' sheets: at 0.04, 2,388 new arcs on
Distiller's sheets and 43 on MicroArts PDF Exchange's, while 1,549 fits of 0.19.0 are gone
and 722 are other arcs (the search, free to take smaller arcs, cuts the strokes elsewhere),
9 of them losing their reference; at 0 there are 6,226 new arcs under 0.02 mm paired with a
reference arc, 2,520 fits gone and 1,318 changed. A lower default is therefore a different
read of every small fillet on every sheet, 14,631 more fits at 0, and it does not answer
this issue. It is not changed. Whether it should be lower for its own sake is a separate
question: most of what it lets in is paired with a reference arc (the matched grow by
14,387 at 0 and the unmatched by 244).

On hand-built small shapes (the shapes of `ClosedCurveCircleTests` and their kin: 19 kinds
at half widths of 0.5 to 4 units, on grids of 0.24, 0.12 and 0.06 point, written three ways,
40 placements each) the smallest radius is what keeps small rounded shapes from being
circles. Circles read, of 8,640 strokes a kind (2,880 for the circle itself), with 0.19.0:

| kind | 0.05 | 0.03 | 0.02 | 0 |
|---|---|---|---|---|
| square with rounded corners | 108 | 159 | 216 | 522 |
| hexagon with rounded corners | 163 | 314 | 395 | 920 |
| obround | 625 | 895 | 1,046 | 1,268 |
| C shape | 843 | 1,120 | 1,228 | 1,404 |
| oval, 5 to 25 per cent longer than wide | 2,224 | 3,067 | 3,464 | 3,916 |
| square with rounded sides | 2,451 | 3,360 | 3,839 | 4,341 |
| circle of four curves | 1,007 | 1,324 | 1,471 | 1,624 |

**The rule as built** (`Arcs/Page+GridStartCircle.swift`, run after the grid gap rule and
under the same option). On a page that shows a grid, a stroked subpath is one `CIRCLE` where

- it is four curves and nothing else;
- its start is off the end of its last curve, by no more than 0.51 of the grid's step (the
  same reach as the gap rule);
- read with the start put where the last curve ends, the four curves go once round one
  circle and close, every point within the tolerance in force and within a fifth of a per
  cent of the radius (a quarter circle drawn as one curve is 0.027 per cent off; the
  driver's are within 0.031 at one unit and 0.09 at three and up);
- the circle's box is a whole number of steps across, to 0.02 of a step, and one step at
  least.

The smallest radius asked is half a step of the grid the page shows, and not
`minimumRadius` while that option is at its default or under it (the limits below have the
rest): the grid is what says that so small a stroke is a circle, and the bound is
relative, since at 0.02 mm a length of a few thousandths says nothing. The circle is fitted
over the points of the stroke read from its end, so the rounded start is no point of it,
and its centre is the centre of the box to 0.0001 mm. The arc of two curves and the splines
of the rest are given up; the entity takes the stroke's place with the identity
`p1:op<n>:0:FITTED`. The narrower rule the issue's brief names (four curves in a square box
of whole steps on a page with a grid) is this rule; it needs no change to the options, and
`PDF.ArcFitting(gridGapCircles: false)` gives the read of 0.18.1 as before. A subpath that
is one circle already, one of which an ellipse took a part, and one with an arc that goes
on into another subpath are left alone.

**Before and after, the 326 pairs.**

| | 0.19.0 | with the rule |
|---|---|---|
| fits | 261,653 | 265,950 |
| circles | 74,601 | 80,805 |
| arcs | 187,052 | 185,145 |
| matched | 249,849 | 254,145 |
| circles on a reference point | 7,844 | 7,844 |
| unmatched fits | 3,960 | 3,961 |
| reference circles and arcs with no fit | 116,821 | 112,527 |
| circle on a reference circle | 65,686 | 71,814 |
| circle on a reference arc | 35 | 39 |
| arc on a reference circle | 2,052 | 220 |
| arc on a reference arc | 182,076 | 182,072 |

Every fit that changes, by kind:

| fits | sheets | before | after | the reference |
|---|---|---|---|---|
| 4,297 | 31, at 0.12 point | no fit (a `SPLINE`) | `CIRCLE` r 0.0212 | a `CIRCLE` at every one: r 0.0751 at 4,272, r 0.060 to 0.0625 at 25 |
| 1,831 | 10, at 0.24 point | `ARC` of two curves, r 0.0557, on a reference `CIRCLE` | `CIRCLE` r 0.0423 on the same `CIRCLE` | r 0.088 at 1,272, 0.100 at 82, 0.113 at 18, 0.125 at 285, 0.15 at 153, 0.163 at 20, 0.334 at 1 |
| 71 | `dd20-1` | `ARC`, unmatched | `CIRCLE`, unmatched | nothing at the place |
| 4 | `dd20-1` | `ARC` on a reference `ARC` | `CIRCLE` on the same `ARC` | arcs of 52.5 to 180 degrees, r 0.167 to 0.358, 0.05 to 0.50 mm off |
| 1 | `dd20-1` | `ARC` on a reference `CIRCLE` | `CIRCLE`, unmatched | the circle is r 0.119 and its centre 0.29 mm from the stroke's |

No fit is gone and no other fit changes: the other 259,746 rows are the same, shape, radius
and pairing. Of the 77 on `dd20-1.pdf`, 76 are these last three rows: it is the sheet whose
placement is
turned by 0.63 degrees (issue 142) and whose reference covers the least of its PDF of all
the pairs (35.5 per cent; the part on issue 143 above). The one pairing lost
there was of a stroke 0.042 mm in radius with a circle whose edge is 0.17 mm from it, which
the larger arc reached and the true circle does not. The sheets are `dd11a`, `dd11b`,
`dd12`, `dd13r`, `dd13s`, `dd13t`, `dd16`, `dd20-1`, `dd50a` and `dd50b` at 0.24 point and
`sm1` (851), `wm20000` (663), `wm21000` (435), the three `wa22000` (862), `wm23000`,
`wm3500`, `wm3500k`, `wa10000`, `wa12000`, `wm90000`, `wm50000` and 18 sheets with 1 to 12
each at 0.12 point.

**The three checks on the 6,204 new circles.**

- *No polygon of the reference on it.* Reference `LINE`s and polyline segments with both
  ends within the circle's radius and 0.2 mm of its centre: none at 6,202. At one stroke on
  each of `wa10000` and `wa12000` there are 4 and 3: chords of a larger curve of the
  lettering layer that passes 0.17 mm away, beside the reference `CIRCLE` the fit is on.
- *The radius.* The file's circle is half a unit; the reference's is 1.03 to 2.0 units at
  all but five on `dd20-1` (the four arcs and a circle of r 0.334), so the file's is 0.53
  to 1.5 units under, the driver's
  truncation as the part above measured it on the larger circles. As a share of the
  reference radius the error is 52 per cent at the median at 0.24 point and 72 per cent at
  0.12: the radius of so small a circle in the file says only "one unit". The centre is
  0.050 mm from the reference's at the median at 0.24 point (0.095 at the 95th percentile)
  and 0.027 at 0.12 point (0.053): within a unit and a quarter, and no better or worse than
  the arc of two curves was (873 of the 1,831 nearer, 956 farther). The report counts a
  matched fit whose radius is under half its reference's as doubtful, and half a unit
  against 1.03 units or more is under half: that count goes from 1,045 to 6,695 (5,650
  more), and the doubtful among the matched from 1,715 to 7,365 (585 and 1,198 since
"The three scoring rules on the reader of 0.20.0", below, which asks the layout). The arc of two
  curves, at r 0.0557, was over half and was not counted, though it was no part of any
  circle in the file. A ratio of radii says nothing of a circle of one unit from this
  driver; the scoring would have to ask the driver's layout instead (a reference circle
  of 1 to 2 units is drawn in a box of one), which belongs with what issue 140 asks of the
  scoring and is not built here.
- *No other fit there.* No other fit has its centre within 0.1 mm at 6,192. The other 12
  are six pairs of the same circle drawn twice by the file (`dd13r` 2, `dd13t` 2, `wa10000`
  1, `wa12000` 1); the four pairs at 0.24 point were two arcs on one reference circle
  before and are two circles on it now, and the two at 0.12 point are new.

**Negatives, hand-built.** The 19 kinds above at 40 placements, 1,368 cells, with 0.19.0
and with the rule, at the default options. Three ways of writing: every point on the grid;
the driver's (curve ends on half units, the start on a whole unit); and the curves kept to
four decimals with only the start rounded, which is what the file shows.

- 40 cells change, and every one is the circle of four curves. Circles read of 2,880: 1,007
  before, 1,523 after. With only the start rounded, 31 or 32 of 40 placements at every
  half width tried but 0.75 units (the others are placements where the rounded start falls more
  than 0.51 of a step away); the circle of 0.75 units in half width, whose box is 1.5 units,
  stays as it was.
- Squares and hexagons with rounded corners, obrounds, C shapes open by half a unit, one
  unit or 60 degrees, ovals 5, 10 and 25 per cent longer than wide, and squares with rounded
  sides (handles of 0.62, 0.70 and 0.85 of the half width): the same count in every cell,
  before and after, at the default and at each smaller `minimumRadius`.
- The bound on roundness is what holds the last two. A first build asked only that the
  points be within what a quarter drawn as one curve leaves in millimetres, and read as
  circles ovals 5 and 10 per cent longer than wide and squares with rounded sides of 0.62 at
  half widths of half a unit and one unit (up to 32 of 40 placements), which are 0.001 to
  0.002 mm from a circle at that size. With the bound as a share of the radius none is.

**Checks.** `pdfprobe typed` over the synthetic pairs prints the same tables with the two
builds, and `pdfprobe digest` the same line for every synthetic PDF and for the 462 of the
paired folder: the digest is of `drawing()`, which this does not change, and no synthetic
PDF has a grid of a device and a stroke of this kind. Each guard of the rule has a
hand-built stroke that only it refuses, but one: no page was built on which an ellipse
takes a part of such a stroke, and that guard is tested on a plan put in that state by
hand.

**Limits.**

- One driver and one family of sheets: all 6,204 are from Acrobat PDFWriter 3.0J, with
  references from one CAD program. No other writer's stroke was found that the rule reads.
- The circle is half a device unit in radius, which is what the file has, and 0.5 to 1.5
  units under the drawing's. A caller gets a `CIRCLE` of r 0.021 or 0.042 mm, under
  `minimumRadius`: the option no longer bounds every fit from below where the page has a
  grid and the option `gridGapCircles` is on. That holds while `minimumRadius` is at its
  default or under it: a caller who raises it over the default is asking for no smaller
  fit, so it is then asked of this circle too, and a stroke whose circle is under it is
  left as it was read (the gap rule needs no such care: its circle is an arc the
  tolerances took, of which the option was asked). The doc comments of the two options
  say so.
- Four curves that are a circle from their end in a box of no whole number of steps, 1.5
  units say, are left as they were read, by intent: a driver that lays out in whole units
  cannot draw that box, so the grid does not say that the start was rounded, and the rule
  takes only what the grid explains. Such a stroke is a true circle with a stray start,
  and it is not read; none was found.
- At 300 to the inch the arc and the spline of a stroke become one entity. Where the
  painted path has more subpaths after it, the pieces that follow are numbered one lower
  than before (`p1:op70:2` becomes `p1:op70:1`). The driver's usual stroke is a path of
  one subpath, where nothing follows.
- A real stroke of four quarter curves round a circle of whole grid steps whose `m` stands
  up to half a step off its end is read as that circle. The driver's is the only one found.
- A circle of one unit drawn with something else in its subpath, or in more or fewer than
  four curves, is left as it was.
- One stray pen position off the page's grid turns this rule off for the page, as it does
  the gap rule.

**Not verified.** Lower values of `minimumRadius` were run with the baseline reader only,
not together with the rule. The unpaired files were not read with the rule. The OCCTSwiftIO
side (a closed edge 0.04 mm across from each such circle) was not run.

### A turn of 347 degrees on a page with no grid: two arcs, and why no grid is found (2026-12-27)

Issue 144, a study and no change to the reader. `el39.pdf` (Acrobat Distiller 5.0) has a
subpath of four curves that the reader reads as one `ARC` of 347.4 degrees at r 0.090 mm with
its ends 0.021 mm apart, and that the scoring pairs with a reference arc of 180 degrees. The
questions were whether it is a whole circle, why its page shows no grid, and what else of
the kind the pages with no grid hold.

**It is not a circle. It is two arcs.** The stroke, as the file has it:

```
270.96 185.211 m
... 270.72 184.971 c      (to the left end)
... 270.96 184.671 c      (to the bottom)
... 271.2 184.971 c       (to the right end)
... 271.02 185.211 c      (back to the top, one unit short of the start)
```

Every end is a whole number of steps of 0.06 point. The box is 8 steps wide and 9 high, and
the last curve ends one step (0.0212 mm) from the start, where the stroke has a corner of 45
degrees. The reference has, at the place, an `ARC` of r 0.1000 from 0 to 180 degrees about
(65.247, 114.309) and an `ARC` of r 0.1147 from 209.3 to 330.7 degrees about (65.247,
114.365), on one layer, `CONTINUOUS`: a lens, a half circle closed by a shallower arc. The
file draws the two in one subpath, two curves each. On a grid of 0.0212 mm a lens 0.2 mm
across is within the tolerance of one circle: the four curves fit r 0.0899 with the worst
point 0.0076 mm off, under the 0.01 allowed, so the search takes the whole run as one arc.
Asked in halves, curves one and two fit r 0.0981 over 166.7 degrees and curves three and
four r 0.0976 over 151.9, and the corner between the halves is 45 degrees. Closing this
stroke into a `CIRCLE` would be wrong; the reference arc of 180 degrees it is paired with is
one of the two it draws.

**Why no grid is found.** Not a stray position, not too few, and not coordinates off a
grid: all 11,065 pen positions of the page are on steps of 0.06 point. `PageGrid` takes the
greatest step, in thousandths of a point, that the differences of the positions are whole
numbers of. Along x every position is a whole number of steps (remainder 0). Along y the
grid sits 0.0505 point off: the file keeps three decimals, so 9,599 positions have the
remainder 0.051 and 1,466 have 0.050 (as 185.211 above, and 184.970 elsewhere), and the
greatest common step of numbers that differ by one thousandth is one thousandth. So the
page has "no grid" by a rounding of the writer's own offset.

It is the same on every one of the 121 Distiller sheets of the 173 in the paired folder
that show no grid: the remainders along y are 0.051 and 0.050 on each (the fewest positions
on one is 980). The 52 that show the step of 0.06 point have one remainder (0.028 on 48 of
them, 0.041, 0.059 or 0). `el23.pdf` and `en31.pdf`, whose real arcs of 352 to 354 degrees
the part on the driver's circles names, are among the 121. What that part says of the other
writers' pages, that they show no grid, is therefore too short for Distiller: 121 pages
have a grid of 0.06
point that `PageGrid` does not find.

A `PageGrid` that allowed each position one thousandth of a point off the step would find
0.06 point on those 121 pages. It is not built here, for two reasons. It changes no read
today: on the 121 sheets no subpath of curves alone ends more than nothing and no more than
0.51 of a step from its start, so neither grid rule would find a stroke. And a grid on these
pages would let the gap rule close a real ring with an opening of half a step should one
occur, on a writer whose rings are real: the gain is nothing and the risk is not nothing.
The defect of the grid search is issue 147. (Built since, more narrowly than a thousandth
of slack for each position; the next part has what was measured, and what the gap rule
then meets on those pages.)

**Census.** First pages of the 461 PDFs of the paired folder, the pages with no grid (159
files with a stroked subpath of curves alone; 171,345 such subpaths, 139,173 of them
Distiller's and 31,379 of MicroArts PDF Exchange). By the issue's terms, a run of curves
that is the whole of its subpath, read as one arc, with ends within 0.05 mm and a sweep of
330 degrees or more:

| sheet | stroke | the read | ends apart | what the reference has |
|---|---|---|---|---|
| `el39` | four curves | `ARC` r 0.090, 347.4 degrees | 0.021 mm | two `ARC`s, r 0.100 over 180 degrees and r 0.115 over 121.4: a lens |
| `el23` | four curves | `ARC` r 0.107, 336.8 degrees | 0.042 mm | one `ARC`, r 0.100 over 318.5 degrees, and a `LINE` of 1 mm beside it: a real open arc |

Two strokes, and neither is a circle. Wider, every stroked subpath of curves alone on those
pages whose ends are more than nothing and at most 0.05 mm apart (1,070), kept where the
circle through all its points sweeps 330 degrees or more (83):

- 4 are `CIRCLE`s already: five curves of 72 degrees from MicroArts PDF Exchange on
  `tr-pc1.pdf` and `tr47.pdf`, 359.1 degrees with ends 0.007 and 0.018 mm apart, which the
  closing test takes.
- The 2 of the table.
- 70 are Distiller's small lenses and teardrops of four or six curves, r 0.06 to 0.10 mm,
  on `ec02`, `en01`, `en30`, `en43`, `en45`, `en46`, `el06` and `el17`, and three larger
  ones on `dml30` and `dt71`: the circle through all their points is 0.010 to 0.33 mm off
  them, and they are read as two arcs, or as an arc and a spline. The reference has two
  `ARC`s at each one read by coordinates (`ec02`: r 0.080 over 180 degrees and r 0.167 over
  57; `en43`: r 0.094 over 180 and r 0.464 over 23; `en30`, `en45`, `el17` and `en01`
  likewise), or one arc of 318 degrees and its chord (`el06`). None is a circle.
- 7 are closed loops of five curves from MicroArts PDF Exchange on `c3000x.pdf`,
  `yo6000.pdf` and `hk60000.pdf`, 0.034 to 0.055 mm off their circle: the two loops of a
  figure 8 drawn as an outline, which the reference has as chords on its lettering layer.

So the pages with no grid hold no whole circle, drawn as one subpath, that ends near its
start and is read as an arc. A rule that closes by the gap alone would close `el23`'s real
arc and `el39`'s lens and gain no circle. Nothing is changed.

**The arcs of 330 degrees or more on those pages**, whole subpath or not, are 88 on the
paired sheets (79 Distiller's, 9 of MicroArts PDF Exchange): 77 are paired with one
reference `ARC` (of 318.5 degrees or more but `el39`'s), 2 on `dt71.pdf` with none, and 9
with two reference arcs of 180 degrees each. Those 9 are a defect of another kind, found
here and not changed (issue 148): on `ec02.pdf` (1), `ec41.pdf` (4) and `ec42.pdf` (4) a circle of r
0.55 or 1.08 mm is drawn as two strokes, each a half circle of two curves, and one of the
two has a straight curve of one step (0.06 point) at each end, so that the halves meet
exactly and the loop closes. The reader joins the two strokes into one `ARC` of 357.8 or
358.9 degrees of five curves: the straight curves at the ends are not on the circle, the
sweep falls short of the 359 degrees the closing test asks, and the read is an arc with a
gap of one step where the file has a closed loop and the reference a whole circle in two
halves (the strokes were read on one of `ec41.pdf`; the other eight are the same fit by
radius, sweep and pairing). It needs no grid to see: the chain ends where it starts.
(Corrected 2026-12-27, in the part on issue 148 below: all were read since. They are 19 on
seven sheets, not 9 on three: this census was of the pages with no grid, and ten more are on
`ec08`, `ec39`, `en48` and `es08`, where a grid was found. The rule built does ask the
grid, for the length of a step.)

**What the scoring could say of `el39`.** The fit is matched to the half circle with an
endpoint error of 0.185 mm on a radius of 0.09: one fit across two reference arcs. That is
the reader's limit at this size (the lens is inside the tolerance of a circle), not a
pairing fault, and a class "one fit over two reference arcs that meet at a corner" would
name it.

**Limits.** One family of sheets and two writers; first pages only. The 70 lenses were read
against the reference at one stroke on each of ten sheets, and the kinds were then counted
by the reader's plan for the stroke, not each by coordinates. The grid search with a
thousandth of slack was run as a diagnostic outside the package and is not in it.

### A fit on the arc its two ends are at (2026-12-27)

Issue 122: among the references a fit may have, the order of "A fit on two circles of the
reference" takes the greatest shared length, then the nearest circle among those within
0.1 mm of it, then the angles. For a short fit all three go by the fit's own centre and
angles, which are loose, and the arc whose two ends the fit's two ends are at loses to an
arc of a nearer circle. **This changes which reference a fit is matched with, and so the
count of references with no fit, the end errors and the doubt flags.** The number of
matched fits does not change, and the reader's output is the same.

**What was measured** (326 pairs, the pairing of 0.19.0: 261,653 fits, 249,849 matched,
116,821 references with no fit). 20,952 matched fits have two or more references to
choose from, and 16,266 of them an end error on one or more. For each, the choice of the
order as it was (before the parting step) was set beside the reference with the least end
error among the same candidates, with the end noise of 0.05 mm (`PDF.endNoise`) as the
line between ends that are at the fit's and ends that are not:

| The order's choice R, the least end error E | fits | of which the parting step already gives E |
| --- | --- | --- |
| E within 0.05 mm, R an arc past it | 309 | 237, and one moved elsewhere |
| E within 0.05 mm, R a whole circle | 61 | 56 |
| both within 0.05 mm | 6 | 2 |
| E past 0.05 mm, R taken by the nearer circle | 184 | 100 |
| E past 0.05 mm, R taken by the greater length | 51 | 4 |
| E past 0.05 mm, R a whole circle | 53 | 12 |
| the same end error on both (a copy) | 110 | |

All 309 of the first row are on Distiller sheets. Of the 4,686 fits with no end error on
any candidate (fitted circles, and fits on whole circles alone), the nearest circle has
the greatest shared length in 4,677; the other 9 (`es08.pdf` 8, `dml30.pdf` 1) take a
whole circle over a nearer arc of part of a turn, which is right.

**Read by coordinates**: more than 50 fits over 30 sheets and both Acrobat writers. In
the first row (22 read, with the named `en01.pdf` fits 68 to 71, 106 and 107) E is the
fit's own arc in 20: the fit's points are 0.01 to 0.05 mm off its circle against 0.14 to
0.18 for R, and the angles the fit is seen under from E's centre are inside E's. Two are
close calls (`es03.pdf` fit 285, 0.066 against 0.048 mm, and `es04.pdf` fit 514, 0.055
against 0.049): E is the arc of the neighbouring fit, and the parting step gives the fit
its first arc back. In the second row (7 read) E is right in 6 and one is not told. In
the third (5 read) the end errors differ by 0.001 to 0.04 mm and nothing says which is
right, so the order as it was is kept among such arcs. In the three rows with E past the
noise (9 read: `dd11a.pdf`, `dd11b.pdf`, `dd12.pdf`, `dd13` sheets, `dt44.pdf`,
`dml30.pdf`, `ec33.pdf` and two sheets with arcs of 356.5 degrees) the least end error is
not the better choice or nothing tells: an end error of 0.3 mm against 0.5 says that
neither is the fit's own arc. Of the cases the issue names, `en43.pdf` fit 244,
`en30.pdf` fit 732 and `en47.pdf` fits 1109 and 1317 have their own arc in 0.19.0
already, by the parting step.

**The rule.** Where one or more reference arcs have both ends within 0.05 mm of the
fit's two ends, the choice is among those arcs alone, by the order as it was (length,
then circle, then angles, then the file). Where none has, nothing changes. The parting
step takes, of two moves as much worse, the one with the smaller end error on the new
reference first.

**What ends within 0.05 mm do not show** (found in review, before any release). For a
fit or an arc not much longer than the noise, ends that near say little: a piece of
0.04 mm of a long arc has both its ends within 0.05 mm of both ends of any arc of 0.005
to 0.09 mm beside it, on a circle 0.03 mm away as well as on its own, and with the rule
as first written that tiny arc was the only one asked and the long arc the piece lies
on was dropped, which is what issue 110 was about. Built by hand (pieces of 0.02, 0.04,
0.08 and 0.15 mm, three tiny arcs, both orders of the file), all 18 cases went to the
tiny arc. Of the 78 fits the rule moved, the fits are 0.069 to 10.5 mm long with a
median of 0.174, and the arcs taken 0.063 to 10.5 mm with a median of 0.189: 4 fits and
4 arcs are under 0.1 mm, 11 and 11 under 0.15, so a bound on the length alone would
give up 5 to 11 of them. What tells the 78 apart is the fit's points: in all of them
the arc taken is on the circle the fit's points are nearest of all its candidates
(13,754 of the 13,802 fits that have a choice and an arc with ends that near; 39 are
within 0.01 mm of the nearest and 9 farther), though the nearer circle by centre and
radius is another. So an arc is the fit's own by its ends only where three things hold:
its two ends are within 0.05 mm of the fit's; the fit's points are no farther from its
circle than from the nearest candidate's by more than 0.01 mm
(`PDF.ownCircleTolerance`); and more than half of the arc is under the fit and more
than half of the fit within the arc, as seen from the arc's centre, which a tiny arc on
the fit's own circle fails. A reference `ARC` of a whole turn, whose two ends are one
point, is not asked. **On the 326 pairs this changes no fit**: the table with the bound
is that without it, row for row, so the hand-built cases do not occur there and the 71
smaller end errors are all kept.

**Orderings tried**, each against 0.19.0 on the 326 pairs (fits whose reference or end
error changes; the number matched is 249,849 in every row):

| Ordering | changed | end error smaller | larger | gained | lost | same | references with no fit | sharing | under half along | radius flag |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0.19.0 | | | | | | | 116,821 | 216 | 502 | 1,045 |
| among arcs with ends within 0.05 mm (taken) | 78 | 71 | 0 | 5 | 2 | 0 | 116,804 | 192 | 483 | 1,062 |
| among arcs within 0.05 mm of the least end error, where that is within 0.05 | 74 | 67 | 0 | 5 | 2 | 0 | 116,804 | 192 | 484 | 1,062 |
| the least end error, whatever it is | 351 | 194 | 3 | 46 | 0 | 108 | 116,807 | 253 | 484 | 1,067 |
| the least end error among those with three quarters of the greatest length | 342 | 154 | 80 | 0 | 0 | 108 | 116,840 | 250 | 512 | 1,070 |
| the parting tie-break alone | 0 | | | | | | 116,821 | 216 | 502 | 1,045 |

The least end error whatever it is moves 108 fits between copies of one arc, which is
the order of the file given up, and leaves more fits sharing a stretch than before
(253 for 216); with a share of the length first, 80 end errors grow, 74 of them by more
than 0.1 mm. Neither is taken. The second row differs from the first by four fits and
was not read apart from it.

**What the rule changes.** 78 fits have another reference, all on Distiller sheets
(`en01.pdf` 33 with a smaller end error, `el23.pdf` 12, `en02.pdf`, `en50.pdf`,
`es17.pdf` and `el34.pdf` 4 each, `et05.pdf` 3). 71 end errors are smaller, by 0.031 to
5.3 mm with a median of 0.12, and 57 by more than 0.1; none is larger. Five fits that
were on a whole circle have an arc with an end error of 0.022 to 0.047 mm. Two fits
lose their end error: `es09.pdf` fits 622 and 844 were paired with their own arc and
the arc before it as one (end error 0.138 and 0.135 mm, which is the neighbour's
length), and with the fit beside each now on its own arc, the parting step moves them
to the whole circle that fit left. Both were wrong before and are wrong after; the next
part gives them their own arc. End errors over 0.05 / 0.1 / 0.5 / 1 / 5 mm: 18,597 /
6,679 / 1,586 / 792 / 136 before, 18,525 / 6,612 / 1,583 / 789 / 135 after. The radius
flag rises by 17 because a fit that leaves a wrong arc of about its own radius for its
own arc of twice it is flagged, as the other fits of those symbols are.

**Where the earlier figures move.** References with no fit 116,821 to 116,804. Fits
that share a stretch ("What "matched" does not say", "Two fits on one reference") 216
to 192, and those under half along their reference 502 to 483.

**What the order was built for** (issue 110). The tests of "A fit on two circles of the
reference" pass unchanged: a fit beside a small circle and a large one, the pieces of a
long arc, a whole circle over two halves, a tie in length. A piece of a long arc that
is itself well over the noise in length has its end error on that arc as large as the
arc is long, and a short arc beside it is taken only where both the piece's ends are
within 0.05 mm of the short arc's. That alone does not make the piece the short arc
where either is little longer than the noise; the part above on what ends do not show
has the bound that was added for it. One test of the pairing was rewritten: it gave a fit an
arc with its own ends and a radius 0.0005 mm off beside a longer arc of its exact
radius, and asked for the longer as the nearer circle; the arc with the fit's ends is
now taken, and the test asks the same of an arc a degree longer at each end.

**Tests** (`ArcOwnEndsTests`, arcs written by hand): a short fit between an arc of a
nearer circle and its own arc, in both orders of the file; six such fits in every order
of the fits; an arc with the fit's ends before a nearer whole circle; a piece of a long
arc beside a shorter arc with nearer ends, which keeps the long arc, and the same piece
beside an arc with its own ends, which it takes; and two moves of the parting as much
worse, of which the one with the smaller end error is made. Each fails on the order as
it was. For the bound: pieces of 0.02 to 0.15 mm of a long arc beside a tiny arc of a
circle 0.03 mm away, which keep the long arc; an arc under half the fit's length on
the fit's circle, which is not taken for the fit's own; and an `ARC` of a whole turn
0.005 mm off beside a `CIRCLE` under the fit, which has it. Each fails without the
bound.

**Checks.** `digest` is byte-identical with 0.19.0 over the 326 PDFs, and no column of
the fit differs in the table. With the fits of every pair reversed the sorted tables
are identical. `arc-misses` twice gives the same bytes.

### Arcs laid end to end, covered as seen from their centre (2026-12-27)

Issue 134: a single reference arc is asked of a fit from the arc's own centre ("A fit
along its reference arc, seen from the arc's centre"), and arcs laid end to end
("Reference arcs laid end to end") were still asked by the fit's own angles: a fit
covered an arc of a chain where more than half of the arc was within the angles the fit
has about its own centre. A short fit with a loose centre has two or three times the
angle it is seen under, and a fitted circle has every angle, so either could be given
an arc it is only beside. **This changes which reference a fit is matched with**; it is
measured against the part above, with that part's rule in. The number of matched fits
does not change, and the reader's output is the same.

**Measured first** (326 pairs, the pairing of 0.19.0). 1,068 fits are offered arcs laid
end to end as one and 928 are matched with them: 436 arcs on arcs that stay open, 19
arcs and 472 fitted circles on arcs that close a circle, and one fitted circle on two
arcs that do not quite close. Seen from the arcs' centres:

- No fit has under half of itself along its chain.
- All 473 fitted circles are seen under a whole turn: the case of the issue's title, a
  fitted circle beside the joint of two arcs that takes both, is not on these sheets.
- Six fits are matched with a chain one of whose arcs is not half under the fit as seen
  from that arc's centre. All six were read. `es09.pdf` fits 622 and 844 (0.22 mm
  radius, 45 degrees) are their own arc with the arc before it, which belongs to the
  fit beside them: end errors 0.138 and 0.135 mm. `es16.pdf` fit 1831 (7.47 mm, 28
  degrees, the fit of "A fit on the circle of its reference" whose reference's centre
  is 0.42 mm away) has its own arc and a piece of 0.2 mm after it: end error 0.193 mm.
  `ef57.pdf` fit 466, `tr217c.pdf` fit 432 and `es06.pdf` fit 1081 have their own arc
  and a piece of 0.035, 0.013 and 0.07 mm at its end that they stop short of.

**The rule.** An arc of a chain is covered where more than half of it is within the
angles the fit is seen under from that arc's own centre (`PDF.ArcStretch.span`, the
walk that `lies` makes). The three cases of `lies` do not all carry over, and the two
that do not were measured:

| Cover asked from the arcs' centres | fits with another reference | end error smaller | larger | gained | references with no fit |
| --- | --- | --- | --- | --- | --- |
| by the fit's own angles (the part above) | | | | | 116,804 |
| more than half of the arc (taken) | 8 | 4 | 0 | 4 | 116,802 |
| ... or all of the arc but 0.05 mm, no farther than that from the fit | 21 | 1 | 16 | 4 | 116,783 |
| ... or, for a reference placed off, half by the fit's own angles | 5 | 3 | 0 | 2 | 116,803 |

The second case of `lies` takes a piece shorter than the noise of an end into the
chain: 19 references more have a fit, and the end the fit is measured to moves 0.02 mm
away from the fit's own on 16 fits. It is not carried. The third case asks the fit's own
angles where the arc is within the on-circle tolerance of the fit along its circle,
which an arc beside the fit's own is: with it three of the eight below stay as they
are (`es09.pdf` 622 and 844 on a whole circle, `tr217c.pdf` 432 on its piece). It is
not carried either. A fit on a reference placed off still has its single arc by `lies`.

**What changes**: eight fits, all read. `es09.pdf` 622 and 844 have their own arc
alone (0.029 and 0.023 mm, for 0.138 and 0.135 in 0.19.0), and the same arcs of two
more groups of that symbol, which the part above had left on a whole circle, have
theirs (0.026 and 0.032 mm). `es16.pdf` 1831: 0.193 to 0.024 mm. `ef57.pdf` 466: 0.040
to 0.017. `tr217c.pdf` 432: 0.059 to 0.051. `es06.pdf` 1081: 0.042 to 0.038. No end
error is larger. 920 fits are matched with a chain after it. Fits sharing a stretch
192 to 184, references with no fit 116,804 to 116,802, end errors over 0.05 and 0.1 mm
18,525 and 6,612 to 18,524 and 6,611.

**Read besides**: 29 of the 920 that keep their chain, by coordinates: five on each of
the kinds above for each writer that has them (21), and the eight whose least covered
arc is covered least (54 to 61 per cent of it under the fit; a fit of 229 to 250
degrees on two arcs of 143 or 161, which it does cover and falls short of at one end,
so its end error of 0.23 to 0.82 mm is the reader's). In all 29 the chain is the fit's
reference.

**Tests** (`ArcChainCoverTests`, written by hand): a fit of 0.12 mm radius through the
ends of the second of two arcs of 25 degrees on a circle of 0.36 mm, which by its own
angles covers both and from their centre is on the second, in both orders of the file;
three such fits and a fit that does cover two arcs, in every order of the fits; a
fitted circle of 0.05 mm at the joint of two quarter arcs, which has the one it is on,
and a circle about the centre of two halves, and one 0.05 mm off it, which has the
reference's circle; and the cover asked of each arc apart. The first three fail on the
cover by the fit's own angles.

### The scoring on sheets laid out in device units (2026-12-27)

Issue 140: on a sheet a driver laid out in whole device units a whole circle is drawn in
a square box of an odd number of units, at a radius of `k - 1/2` units, where `k` is the
reference's radius in units with its fraction dropped or rounded ("Circles a driver laid
out in whole device units"). The reader has the circle the PDF draws. The scoring read
the half unit to a unit and a half as the reader's error, and paired some rings with the
next reference circle in. **This changes which reference six fits are matched with**; it
is measured against the part above, with both rules above in. The number of matched fits
does not change, and the reader's output is the same.

**The step and the layout.** `PDF.Page.deviceStep` is the step the reader's `PageGrid`
finds for a page, in millimetres on the paper, and `compareArcs` takes it as
`deviceStep:`. On the 326 pairs a page has a step on 168 sheets: 103 of PDFWriter's at
0.0423 mm and 13 at 0.0847, and 52 of Distiller's at 0.0212. It has none on 121 of
Distiller's and on the 37 of the other writers. With a step, the sheet's whole turns of
curves (fitted circles from curves; a circle from chords is not drawn in the driver's
box, and `2120.pdf`, `h15a.pdf` and `h15b.pdf`, whose circles are chords, do not follow
it) show a layout where there are five or more and four in five are within 0.06 unit of
a whole number of units and a half (`PDF.DeviceLayout`). The writer's name is not asked.
Which rule the sheet follows is read from the turns that have one reference circle to be
paired with (a circle the reference draws twice is one): a reference over half a unit
above `k` can only be the fraction dropped, one under `k` only the nearest unit. Radii
are counted and not turns, since five equal holes are one sample: the turns at a half
unit must be of three different radii for the sheet to show a layout, and a rule is
taken where turns of three different radii say it and more say it than say the other;
otherwise a reference that either rule allows is taken. A reference radius may be 0.05
unit past either end of the range a rule allows (`DeviceLayout.atBoundary`): one of
exactly `k` units computes as a hair under, and a placement's scale leaves as much (a
turn of 2.5 units on a reference of 2.955 on two sheets).

| | Sheets with a step | showing a layout | fraction dropped | nearest | either |
| --- | --- | --- | --- | --- | --- |
| Acrobat PDFWriter | 116 | 82 | 70 | 0 | 12 |
| Acrobat Distiller | 52 | 3 | 0 | 2 | 1 |

(As first written, one turn decided the rule and turns were counted: 81 and 1 for
PDFWriter, and four Distiller sheets, 3 nearest and 1 either. Eleven of PDFWriter's
went from the fraction dropped to either, `en07.pdf` from nearest to either, and one
Distiller sheet with turns of under three radii shows no layout now. No pairing
changed by it.)

The 34 of PDFWriter's with a step and no layout have under five whole turns of curves,
or circles from chords. Of the 52 of Distiller's, 48 have 0.11 to 0.77 of their whole
turns at a half unit, so their pen positions lie on a grid and their circles do not:
the 44 Distiller sheets the census of the part named above counted as laid out are for
the most part not among the 52 that `PageGrid` finds a step on (it finds none on 121
of Distiller's 173 sheets, issue 147), and are scored as before. So the radius error in
units is reported on 168 of the 326 sheets and the layout on 86, 82 of them
PDFWriter's. That is a limit of this change.
(Since, 2026-12-27: with the grid of "The grid of a page whose offset falls on half a
thousandth" below, a step is found on all 173 of Distiller's sheets, so on 289 of the 326,
and a layout on 114. That part has what the scoring then reports.)

**(a) The radius error in units.** `ArcMatch.radiusErrorSteps` has it for every fitted
circle on a whole circle of the reference where the page has a step (26,609 fits), and
`ArcMatch.followsLayout` says whether a whole turn of curves is drawn as the sheet's
layout draws its reference. On the 85 sheets 20,288 whole turns of curves are matched
with a whole circle, and 20,197 follow the layout: 17,569 of PDFWriter's 17,573, and
2,628 of 2,715 on the three Distiller sheets. Their radius error is -1.46 to 0.00 units
with a median of -1.03. Of the 91 that do not, 87 are on those three Distiller sheets
(`en07.pdf` 53, `es07.pdf` 25, `es20.pdf` 9) and are circles not drawn at a half
unit. The four of PDFWriter's are read below. (`to20000r.pdf` and `to20000s.pdf` have
one turn each of 2.5 units on a reference of 2.955, 0.045 unit under what the fraction
dropped allows: they follow, by the 0.05 unit allowed at the end of a range.)

**(b) The reference circle the layout gives.** Of the reference's whole circles about
one centre, within the on-circle tolerance, those the layout does not give for a turn's
radius are left out where it gives one. Six fits change, and nothing else but the flag
of the six fits beside them: the six of the issue, one stroke of 0.6358 mm (7.5 units)
on `dd13r.pdf`, `dd13s.pdf` and `dd13t.pdf`, twice on each, at (94.955, 146.940) and
(123.234, 146.940). Each was paired with the reference circle of 0.6253 mm (radius
error +0.010 mm) that the ring of 0.5512 mm inside it has too, and is now paired with
the one of 0.7504 mm (8.86 units: -0.115 mm, -1.36 units), which had no fit. All
twelve follow the layout and none shares its reference. References with no fit 116,802
to 116,796; fits sharing a stretch 184 to 172; any flag 1,687 to 1,675.

The preference acts only where the layout says which circle: exactly one of the
circles about the centre follows it, and the one left out neither follows it, within
the 0.05 unit, nor has the turn's own radius within 0.06 unit, as the reference of an
accurately drawn circle has. As first written it left out every circle that did not
follow where any did, so a ring's own circle a hair under `k` units, or an accurate
circle's, lost to a circle half a unit out that happened to follow; built by hand that
gave the wrong circle, and on the pairs it changed no pairing.

The issue counts ten such turns. The census before the change, over every sheet with a
step, has eleven whole turns at a half unit that neither rule allows: those six, two
on `dd16.pdf`, two on `tm5000.pdf` and one on `en59.pdf`, a Distiller sheet that shows
no layout (43 of its 100 whole turns are at a half unit) and so is not among the
sheets or the counts above. The other five were read and are not a choice between two
circles the fit may have:

- `dd16.pdf`, a turn of 19.5 units (1.652 mm) about (250.549, 87.649) on a reference
  circle of 1.5634 mm, and one of 4.5 units (0.382 mm) about (41.867, 95.574) on one of
  0.3127 mm. The reference has the circles the layout gives, of 1.7510 and 0.5003 mm
  about the same centres, and the fits are 0.21 and 0.203 mm from them at the farthest
  point, their centres being 0.07 and 0.085 mm off: past the on-circle tolerance of 0.2
  mm, so they are no candidates and the layout has nothing to choose. These two are
  still paired with the wrong ring. Left as it is: the tolerance is what says a fit is
  on a circle at all.
- `tm5000.pdf`, two turns of 1.5 units (0.064 mm) on reference circles of 3.55 units
  (0.150 mm), the only circle in reach of each: two units inside, which neither rule
  gives. Not explained.
- `en59.pdf` (Distiller, the nearest unit), a turn of 18.449 units on a reference of
  18.499: an accurate circle that is near a half unit by chance, 0.001 unit outside
  what the rule allows.

**(c) The radius flag.** The doubt flag `r` (a radius over twice or under half the
reference's; `ArcMatch.radiusIsDoubtful` in the library, which `pdfprobe` asks) is not
raised for a turn that follows the layout. The case it is for is the driver's circle of
one unit: drawn at half a unit for a reference of 1 to 2 units, a quarter to a half of
its radius, `k` being 1. **On these sheets with the reader of 0.19.0 that changes no
count**: the reader has no such circle as a whole turn yet (issue 139, below), and no
turn that follows is past the bound, the smallest ratio among them being 0.512 (1.5
units for a reference just under 3), so the flag stays at 1,062.
What the layout does explain is the wider band of the summary: 18,100 of the 20,195
have a radius outside 0.8 to 1.25 of their reference's, and the summary of `arc-pairs`
now says so in a line of its own. The 484 fits with the flag on PDFWriter's sheets are
not whole turns: 478 are arcs of 120 degrees and 0.66 units on reference circles of
between 1 and 2 units (median 1.48), the circle of one unit that the reader does not
yet read as a circle (issue 139), where the flag is right.

**New columns** of `arc-pairs --table`, after `doubt`: `step` (the page's device step
in mm on the paper, empty for none), `layoutRule` (`truncated`, `nearest` or `either`,
empty where the sheet shows no layout), `radiusSteps` (the radius error in steps of a
fitted circle on a whole reference circle) and `layout` (1 for a whole turn of curves
that follows the layout, 0 for one that does not, empty for any other fit). The thirty
columns before them are byte for byte those of the table without the change but in the
six rows above and the six beside them.

**Tests** (`ArcDeviceLayoutTests`, written by hand): the rule a sheet shows, from turns
whose references are over the whole number, under it, both and too few; what each rule
makes of a reference radius; a sheet of four rings and a symbol of two rings about one
centre, drawn at 7.5 and 6.5 units for references of 8.86 and 7.39, in which each ring
has its own circle in five orders of the fits and both orders of the file, and a step
of 0 gives the comparison made without one; the same sheet 1.07 times the size,
which shows no layout and is paired as with no step; a ring with only the wrong
circle in reach, which keeps it and does not follow; a ring whose reference is exactly
`k` units or 0.04 either side, with a circle half a unit out about the same centre,
which keeps its own; an accurately drawn circle beside a circle the rule gives, which
keeps its own; sheets of the nearest unit and of either rule through the comparison; a
circle from chords, which is not asked the layout and does not show one; radii counted
and not turns; `PDF.Page.deviceStep` on pages written by hand with a grid and without
(`PageDeviceStepTests`); and circles of half a unit for
references of 1.03, 1.5 and 1.99 units, which follow, are under half their reference's
radius and are not doubted, where with no step, or for a reference of 2.2 units, they
are.

**Checks, for the three parts of this date together** (0.19.0 against the tree with all
three): `digest` over the 326 PDFs is byte-identical, and no column of the fit differs
in the table. Matched 249,849, on a reference point 7,844 and unmatched 3,960 are the
same; references with no fit 116,821 to 116,796; 90 fits have another reference or end
error (77 end errors smaller, none larger, 7 fits leave a whole circle for an arc, 6
rings change circle); sharing 216 to 172, under half along 502 to 483, the radius flag
1,045 to 1,062, any flag 1,715 to 1,675. With the fits of every pair reversed the
sorted tables are identical. `arc-misses`, which is given the step too, writes the same
bytes twice (116,796 misses, 261,653 fits). `typed` on the 364 synthetic pairs writes
the report and the three tables of 0.19.0, byte for byte. With `--dashes merged` the
fits and their pairing are those above, what comes from dashes is the same (2,185
circles and arcs, 2,147 matched, the table of them byte-identical), and the references
with no fit and none from dashes go from 114,734 to 114,709.

**Not verified.** One family of sheets and one CAD program's references, as in the
parts above. The fits read by coordinates are those named in the three parts (more than
50, 37 and 11); the classes and the counts are by script. The rule of the nearest unit
rests on two Distiller sheets. The one-unit circle is tested on arcs written by hand
and not on a sheet, the reader of 0.19.0 having none as a whole turn; the next part
has it on the sheets, with the reader of 0.20.0.

### The three scoring rules on the reader of 0.20.0 (2026-12-27)

The three parts above were measured on the reader of 0.19.0. The reader of 0.20.0 reads
the driver's circle of one device unit ("The driver's circle of one device unit, read
from where its stroke ends"), which is the case the radius flag of the part above was
built for and had no sheet for. This part has the same rules, with the bounds found in
review, on that reader: **the figures of the scoring from here on are these.**

| 326 pairs, no layer excluded | 0.20.0 | With the three rules |
| --- | --- | --- |
| Fits, matched, on a reference point, unmatched | 265,950, 254,145, 7,844, 3,961 | the same |
| Reference circles and arcs with no fit, of 364,776 | 112,527 | 112,502 |
| Matched arcs with an end error | 182,072 | 182,079 |
| End error over 0.05, 0.1, 0.5, 1, 5 mm | 18,593, 6,675, 1,586, 792, 136 | 18,520, 6,607, 1,583, 789, 135 |
| Sharing a stretch of their reference | 216 | 172 |
| Under half along their reference | 502 | 483 |
| A radius over twice or under half the reference's | 6,695 | 585 |
| Any flag | 7,365 | 1,198 |

**Which reference.** The same 90 fits as on 0.19.0 have another reference or end error,
row for row: 77 end errors smaller, none larger, 7 fits leave a whole circle for an arc,
and the six rings of the `dd13` sheets have their own circle. No one-unit circle changes
its reference.

**The one-unit circles.** The reader of 0.20.0 has 6,204 fitted circles of half a unit
that 0.19.0 did not have, on 41 sheets, and 6,132 are matched. 6,127 of them follow
their sheet's layout: drawn at 0.5 unit for a reference of 1.03 to 1.92 units, which is
`k` = 1, on 40 sheets (4,297 at 0.0423 mm to the unit and 1,830 at 0.0847; 6,114 on
sheets that show the fraction dropped and 13 on sheets where either rule is taken).
Each is under half its reference's radius and was flagged; none is now. That is the
whole of the change in the flag: 6,695 less 6,127 is 568, and the 17 of "A fit on the
arc its two ends are at" make 585. On PDFWriter's sheets the flag goes from 6,136 to 9.

Five matched circles of half a unit do not follow, all on `dd20-1.pdf` (0.0847 mm to
the unit, either rule), and keep the flag. One is on a reference circle of 3.94 units
(radius error -3.44 units, at (175.556, 50.165)); four are on reference arcs, not
whole circles, of 2 to 4.2 units (ratios 0.118 to 0.253, at (261.408, 60.156),
(242.697, 61.680), (251.926, 60.156) and (107.569, 49.572)). None is the driver's
drawing of its reference: a circle of one unit is drawn for a reference of 1 to 2
units, and these are small circles within reach of something larger, which is what
the flag is for. 72 circles of half a unit have no reference at all.

**The layout.** The sheets are those of the part above: a step on 168, a layout on 85
(PDFWriter 82: 70 the fraction dropped, 12 either; Distiller 3: 2 the nearest unit, 1
either). 26,416 whole turns of curves are matched with a whole circle there and 26,324
follow the layout (PDFWriter 23,696 of 23,701; Distiller 2,628 of 2,715), with a radius
error of -1.46 to 0.00 units and a median of -1.15. Of the 92 that do not, 87 are on
the three Distiller sheets, and five on PDFWriter's: two each on `dd16.pdf` and
`tm5000.pdf`, read in the part above, and the one of `dd20-1.pdf`. The radius error in
units is given for 32,737 fits. 24,227 of the turns that follow have a radius outside
0.8 to 1.25 of their reference's.

**Checks**, on the tree with the three rules against 0.20.0, all with one binary.
`digest` over the 326 PDFs and over the synthetic pairs is byte-identical, and the
thirty columns of the table before the four new ones differ only in the rows counted
above (90 with another reference or end error, 6,127 in the flag alone, 28 in the
sharing or the share along). With the fits of every pair reversed the sorted tables
are identical. `arc-misses` writes the same bytes twice (112,502 misses, 265,950
fits). `typed` on the 364 synthetic pairs writes the report and the three tables of
0.20.0 byte for byte. With `--dashes merged` the fits and their pairing are those
above, the table of what comes from dashes is byte-identical, and the references with
no fit and none from dashes go from 110,440 to 110,415.

**Not verified.** One family of sheets and one CAD program's references. The five
circles of `dd20-1.pdf` were read from the table (centre, radius, reference radius)
and not in the PDF. The layout is reported on 85 of the 326 sheets: `PageGrid` finds
no step on 121 of Distiller's 173 (issue 147), and those are scored as before. (Since,
2026-12-27: that grid is found, in the part below, which has the counts with it.)

### The grid of a page whose offset falls on half a thousandth (2026-12-27)

Issue 147, which the part above left open: `PageGrid` found no grid on 121 of Distiller's
173 paired sheets, though every pen position on them is on steps of 0.06 point. This part
has the rule as built, what it finds and does not find on every page measured, and what the
two grid rules then meet on the sheets that gain a grid. The baseline is 0.20.0. **Outcome:
the grid is found on all 173; four more pages gain one, all Distiller's of the same family
(the three later pages of `dt71.pdf` and one unpaired sheet), so 125 of the 2,426 pages
measured; no page loses one or changes its step; and no fit, entity or pairing changes on
any of them.** The grid is not behind an option: on a page not measured it can let the two
grid rules read a stroke they did not, and `gridGapCircles: false` is what turns them off.

**The cause, confirmed on every sheet.** For each first page of the 326 pairs, the divisor
of the differences of the pen positions along x alone, along y alone and of the two
together, in thousandths of a point:

| Writer | Sheets | x alone | y alone | together (the step of 0.20.0) |
|---|---|---|---|---|
| Acrobat PDFWriter (3.0J on 85 sheets, 4.0 on 31) | 116 | 120 or 240 | the same | 120 on 103, 240 on 13 |
| Acrobat Distiller, one remainder along y | 52 | 60 | 60 | 60 |
| Acrobat Distiller, two remainders along y | 121 | 60 | 1 | 1: no grid |
| MicroArts PDF Exchange | 35 | 1 | 1 | 1 |
| PDF-XChange, Ghostscript | 2 | 1 | 1 | 1 |

On each of the 121 the positions along y have, of a step of 60, the remainders 50 and 51
and no other (980 positions on the sheet with the fewest, 11,057 at the median, 50,018 on
the one with the most), and along x the remainder 0 alone. The 52 have one remainder along
y: 28 on 48 of them, 41, 59 or 0 on the others. The 173 are of three versions of the
writer: Distiller 5.0 (151 sheets, 102 of them among the 121), 17.0 (20, 18) and 10.1 (2,
1); the parts above call them all Distiller 5.0.

**Three rules were measured, and the least permissive is built.**

- *One axis exact* (built). Where the divisor of the two axes together shows no grid, the
  step is the divisor of one axis alone, where that is a grid by the bounds in force (0.01
  point to 0.09 mm, 32 positions) and every coordinate along the other axis has one of two
  remainders of it that are one thousandth apart. Two remainders a thousandth apart are
  what three decimals leave of an offset on half a thousandth; one remainder is a grid the
  divisor finds already; three, or two further apart, are positions off the step.
- *Both axes, by a search*: the greatest step for which the coordinates along each axis
  have one remainder or two a thousandth apart.
- *Both axes, one thousandth either way*: the same with three remainders in a row.

Pages that gain a grid, of all those measured (2,426: the 468 pages of the 461 PDFs in the
paired folder, the 364 synthetic pairs, and 1,594 pages of the unpaired folders, with 52
different producer strings among them):

| Rule | Paired sheets | Other pages of the paired folder | Synthetic pairs | Unpaired pages |
|---|---|---|---|---|
| One axis exact | 121, all Distiller's | 3 (the later pages of `dt71.pdf`) | 0 | 1, a Distiller 5.0 sheet of the same family |
| Both axes, by a search | the same 121 | the same 3 | 0 | 5: that sheet, and 4 pages of one file from Online2PDF.com |
| Both axes, one thousandth either way | the same 121 | the same 3 | 0 | 7: those 5, and 2 pages from PowerPoint 2013 |

No page loses a grid or changes its step under any of the three (347 pages had one: 119
of PDFWriter's and 57 of Distiller's in the paired folder, and 171 unpaired). The four
pages from Online2PDF.com are a false grid: 34 pen positions on 10 values of x and 6 of y
each, where a step of 0.05 point leaves two remainders along each axis by chance. The two
from PowerPoint have y on hundredths of a point with 2 or 4 positions of 89 and 169 eight
thousandths off. The rule built finds neither, since along x those pages have no divisor
that is a step, and finds every page the two wider rules find that is a real grid. The
synthetic pairs, written at full precision by cairo, LibreOffice and Quartz, stay without
a grid under all three.

The rule as built was run over the same 2,426 pages through `PageGrid.step` itself, and
gives the step of the first row on every one.

**Hand-built pages** (400 pages of each kind, of 32 to 1,000 pen positions, the offset of
the grid stepped by a ten-thousandth of a point across the half thousandth):

| Page | 0.20.0 | With the rule |
|---|---|---|
| Six decimals, at random | no grid, 400 | no grid, 400 |
| Three decimals, at random | no grid, 400 | no grid, 400 |
| x on 0.06 point, y at random to three or to six decimals | no grid | no grid, 800 |
| x on 0.06, y on 0.06 at an offset | 0.06 on the 364 with one remainder | 0.06 on all 400 |
| x on 0.24, y on 0.24 at an offset | 0.24 on 364 | 0.24 on all 400 |
| Both axes on 0.06 at the offset | 0.06 on 364 | 0.06 on 364: the 36 split along both are no grid |
| x on 0.06, y on 0.06 at an offset, one position in fifty 0.002 off along y | 0.06 on 111 | 0.06 on 117 |
| x on 0.12, y on 0.06 at an offset | 0.06 on 364 | 0.06 on 364 |
| x on 0.06, y on 0.03 at an offset | 0.03 on 364 | 0.03 on 364 |
| x on 0.06, y on 0.12 at an offset | 0.06 on 364 | 0.06 on all 400 |
| x one of two values a step apart, y on 0.06 at an offset | 0.06 on 364 | 0.06 on all 400 |
| x on 0.06, y to two decimals at random | 0.01, 400 | 0.01, 400 |

Each build was run on pages drawn afresh, so the row with the stray positions differs by
the draw: a page of that row has a grid where it happens to have no stray position, and
the rule adds none (a remainder 0.002 off is a third one, or is not a thousandth from the
other). Rows eight and nine are the limit of the rule: where the axis that is split lies
on a finer step than the other, the divisor of the exact axis is not a step of the split
one, and the page is left without a grid as before. The last row is the search as it has
been since 0.19.0 and is not this part's: a page whose coordinates are whole hundredths of
a point has a "grid" of 0.01 point, the finest step allowed (25 unpaired pages from
PowerPoint and Word have 0.01 or 0.02 so; issue 155).

**What the two grid rules meet on the 121 sheets.** Both ask that a stroke of curves alone
ends more than nothing and no more than 0.51 of a step from its start. On the first pages
of the 121, the stroked subpaths of curves alone whose ends are up to three steps apart
are 1,366. By the distance between their ends, in steps of 0.06 point:

| Ends apart | Subpaths |
|---|---|
| up to 0.97 | 0 |
| 0.98 to 1.02 (one step; a thousandth short or long where it is along y) | 125 |
| 1.40 to 1.43 (one step along each axis) | 256 |
| 1.98 to 2.02 | 109 |
| over that, to 3.05 | 876 |

So neither rule has a stroke to ask on those pages. With the scoring of 0.20.0, which
does not ask the page's step, `pdfprobe arc-pairs --detail --table` over the 326 pairs is
the same with the two builds, byte for byte: the table of 265,950 fits (80,805 circles,
185,145 arcs; 254,145 matched, 3,961 unmatched, 112,527 reference circles and arcs with no
fit), every line of the report, and the placements kept. No fit changes kind, so there is
none to read against the reference. (The scoring of 0.21.0 does ask the step; what it
reports with this grid is below.) The two strokes the part
above names stay as they were read: the lens of `el39.pdf` ends 0.93 of a step from its
start by the fit and one step in the file, and the open arc of `el23.pdf` two steps. The 70
lenses and teardrops and the 7 loops of that part's census end one step or more from their
start where they are on these pages; the loops are MicroArts PDF Exchange's, on pages with
no grid under any rule.

**What the scoring of 0.21.0 reports with this grid.** The scoring of 0.21.0 takes the
page's step (`PDF.Page.deviceStep`, which is `PageGrid`'s) and reads a layout from the
sheet's whole turns of curves ("The scoring on sheets laid out in device units" above). The
reader of 0.21.0 is that of 0.20.0, so this is measured against 0.21.0, with this change
alone (the rule of the next part off) and no change to any scoring rule:

| | 0.21.0 | with this grid |
|---|---|---|
| sheets with a step | 168 | 289 (all 173 of Distiller's) |
| sheets that show a layout | 85 (82 of PDFWriter's, 3 of Distiller's) | 114 (82, and 32) |
| whole turns of curves on a whole reference circle, on those sheets | 26,416 | 51,266 |
| of them drawn as the layout draws their reference | 26,324 | 50,185 |
| of them not | 92 | 1,081 |
| fits, circles, arcs | 265,950, 80,805, 185,145 | the same |
| matched, unmatched, reference with no fit | 254,145, 3,961, 112,502 | the same |
| doubtful among the matched | 1,198 | 1,198 |
| flag `r` (a radius over twice or under half the reference's) | 585 | 585 |
| flags `s` and `a` | 172 and 483 | the same |

128,766 rows of the table of fits change, all on the 121 sheets, and only in the four
columns of the layout: `step` on every one (0.0212 mm), `layoutRule` on 50,186,
`radiusSteps` on 33,848 and `layout` on 24,850. No fit is paired with another reference,
none gains or loses a flag of doubt, and the two lines of the report that differ are the
count of sheets laid out, for all writers and for Distiller. Of the 121 sheets 29 show a
layout: 25 by the nearest unit and 4 by either rule, none by the dropped fraction, which
is what the 3 of Distiller's that had a step before show (2 nearest, 1 either). On the 29,
23,861 whole turns follow the layout (their radius error is -1.05 to 0.02 units, 13,933
of them about one unit under and 6,394 about none) and 989 do not, with radii a tenth of a
unit off the half (6.6, 8.6, 13.4 and 10.6 units are 627 of them) and errors of a unit
under to half a unit over (issue 156). The 989 were counted from the table and not read in the file or
against the reference, and whether a layout by the nearest unit is what Distiller does,
as it is not a driver that draws in a box, was not asked here: the scoring's rules are
left as they are, and its flag `r` moves on no fit of these sheets.

**What the grid on these pages opens, and the guard.** A later rule that reaches one step
would meet the 125 (`en45` 21, `en27` 14, `en01` 14, `ec02` 11, `en43` 10 and sixteen more
sheets): 35 of one curve, 25 of two, 14 of four and 51 of six. Those of four and six
curves are the lenses and teardrops of two arcs that the part above read against the
reference at one stroke on each of ten sheets; they were not read again here, and none
may close. The
gap rule's reach of 0.51 of a step is that guard and is left as it is. One thing the
rounding costs it: a gap of half a step along y may be written 0.031 point long, which is
0.517 of a step and over the reach (issue 155), so on a page whose grid is found by this rule a
driver's half-step start along y could be refused. No such stroke is on these pages, and
the reach is not widened for it.

**Limits.**

- One family of sheets and, in effect, one writer: every page that gains a grid is
  Acrobat Distiller's (5.0, 17.0 or 10.1), from one family of drawings.
- The rounding is allowed for along one axis. A grid split along both, which an offset of
  half a thousandth along x and y would give, is not found; no page measured has one.
- The split axis must lie on the step of the other. A page with x on 0.12 point and y on
  0.06 with the rounding has no grid by this rule; none was found.
- A page whose positions take two values a thousandth apart along one axis and lie on a
  grid along the other has that grid, as a page with one value along an axis did before.
- The grid found changes no read today. It is used by the two grid rules, by the rule of
  the next part and, through `PDF.Page.deviceStep`, by the scoring (above).

**Not verified.** Why Distiller's grid sits half a thousandth off along y on these sheets
and not on the 52 (the offsets are 0.028, 0.041, 0.059 and 0 there) was not looked into.
The unpaired pages were measured for the step only; their typed read was not run with the
two builds. `digest` and `typed` are with the checks of the next part.

### A circle in two half strokes, one step short of the turn (2026-12-27)

Issue 148, which the part on issue 144 found and left: a circle that the file draws as two
half strokes was read as one `ARC` of 357.8 or 358.9 degrees. This part has every such fit
read by coordinates, where the decision sits, the rule as built
(`PDF.ArcFitting.bridgedCircles`, on by default), what it changes and the negatives. The
baseline is 0.21.0, whose reader is that of 0.20.0, with the grid of the part above.

**The fits: 19 on seven sheets, not 9 on three.** Every fitted `ARC` of the first pages of
the paired folder that sweeps 330 degrees or more (176) was listed with the distance between
its two ends. Those joined from more than one subpath whose ends are one step of 0.06 point
apart are 19, all on sheets of Acrobat Distiller 5.0:

| sheet | fits | radius of the fit (mm) | sweep (degrees) | the reference at the place | radius error |
|---|---|---|---|---|---|
| `ec02` | 1 | 0.5711 | 357.87 | two `ARC`s of 180 degrees, r 0.5755 | 0.8 per cent under |
| `ec08` | 2 | 0.7199 | 358.31 | two of r 0.7194 at each | 0.07 over |
| `ec39` | 3 | 0.6769 | 358.20 | two of r 0.6870 at each | 1.5 under |
| `ec39` | 3 | 1.3337 | 359.09 | two of r 1.3412 at each, about the same centres | 0.6 under |
| `ec41` | 2 | 0.5514 | 357.79 | two of r 0.5495 at each | 0.3 over |
| `ec41` | 2 | 1.0808 | 358.87 | two of r 1.0728 at each, about the same centres | 0.7 over |
| `ec42` | 2 | 0.5514 | 357.79 | two of r 0.5495 at each | 0.3 over |
| `ec42` | 2 | 1.0808 | 358.87 | two of r 1.0728 at each, about the same centres | 0.7 over |
| `en48` | 1 | 1.2292 | 359.01 | two of r 1.2321 | 0.2 under |
| `es08` | 1 | 1.0372 | 358.83 | two of r 1.0464 | 0.9 under |

The issue counted the nine of `ec02`, `ec41` and `ec42`, the sheets on which no grid was
found; the other ten are on sheets that had one. Each of the 19 was read twice: the
operators of its strokes, and every reference `CIRCLE`, `ARC`, `LINE` and polyline within
0.15 mm of its centre. The other 157 arcs of the list are not this: 140 end more than five
steps from their start, 13 are a run of 106 chords in two strokes on PDFWriter's sheets (at
the end of this part), and the four left are the lens of `el39`, the open arc of `el23` and
two arcs of `el15` and `en31` whose ends are four and five steps apart.

**The strokes.** All 19 are one figure. On `ec41.pdf`, about (61.970, 154.046) mm, in two
painted paths:

```
158.28 174.111 m                                   (P)
158.28 174.111 158.28 174.111 158.34 174.111 c     (to Q, one step along x)
159.18 174.111 159.9 174.771 159.9 175.671 c
159.9 176.511 159.18 177.231 158.34 177.231 c      (to R)
158.28 177.231 158.28 177.231 158.28 177.231 c     (to S, one step back along x)
...
158.28 177.231 m                                   (S)
157.44 177.171 156.78 176.511 156.78 175.671 c
156.78 174.771 157.44 174.111 158.28 174.111 c     (to P)
```

The first stroke goes from P to S round the right, the second from S back to P round the
left: a closed loop, to the last decimal. The first and the last curve of the first stroke
are one step long with their control points on their ends: what the grid of 0.06 point
leaves of a piece of the circle 2.2 degrees long. P and S are 0.0012 point off the circle
through the quarters (the square of a step over twice the radius), so the whole loop is
one circle of r 1.56 point to a fiftieth of a step. The same figure on the other sheets
has the pieces along y (`es08`: the halves are the upper and the lower), or a control point
one step past an end of the piece along its chord's line (`ec39` and `en48`, the larger
radii); nothing else varies. The reference has, at each, two `ARC`s of 180 degrees of one
radius about one centre, on one layer, and no `CIRCLE` of that radius: a whole circle in
two halves, which the scoring pairs as a circle (the 19 are "arc on a reference circle"
before, of 213).

**Where the decision sits.** Arc recovery takes, of the first stroke, the two quarters and
the piece at its end, and not the piece at its start (the joined arc starts at 270.2
degrees, at Q). `ArcJoining` joins that arc and the second stroke's into one run of five
curves from Q round to P, and asks `ArcRecovery.closed` of it: 359 degrees and ends within
twice the tolerance (0.02 mm). The run lacks the piece from P to Q, 0.0212 mm and 2.2
degrees at r 0.55 mm (0.9 at r 1.33), so it is an `ARC`, and the piece is left over as a
`SPLINE` 0.0212 mm long. The decision is in `ArcJoining.refit`, which has the points of the
arcs it joins and not the segments beside them; `Page+ArcPlan.swift` only calls it. Why
the search takes the last piece and not the first was not traced: `ArcRecovery.swift` is
under change in an open pull request and was not altered.

**The rule** (`Arcs/Page+BridgedCircle.swift`, the last stage of the plan). On a page that
shows a grid, an arc with no chord in it is a `CIRCLE` where

- the subpaths it has segments in make one closed loop as the file has them: every end of
  one is, to the last decimal, an end of one other (or its own other end), and they are one ring, not several;
- one segment of those subpaths, and only one, is not the arc's: a curve (`c`) that no arc
  and no ellipse took, of some length and no longer than one step of the grid and a
  thousandth of a point, with both control points within a thousandth of the line of its
  chord and no further than that reach past its ends;
- that piece runs from one end of the arc to the other: its two ends are the arc's two
  ends, the same points of the file;
- the arc is short of a whole turn, and by no more than 20 degrees (the bound of the gap
  rule).

The circle is the fit the arc had. The piece becomes its segment, so no entity is left
over: one `CIRCLE` where there were an `ARC` and a `SPLINE`.

**One piece, and why (the review before the pull request).** As first built the rule took
every free segment of the loop that was a straight `c` of one step, however many, and
bounded the sweep lacking by what they subtended together, which grows with each piece.
Hand-built on the strokes of `ec41`: with the piece replaced by three (one step out of the
circle, one across, one back: a notch one step deep; the same into the circle; and a spur
out and back along one line), the curve plan leaves three splines, the 90 degree joints
being corners, and that rule made one `CIRCLE` of all eight segments in each of the three,
so the notch was lost. The rule now takes one piece. All 19 fits of the pairs have exactly
one (the count of fits and of circles is the same with the two builds on every one of the
2,426 pages), and the three figures are the arc and three splines with the rule on, as
with it off. A V of two pieces of one step between two points one step apart, and two
pieces in one line, have a point off the grid and were not built: such a page shows a
finer grid, or none. With one piece that joins the arc's ends two things asked before are
no longer questions: its ends are points the circle was fitted over, within the fit's own
residual (0.005 mm at most on the 19), and the sweep the arc lacks is the angle between
its own two ends, which is what the piece subtends (0.998 to 1.006 of it on the 19), so
the bound of 1.1 times is gone. What is asked instead is that the arc is short of the
turn: a joined run that went more than once round would lack less than nothing.

**The bound, and what it lets through.** One step of the grid the page shows, 0.0212 mm on
these sheets, and the thousandth of a point is for a step along an axis whose grid three
decimals split (the part above), written 0.059 or 0.061. A piece that long cannot be told
from a piece of the circle by any coordinate: on a grid no control point fits between two
points one step apart. What says it is no flat is the operator: the file draws it with
`c`, in the stroke of the arc, where a flat is a straight segment. So the rule lets through
a real flat of one step that a writer drew as a `c` curve between the arc's two ends, and
nothing longer and nothing of more than one segment. On the three grids the sheets have
(0.06, 0.12 and 0.24 point) that flat is 0.021, 0.042 or 0.085 mm long. The 20 degrees
keep the rule to circles of 2.88 steps in radius or more (0.061, 0.122, 0.244 mm), where
the middle of the flat is 0.044 of a step inside the circle: 0.0009, 0.0019 and 0.0037
mm, and less as the radius grows (0.0002 mm at r 0.3 mm on the finest grid).

**Before and after, the 326 pairs.**

| | 0.21.0 with the grid above | with the rule |
|---|---|---|
| fits | 265,950 | 265,950 |
| circles | 80,805 | 80,824 |
| arcs | 185,145 | 185,126 |
| matched | 254,145 | 254,145 |
| circles on a reference point | 7,844 | 7,844 |
| unmatched fits | 3,961 | 3,961 |
| reference circles and arcs with no fit | 112,502 | 112,502 |
| doubtful among the matched, and the flag `r` | 1,198 and 585 | 1,198 and 585 |
| sheets with a step, and with a layout | 289 and 114 | 289 and 114 |
| circle on a reference circle | 71,814 | 71,833 |
| arc on a reference circle | 213 | 194 |
| circle on a reference arc | 39 | 39 |
| arc on a reference arc | 182,079 | 182,079 |

19 rows of the table of fits change, the 19 above, and no other: the shape, the sweep,
`segments` from 5 to 6, on 12 of them which of the two reference halves is listed, on 6
`along` in its sixth decimal, and `radiusSteps`, which the scoring gives a fitted circle
on a whole reference circle: the 19 are 0.48 of a step under to 0.38 over their
reference. One, on `ec02`, a sheet that shows a layout, is counted with the whole turns
that do not follow it (26.98 units in radius, no half unit), which are 1,082 with it. The radius, the centre, the residuals, the errors against the
reference and the flags of doubt of those rows are the same, and so are the placements
kept. The lines of the report that differ are those 19 fits' and the two that count the
whole turns on sheets laid out.

**The three checks on the 19 new circles.**

- *No polygon of the reference on it.* The `LINE`s within 0.15 mm of each centre are the
  centre lines of the figure, one to three at each, 1.6 to 264 mm long and through the
  centre; none is a chord of the circle, and there is no polyline.
- *The radius.* Within 1.5 per cent of the reference's at all 19 (0.0101 mm at most, half
  a step), over at 10 and under at 9; the centre is 0.002 to 0.024 mm from the
  reference's. These are not the driver's small circles: at 26 to 63 steps in radius the
  nearest whole unit is under one part in fifty.
- *No other fit there.* The fits within 0.1 mm of each centre are other circles of the
  figure: the ring of the other radius at `ec39`, `ec41` and `ec42`, an inner `CIRCLE` of r
  0.33 or 0.41 at `ec02` and `ec08`, larger arcs at `en48`, and none at `es08`. None is the
  same circle a second time.

**Negatives, hand-built.** Each cell at 40 placements on a page with the grid of 0.06
point split along y as the sheets have it, read with the rule off and on; the pieces and
flats are of 1, 2 and 5 steps at radii of 0.3, 0.55, 1.08, 2 and 5 mm, every point on the
grid unless said.

| figure | rule off | rule on |
|---|---|---|
| the file's two half strokes, pieces of one step as `c` | an `ARC` and a `SPLINE`, 40 of 40 at every radius | a `CIRCLE`, 40 of 40 |
| the same, pieces of two or of five steps | an arc and a spline (two arcs and a spline at five steps at r 0.3 and 0.55) | the same |
| the same, the inner control points at four decimals | as the first two rows (one arc at five steps and r 0.55) | as the first two rows |
| an arc of four curves, and its flat as a stroke of its own (`m`, `l`) | an `ARC` and a `LINE` | the same |
| a keyed hole: the arc, and three `l` round a slot in its stroke | an `ARC` and a polyline | the same |
| an arc of four curves with its flat as `l` in the same stroke, or closed by `h` | a `CIRCLE` | the same |
| the two half strokes with the pieces as `l` | a `CIRCLE` at one and two steps; at five, two arcs at r 0.3 and 0.55 and a circle above | the same |

Every cell with a straight segment reads the same with the rule off and on (75 cells of
40). The rule changes the first and the third row at one step, and no other cell. The
table was measured again with the rule of one piece, and is the same.

Three more figures, on the strokes of `ec41` and one built on the grid:

| figure | rule off | rule on |
|---|---|---|
| the piece replaced by a notch of three pieces of one step, out of the circle or into it, or by a spur | an `ARC` of five curves and three `SPLINE`s | the same (a `CIRCLE` of eight segments as first built) |
| the piece drawn as `l`, or the loop as one stroke closed by `h` over the step | a `CIRCLE`: arc recovery takes the straight segment (issue 153) | the same |
| the second stroke begun a thousandth of a point off along y, at the page's other remainder | an `ARC` of five curves and a `SPLINE` | the same |
| a loop through the eight grid points of a circle of 2.55 steps, r 0.105 mm on steps of 0.12 point, one piece of one step (22.6 degrees) | an `ARC` of four curves and a `SPLINE` | the same |

The second row is why no page can show the rule refusing a straight segment: where the
file has an `l` or an `h` of one step between the ends, arc recovery has taken it before
the rule runs, and the read is a circle with the rule off (issue 153, not this rule's).
The rule's own refusal is tested on the plan: the plan of the real strokes, asked of the
same paths with the free piece made a straight segment between the same points, makes no
circle.

**Checks.** Every page of the paired folder, of the synthetic pairs and of the unpaired
folders (2,426 pages) was read with the rule off and on: the fits, the circles and the
entities are the same in number on 2,419, and the seven that differ are the seven sheets
above, with 19 circles more and 19 entities fewer (the splines of the pieces). `pdfprobe
digest` over the paired folder prints the same 461 lines with the builds of 0.20.0, of
0.21.0 and this one (`drawing()` is not touched), and `pdfprobe typed` over the 364 synthetic pairs
the same report: no synthetic PDF has a grid.

**What the last two rows say of 0.20.0, which this part does not change.** A flat drawn
by `l` inside the stroke of its arc is a `CIRCLE` already, with the rule off: arc recovery
takes a chord into a run with curves where its middle lies within the tolerance of the
circle (0.01 mm), and the run then closes. Hand-built, one stroke of four curves and a
flat: a circle at flats of 1, 2 and 5 steps at every radius from 0.3 to 5 mm, at 10 steps
(0.21 mm) from r 0.55 to 5 and at 30 steps (0.64 mm) at r 5; an `ARC` and a `LINE` at 10
steps at r 0.3 and at 30 steps at r 1.08 and 2. So a D-shaped section whose flat is
shorter than about the square root of 0.08 times the radius, in millimetres on the paper,
is read as a whole circle, and was before. Whether that is wanted is a question about the
tolerance and not about this rule; it is issue 153 and is not changed here.

**Limits.**

- One writer and one family of sheets: all 19 are from Acrobat Distiller 5.0, with
  references from one CAD program. No other writer's stroke was found that the rule reads.
- A real flat of one step drawn with a `c` operator is read as part of the circle.
- The loop must close in the file to the last decimal, and the page must show a grid. The
  same figure on a page with no grid, or with its two strokes a thousandth apart, is the
  arc and the spline it was.
- The option turns this rule off and not the grid of the part above, which the two older
  grid rules ask as well. With `bridgedCircles` set to `false` the read is that of 0.21.0
  on every page measured, and not by construction.
- The circle's radius and centre are those of the arc's fit, over the five curves: the
  points of the piece are not fitted. They are within 0.005 mm of it on the 19.
- Where the piece comes before the arc in its painted path, the circle takes its piece
  number, one lower than the arc's was, and the pieces after it are one lower too.
- `pdfprobe` has no flag for the option (its `main.swift` is under change in other open
  pull requests); the figures with the rule off are those of a build of this tree with
  the option's default turned to `false`.
- The rule asks no smallest radius of its own. The arc it reads was asked
  `minimumRadius`, and the 20 degrees it may lack keep it to circles of three steps in
  radius or more.

**Not verified.** Each guard of the rule has a test that only it fails, but four. That the
subpaths are one ring and not several, and that the piece runs between the arc's ends,
follow from the others where the arc is one run round the loop with one segment left
over, and no stroke was built where they do not. A joined run of more than a whole turn
was not built either, nor a piece that an ellipse or a longer spline took. Why arc
recovery leaves the first piece out (above). The 13 `ARC`s of 356.5
degrees from 106 chords in two strokes, about (243.459, 58.166) mm on thirteen sheets of
Acrobat PDFWriter 4.0 (`mn71`, `mn72`, `oh70-1` and others), whose ends are 0.085 mm
apart, two steps of that page's grid (issue 154): not read against a reference, and not touched by
this rule, which asks an arc with no chord. The OCCTSwiftIO side (a closed edge from each
circle) was not run.

### How a closed stroke of curves is cut: hooks and sweeps (2026-12-27)

Issue 125: the closed curve rule of 0.17.0 ("A closed stroke of curves, asked whole", above)
reads small rounded squares, hexagons and obrounds made of curves as a `CIRCLE`. This part
has the misreads of 0.21.0 on hand-built shapes, what in the file separates them from a
circle and what does not, the guard that was added (`PDF.ArcFitting.closedCurvePieces`, on
by default) and what is left. **Every misread here is hand-built. None was found on a real
sheet, and the circles the rule is known to read rightly are one family of sheets from one
driver.**

**The shapes.** Exact outlines of half-width a (the inradius of a polygon, the radius of the
half circles of an obround, the smaller half-axis of the rest), every stored point then
rounded to the grid, 40 placements a cell (each at its own place between the grid's lines,
the second twenty each turned by its own angle), sides written as curves that are straight.
Squares, hexagons, triangles, pentagons and octagons with corners of 0.8, 0.6 and 0.3 of a
(squares 0.45 too); obrounds 10, 25 and 50 per cent longer than wide and slots two and
three times as long; ellipses of axis ratio 1.02, 1.05, 1.10 and 1.25 in four curves; four
curves through the ends of two axes with handles of 0.62, 0.70 and 0.85 of a (a circle has
0.5523); superellipses of exponent 2.5 and 4 in eight curves; a circle with a flat at 0.95,
0.8 and 0.5 of a from the centre (a D); a circle and the two tangents from a point at 1.1,
1.25 and 1.41 a (a teardrop); a lens of two arcs of 170, 150 and 120 degrees. a is 0.05,
0.075, 0.1, 0.15, 0.2, 0.3, 0.5, 0.75, 1, 1.5 and 2.5 mm, so 0.1 to 5 mm across; written to
five decimals of a point ("exact") and on grids of 0.24, 0.12 and 0.06 point (0.0847, 0.0423
and 0.0212 mm). 440 strokes for each shape and grid, 72,160 in all, and true circles in 4,
6, 8 and 12 curves beside them.

**What 0.21.0 reads as a `CIRCLE`**, by the stage that decides. "The rule" is a circle that
is none with `closedCurveCircles` off; the bracket is what the other stages read (the
tolerances of arc recovery, 0.01 mm, and the test of chains), which this change does not
touch. Each cell is the rule at 0.21.0, the rule now, and the other stages in brackets.

| Shape (strokes a grid) | exact | 0.0847 mm | 0.0423 mm | 0.0212 mm |
|---|---|---|---|---|
| circle (1,760) | 49, 49 (1,677) | 1,164, 1,130 (55) | 1,008, 1,008 (242) | 218, 218 (1,242) |
| square (1,760) | 135, 0 (160) | 268, 210 (14) | 95, 70 (51) | 22, 17 (111) |
| hexagon (1,320) | 269, 0 (411) | 250, 95 (0) | 140, 69 (0) | 60, 38 (88) |
| triangle (1,320) | 79, 0 (0) | 125, 66 (0) | 22, 19 (0) | 4, 4 (1) |
| pentagon (1,320) | 200, 0 (360) | 233, 104 (0) | 124, 71 (1) | 39, 21 (76) |
| octagon (1,320) | 255, 71 (625) | 379, 131 (0) | 315, 103 (6) | 262, 55 (108) |
| obround (1,320) | 115, 29 (80) | 370, 363 (20) | 170, 167 (49) | 22, 22 (113) |
| slot (880) | 0, 0 (0) | 6, 6 (0) | 0, 0 (0) | 0, 0 (0) |
| ellipse (1,760) | 0, 0 (800) | 1,046, 1,046 (123) | 673, 673 (245) | 76, 76 (581) |
| four curves, long handles (1,320) | 120, 0 (400) | 783, 783 (143) | 501, 501 (138) | 103, 103 (327) |
| superellipse (880) | 40, 0 (280) | 159, 152 (1) | 74, 74 (10) | 35, 35 (69) |
| D (1,320) | 0, 0 (200) | 576, 432 (3) | 390, 246 (22) | 59, 26 (182) |
| teardrop (1,320) | 18, 0 (94) | 539, 445 (2) | 344, 247 (3) | 98, 48 (90) |
| lens (1,320) | 0, 0 (200) | 474, 474 (30) | 246, 246 (67) | 46, 46 (133) |

How far the true outline is from the circle that is emitted, over the misreads of the
rule (the largest distance of a stroke, in steps of the grid, and as a share of the
emitted radius; median, nine in ten, largest):

| Grid | Misreads at 0.21.0 | Distance in steps | Share of the radius | Misreads now | Distance in steps | Share of the radius |
|---|---|---|---|---|---|---|
| 0.0847 mm | 5,208 | 0.31, 0.53, 1.15 | 16, 41, 82% | 4,307 | 0.32, 0.52, 1.15 | 17, 40, 82% |
| 0.0423 mm | 3,094 | 0.32, 0.60, 1.17 | 10, 24, 56% | 2,486 | 0.32, 0.57, 1.17 | 12, 25, 54% |
| 0.0212 mm | 826 | 0.37, 0.72, 1.16 | 6, 16, 32% | 491 | 0.35, 0.57, 0.98 | 9, 18, 32% |
| exact | 1,231 | up to 0.010 mm | 5, 10, 18% | 100 | up to 0.008 mm | 3, 5, 5% |

The largest on the 0.0847 mm grid is 0.097 mm. A true circle that the rule reads is 0.15 to
0.19 of a step from its emitted circle at the median and 0.47 to 0.57 at most: the two
overlap. 3,641 of the 5,208 on the 0.0847 mm grid have an emitted radius under 3 steps
(3,231 of the 4,307 now). The largest half-width the rule read as a circle on that grid is
0.5 mm for a square, 1 mm for a hexagon, 1.5 mm for four curves with long handles, and
2.5 mm, the largest tried, for an octagon and an ellipse.

The table of the issue was rebuilt as well (40 placements, none turned, at eight half-widths
of 1.5 to 12 steps; of 960 strokes a shape, 320 circles), any stage:

| Grid | Circles | Squares | Hexagons | Triangles | Obrounds |
|---|---|---|---|---|---|
| 0.0847 mm, without the rule | 125 | 1 | 0 | 0 | 22 |
| 0.0847 mm, 0.21.0 | 320 | 274 | 286 | 20 | 239 |
| 0.0847 mm, now | 320 | 217 | 146 | 20 | 239 |
| 0.0212 mm, without the rule | 240 | 249 | 154 | 2 | 168 |
| 0.0212 mm, 0.21.0 | 240 | 260 | 239 | 4 | 168 |
| 0.0212 mm, now | 240 | 255 | 198 | 4 | 168 |

The coarse row of 0.21.0 is the issue's (280, 285, 65, 237) but for the triangles, which
are placed another way round here. The fine rows are not: the issue has 50 squares and 5
hexagons for 0.16.0 and 158 and 182 with the rule, and this build has 249 and 154 without
the rule. Those are circles by the tolerances (a square of 6 steps with corners of 0.8 a is
0.005 mm from its circle, where 0.01 is allowed), and the difference is in how the sides
were written, which was not traced. By cell, on the 0.0847 mm grid, 0.21.0 and now where
they differ:

| Shape | a = 1.5 steps | 2 | 3 | 4 | 5 | 6 | 8 | 12 |
|---|---|---|---|---|---|---|---|---|
| Square, corners 0.8 a | 40, 33 | 40 | 40, 13 | 31, 25 | 30, 13 | 0 | 0 | 0 |
| Square, corners 0.6 a | 39 | 40 | 14 | 0 | 0 | 0 | 0 | 0 |
| Hexagon, corners 0.8 a | 20, 8 | 21, 1 | 29, 14 | 24, 7 | 37, 6 | 14, 9 | 17, 0 | 14, 0 |
| Hexagon, corners 0.6 a | 5 | 8 | 31 | 22 | 8 | 9 | 0 | 0 |
| Hexagon, corners 0.3 a | 10, 7 | 10, 4 | 7 | 0 | 0 | 0 | 0 | 0 |
| Triangle, corners 0.8 a | 12 | 5 | 2 | 0 | 0 | 0 | 0 | 0 |
| Obround, 10 per cent longer | 40 | 38 | 34 | 27 | 26 | 17 | 0 | 0 |
| Obround, 25 per cent longer | 26 | 25 | 0 | 0 | 0 | 0 | 0 | 0 |

**What separates a circle from these shapes in the file, one question at a time.**

- *The distance from the best circle* does not. The 406 circles of the symbol of `es06.pdf`
  are 0.67 of a step from theirs, and the misread strokes are 0.37 to 0.52 of a step from
  theirs at the median and under 0.67 at 87 to 97 in a hundred. A square of 1 mm with
  corners of 0.45 mm is between 0.500 and 0.521 mm from its centre, so 0.010 mm from its
  circle, 2 per cent of the radius (by the geometry; it is not in the set): 0.12 of a
  step of 0.0847 mm, 0.25 of 0.0423 and 0.49 of 0.0212, under the rounding on each. The
  same square with corners of 0.225 mm is 0.062 mm from its circle, 11 per cent of the
  radius and 0.73, 1.5 and 2.9 steps, and no stage reads it on any grid or in exact
  numbers. Rounding alone moves a stored point, and so
  every point of a curve, 0.71 of a step at most; the rule allows 1.01 (3.5 noises). A bound
  of 0.75 of a step would keep the symbol by 0.08 of a step and refuse few misreads, so the
  bound is as it was.
- *A bound that scales with the grid step* is what the rule has where the file shows a
  grid, and is the right question there. *A bound as a share of the radius* is the right
  question where it does not: in exact numbers the tolerance, 0.01 mm, is up to 18 per cent
  of the radius of the misreads, and nothing in such a file moves a point of a circle that
  far. A quarter circle as one curve is 0.027 per cent off its circle. The five circles of
  the pairs in numbers of three decimals are 0.2 to 2.0 per cent off theirs (0.0046 to
  0.0067 mm), which a share of the radius alone would refuse; what puts them there is their
  two hooks of one device step, 0.0212 mm, which move one half of the circle against the
  other, and half a hook covers each (0.0106 mm).
- *The harmonics* of the distance by the angle (a polygon of n corners has a period of n,
  the rounding has none) are what the rule asks already, and they are what refuses the
  squares from 6 steps. Under that the amplitude is under the noise: a square with corners
  of 0.8 a departs from its circle by 4 per cent of a, a fifth of a step at 5 steps.
- *The handles.* A quarter circle has handles of 0.5523 of the radius. On a grid a handle
  of 2.2 steps is written as 2 or 3, and the driver's own are not a quarter's (3 and 2 steps
  on the symbol), so the handles refuse the confirmed circles before they refuse a
  squircle. In exact numbers they are covered by the share of the radius: handles of 0.62
  put the curve 2 per cent off.
- *The curvature of a corner against the fitted radius* is the same fact as the sweeps
  below: a corner of radius 0.8 a turns 90 degrees over 67 seen from the centre.
- *The number and kind of the pieces* does, and is what was added. A circle is cut into
  curves of one sweep: all 422 circles of the rule on the pairs are four curves of 70 to
  92 degrees (85 to 90 on all but the symbol) and two pieces of one device step, one
  where each half ends (chords of 1.0 and 1.41 steps; on the symbol the longest other
  chord is 5.66). A polygon with rounded corners has a side between every two corners, so
  as many short or straight pieces as corners: where rounding leaves a side a step, it is
  a third, fourth or sixth piece of a step; where the side is longer, it is a curve that
  sweeps far less than a corner (13 degrees against 47 on a hexagon with corners of 0.8 a
  at 12 steps, where two ends moved by the noise add 9.5).

**What the file cannot tell apart**, and what was chosen for it.

- A shape with no sides a few steps across: an ellipse, four curves with long handles, a
  lens, an obround whose two flats are a step (it is the driver's circle, hooks and all).
  And a polygon with rounded corners while it is small, which is further than three steps
  (the table and the reason are under "The limit by shape and size" below). Its stored
  points are those a circle's could be. **These stay as they are read today, a
  `CIRCLE`.** The more conservative read was weighed and not taken: every question that
  refuses them by size or by distance refuses the 406 confirmed circles of the symbol too
  (4.0 steps in radius, 0.67 of a step off), and the emitted circle is within the rounding
  of the file of the true outline (half a step at nine in ten, 1.2 at most). A floor on
  the radius in steps would be a decision about circles of under 4 steps, of which the
  pairs have none either way: 3,231 of the 4,307 misreads left on the 0.0847 mm grid are
  under 3 steps, and so are 418 of the 1,130 true circles the rule reads there. It is
  left to the maintainer, with these counts.
- A curve of no length. One is passed (a writer that closes its stroke with a curve to
  where the pen is leaves one, and a test of 0.17.0 holds the rule to that); a second is a
  hook. With none passed 34 more true circles of the coarse grid are lost; with all passed
  the squares go from 282 to 265 only and the triangles do not fall at all.

**The guard as built** (`Curves/ClosedCurvePieces.swift`, asked in
`CurveClassifier.closedCurveCircle` before the harmonics; `PDF.ArcFitting.closedCurvePieces`,
on by default, `false` gives the read before this change).

- A *hook* is a curve whose chord is no more than 1.5 steps of the file's rounding (the
  noise times the square root of 12), or three tolerances where that is more (0.03 mm, for
  a file whose numbers are finer than the device its driver laid out on), and under a
  third of the longest chord of the stroke. One curve of no length is not counted. **No
  more than two hooks.**
- **The other curves each sweep the same angle** about the fitted centre, to within twice
  the bound on a point (the tolerance in force, or 3.5 noises) over the radius, which is
  what two ends moved by that bound add to a sweep. On the symbol the sweeps are 70 to 92
  degrees about a mean of 82, where 29 are allowed.
- **Where the tolerance is the wider** (numbers finer than the tolerance), the stroke is
  within 0.2 per cent of the radius of its circle, with 3.5 noises and half the longest
  hook more. In exact numbers this is what refuses the shapes with no sides.

The thresholds against the confirmed circles: the symbol's hooks are 1.0 and 1.41 steps
and a quarter of its longest chord at most, and its sweeps are within 12 degrees of their
mean where 29 are allowed. A share of a half in place of a third was tried while the rule
was built and lost true circles of many curves for fewer misread polygons; the figures of
that run were not kept, and no other value of the three constants was swept on the rule as
built.

**What it costs.** True circles, hand-built, 15 radii from 2 to 300 steps at 40 placements,
600 for each number of curves. Read as a `CIRCLE` at 0.21.0 and now:

| Curves | 0.0847 mm grid | 0.0212 mm grid |
|---|---|---|
| 4 | 597, 597 | 553, 553 |
| 6 | 548, 548 | 510, 510 |
| 8 | 464, 464 | 455, 455 |
| 12 | 326, 326 | 331, 331 |
| 16 | 266, 263 | 268, 268 |
| 32 | 194, 165 | 142, 142 |

The 32 lost are circles of 2 to 5 steps of radius in 16 or 32 curves, whose curves are a
step or less and round to chords of nothing, one step and two. In the set of the table
above 34 of 1,164 are lost on the coarse grid, all in 8 or 12 curves at a radius of 1.2
steps or less (0.05 to 0.1 mm of radius). They are read as with the rule off, which is
how 0.16.0 read them.

**The pairs.** The rule makes 422 circles on the 326 pairs at 0.21.0, the same 422 as when
it was introduced: `es06.pdf` 384, `en01.pdf` 22, `ec11.pdf`, `en09.pdf`, `en10.pdf`,
`en12.pdf` and `en14.pdf` 2 each, `el06.pdf`, `el18.pdf`, `el23.pdf`, `el31.pdf`,
`el34.pdf` and `en49.pdf` 1 each. Each is six curves: two hooks and four curves of one
sweep, as above. **All 422 are circles still, with the same centre and radius, and no
other row of the table of `arc-pairs` changes**: 265,950 fits, 80,805 circles, 185,145
arcs, 254,145 matched, 3,961 unmatched, 112,502 reference circles and arcs with no fit,
before and after, and the table of rows is the same to the byte. So no circle is lost and
none had to be read against its reference again; the reading of each against the
reference is in the part on the rule above (no reference line ends on the circle at 417,
ends of lines that run to it from outside at four, and 12 ends and two lines across the
one of `el31.pdf`, which the reference draws as a `CIRCLE`; the radius 9.6 per cent under
on the symbol of `es06.pdf` and 13.1 over on `el06.pdf`, which is the driver's rounding
of a circle of 4.4 and 3.5 steps to 4, and 0.2 to 3.9 per cent on the 16 others; another
fit on the circle at 3, where the file draws a half twice). `pdfprobe digest` over the
folder is the same to the byte, and `typed` over the synthetic pairs prints the same
tables and the same three files of rows.

**On the reader of 0.22.0**, with which this change was merged (the grid of 121 more
Distiller sheets, and the circle in two half strokes), everything was measured again. The
rule's noise, and with it the step of a hook, is that of the stroke's own grid where its
coordinates show one, of the page's grid where they do not, and of the producer's after
that (`CoordinateNoise.sigma(grid:)`), or what the caller sets as `coordinateNoise`. So a
page that gains a grid can change what the rule asks of a stroke whose own coordinates
show none, and 121 pages gained one. What was measured: each of the 422 is asked with the
same grid and the same noise as on 0.21.0, to the last digit printed, and is a circle
still; and the table of `arc-pairs` over the 326 pairs with this change is that of 0.22.0
without it to the byte, as it was that of 0.21.0 before the merge, which is the evidence
that on these sheets, the 121 included, the rule refuses no stroke that the reader
without it reads as a circle, with either grid. Totals: 265,950 fits, 80,824 circles, 185,126
arcs, 254,145 matched, 3,961 unmatched, 112,502 with no fit; `digest` and `typed` the
same. The option's `false` is the read of 0.22.0. The hand-built tables above are of
0.21.0 and move by a few strokes on the 0.0212 mm grid, none by this change: the rule of
0.22.0 for a circle in two half strokes takes 18 of the 7,040 polygons of that grid
whose arc is all the stroke but one straight side of a step (5 squares, 5 octagons, 4
pentagons, 3 hexagons and a triangle of 0.05 to 0.15 mm of half-width, up to 0.013 mm and
22 per cent of the radius from the outline; each is an `ARC` and a `SPLINE` with
`bridgedCircles` off; issue 164), and 10 of the 720 hexagons of the issue's table, whose fine rows
become 166, 249 and 208. In the first table the other stages' squares on that grid go
from 111 to 116, the hexagons from 88 to 91, the pentagons from 76 to 81, the octagons
from 108 to 114, and the rule's own counts fall by at most two a cell. One more true
circle of 32 curves is read. The table of flats in the next part is the same on 0.22.0,
cell for cell.

**The limit by shape and size.** The largest half-width at which any of 40 placements is
read as a `CIRCLE` by any stage of the reader as it is now (0.22.0 with this change), with
how many of the 40, and in steps of the grid; then the smallest size tried at which none
is. Sizes tried: 0.05, 0.075, 0.1, 0.15, 0.2, 0.3, 0.5, 0.75, 1, 1.5 and 2.5 mm.

| Shape, corners as a share of the half-width | 0.0847 mm grid | 0.0423 mm grid | 0.0212 mm grid | exact |
|---|---|---|---|---|
| Square, 0.8 | 0.3 mm, 14 (3.5 steps); none from 0.5 | 0.2 mm, 3 (4.7); none from 0.3 | 0.2 mm, 2 (9.4); none from 0.3 | 0.15 mm, 40; none from 0.2 |
| Square, 0.6 | 0.2 mm, 13 (2.4); none from 0.3 | 0.1 mm, 9 (2.4); none from 0.15 | 0.1 mm, 3 (4.7); none from 0.15 | 0.1 mm, 40; none from 0.15 |
| Square, 0.45 | 0.2 mm, 2 (2.4); none from 0.3 | 0.15 mm, 1 (3.5); none from 0.2 | 0.1 mm, 7 (4.7); none from 0.15 | none |
| Square, 0.3 | 0.15 mm, 8 (1.8); none from 0.2 | 0.15 mm, 3 (3.5); none from 0.2 | 0.1 mm, 3 (4.7); none from 0.15 | none |
| Hexagon, 0.8 | 0.5 mm, 1 (5.9); none from 0.75 | 0.2 mm, 4 (4.7); none from 0.3 | 0.3 mm, 1 (14.2); none from 0.5 | 0.3 mm, 40; none from 0.5 |
| Hexagon, 0.6 | 0.75 mm, 1 (8.9); none from 1 | 0.3 mm, 4 (7.1); none from 0.5 | 0.2 mm, 6 (9.4); none from 0.3 | 0.2 mm, 40; none from 0.3 |
| Hexagon, 0.3 | 0.2 mm, 11 (2.4); none from 0.3 | 0.1 mm, 10 (2.4); none from 0.15 | 0.1 mm, 2 (4.7); none from 0.15 | 0.15 mm, 10; none from 0.2 |
| Triangle, 0.8 | 0.2 mm, 7 (2.4); none from 0.3 | 0.1 mm, 9 (2.4); none from 0.15 | 0.075 mm, 1 (3.5); none from 0.1 | none |
| Triangle, 0.6 | 0.1 mm, 6 (1.2); none from 0.15 | 0.05 mm, 6 (1.2); none from 0.075 | none | none |
| Pentagon, 0.8 | 0.3 mm, 4 (3.5); none from 0.5 | 0.2 mm, 1 (4.7); none from 0.3 | 0.3 mm, 1 (14.2); none from 0.5 | 0.3 mm, 40; none from 0.5 |
| Pentagon, 0.6 | 0.3 mm, 9 (3.5); none from 0.5 | 0.2 mm, 2 (4.7); none from 0.3 | 0.15 mm, 2 (7.1); none from 0.2 | 0.15 mm, 40; none from 0.2 |
| Pentagon, 0.3 | 0.2 mm, 2 (2.4); none from 0.3 | 0.1 mm, 3 (2.4); none from 0.15 | 0.075 mm, 1 (3.5); none from 0.1 | none |
| Octagon, 0.8 | 0.3 mm, 11 (3.5); none from 0.5 | 0.15 mm, 17 (3.5); none from 0.2 | 0.75 mm, 2 (35.4); none from 1 | 0.75 mm, 40; none from 1 |
| Octagon, 0.6 | 2.5 mm, 1 (29.5); the largest tried | 1 mm, 2 (23.6); none from 1.5 | 0.5 mm, 2 (23.6); none from 0.75 | 0.5 mm, 40; none from 0.75 |
| Octagon, 0.3 | 0.75 mm, 8 (8.9); none from 1 | 0.3 mm, 2 (7.1); none from 0.5 | 0.2 mm, 6 (9.4); none from 0.3 | 0.2 mm, 40; none from 0.3 |
| Obround, a tenth longer | 0.75 mm, 3 (8.9); none from 1 | 0.3 mm, 3 (7.1); none from 0.5 | 0.2 mm, 2 (9.4); none from 0.3 | 0.15 mm, 12; none from 0.2 |
| Obround, a quarter longer | 0.2 mm, 6 (2.4); none from 0.3 | 0.1 mm, 10 (2.4); none from 0.15 | 0.1 mm, 2 (4.7); none from 0.15 | none |
| Obround, a half longer | 0.15 mm, 5 (1.8); none from 0.2 | 0.075 mm, 6 (1.8); none from 0.1 | none | none |

A triangle with corners of 0.3 is read once, at 0.05 mm on the coarse grid. The table of
the issue, whose shapes are not turned and whose sizes are in whole steps, reaches a
little further on the coarse grid for a square: corners of 0.8 at 13 of 40 at 5 steps
(0.42 mm) and none from 6 (the by-cell table above), and on the fine grid a hexagon with
corners of 0.8 at 14 of 40 at 12 steps (0.25 mm), the largest it has. So a polygon with
rounded corners is not safe at 4 to 6 steps: on the coarse grid a hexagon with corners of
0.6 is a circle at 31, 22, 8 and 9 of 40 at 3, 4, 5 and 6 steps.

**Why they pass in that band, and whether the rule can do better.** Each of the 362
squares and hexagons of the issue's coarse table that the rule still reads was parted
into its pieces. Under 3 steps the sides round to nothing or to one step and the corners
to one or two, and nothing is left to tell. From 3 steps the sides are not hooks: a side
of 1.0 step beside corners of 2.2 (a hexagon with corners of 0.6 at 3 steps) is 0.45 of
the longest chord, and a side of 2.0 beside corners of 5.7 (a square with corners of 0.8
at 5 steps) is 0.35, where a hook is under a third. So they are curves of the cut, twelve
or eight in all, and they pass the test of one sweep because what two moved ends add is
wide at such a radius: the hexagon's sides sweep 19 degrees and its corners 43, 12 either
side of the mean, where 2.02 steps over a radius of 3.02 allow 38; the square's sweep 23
and 67, 22.4 either side, where 22.5 are allowed at 5.1 steps. Of the 362, 260 have no hook
at all and 102 have one or two sides of a step as hooks and the rest as curves. Two
tighter bounds on the sweeps were measured in a scratch build, each with the 422 of the
pairs and the hand-built circles:

| Bound on a point, for the sweeps | 422 of the pairs | True circles lost (7,200 and 7,040 hand-built) | Squares, hexagons of the issue's coarse table (217, 146) | Octagons, squares of the first table on 0.0847 mm (131, 224) |
|---|---|---|---|---|
| 3.5 noises, 1.01 steps (as built) | 422 | none | 217, 146 | 131, 224 |
| 2.94 noises, 0.85 of a step | 422 | none | 189, 146 | 110, 222 |
| 2.45 noises, 0.71 of a step, the most rounding moves a point | 422 | one, of 12 curves at 35 steps of radius on the 0.0423 mm grid | 156, 140 | 89, 206 |

Neither was adopted. The bound that has a reason, 0.71 of a step, loses a true circle of a
size that drawings have (its centre is fitted, so a sweep about it moves by more than its
two ends do); 0.85 loses none of those tried, by a margin that is not known, takes 28
squares of 960 and no hexagon. And no bound on the sweeps reaches the hexagons of 3 to 6
steps: rounding alone moves a sweep of a true circle by up to 1.41 steps over the radius,
27 degrees at 3 steps and 13 at 6, and the hexagon's sides are 12 and 5 from the mean
there. What would reach them is the order of the sweeps (a polygon's go long, short, long,
short all the way round, and noise does not), which is a new statistic to calibrate
against the 406 circles of the symbol, whose four sweeps are 70 to 92 degrees; it was not
built.

**What a refused stroke becomes.** What it is with `closedCurveCircles` off, kind for kind
on all 3,009 strokes refused here: the arcs the tolerances took of it, each an `ARC`, and
a `SPLINE` for each stretch between them, in the order of the stroke (a hexagon in exact
numbers is three `ARC`s and three `SPLINE`s, each arc a corner with the sides beside it
where they are within the tolerance). The pieces do not close exactly. A spline ends on
the file's vertex and an arc ends on its own circle, so between one piece and the next
there is a gap of 0.003 mm at the median in exact numbers and 0.007 on the grids, 0.014 at
nine in ten and 0.02 at most on the 0.0212 mm grid and in exact numbers, 0.09 and 0.12 on
the coarser two. That is so of every stroke read as arcs and splines, in every version,
and is not of this change; it matters to a reader that builds a closed wire (issue 159).

**Limits.**

- The misreads that are left are in the tables: on a grid, shapes with no sides, and
  polygons with rounded corners up to the sizes of "The limit by shape and size" (224 of
  1,760 squares and 95 of 1,320 hexagons on the 0.0847 mm grid, from 282 and 250).
- With the sides written as lines the rule is not asked, as before, but where every side
  rounded to no length, which is a point the subpath repeats and no piece at all: 29
  squares, 31 hexagons, 19 pentagons, 7 octagons and 7 triangles of the same set on the
  0.0847 mm grid are still circles by the rule so, all of 0.2 mm of half-width or less
  (issue 160).
- The circles the tolerances and the test of chains read are not touched: a rounded
  square, an ellipse of ratio 1.25 or a lens that is within 0.01 mm of a circle all the way
  round is a `CIRCLE` at any precision (the brackets of the first table: 160 squares, 411
  hexagons and 800 ellipses of the exact set, up to 18 per cent of the radius off). That
  is the same defect in another stage, `ArcRecovery.evaluate`, and is not mended here
  (issue 158).
- Two hooks is what one driver draws. A circle a writer cut into three arcs with a piece
  of a step at each joint would be refused; none was found.
- One sweep is what the writers measured cut. A true circle cut into curves of unequal
  sweep (120, 120, 60 and 60 degrees) is refused where the difference is more than two
  ends moved by the bound add; the rule is asked only where the tolerances had already
  cut the stroke into arcs, and it then stays those arcs. None was found and none was
  hand-built.

**Not verified.** One driver and one family of sheets for the confirmed circles. The
shapes are those listed: no shape was turned on the table of the issue, the sides were
written one way (control points at the thirds), and no size between those tried. The
difference from the issue's fine-grid rows was not traced. The gaps between the pieces of
a refused stroke were measured from the ends of the entities (an arc's from its angles)
and not through OCCTSwiftIO. `--dashes marked` and `merged` and `--min-lines 8` were not
run.

### A circle with a flat, drawn as one stroke: where the flat is lost (2026-12-27)

Issue 153: four curves of a circle and a flat between the ends of the first and the last,
drawn with `l` or closed by `h`, are read as a whole `CIRCLE`. This part finds the stage and
measures it; **nothing in the reader is changed by it**. The shapes are hand-built; no D
of this kind was found on a real sheet.

**The stage is arc recovery**, not the closed curve rule: `planClosedCurveCircle` leaves a
stroke with a chord in it alone. In `ArcRecovery.evaluate` a line inside a run with curves
is one more piece of the run: its middle is held to the tolerance of the circle and its
step to `maximumLineStepDeg`, and nothing asks whether a circle has a line there. So a
flat of length L on a circle of radius r passes wherever its sagitta, L squared over 8 r,
is within the tolerance (0.01 mm, more with the noise of a grid). Of 2,386 circles read
here 2,368 have `decidedBy == .gates` and are the same with `chainCircles` off and with
`gridGapCircles` off; 18, all with a flat of one step, are by the test of chains. `l` and
`h` read the same in every cell.

Read as a `CIRCLE`, of 40 placements, by the length of the flat in steps (on a grid, the
grid's own step; in exact numbers, five decimals of a point, a step of the length named),
with the longest flat that is lost in any placement:

| Numbers | r (mm) | 1 | 2 | 5 | 10 | 30 | 60 | Longest flat lost: length, share of r, sagitta |
|---|---|---|---|---|---|---|---|---|
| exact, steps of 0.0212 mm | 0.3 | 40 | 40 | 40 | 0 | | | 0.106 mm, 0.35, 0.0047 mm |
| exact, steps of 0.0212 mm | 0.55 | 40 | 40 | 40 | 0 | 0 | | 0.106 mm, 0.19, 0.0025 mm |
| exact, steps of 0.0212 mm | 1 | 40 | 40 | 40 | 40 | 0 | 0 | 0.212 mm, 0.21, 0.0056 mm |
| exact, steps of 0.0212 mm | 2 | 40 | 40 | 40 | 40 | 0 | 0 | 0.212 mm, 0.11, 0.0028 mm |
| exact, steps of 0.0212 mm | 5 | 40 | 40 | 40 | 40 | 0 | 0 | 0.212 mm, 0.042, 0.0011 mm |
| exact, steps of 0.0423 mm | 0.3 | 40 | 40 | 0 | 0 | | | 0.085 mm, 0.28, 0.0030 mm |
| exact, steps of 0.0423 mm | 0.55 | 40 | 40 | 0 | 0 | | | 0.085 mm, 0.15, 0.0016 mm |
| exact, steps of 0.0423 mm | 1, 2 | 40 | 40 | 40 | 0 | 0 | 0 | 0.212 mm, 0.21 and 0.11, 0.0056 and 0.0028 mm |
| exact, steps of 0.0423 mm | 5 | 40 | 40 | 40 | 40 | 0 | 0 | 0.423 mm, 0.085, 0.0045 mm |
| exact, steps of 0.0847 mm | 0.3 | 40 | 0 | 0 | | | | 0.085 mm, 0.28, 0.0030 mm |
| exact, steps of 0.0847 mm | 0.55, 1, 2 | 40 | 40 | 0 | 0 | 0 | | 0.169 mm, 0.31 to 0.085, 0.0066 to 0.0018 mm |
| exact, steps of 0.0847 mm | 5 | 40 | 40 | 40 | 0 | 0 | 0 | 0.423 mm, 0.085, 0.0045 mm |
| 0.0212 mm | 0.3 | 38 | 37 | 29 | 0 | | | 0.106 mm, 0.35, 0.0047 mm |
| 0.0212 mm | 0.55 | 39 | 38 | 37 | 15 | 0 | | 0.212 mm, 0.38, 0.0103 mm |
| 0.0212 mm | 1 | 34 | 34 | 36 | 32 | 0 | 0 | 0.212 mm, 0.21, 0.0056 mm |
| 0.0212 mm | 2 | 39 | 39 | 36 | 34 | 0 | 0 | 0.212 mm, 0.11, 0.0028 mm |
| 0.0212 mm | 5 | 37 | 38 | 38 | 35 | 18 | 0 | 0.635 mm, 0.13, 0.0101 mm |
| 0.0423 mm | 0.3 | 12 | 7 | 0 | 0 | | | 0.085 mm, 0.28, 0.0030 mm |
| 0.0423 mm | 0.55 | 17 | 9 | 1 | 0 | | | 0.212 mm, 0.38, 0.0103 mm |
| 0.0423 mm | 1 | 9 | 7 | 2 | 0 | 0 | | 0.212 mm, 0.21, 0.0056 mm |
| 0.0423 mm | 2 | 8 | 1 | 4 | 0 | 0 | 0 | 0.212 mm, 0.11, 0.0028 mm |
| 0.0423 mm | 5 | 9 | 5 | 1 | 13 | 0 | 0 | 0.423 mm, 0.085, 0.0045 mm |
| 0.0847 mm | 0.3, 0.55 | 0 | 0 | 0 | 0 | | | none |
| 0.0847 mm | 1 | 2 | 0 | 0 | 0 | | | 0.085 mm, 0.085, 0.0009 mm |
| 0.0847 mm | 2 | 1 | 0 | 0 | 0 | 0 | | 0.085 mm, 0.042, 0.0004 mm |
| 0.0847 mm | 5 | 1 | 1 | 0 | 0 | 0 | 0 | 0.169 mm, 0.034, 0.0007 mm |

In exact numbers every flat with a sagitta of 0.0066 mm or less is lost at all 40
placements and every one of 0.0101 mm or more is kept at all 40; none was tried between.
The issue's counts (1, 2 and 5 steps at every radius from 0.3 mm, 10 from 0.55, 30 at 5)
are the rows of a step of 0.0212 mm but for its two last cells, which have sagittas of
0.0103 and 0.0101 mm and are kept here; the pages of the issue were not rebuilt, and how
its circle differs was not found.

**The circles of the pairs that close with a line.** At 0.21.0 the 326 pairs have 2,449
circles of four curves and one line in one subpath, all by the tolerances, all from
Acrobat PDFWriter in numbers of three decimals: 2,375 on 31 sheets with a line of
0.0212 mm on a radius of 0.276 mm (0.077 of the radius, a sagitta of 0.0002 mm), and 74 on
three sheets (`2120.pdf`, `h15a.pdf`, `h15b.pdf`) with a line of 0.0423 mm on a radius of
0.213 mm (0.199 of the radius, a sagitta of 0.0011 mm). Every one of the 2,449 is at a
`POINT` of the reference (a marker the drawing has as a point and the driver draws as a
small circle), so the reference says where each is and not what shape it has; none is on
a reference `CIRCLE`. The lines are one and two steps of a device of 1,200 to the inch.

**What tells a closing line from a flat, and what does not.**

- *The sagitta against the tolerance* is the question the reader asks now, and it is the
  defect: every flat of the table that is lost has a sagitta of 0.0103 mm or less.
- *The length as a share of the radius* does not: the 74 circles of the pairs have 0.199,
  and the flats lost in exact numbers have 0.004 to 0.35.
- *The length itself* does, as far as these two sets go. The lines of the pairs are 0.0212
  and 0.0423 mm, and a real circle whose stroke is closed by `h` over a gap of a
  thousandth of a millimetre is far under either. So a line in a run with curves that is
  longer than a bound is a flat, and the bound that keeps all 2,449 is over 0.0423 mm:
  4.5 tolerances (0.045 mm) keeps them and refuses every flat of the exact rows from
  0.085 mm. A flat of 0.021 or 0.042 mm in exact numbers (the first columns of the first
  two sets) is as long as the line of the pairs and stays a circle. The hook of the
  closed curve rule (1.5 steps of the file's rounding or three tolerances, 0.03 mm in
  these files) would refuse the 74, which nothing in the reference shows to be anything
  but markers. On a grid of 0.0423 mm or coarser a flat of one step is a line of one step
  as the driver's closing line is, and the file cannot tell them apart: there the read
  should stay as it is.

**The change it needs** is in `Arcs/ArcRecovery.swift`, which another branch holds, in
`evaluate`, where the middles of the chords of a run with curves are gathered: a line of
such a run that is longer than the larger of 4.5 tolerances and 1.5 steps of the subpath's
grid makes the run infeasible, as a point over the tolerance does. The question it asks of
a straight segment inside a run of curves is its length, where the reader now asks only
how far its middle is from the circle. A run of chords alone is not asked. The search then
ends the arc at the flat and the flat stays a `LINE`.

In the loop of `evaluate` that gathers the middles, where `a` and `b` are the ends of a
line of a run that has curves:

```swift
if distance(a, b) > max(4.5 * options.tolerance, 1.5 * grid) { return .infeasible }
```

**That change measured in a scratch build** (the reader of 0.22.0 with this branch and
that line, not committed anywhere). Hand-built, in exact numbers: every flat of
0.085 mm or more is an `ARC` and a `LINE` (2,360 strokes, each those two entities), and
the flats of 0.021 and 0.042 mm are circles still, as the closing lines of the pairs
are. On the grid of 0.0212 mm the 620 circles with a flat over 0.045 mm are gone and 652
of the 746 with a shorter one stay (the rounding lengthens some of those past the
bound); on 0.0423 mm 100 are gone and 110 stay; on 0.0847 mm, where the bound is 1.5
steps, 8 of 10 stay. On the 326 pairs: **no circle changes, and all 2,449 that close
with a line are circles still.** 15 arcs on 12 of Distiller's sheets become 13: 11 arcs
of one or two curves and a line (`danmen1.pdf`, `ec03.pdf`, `ec27.pdf`, `ec40.pdf`,
`el36.pdf`, `en41.pdf`, `en48.pdf`, `en61.pdf`, `rinjikus.pdf`, two on `en59.pdf`) lose
the line and are arcs of their curves, each on the same reference arc as before, 1.5 to
31 degrees shorter, and from 0.002 to 0.010 mm off their circle to 0.0002 to 0.0025; the
radius error against the reference falls on nine (4.4 to 0.9 per cent on the two of
`en59.pdf`, 3.9 to 1.3 on `ec27.pdf`, 9.7 to 5.8 on `ec40.pdf`) and rises on two (0.1 to
2.8 per cent on `ec03.pdf`, 0.01 to 1.2 on `el36.pdf`). Two
pairs of arcs of curves, on `el17.pdf` and `en08.pdf`, become one arc each, of 69 and 170
degrees, since the search starts elsewhere once the run with the line is gone. The
headline goes from 265,950 fits to 265,948, the arcs from 185,126 to 185,124, matched
from 254,145 to 254,143, the unmatched stay 3,961, and the reference circles and arcs
with no fit go from 112,502 to 112,503; which reference lost its fit was not found (the
two arcs gone were listed on the same references as the arcs that replace them). With
the bound asked only of a run with a single line the table is the same, row for row.
The 11 lines were not read against the reference one by one: whether each is a short
straight the drawing has or the end of a neighbouring line is not known.
### Sheets whose reference has less than the PDF, and circles it has none of (2026-12-27)

Issue 149, scoring and reporting only: the reader's output is the same (`digest` and `typed`
byte for byte), and no fit changes its reference. "Unmatched fit" counted a circle the
reference does not draw with a circle the reader made of something else, and most of the
unmatched fits are on a few sheets whose reference has much less than the PDF. Two things
are now in the report of `arc-pairs`, and every count that was there is still there.

**(a) The covered share, both ways.** `PDF.coveredShare(of:with:placedBy:tolerance:)` gives,
for a reference that is already placed, the share of the PDF's length that the reference has
within 0.2 mm and the share of the reference's that the PDF has: each drawing sampled every
0.25 mm along all it draws, a sample covered where the other has geometry of any kind within
the tolerance. They are the `pdfCovered` and `referenceCovered` of `PDF.compare`, which now
computes them through the same code, without the placing. `arc-pairs` prints both at the end
of each sheet's line and in two columns of the table, of the default `drawing()` as `pairs`
has them.

The share of the PDF that the reference has, over the 326 pairs with the placements of
0.21.0:

| Share of the PDF's length the reference has | Sheets | Unmatched fits | Reference circles and arcs with no fit |
| --- | --- | --- | --- |
| under 50 % | 1 | 353 | 1,206 |
| 50 to under 75 % | 3 | 1,895 | 4,579 |
| 75 to under 90 % | 9 | 692 | 3,743 |
| 90 to under 95 % | 5 | 33 | 438 |
| 95 to under 99 % | 11 | 22 | 1,422 |
| 99 % and over | 297 | 966 | 101,114 |
| all | 326 | 3,961 | 112,502 |

The median is 100.0 %, and 297 sheets are at 99 % or over. The thirteenth lowest is at
88.9 % and the fourteenth at 93.1 %, with no sheet between, so the summary counts apart the
sheets **under 90 %** (`ArcSheetCoverage.leastShare`): the bound is in the one gap of the
distribution and is not fitted to a count. The five sheets from 93.1 to under 95 % have 33
unmatched fits between them, all on `h15b.pdf`.

| Sheet | PDF covered | Reference covered | Unmatched fits | of which the reference lacks | Reference with no fit |
| --- | --- | --- | --- | --- | --- |
| `dd20-1` | 35.5 % | 37.7 % | 353 | 173 | 1,206 |
| `dt71` | 50.5 | 11.2 | 578 | 141 | 2,614 |
| `ec33` | 54.2 | 58.0 | 731 | 0 | 942 |
| `ec34` | 63.5 | 56.1 | 586 | 0 | 1,023 |
| `tm19000z` | 84.7 | 71.8 | 70 | 65 | 411 |
| `tm19000y` | 84.8 | 72.0 | 65 | 64 | 414 |
| `tr4000` | 85.1 | 72.8 | 80 | 79 | 428 |
| `to20000s` | 85.3 | 69.0 | 66 | 62 | 368 |
| `to20000r` | 85.3 | 69.6 | 74 | 70 | 375 |
| `tm50000` | 86.7 | 73.0 | 48 | 47 | 484 |
| `tr1` | 87.8 | 74.4 | 124 | 119 | 462 |
| `tm16000` | 88.6 | 75.0 | 100 | 95 | 412 |
| `tm5000` | 88.9 | 74.2 | 65 | 62 | 389 |
| the 13 | | | 2,940 | 977 | 9,528 |
| the other 313 | | | 1,021 | 0 | 102,974 |

So the headline of the scoring, with and without the sheets under 90 %: **3,961 unmatched
fits, 1,021 without the 13 sheets; 112,502 reference circles and arcs with no fit, 102,974
without them.** (The issue has 2,939 of 3,960 on the reader of 0.19.0; 0.20.0 added one.)

A low share says that the two drawings differ as they are placed. It does not say why. That
the reference holds another revision is an inference from the shares for the nine sheets at
84.7 to 88.9 % ("Small whole circles that the reference has none of"), and **it is wrong
for two of the thirteen**: `dd20-1.pdf` and `dt71.pdf` are placed wrongly, and with the
right placement the reference has 99.9 % of each PDF (the next part, issue 142). `ec33.pdf`
and `ec34.pdf` were not looked into here. (The figures of this part are with the placements
of 0.21.0. Since the next part `dd20-1.pdf` is placed rightly: twelve sheets are under
90 %, with 2,587 unmatched fits, and 804 unmatched fits are of the class.)

**(b) A class of its own for a circle the reference lacks.** `PDF.UnmatchedFitClass` has
three cases (two when this part was written; the third was split off in review, below), and
`ArcComparison.unmatchedClasses(of:on:)` gives one for each unmatched fit.

- `referenceLacks`: the file strokes the fit as one closed subpath of curves, and the
  reference has nothing round within reach.
- `referenceLacksUnclosed`: the same of a subpath that does not close in the file.
- `undecided`: every other unmatched fit. The reader may have got it wrong, or the
  reference differs there or is placed off; the comparison does not say which.

Both halves are exact and neither is a new tolerance. *One subpath of curves*
(`PDF.Page.strokesAsOneSubpath`): the fit is a circle from curves alone, one operator drew
it, the path that operator painted is stroked and is one subpath, and that subpath is
curves alone, as many as the fit replaced. No distance is asked. That alone does not make
the circle the file's: a driver's turn that starts half a device unit from where it ends
passes all four, and it is the reader that closes it, by the grid of the page. So the
closing is asked too (`strokesAsOneClosedSubpath`: the subpath ends with `h` or at the
very point it starts at), and only then is the stroke a closed round thing in the file
whatever the reader does. A stroke that passes the four and does not close is
`referenceLacksUnclosed`: the circle is the reader's reading of it. *Within reach*: a reference `CIRCLE` or `ARC` whose centre is within the bound of the
comparison (0.5 mm, `--bound`) of the fit's centre and whose radius is within that bound of
the fit's radius. Those are the circles and arcs the comparison measures the fit against at
all, and `ArcComparison.inReach` has their number for each fit. A reference arc counts by
its circle, wherever its span is, which keeps a fit out of the class and not in it. A circle
the reference draws as an `ELLIPSE` whose axes are equal within a thousandth, or as bulged
segments of a polyline, is no `CIRCLE` or `ARC` and no fit is paired with it, but it is not
lacking: `ArcComparison.otherRoundsInReach` counts those by the same reach, and a fit with
one is `undecided`. **Of the 804 unmatched fits of the two classes on the reader of 0.22.0 (and of 0.23.0,
whose table over the pairs is the same),
141 close in the file (`referenceLacks`, all on `dt71.pdf`, whose placement is wrong: issue
161) and 663 do not (`referenceLacksUnclosed`, the nine sheets: each starts 0.50 unit from
where it ends); none has an `ELLIPSE` or a bulged segment within reach. The counts of 977
and 804 in this part and the next are of the two together.**

| Unmatched fits, 326 pairs, placements of 0.21.0 | Count |
| --- | --- |
| The reference lacks it | 977 |
| Undecided | 2,984 |
| of which arcs of curves, nothing within reach | 2,219 |
| arcs of curves, a circle or arc within reach | 382 |
| arcs of chords or mixed | 252 |
| circles of curves, a circle or arc within reach | 65 |
| circles of curves that are not one stroked subpath, nothing within reach | 56 |
| circles of chords | 10 |
| all | 3,961 |

All 977 are on eleven of the thirteen sheets, and none on any other sheet. 663 are on the
nine sheets of the part named above (of its 679 small circles, the other 16 have a
reference circle or arc within reach that they are not on, and stay undecided). 314 are on
`dd20-1.pdf` and `dt71.pdf`, and there the class is an effect of the placement: a reference
placed more than the reach off has no circle within reach of anything. **The class says
"as placed", so a sheet with a low share is to have its placement checked before its
circles are read as lacking.** By radius the 977 are 449 of 0.064 mm, 185 of 0.149, 65 of
0.042, 29 of 0.106 and 249 others up to 0.89 mm.

Twelve of the 663 were read by coordinates, drawn at random on seven of the nine sheets
(`tm50000`, `tm19000y` twice, `to20000s`, `tm16000` three times, `tr1` twice, `to20000r`,
`tr4000`, `tm19000z`): each is one `m`, four `c` and an `S` in a box of 3 or 7 device units;
within 0.6 mm of its centre the reference has `LINE`s only for ten (none at all for four of
those), an `ARC` of 0.150 mm whose centre is 0.71 mm away for one, and a `CIRCLE` of 0.150
mm 0.66 mm away, which another fit has, for one.

**The report.** After the lines it had, the summary of each block has the unmatched fits by
class, the sheets by share with the median, and the unmatched fits and the reference circles
and arcs with no fit on the sheets under 90 % and on the others. `--detail` ends the line of
an unmatched fit of the class with `the reference lacks it`. The table has four columns
after `layout`: `pdfCovered` and `referenceCovered` (the sheet's, the same on each of its
rows), `inReach` and `unmatchedClass` (`referenceLacks`, `undecided`, or empty for a fit
that is not unmatched). The thirty-four columns before them are byte for byte those of
0.21.0 on every one of the 265,950 rows.

**Tests** (written by hand): `CoveredShareTests` (three lines against two of them and a
fourth, two thirds and four fifths; a reference turned a quarter, scaled and moved; the
tolerance; the shares of `PDF.compare` for its own placement; a drawing with no length) and
`ArcUnmatchedClassTests` (pages written with `MiniPDF`: a circle of four curves, the same
near a reference circle 0.4 mm larger, a circle of chords, an arc and a circle of two
subpaths, with the reference's entities in both orders; a subpath with a fifth curve and a
filled one; the path alone by its paint and its pieces; the reach at 0.45 and 0.55 mm and
with a bound of 1 mm; a comparison with no count of what is within reach).

**Not verified.** One family of sheets and one CAD program's references (sixteen of the
326 are a JWW read as a DXF, of the same program). The class is as good as the placement,
as the two sheets show. That the nine sheets' references are another revision is inferred
from the shares and from what was read at the circles; no revision mark was read. The
shares are of length, so a sheet whose reference lacks many small circles and little else
is not under 90 % by them. `ec33.pdf` and `ec34.pdf` (1,317 unmatched fits, none in the
class) were not read. The 2,984 undecided were not classified further.

### The placement of a reference, asked of the geometry (2026-12-27)

Issue 142: the placement of `dd20-1.pdf` came out turned by 0.63 degrees. Scoring only: the
reader's output is the same, and `PDF.compare` gives every other sheet of the pairs the
placement it gave, to the last digit of every column of the table.

**What was wrong.** Neither drawing is turned: the long lines of the PDF and of its
reference (a JWW) are along the axes in both. The placement was also 4.7 % small (a scale
of 0.011917 where the sheet is at 1:80, 0.0125), which the rotation had hidden. The two
drawings share 18 texts that occur once in each. Twelve of them land within 2 mm under a
placement at 1:83.9 turned 0.63 degrees, and eleven under the right one. All twelve are in
the right 60 mm of the sheet (the list of particulars and the dimensions beside it), where a
placement that is wrong by that much is still within 2 mm of each; the dimension texts over
the rest of the sheet are 3 to 9 mm off under it. The start took the agreement with the
most anchors, and the refining on the geometry matches within 1 mm and then 0.5 mm, which
cannot bring back 4.7 % of scale over 280 mm. So the sheet was not "another revision", as
its covered shares of 35.5 and 37.7 % had suggested: it was placed wrongly.

**The rule.** The count of anchors is not asked alone where it decides little. `PDF.compare`
now places the reference through `PDF.ReferencePlacer`:

- The placement that the most anchors agree with is refined on the geometry, as before
  (the same six passes).
- Where the share of the PDF and the share of the reference that it leaves uncovered add
  to a tenth or more (the two covered shares added come to 1.9 or less: 5 per cent of each
  is enough, or 10 of one), up to five other agreements are refined too
  (`Similarity.agreements`): those of at least three anchors and at least half as many as
  the first has, each putting some corner of the PDF's box more than 0.5 mm from where
  every placement tried before puts it.
- One of them is taken in place of the first only where it covers more of each drawing and
  a tenth more of the two together; of several, the one that covers most.

`Comparison.placementsTried` and `placementTaken` say what was done. The shares are the ones
the comparison reports, at its tolerance, so no new distance is in the rule; the tenth is
`ReferencePlacer.gain`.

**Measured on all the pairs.** Every agreement of the texts was first tried on every sheet,
without the bound of a tenth: 105 other placements on 75 sheets. One gains: `dd20-1.pdf`,
1.265 of the two shares. The next largest gain is 0.0006 (`el14.pdf`), two starts that the
refining brings to one place. With the rule as it is, the first placement's two uncovered
shares add to a tenth or more on 112 sheets, 23 others are tried on 12 of them, and one is taken.

| `dd20-1.pdf` | 0.21.0 | now |
| --- | --- | --- |
| Anchors agreeing, of 18 | 12 | 11 |
| Scale | 0.011917 | 0.012504 |
| Rotation, degrees | 0.630 | -0.014 |
| PDF covered by the reference | 35.5 % | 99.9 % |
| Reference covered by the PDF | 37.7 % | 99.8 % |
| Fits matched, of 360 | 7 | 357 |
| Unmatched fits | 353 | 3 |
| of which "the reference lacks it" | 173 | 0 |
| Reference circles and arcs with no fit, of 1,213 | 1,206 | 857 |
| Matched fits flagged for the radius | 5 | 0 |

No other sheet has a row of the table that differs in any of its thirty-eight columns
(the rows of the other sheets are byte for byte the same). Of
the seven fits that were matched, all whole circles, each is now on another reference
circle and nearer it (centre error 0.050 to 0.496 mm before, 0.044 to 0.112 after); none
had an end error. The 162 arcs matched now have end errors of 0.079 mm at the median and
0.184 at the most; 194 of the 195 matched whole turns follow the sheet's layout in device
units. Twelve places were read by coordinates, every thirtieth matched fit (15 fits): each
reference has the fit's centre within 0.02 to 0.11 mm and the angles the fit has (a quarter
from 90 to 180 on one from 90 to 180, an arc from 213.8 to 270.6 on one from 214.1 to 270,
three rings of 8.5, 4.5 and 1.5 units on circles of 9.60, 5.54 and 2.22 about one centre).
The five circles of half a unit that kept the radius flag on this sheet (issue 151) were
mispairings of the placement and are gone.

| 326 pairs | 0.21.0 | now |
| --- | --- | --- |
| Fits | 265,950 | 265,950 |
| Matched | 254,145 | 254,495 |
| Circles on a reference point | 7,844 | 7,844 |
| Unmatched fits | 3,961 | 3,611 |
| of which "the reference lacks it" | 977 | 804 |
| Reference circles and arcs with no fit | 112,502 | 112,153 |
| Doubtful among the matched | 1,198 | 1,193 |
| sharing a stretch of their reference | 172 | 174 |
| under half along their reference | 483 | 481 |
| radius over twice or under half | 585 | 580 |
| Sheets whose reference has under 90 % of the PDF | 13 | 12 |
| unmatched fits there, and on the others | 2,940 and 1,021 | 2,587 and 1,024 |
| reference with no fit there, and on the others | 9,528 and 102,974 | 8,322 and 103,831 |

Every difference is `dd20-1.pdf`. The two fits more that share are a ring of 4.5 units and
one of 2.5 on one circle of that sheet (the next part).

**A second fault, measured and not fixed (issue 161): the refining stops before it has
settled.** The
six passes are a fixed number. Continued until a pass moves no corner of the PDF's box by
more than 0.001 mm, the refining takes 1 to 30 passes more and moves the placement of every
sheet: 0.015 mm at the median, over 0.05 mm on 34 sheets, over 0.2 mm on two.

| Sheet | Moved | PDF covered | Reference covered |
| --- | --- | --- | --- |
| `dt71` | 2.05 mm | 50.5 to 99.9 % | 11.2 to 22.5 % |
| `ec33` | 0.32 | 54.2 to 57.9 | 58.0 to 61.9 |
| `dmh17` | 0.20 | 99.82 to 99.89 | 98.82 to 98.98 |
| `tm16000` | 0.03 | 88.56 to 88.54 | 75.00 to 74.74 |
| `tm5000` | 0.10 | 88.90 to 88.89 | 74.18 to 74.00 |
| `ec34` | 0.10 | 63.46 to 63.44 | 56.06 to 55.92 |

`dt71.pdf` is the clear case: five anchors within 10 by 33 mm start it at a scale of
0.033651 turned 0.29 degrees, and the settled placement is 0.033326 and 0.002 degrees with
the reference on 99.9 % of the PDF (its DXF holds four variants of the sheet, so the PDF
has 22.5 % of it). Its 578 unmatched fits and its 141 of the class above are an effect of
that placement, as was said of it in the part before. But settling is not adopted: a share
goes down on 155 of the 326 sheets, by 0.26 % of the reference at the most (`tm16000`), and
the rule here was to take a change to the placement only where no sheet is worse. With the settled
placements (on the reader of 0.21.0 with the rule of the next part) 14 sheets gain 645
matched fits (`dt71.pdf` 41 to 604, `ec33.pdf` 386 to 453, twelve others one to three) and
five lose 14 (`dd16.pdf` 7, `dd11b.pdf`, `ec34.pdf` and `en02.pdf` 2 each, `dd50a.pdf` 1);
fits sharing a reference go from 170 to 98; the end error of a matched arc is over 0.01 mm
smaller on 17,250 fits and larger on 12,313, and over 0.1 mm larger on 27 (`dmh17.pdf` 18,
`dml30.pdf` 8, `dd16.pdf` 1). The losses were not read.

**Tests** (written by hand): `ReferencePlacerTests`. A sheet at 1:80 with two sets of
texts, one standing 6 mm to the right on the paper: with six of those and five of the
others the placement of the five is taken and both drawings are covered; with five and six,
and a view in the reference that the paper lacks, the other is tried and not taken; where
the first covers both drawings nothing else is tried; where all agree there is one. The
choice among placements by their shares (a fifth more taken, a fiftieth more not, less not,
the most of several). The agreements: most anchors first, the first the one `robustFit`
gives, no two of the same anchors, the same sets with the anchors in the other order.

**Not verified.** One sheet shows the fault and one sheet is fixed, so the rule is shown
to do no harm on the other 325 and to be right on one. A sheet whose right placement has
under half the anchors of a wrong one, or fewer than three, is not found by it. The shares
are of length: a wrong placement that covers long lines by chance could outdo a right one
on a sheet of parallel lines, which no pair here shows. A file of kept placements
(`PDFPROBE_PLACEMENTS`) made before this change holds the old placement of `dd20-1.pdf` and
is to be deleted.

### Whole turns still off their circle, and marks the reference draws in lines (2026-12-27)

Issues 151, 133 and 156, with what 136 and 127 have left. Scoring only. The figures are on
the reader of 0.22.0 (a device step on 289 of the 326 sheets, a layout on 114), with the
placement of the part above; the table over the pairs is the same on the reader of 0.23.0.

**`dd16.pdf`, two whole turns (issue 151), read by coordinates.** About (250.5495, 87.6488)
the reference has three `CIRCLE`s of 140, 125 and 20 drawing units: 20.68, 18.47 and 2.95
device units of 0.0847 mm. The PDF strokes three rings in boxes of 39, 35 and 3 units (19.5,
17.5 and 1.5 units), about (250.572, 87.758), which is 0.111 mm or 1.31 units from the
reference's centre. Each ring is what the layout makes of its own circle (the fraction
dropped: 20, 18 and 2 units, less a half). The farthest point of the outer ring from its own
circle is 1.18 + 1.31 = 2.49 units, 0.2105 mm, past the on-circle tolerance of 0.2 mm, and
from the next circle in 1.03 + 1.31 units, 0.199 mm: so it was on the circle of 125 with the
ring of 17.5, and the two were flagged as sharing. The second place is the same with
`CIRCLE`s of 40 and 25 (5.91 and 3.69 units) about (41.867, 95.574) and rings of 4.5 and 2.5
units 0.087 mm off: 0.205 mm from its own.

So nothing is wrong in the file or the reference. A turn is up to a unit and a half inside
its circle by the layout, its box is laid on whole units, and at 300 to the inch those two
together pass 0.2 mm.

**The rule.** On a sheet with a layout, a whole turn of curves is also on a reference
`CIRCLE` that the layout gives for its radius where no point of it is more than 2.5 units
from that circle (`DeviceLayout.farthestUnits`: a unit and a half of shortfall and one of
the box). What the code asks is that the distance between the two centres and the
difference of the two radii add to no more than 2.5 units, which for a turn that goes
round the centre of its circle is the distance of its farthest point from it, and which
keeps out a small ring wholly outside a circle (every point of such a ring is near the
circle; asking the farthest point alone would have let its centre be about 4 units off).
Nothing in the pairs is admitted by the difference: the table is the same with either.
The length is capped at the bound of the search (0.5 mm), which a grid coarser than 127 to
the inch would reach; no pair has one. "Past the tolerance only at 300 to the inch" is for
the default on-circle tolerance of 0.2 mm; with a smaller one the finer grids are asked
too. The layout is the one the plain tolerance shows; an arc of the reference, a circle
from chords and a circle the layout does not give are asked the tolerance as before. On a
grid finer than 0.08 mm 2.5 units are under the tolerance and nothing is asked: of the 289
sheets with a step, 173 are at 1200 to the inch (0.053 mm), 103 at 600 (0.106 mm) and 13 at
300 (0.212 mm), so the rule can act on those 13 and on none of the other 276, and the table
of the other 313 sheets is byte for byte what it was.

*What a plain wider tolerance does was measured first* (2.5 units for every fit on the 13
sheets): 15 fits gain a reference and 6 move, and among them two arcs from chords of
`dd16.pdf` leave an arc of 1.2507 mm for one of 1.0006 with their end errors going from
0.064 and 0.100 mm to 0.208 and 0.223, one of `dd13r.pdf` and one of `dd13t.pdf` move
likewise (0.231 to 0.201), and two rings of `dd16.pdf` go onto the next circle in, which
the layout does not give. That is why the rule asks the layout and whole turns only.

| Sheet | Fit | Ring, units | Was | Now on a `CIRCLE` of, units | Centre off, mm |
| --- | --- | --- | --- | --- | --- |
| `dd13r` | 107 | 7.5 | unmatched | 8.87 | 0.097 |
| `dd13t` | 56 | 7.5 | unmatched | 8.87 | 0.095 |
| `dd16` | 268 | 17.5 | unmatched | 18.47 | 0.122 |
| `dd16` | 276 | 19.5 | on 18.47, sharing | 20.68 | 0.111 |
| `dd16` | 323 | 4.5 | on 3.69, sharing | 5.91 | 0.087 |
| `dd16` | 344 | 1.5 | unmatched | 2.95 | 0.083 |
| `dd20-1` | 286 | 17.5 | unmatched | 18.46 | 0.130 |
| `dd50a` | 16 | 16.5 | unmatched | 17.72 | 0.098 |
| `dd50a` | 219 | 1.5 | unmatched | 2.95 | 0.088 |
| `dd50a` | 224 | 1.5 | unmatched | 2.95 | 0.084 |
| `dd50b` | 36 | 2.5 | unmatched | 3.69 | 0.102 |
| `dd50b` | 147 | 12.5 | unmatched | 13.30 | 0.134 |
| `dd50b` | 311 | 4.5 | unmatched | 5.91 | 0.091 |

Those are all the fits that change: eleven gain a reference, two move, and the two rings
they shared with (`dd16.pdf` 277 and 324) lose the flag. All thirteen were read by
coordinates: each is a ring about the centre of one to three reference circles, the other
rings of the symbol that are matched are on the other circles, and the one it has now is the
one of its rank.
All follow the layout (radius error -0.79 to -1.44 units). None has an end error, being
whole circles.

| 326 pairs | 0.22.0 | with the placement (issue 142) | and this rule |
| --- | --- | --- | --- |
| Fits | 265,950 | 265,950 | 265,950 |
| Matched | 254,145 | 254,495 | 254,506 |
| Unmatched fits | 3,961 | 3,611 | 3,600 |
| of which "the reference lacks it" | 977 | 804 | 804 |
| Reference circles and arcs with no fit | 112,502 | 112,153 | 112,140 |
| Doubtful among the matched | 1,198 | 1,193 | 1,189 |
| sharing a stretch of their reference | 172 | 174 | 170 |
| under half along their reference | 483 | 481 | 481 |
| radius over twice or under half | 585 | 580 | 580 |
| Whole turns on a sheet with a layout that follow it | 50,185 of 51,267 | | 50,392 of 51,472 |

(The middle column is of the reader of 0.21.0, whose counts in these rows are those of
0.22.0.) Six turns stay out by a little, 2.51 to 2.60 units from their own circle:
`dd16.pdf` 182 and 266 (2.53), `dd50b.pdf` 310 (2.51), `dd20-1.pdf` 318 (2.52, sharing with
319), 294 (2.52) and 179 (2.60). The bound was taken from the issue before they were seen and
was not moved to take them. On the placements of 0.21.0 the rule also paired one circle of
half a unit on `dd20-1.pdf` with a centre 0.277 mm away: a layout rule is as good as the
placement.

**`tm5000.pdf`, two whole turns (issue 151), read by coordinates.** At (74.613, 150.644)
and (87.525, 150.644) the PDF strokes rings in boxes of 3 units (1.5 units of 0.0423 mm),
and the reference has one `CIRCLE` at each, of 12 drawing units (3.55 device units), in a
slot between two `LINE`s 0.75 mm apart. On the same sheet 83 turns on a reference of 3.55
units are drawn at 2.5 units, as the layout says, and 1,307 on the other sheets that drop
the fraction (counted on the reader of 0.21.0); its 210
turns of 1.5 units are on references of 2.95 (10 drawing units). So these two rings are what
the driver makes of a circle of 2 to 3 units, 6.8 to 10.2 drawing units, where the reference
has 12. The second is also 0.217 mm to the right of its reference circle, and the PDF has
an upright there at x 87.715 where the reference's is at 87.309. The inference is that the
reference differs from the drawing that was printed at these two places (the sheet is one
of the twelve under 90 %); no rule follows.

The rest of the issue: the five circles of half a unit on `dd20-1.pdf` that kept the
radius flag were mispairings of its placement and are gone. Which Distiller sheet stopped
showing a layout, and the four circles between 6,132 and 6,128, were not looked into.

**Distiller's turns that do not follow the layout (issue 156).** On the 32 Distiller sheets
with a layout, 1,077 matched whole turns do not follow it (26,489 do). Eight were read in
the file, on `el12`, `el23`, `el03` (two), `en01`, `en45`, `ec03` and `es19`. Each is one
stroke of two halves (`m`, two `c`, an `l` of no length, two `c`) in a square box of an odd
number of units: 17, 13, 27, 15, 21, 23, 21 and 17 for reference radii of 8.86, 7.09, 14.21,
7.90, 10.51, 11.54, 10.72 and 9.45 units, which is twice the nearest unit less one each
time. So Distiller does not draw them at their true radius: it draws them as the layout
says, at the nearest unit less a half. They fail the test because the stroke is lopsided:
its four points are 8 units to the left of and below the point the halves are drawn about
and 9 to the right and above (for the box of 17), so the circle fitted to it has a radius
0.06 to 0.14 unit from the half box, and `DeviceLayout.onHalf` asks 0.06. By the box of
the turn's own stroke, over all of them: 1,012 of the 1,077 are in a square box of an odd
number of units whose half is the nearest unit to the reference's radius less a half (the
fitted radius is 0.088 unit over half the box at the median, against 0.034 for the turns
that follow); 34 are in a box of an even number; for 31 the measure picked no single
square stroke. Not built: asking the box of the stroke in place of the fitted radius, which
would be a change to what shows a layout and needs its own measurement. The 34 were not
read.

**`c3000x.pdf`: the marks are not mirrored (issue 133).** The reference has 16 `ARC`s on
its mark layer with sweeps of 65.6 and 64.0 degrees (four each of 12.8, 16, 32 and 40
drawing units, from 90 to 155.6 and from 206 to 270 degrees). All 16 are matched, by fits
within 0.006 mm in centre and end. The fits the issue took for their mirror images (from
32 to 96 degrees, radii 0.24 and 0.60 mm) are another part of the same mark: the curve on
its right-hand side, which the PDF strokes as two curves and the reference draws as a chain
of 18 short `LINE`s (the layer has 4,017 `LINE`s, 457 `ARC`s and 6 `CIRCLE`s). Read at six
marks. So no reference fault is there to name. What the sheet shows is general: every one
of its 170 unmatched fits is an arc of curves with all of its points within 0.02 mm of
reference geometry, where the reference has lines and no arc. Over the pairs, 1,291 of the
3,600 unmatched fits have every point within 0.2 mm of reference geometry and 881 within
0.05 mm (`c3000x` 170, `hkpc2` 124, `c5000x` 116, `hk60000` 107). A class for them ("the
reference draws it otherwise", issue 163, which also corrects the diagnosis of 133) was
measured so far and not built; none was read outside
`c3000x.pdf`, and whether the reader's arcs there are right (an ellipse read as two arcs
would look the same) is not shown by lying on the lines.

**Issues 136 and 127, what is left.** The `along` flag is on 481 matched fits on 64 sheets
(511 at the issue): 240 wholly past the end of their arc, 442 of a radius of 0.2 mm or
less; `en12` 77, `es04` 56, `el12` 53, `es03` 52, `ec33` 38, `dmh17` 26, and `ec29.pdf`
still its 15. The two doubtful gains on `dd20-1.pdf` went with its placement. The residual
the issue asks for now exists per sheet (the covered shares, and `geometryResidual`), but
no allowance is scaled by it: that rule was not built. 170 matched fits share a reference
(216 at the issue's last count): `au13` 46, `dmh17` 34, `es18` 20, `ec19` 16, `en45` 10,
`ec11` 8 and 36 on thirteen other sheets. The chains of `au13.pdf` and `dmh17.pdf` need an
assignment along the whole chain, and `es18.pdf` a bound for copies; neither was tried.
With the settled placements of the part above 98 share, so part of this is the placement.

**The order of the file (issue 162).** With the fits and the reference's entities both
reversed, 33 of
the 326 sheets give a line of the comparison that differs, and none a different count of
matched or unmatched fits. All are ties between reference entities that are the same
circle: 15 sheets pair an arc with one or the other of two half arcs of one circle (the end
error differs by 0.0003 mm), 17 pair a circle with one or the other of two copies a few
millionths of a millimetre apart, and on `en41.pdf` an arc the reference draws both whole
and as three pieces end to end has the whole or the pieces, which moves the count of
reference arcs with no fit by two. They are in arcs and copies, which nothing here changes.

**Tests** (written by hand): `ArcLayoutReachTests`. A symbol of two rings 1.3 units off the
centre of its two circles: the outer ring has its own circle and follows, in three orders of
the fits and both of the file, and with no step is on the inner circle; 1.4 units off it is
not; a circle the layout does not give at 2.5 units, a circle from chords and an arc of the
layout's radius are not taken; a ring of half a unit wholly outside a circle the layout
gives, 2.47 units from it at the farthest, is not taken; at 1200 to the inch nothing is
asked. Added in review to `ArcUnmatchedClassTests`: the driver's stroke of `dd16.pdf` that
starts half a unit from its end is `referenceLacksUnclosed`; an `ELLIPSE` of equal axes and
a polyline of two bulged halves within reach make a fit `undecided`, and an ellipse half as
high or the same corners joined straight do not; the circle of a bulged segment.

**Not verified.** The rule acts on 13 sheets of one driver and changed 15 fits, all read.
The 2.5 units are an argument (1.5 and 1), not a measured limit, and six turns just past it
stay out. That the reference of `tm5000.pdf` differs at the two rings is inferred from the
radius and the offset; the drawing that was printed is not at hand. The reading of
Distiller's rings is eight strokes and a count by boxes; the driver's rule was not derived.

### A loop and a pointed stroke that are cut as no circle is, and the order of the sweeps (2026-12-27)

Issues 164, 160 and 125: what the cut of a closed stroke (the part above on hooks and sweeps)
was not yet asked of, and the one question that part left unbuilt. The baseline is 0.23.0,
whose `fittedDrawing()` is that of 0.24.0. **Every misread here is hand-built. None was found
on a real sheet.** The sets are those of the parts above unless said: hand-built outlines at 40
placements, rounded to grids of 0.085, 0.042 and 0.021 mm and in numbers of five decimals.
The one change made can only refuse a circle: in the loop's stage the new question is a
`continue` before the plan is touched. In every hand-built loop whose read changed, the read
is that with `bridgedCircles` off.

**The loop `bridgedCircles` closes (issue 164).** The rule of 0.22.0 asked nothing of how its
loop is cut, and arc recovery's tolerances can take all of a small polygon with rounded
corners but one side of one step: 18 of the 7,040 polygons of the 0.021 mm grid and 10 of the
720 hexagons of issue 125's table were a `CIRCLE` by it, 0.05 to 0.15 mm in half-width. With
`closedCurvePieces` on, the loop is now asked what a closed stroke is asked
(`ClosedCurvePieces`), about the arc's circle and with the step of the page's grid as the
rounding: the one piece is a hook of the cut, so under a third of the loop's longest chord;
there are no more than two hooks; and the other curves are of one sweep. The loop's strokes
are first put in the order of the ring, a stroke drawn the other way being turned round, so
that every curve sweeps the same way. A refused loop is read as with `bridgedCircles` off.

| Set | `CIRCLE` by this rule, 0.23.0 | now |
|---|---|---|
| Polygons of the 0.021 mm grid (7,040) | 18 | 2 |
| Hexagons of the issue's table (720) | 10 | 0 |
| Two half strokes as the driver makes them (3,200 hand-built loops: radii of 0.065 to 5 mm that are 2.9 steps or more, grids of 0.021, 0.042 and 0.085 mm, the pieces along x and along y) | 1,680 | 1,680 |
| Circles in 4 to 32 curves (74,880, of which 47,970 are read as a `CIRCLE` by some stage) | 9 | 0 |

The last row is the cost: **every circle that this rule read in the circle sets is refused**, 3
in 14 curves, 3 in 16, 2 in 20 and 1 in 32, 0.063 to 0.127 mm in radius, all on the 0.021 mm
grid; none in 12 curves or fewer. All nine are refused by the first condition alone, that the
piece is a hook: their longest curve is under three steps. Without that condition the guard
refuses 17 of the 28 misreads of the first two rows and none of the nine; with it, 26 and all
nine. It is kept: 6 of the 10 hexagons of the issue depend on it, and what it loses is circles
of 14 curves or more that are 3 to 6 steps in radius. The 2 polygons left are pentagons, of 0.05 and
0.1 mm, whose sides and corners differ in sweep by less than two moved ends add.

With the sides as curves the limits of the part above move on the 0.021 mm grid only: of
the shapes of its first set, 16 fewer strokes are a `CIRCLE` by any stage (2,388 to 2,372),
and one cell of "The limit by shape and size" changes, the pentagon with corners of 0.3, from
1 of 40 at 0.075 mm to 8 of 40 at 0.05 and none from 0.075. The fine row of the issue's table
for hexagons is 198 of 960 (208 in 0.23.0).

**Sides written as lines that round to no length (issue 160): measured, not adopted.** A polygon whose sides are
written with `l`, each rounded to nothing, is curves and repeated points, and the points were
left out before the cut is asked. The rule tried made a joint where the stroke repeats its
point a hook of no chord. Points written one after another are one joint, and so are one before the first
curve and one after the last. The set with its sides as lines, `CIRCLE` by any stage:

| Grid | Square | Hexagon | Pentagon | Triangle | Octagon | Obround |
|---|---|---|---|---|---|---|
| 0.085 mm | 31 to 2 | 31 to 0 | 19 to 0 | 7 to 0 | 11 to 4 | 191 to 188 |
| 0.042 mm | as before | 1 to 0 | 2 to 0 | as before | as before | as before |

By the closed curve rule these are 29 squares, 31 hexagons, 19 pentagons, 7 octagons, 7
triangles and 3 obrounds on the 0.085 mm grid, 1 hexagon and 2 pentagons on 0.042, and none
of the polygons is left; what stays is by the tolerances. The 0.021 mm grid and the exact
numbers do not change.

**What it costs.** Circles in 4 to 32 curves, 15 radii from 2 to 300 steps at 40 placements,
600 for each number of curves, with a `l` to where the pen is written at some joints.
`CIRCLE` by any stage, 0.23.0 and now:

*After every curve.* A writer that does this writes, number for number, what a polygon whose
sides rounded to nothing is, so no rule can keep one and refuse the other:

| Grid | 4 curves | 6 | 8 | 12 | 16 | 32 |
|---|---|---|---|---|---|---|
| 0.085 mm | 597, 23 | 548, 0 | 464, 2 | 326, 0 | 263, 8 | 165, 24 |
| 0.042 mm | 595, 161 | 548, 39 | 450, 19 | 295, 7 | 225, 0 | 144, 0 |
| 0.021 mm | 553, 513 | 510, 384 | 455, 328 | 331, 175 | 268, 113 | 143, 17 |
| exact | 600, 600 | 600, 600 | 600, 600 | 600, 600 | 600, 600 | 600, 600 |

*At fewer joints.* Between the two halves only, as Distiller writes it: 4 to 12 curves lose
none; 16 curves go from 263 to 260 on the 0.085 mm grid; 32 curves from 165 to 162 there and
from 143 to 142 on 0.021. Between the halves and at the end: on the 0.085 mm grid 12 curves go
from 326 to 325, 16 from 263 to 256 and 32 from 165 to 159; on 0.042, 12 curves from 295 to
293; on 0.021, 32 curves from 143 to 142. A circle with the driver's two hooks and one
repeated point has three hooks and would be refused; none of the 422 on the pairs has a
repeated point.

**Not built.** What the rule refuses differs from a circle by less than the file's rounding:
a polygon whose sides are all under a step is a circle to the precision of its own file. The
price is paid by true circles, and by almost all the small ones of a writer that repeats its
point after every curve. No sheet shows either shape or writer. The choice is the one made for
`closedCurveCircles` (issue 98), to keep the circles; issue 160 stays open, and commit
`84c6dc2` holds the rule with its tests.

**The order of the sweeps (issue 125): measured, not adopted.** A polygon's sweeps go long,
short, long, short all the way round, and the rounding of a circle's does not as a rule. For
a stroke of an even number m of pieces (6 or more) in which every longer one is longer than
both its neighbours, let D be the mean of the even sweeps less the mean of the odd, and
z = |D| sqrt(m) r / (4 sigma), which is D in its own standard deviations where the rounding
is taken as noise of sigma, a step over the square root of 12. Rounding moves a point by 0.71
of a step at most, so a circle has z of no more than sqrt(6 m), to the error of its fitted
centre. A stroke was to be refused where z is over a bound. Measured over every stroke the
closed curve rule reads in the sets (29,246 of them circles):

| Bound on z | Circles lost | Squares, hexagons of the issue's 0.085 mm table (216, 146 read by the rule) | Misreads of the first set on 0.085 mm (4,307) | In exact numbers (100) |
|---|---|---|---|---|
| sqrt(6 m), which the rounding cannot pass | none | 28, 0 | 9 | 0 |
| 4, raised for a symmetric cut (the lesser of 4 s and sqrt(6 m), s = 2 where 8 divides m, 1.41 where 4 does) | none | 28, 15 | 27 | 0 |
| 6 | 10, all in 24 curves | 38, 15 | 46 | 38 |
| 5 | 2 in 8 curves, 6 in 16, 9 in 20, 17 in 24, 2 in 32 | 38, 21 | 67 | 38 |

None of the 422 circles of the pairs alternates so, and no bound refuses one. **None was
built.** The bound that has a reason removes no hexagon, which is what the issue stays open
for, and the 28 squares it takes are as many as the tighter bound of 0.85 of a step took,
which was not adopted. The bound of 6 loses no circle of 12 curves or fewer in these sets and
takes 10, all of 24 curves; for that it removes 15 of the 146 hexagons of the issue's table, 1 of the 95
of the first set and 46 of its 4,307 misreads. It is also fitted to these sets: the largest z
of a circle of 8 curves in them is 5.51, and the rounding allows 6.9.

The bound of 4 raised for a symmetric cut does better than either on these sets: it loses no
circle and removes 28 squares, 15 hexagons and 27 misreads. It was not built because the
number 4 has no argument behind it and was fitted to the sets it is scored on. It is the one
to take up again, with sets it has not seen.

**Checks.** Every page of the paired folder, of the synthetic pairs and of the unpaired
folders (954 files, 2,426 pages) gives the same fits, to the last digit printed, and the same
number of entities of each kind as 0.23.0: no loop of any of them is one the new question
refuses. So the 19 circles of the loop rule and the 422 of the closed curve rule on the pairs
are circles still, and the table of `arc-pairs` over the 326 pairs is that of 0.24.0: 265,950
fits, 80,824 circles, 185,126 arcs, 254,506 matched, 3,600 unmatched, 112,140 reference
circles and arcs with no fit.

**Not verified.** No sheet has the misread, so nothing here is shown on a file a writer
made. Whether any writer repeats its point after every curve is not known. The half strokes of the third row of the
first table are built from the driver's operators and are not its file. The order of the
sweeps was tried with this one statistic, and a stroke of an odd number of pieces cannot
alternate so and is not asked.

### Traced input (2026-12-24)

One page, so a first look and no more: a dimensioned section of a rail from a published standard,
a picture of 1058 by 836 pixels (0.2024 mm to the pixel on the paper, the drawing at about
1:2.2), traced two ways and read with `pdfprobe arcs`. Chords: the skeleton of the ink walked into
425 polylines and simplified at 0.6 pixel, 863 segments. Bezier: the same points joined by
Catmull-Rom curves, 748 curves. The page is not in the repository.

| input | options | fits |
|---|---|---|
| chords | default | 0 |
| Bezier | default | 279, radius 0.11 to 3.98 mm, median 0.53: the wobble of the trace |
| chords | `--traced 0.2024` | 9 |
| Bezier | `--traced 0.2024` | 9 |

The nine, by where they are on the drawing (the radius it states, on the paper, in brackets):

| what | chords | Bezier |
|---|---|---|
| the two corners of the head (5.9) | 4.68, 4.85 | 4.82, 4.84 |
| the two fillets of web and foot (6.8 and 9.0, compound) | 8.12, 8.61 | 6.30, 9.44 |
| a fillet under the head (compound) | 5.10 | 4.96 |
| the two bolt holes of the side view | 1.37, 1.35 | 1.36, 1.32 |
| a stroke of a letter | 1.07 | 1.09, 1.03 |
| four chords along the lettering under the section, no arc of the drawing | 103.6 | none |

So the preset takes the trace's wobble out (279 fits to 9) and finds the corners, fillets and
holes, and the radii are rough: the two corners come back 17 to 20 per cent under what the
drawing states, alike in both tracings, and a compound curve comes back as one arc. The crown of
the head (36 and 134 mm on the paper, compound) and the sides of the web (224 mm, a bow of under
three pixels) were not found. Two of the nine are a letter's strokes, and one in the chords is no
arc at all. Which of the limits costs a true arc on other drawings, and what a better tracer
changes, was not measured.

### Traced input against the later rules (2027-01-02)

The floor and the preset above were written on a reader 156 commits older than the one they were
merged into, so both were checked against the rules added in between.

**The floor.** `minimumSagitta` was asked in arc recovery and in the circle test of chains of
curves and of runs of chords. It is now asked at every place a circle, arc or ellipse is made:
also in the search of runs under eight chords, of a closed stroke of chords asked whole, of the
driver's circle of one unit, of ellipses and elliptical arcs, and of dashed circles, arcs and
ellipses. `MinimumSagittaTests` and `TracedArcTests` hold each check: with any one switched off,
a test fails. The grid-gap and bridged-circle rules do not ask it, since the arc they close has
passed it and bows by the same radius.

One rule is asked only where the tolerances took an arc: the closed-stroke rule of curves. With
the floor refusing those arcs it was not asked, and a circle far over the floor was lost. Of 415
circles written by hand in 4 to 12 curves on a grid of 0.085 mm and found by default, a floor of
a third of the radius lost 156. An arc the floor refuses now counts as taken there, and none of
the 415 is lost.

What the floor changes on the paired sheets, at 0.1, 0.3 and 1 mm: of the default read's fits
that bow at least the floor (145,303, 47,451 and 9,321), all but 5, 2 and 0 are still there as
they were, and no circle is gone. The 5 are arcs of the circle test of chains that go when a
smaller arc beside them is refused; each of the 2 is now part of a longer arc. The fits that bow
under the floor (38, 57 and 44) are each part of a circle stroked in more than one dash pattern.

**The preset.** Read again on input made for this, none of it in the repository:

- a sheet of 32 hand-drawn shapes, 3 pixels wide: 8 circles of 6 to 70 pixels in radius, 6
  quarter fillets of 6 to 70, and 18 shapes with no circle (regular polygons sharp and rounded,
  ovals, obrounds). Traced three ways (the skeleton of the ink as chords, Catmull-Rom curves
  through the same points, potrace's outlines), each written at 125, 300 and 600 pixels to the
  inch;
- the rail section again, traced by a skeleton tracer (1,556 chords, so not the file of
  2026-12-24) and by potrace (polygons and curves).

Of the 14 shapes with a true circle, those that got one:

| trace | older reader, preset as written | merged reader, preset as written | merged reader, preset now |
|---|---|---|---|
| chords, 125 | 9 | 9 | 9 |
| chords, 300 and 600 | 9 | 3 | 9 |
| Bezier, 125 / 300 / 600 | 9 / 10 / 10 | 9 / 10 / 10 | 9 / 10 / 10 |
| potrace, 125 / 300 / 600 | 9 / 9 / 9 | 9 / 9 / 9 | 9 / 9 / 9 |

What each new choice rests on:

- `gridMaximumChord` is `.infinity`. The whole-turn rule of issue 108 takes a turn of chords
  longer than three grid steps for a polygon. A chord trace in whole pixels at 300 or 600 to the
  inch lies on a grid of 0.085 or 0.042 mm, where that rule is asked, and it lost the six circles.
- `closedCurveCircles`, `gridGapCircles` and `bridgedCircles` are off. No fit on any of the 13
  inputs differs with the three on or off. They are off for what they read (a writer's circle of
  a few grid steps, a driver's device grid, Distiller's two half strokes), not for a measured
  effect.
- `chainCircles` stays on: with it off the counts on the sheet, and the fits on the skeleton
  traces of the rail, are the same. `closedCurvePieces` stays on: it only refuses, within rules
  that are now off. `ellipses` and `dashedLines` are off and were not measured on traced input.
- The preset's numbers (5 pixels, 3.5 pixels, 15 and 60 degrees, 3 chords) are as they were.

On the sheet's chord traces the merged reader finds 8 of the 8 circles whole where the older one
found 6. On potrace's polygons of the rail it finds 38 arcs where the older one found 25: the
difference is all in runs under eight chords (19 fits from both with `--min-lines 8`), which are
now sought in a stage of their own. Neither count was checked against coordinates.

**Limits seen**, with the preset as written and as it is now. Regular polygons of 7, 8 and 12
sides with exact corners are read as the circle through the corners (an octagon of 40 pixels in
circumradius, its sides 3 pixels inside; a dodecagon of 100, 3.4 pixels): a chord may subtend 60
degrees, and the middle of a chord is not counted in a run of chords. On the sheet an obround of
19 by 16 pixels is read as a circle, and so, in potrace's outlines, is a hexagon of 12 pixels in
circumradius.

**Default options.** With `minimumSagitta` 0 the read is that of the reader without this change.
`pdfprobe digest` and `pdfprobe arcs --detail` over the 953 files of the corpus, `arc-pairs` over
the paired sheets, and `arcs --dashes merged` over their 460 files, give output that is the same
byte for byte.

### Known limits of the spike reader

- A dashed line is a line type only where the writer used the dash operator, unless
  `PDF.ArcFitting.dashedLines` is set. The two Acrobat printer drivers draw each dash as a solid
  stroke, which by default stays a short `Continuous` line (273 of their 289 pairs, "Line types"
  above). The option recovers the straight ones of three dashes or more and the circles and
  arcs of four or more (82 per cent of those entities on the pairs; "Dashed lines drawn as
  strokes" and "Dashed circles and arcs drawn as strokes"), and the ellipses whose dashes go
  all the way round ("Dashed ellipses drawn as strokes"); no dashes along an arc of an
  ellipse or along a spline. A
  dash or a line width set through `gs` is not read (issue 40).
- Clipping paths and a form's bounding box are not applied, so geometry a printer would clip away
  is still in the drawing.
- Layers the document turns off by default are read like the others; `Document.layersOff` lists
  them.
- Vertical writing (`-V` CMaps) is advanced horizontally.
- Character widths in fonts with a predefined CMap other than Identity use the font's default
  width, since the code-to-CID tables are not carried.
- The PDFKit pairing assumes PDFKit's page coordinates are the PDF's own; this was checked on
  sheets whose page box starts at the origin. A run along or across the page is asked for through
  an axis-aligned box; an inclined run, whose box would take in its neighbours, from a point inside
  its first character to its end, which follows PDFKit's text flow along the run, and is filled
  only when the characters number its codes.
- Colours in Indexed, Pattern, DeviceN and Lab spaces are drawn black; device, calibrated,
  ICC-based and Separation colours are read.
- The comparison's reference reader runs `/usr/bin/unzip`, so it is macOS only.
- A font read from its embedded program (`embeddedFont`) is taken at its word: a writer whose
  Unicode `cmap` is not the real character mapping would give wrong text, which only the decoding
  says apart from `toUnicode`; private-use code points are not read as characters. Only TrueType
  programs (`FontFile2`) are read, from `cmap` formats 4 and 12, and only where the font has no
  `ToUnicode` map (or, if composite, an empty one); one that has a map keeps it, gaps included.
  Where a `CIDToGIDMap` stream does not show the CIDs to be Unicode, a space the subset left out is
  U+FFFD. One corpus file reaches this path, so how far it generalises is not measured.
- Text recovered by OCR (`PDF.Document.recoveringShapeText`, opt-in) is only as good as Vision,
  whose output differs by OS version and machine (the figures here are from macOS 27.2). It can read
  a character that looks like another as that one where the geometry cannot tell (`/` as `V` in
  `L/R`, `&` as a dot, a character under a ruling line), and Vision reports a confidence of 1.0 for
  nearly everything, so the confidence tells nothing: `.ocr` text is unchecked text. Any other ink
  under a line (a ruling line through a word) reaches the recogniser with it. Not looked at:
  clusters of fewer than two glyph pieces (a lone character cannot be checked), a line of two
  glyphs at an angle that is not along or across the page (the principal axis needs three), shapes
  over 64 page units, and pieces in a blob of more than 5,000 glyphs (hatching) or on a page so
  dense that grouping them would take too long. Three or more characters that are all plain
  vertical strokes (`I`, `l`, `1`, `|`, `!`) are refused, since a row of ticks reads that way, and
  that refuses a value such as `111` with them. A gap wider than a glyph cuts a line
  into words, each its own run; lines are not joined into blocks; a page's images are rendered under
  the shapes (a drawing over a full-page image gave two accepted strings that are not text), and
  superscripts and `1/2` come back as the recogniser writes them (`½`). An OCR run's `height` is
  the ink above its baseline, not a font size, and the baseline is estimated from where most
  glyphs stand. The first Vision call after a boot takes tens of seconds while the system loads its
  model.
- A traced scan is a poor source for it, and the three readings are what guards it
  ([#49](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/49)). One dimensioned section, a
  1058 pixel wide page image with text about 12 pixels high, traced to filled outlines with potrace
  1.16: 241 shapes, 43 clusters, 5 accepted (`153`, `127`, `130` right; `716` for 71.6 and `RIS`
  for R15 wrong), 38 refused, 6 of them as `inconsistent`, where the readings did not agree
  (`(49)` then `(44)`; `RAO` then `RIO` for R80; `NA`, right twice, then nothing). The decimal point of 71.6 is two pixels,
  which potrace drops as a speck by default, so the file's shapes draw `716` and all three readings
  agree on it. Traced with specks kept (`-t 0`) the point is a fourth shape, the readings are
  `71.6` at 40 pixels and `71.0` at 64, and the cluster is refused. `RIS` is Vision's own reading
  at every size. `R20` along a leader at 66 degrees is refused for `direction`: read as it runs,
  Vision gave `078` and said the line is upside down, and read the other way round it gave `R20`
  and said the same, so the two readings contradict each other on which way the text runs and
  neither is believed. Each reading's string, both ways round, is in
  `ShapeTextDecision.attempts`.
- A code a `ToUnicode` map does not cover takes the font's own character when its encoding is
  known, and U+FFFD otherwise, rather than being dropped. Codes from a symbolic, TrueType, Type 3
  or embedded font with no encoding are only guessed to be ASCII (`TextDecoding.asciiGuess`).
  PDFKit's characters replace a guess or a U+FFFD where the two differ, for runs along or across
  the page; for an inclined run they only fill in where this reader has none.

## Decision

Option 1 holds. CoreGraphics' scanner gives exact geometry, and this package's own font decoding
covers every font in the corpus except one Japanese font on the Fowler sheets, which PDFKit reads
(three runs on one sheet are read by nothing); an embedded font without a `ToUnicode` map is read
from the font file itself (its `cmap` table).
PDFKit is worth keeping as a cross-check and a fallback, through selection boxes only. PDFium would add a large
binary for nothing the corpus needs.

## Next

1. Done: the ODA text is recovered from the embedded font's `cmap` (`TextDecoding.embeddedFont`).
2. Done: arc and circle recovery from curves and from runs of short lines, tagged `FITTED` with
   the residual, radius fitted over the whole run (`PDF.Page.fittedDrawing()`, see Arcs). Curves
   are taken from 25 degrees and chords from 45; chords rounded to a coarse grid by the writer are
   taken at one grid step (2026-12-18, see Arcs). Still open: arcs of curves under 25 degrees,
   chords under 45 degrees (4,555 references of Acrobat PDFWriter's above the noise floor; a floor
   of 30 gains 1,225 references for 127 unmatched fits), flattened circles with a reference to
   check against. Ellipses, one spline for a chain of curves and for a smooth run of chords, the
   circle test for what the tolerances leave and a radius uncertainty are on by default
   (2026-12-18, see "Typed recovery by default"); still open: an ellipse large enough to score
   against (the corpus has none over 2.6 mm), and elliptical arcs under 100 degrees.
3. Done, see [dimensions and scale](dimensions-and-scale.md): dimension rebuilding without Jw_cad's
   flags (shared with OCCTSwiftIO#72), as `PDF.Page.recoveringDimensions(_:)` on SwiftDXF's
   `rebuildingDimensions`: value text first, then the dimension line, the extension lines and the
   arrowheads (filled-only paths, still `skipped["FILL"]` in `drawing()`). Diameters and radii are
   not rebuilt yet: the rebuild runs on `drawing()`, where circles are splines, and item 2's are
   not fed to it.
4. Done, on the same page: the scale from the values against the drawn lengths, with the evidence
   (values that support it, values that do not, each unexplained value as a warning, and per view
   what the view's own values favour, reported and not applied).
5. Wire into OCCTSwiftIO's `DrawingLoader` as `.pdf`. This package is public and LGPL-2.1 like
   OCCTSwiftIO, and builds for macOS, iOS and visionOS (the comparison's `unzip` reader is macOS
   only).
6. Done: text drawn as shapes is recovered by OCR on the rendered area (Apple Vision), accepted only
   where it agrees with the measured geometry (`PDF.Document.recoveringShapeText`, opt-in; the
   figures are in Results, section 2). It is the first piece of the raster path: its render and
   recognise steps are what the scanned sheets will use. What it leaves: a check of each recognised
   character against the ink it was read from (which would catch the look-alikes it passes), reading
   a cluster from its own shapes without the other ink under it, and joining lines into blocks.

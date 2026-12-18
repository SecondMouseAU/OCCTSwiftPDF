---
type: experiment
title: Typed recovery against synthetic pairs
resource: https://github.com/SecondMouseAU/OCCTSwiftPDF
tags: [pdf, typed-geometry, synthetic, dxf, measurement]
description: On 336 synthetic PDF and DXF pairs fittedDrawing() reads every line and circle as such, but 45 per cent of elliptical-arc length and, on the chord producers, half or less of the spline length arrives as the right kind. Nothing drawn is lost; the losses are in typing.
timestamp: 2026-12-18
---

# Typed recovery against synthetic pairs

**Status: measured 2026-12-18 on the typed recovery of commit `2f1fa8e`. No recovery code was
changed for it.**

The question: how well does `fittedDrawing()` turn a PDF back into the typed geometry of the DXF it
was made from?

```bash
swift run -c release pdfprobe typed [--tsv <folder>] <folder>   # about 30 s for the whole set
```

## The pairs

336 pairs from a synthetic pair generator kept outside this repository, in a snapshot taken before
its dimensioning and centre lines were reworked. 14 solids, each on first and third angle sheets (plain and dimensioned)
and an oblique sheet, written by OCCTSwift's PDFWriter at 0.1 and 0.01 mm deflection (chords),
CoreGraphics, cairo, and on two plain sheets Inkscape and LibreOffice (Bezier curves). The pairs are
not in this repository. None of the writers is Acrobat or Distiller, and none rounds to a coarse
grid, so nothing here speaks for those.

## How it is scored

- The transform is the manifest's (`sheet = pdf_pt / pointsPerMillimetre`); nothing is fitted.
  `fittedDrawing()` runs at its defaults.
- View geometry is what the DXF holds on `VISIBLE` or `HIDDEN` in a view. Centre lines, dimensions,
  text, border and title block are furniture: recovered length on them is not scored. This does not
  depend on the dimension style, so the command can be rerun on a reworked set.
- By coverage of length, not entity to entity: curves are cut into pieces of at most 0.1 mm, and a
  piece is on another curve within the tolerance and 30 degrees of its direction.
- **Recall**: the share of a truth kind's length read as the same kind. A whole circle or ellipse
  that lies on truth of its family counts as the same kind for the truth arcs it covers, which the
  DXF splits where they become hidden. **Precision**: the share of a recovered kind's length that
  lies on truth of its own family.
- A truth spline within 0.005 mm of a circle (flagged in the manifest) or of an ellipse (fitted by
  `EllipseThrough` here) may be read as that conic.
- Tolerances, above each producer's measured distance from its PDF paths to the DXF:

| producer | tolerance mm | measured p99.9 / max mm |
|---|---|---|
| occtswift-0.1 | 0.25 | 0.108 / 0.195 |
| occtswift-0.01 | 0.04 | 0.0195 / 0.020 |
| coregraphics | 0.04 | 0.010 / 0.016 |
| cairo | 0.04 | 0.009 / 0.016 |
| inkscape | 0.05 | 0.015 / 0.036 |
| libreoffice | 0.05 | 0.0135 / 0.016 |

Over half to four times these tolerances, and direction gates of 15 to 60 degrees, each producer's
headline figures move by at most 0.7 points; of the truth kinds only elliptical arcs move by more
than 2 (44.4 to 46.5 per cent).

## Results

`drawing()`, without recovery, leaves 0.0 per cent of the truth of any kind uncovered, and so does
`fittedDrawing()`. What follows is about the kind a curve arrives as.

Recall as the same kind, per cent of truth length (the length is of all producers together):

| truth kind | length mm | occt 0.1 | occt 0.01 | CoreGraphics | cairo | Inkscape | LibreOffice |
|---|---|---|---|---|---|---|---|
| line | 1,217,490 | 100 | 100 | 100 | 100 | 100 | 100 |
| circle | 26,205 | 100 | 100 | 100 | 100 | 100 | 100 |
| arc | 28,479 | 98.2 | 98.5 | 99.4 | 99.4 | 83.7 | 99.5 |
| ellipse | 10,763 | 100 | 100 | 100 | 87.3 | 92.6 | 0.0 |
| elliptical arc | 111,691 | 75.3 | 72.7 | 48.4 | 18.4 | 20.3 | 9.9 |
| spline | 51,685 | 31.3 | 48.3 | 75.7 | 79.2 | 81.7 | 81.8 |
| spline on a circle | 19,658 | 63.7 | 91.9 | 100 | 100 | 100 | 100 |
| spline on an ellipse | 13,482 | 60.8 | 66.5 | 88.7 | 78.0 | 83.7 | 80.7 |

Precision, per cent of recovered length on truth of its own family (a raw Bezier is one the reader
left as drawn):

| recovered kind | occt 0.1 | occt 0.01 | CoreGraphics | cairo | Inkscape | LibreOffice |
|---|---|---|---|---|---|---|
| line | 94.7 | 95.4 | 100 | 100 | 100 | 100 |
| circle | 100 | 100 | 100 | 100 | 100 | 100 |
| arc | 95.3 | 92.6 | 40.8 | 34.7 | 29.1 | 15.7 |
| ellipse | 100 | 100 | 100 | 100 | 100 | none recovered |
| elliptical arc | 100 | 100 | 96.0 | 100 | 100 | 100 |
| spline | 95.6 | 94.2 | 100 | 100 | 94.4 | 42.9 |
| raw Bezier | none | none | 5.9 | 21.1 | 18.4 | 47.0 |

Parameters of the conics that are found: circles are within 0.009 mm in centre and radius, whole
ellipses within 0.0055 mm, and arcs and elliptical arcs within 0.025 mm at the 95th percentile
(LibreOffice 0.14 mm). The worst is a CoreGraphics elliptical arc of 109 degrees read with a centre
3.2 mm and a major radius 3.4 mm off (`revolved-spline/first-std-plain/coregraphics`; a short arc
that does not fix its ellipse well, which is a guess). Of 5,546 truth corners (2,519 for Inkscape
and LibreOffice) none is rounded off.

## Why recall falls

1. **Elliptical arcs left as raw Beziers, 35,084 mm.** 10,897 mm sweep less than 100 degrees,
   which `EllipseTest.minimumSweep` rules out (and one Bezier gives 9 sample points, fewer than
   `minimumEllipsePoints`). The other 24,187 mm sweep 100 degrees or more, and for cairo,
   CoreGraphics and Inkscape nearly all of it is cut at every joint: 926 of the 935 joints cut are
   on subpaths where no coordinate grid was found, so `CurveJoints` allows a turn of 1e-9 radians,
   and the writers' joints turn by a median of 0.001 to 0.014 degrees (at most 0.18). LibreOffice's
   cut joints all have a grid, and turn by a median 0.11 degrees; why was not looked into.
2. **False arcs, 13,195 mm over elliptical arcs and 7,546 mm over splines.** A single Bezier, or a
   short chain, passes the circle test at the arc tolerance. For cairo 3,185 of the 3,456 arcs on
   elliptical arcs are one Bezier (CoreGraphics 2,787 of 3,095, Inkscape 1,471 of 1,492).
3. **Chords left as lines, 26,900 mm.** On the chord producers, elliptical arcs under 100 degrees
   stay 83 to 97 per cent lines where drawn with fewer than 24 chords; at 100 degrees or more with
   12 chords or more, 0 to 6 per cent. Splines of fewer than 12 chords stay 94 to 99 per cent lines,
   of 12 to 23 chords 70 to 83 per cent (`minimumSmoothChords` is 24), and of 24 or more still 26 per
   cent (0.01) and 49 per cent (0.1), which was not looked into.
4. **A smoothed spline that leaves its chords**, two pairs
   (`spline-edged-plate/third-std-dims/occtswift-0.01` and its first angle sheet): a spline made of
   113 chords reported `maxError` 0.002 mm and passed 11.45 mm from the chord path between two
   vertices, because `BSplineFit` measures its error at the vertices only. Since fixed, see "A
   spline between its vertices" below; the tables above are from before the fix.
5. **LibreOffice's whole ellipses** arrive as splines, arcs, Beziers and elliptical arcs, none as an
   ellipse (958 mm). It splits each curve differently from the other writers; the cause was not
   traced.

## A spline between its vertices

A spline smoothed from chords is now also held between their ends (`ChordStandOff`): at every point
it may stand off a chord by the vertex tolerance plus the chord's sagitta (a quarter of the chord's
length times the turn at its ends), and a run whose fit goes further stays chords. `maxError` is an
upper bound over the whole spline. Measured before and after:

| | before | after |
|---|---|---|
| synthetic: recovered splines and Beziers straying over the tolerance, `occtswift-0.01` | 2 of 174, 483 mm | 0 of 172 |
| synthetic: spline truth recovered as spline, `occtswift-0.01` | 48.3% | 45.6% |
| synthetic: the same, all producers | 63.2% | 62.6% |
| TECS: runs of chords smoothed (`smooth-census`) | 2,847 | 2,844 |
| TECS: `arc-pairs` fits, matched, unmatched | 257,760, 246,231, 3,687 | the same |
| PDFs folder: runs of chords smoothed | 1,091 | 1,091 |

The other rows of the typed comparison moved only as chords took the place of the two splines, and
`ellipse-census` did not change. Of the three TECS runs no longer smoothed, two had splines 1.56 and
0.97 mm off their chords with a reported `maxError` of 0.012 and 0.025 mm, and one stood 0.038 mm off
where 0.027 was the tolerance. The whole of a rejected run stays chords: splitting it and fitting
each side was not tried, and would be what wins back the lost spline length.

Arcs and ellipses from chords report the residual at the vertices, and stand off a chord between
them by about its sagitta. None was found to do more than that: the farthest any point of one was
from the operators that drew it was 0.19 mm on the synthetic pairs (`occtswift-0.1`, whose chords
are that far from the truth) and 0.10 mm on the PDFs folder.

## The arc fits `arc-pairs` leaves unmatched

None lies on furniture, and no glyph or text outline is among them. They lie on:

| producer | unmatched | elliptical arcs | other splines | splines on a circle (right) | other |
|---|---|---|---|---|---|
| occtswift-0.1 | 425 | 375 | 13 | 37 | 0 |
| occtswift-0.01 | 580 | 528 | 15 | 37 | 0 |
| coregraphics | 3,685 | 3,095 | 475 | 115 | 0 |
| cairo | 4,090 | 3,456 | 533 | 101 | 0 |
| inkscape | 1,742 | 1,492 | 212 | 38 | 0 |
| libreoffice | 3,385 | 3,100 | 215 | 44 | 26 |

They are small: on elliptical arcs a median radius of 0.4 to 1.3 mm and sweep of 44 to 58 degrees.

## Not measured

Layers, line types and hidden against visible; text and dimensions; how curves are split into
entities (a circle in ten arcs scores full marks); doubled or overlapping entities; anything smaller
than the tolerance; and nothing is compared with the solid.

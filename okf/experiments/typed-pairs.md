---
type: experiment
title: Typed recovery against synthetic pairs
resource: https://github.com/SecondMouseAU/OCCTSwiftPDF
tags: [pdf, typed-geometry, synthetic, dxf, measurement]
description: On 336 synthetic PDF and DXF pairs fittedDrawing() reads every line and circle as such, but 45 per cent of elliptical-arc length and, on the chord producers, half or less of the spline length arrived as the right kind. Three recovery defects found there are fixed (a spline that left its chords, elliptical arcs cut at every joint, single Beziers taken for arcs); the last is an option, because on real drawings it trades 236 true arcs for 118 false ones. A fourth reading (a run a circle fits that another curve carries on is a piece of that curve, not an arc) lifts arc precision on the Bezier writers by up to 25 points and is also an option, off by default: on real drawings it loses 52 or 371 matched arcs for 69 or 182 unmatched fits.
timestamp: 2026-12-24
---

# Typed recovery against synthetic pairs

**Status: measured 2026-12-18 on the typed recovery of commit `2f1fa8e`; three defects it found
were fixed on 2026-12-22 (the sections "A spline between its vertices", "Joints of curves" and
"Single Bezier curves as arcs"). The tables up to "Why recall falls" are from before the fixes, on
the 336-pair snapshot; the sections that follow give the before and after of each fix. "A piece of
a longer curve as an arc" was added on 2026-12-24, on the pairs as regenerated that day.**

The TECS `arc-pairs` rows of this page (fits, matched, unmatched) were counted with the match as
it was before 2026-12-26, a reference circle or arc within 0.5 mm in centre and radius. A match
also needs the fit's points on the reference's circle now ("A fit on the circle of its reference"
in [the spike](option-1-spike.md), issue 99), which takes 496 matches away, of the 250,121
of the reader of 0.14.0 and of the 250,481 of the reader of 0.15.0; the rows are left as
measured. The figures of the synthetic pairs do not
depend on it: `typed` writes the same report and tables with the rule and without. Of
those rows only the table of "A piece of a longer curve as an arc" was run with
`--exclude-layer ADD_LINE`, as it says; the rows before it were run without, by their
counts (246,228 matched and 3,660 unmatched where that table has 246,229 and 3,661 of the
same 257,730 fits), and the two kinds differ by a fit ("Two sets of counts one fit apart"
in [the spike](option-1-spike.md)).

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
   cut joints all have a grid, and turn by a median 0.11 degrees; why was not looked into. Since
   fixed, see "Joints of curves" below.
2. **False arcs, 13,195 mm over elliptical arcs and 7,546 mm over splines.** A single Bezier, or a
   short chain, passes the circle test at the arc tolerance. For cairo 3,185 of the 3,456 arcs on
   elliptical arcs are one Bezier (CoreGraphics 2,787 of 3,095, Inkscape 1,471 of 1,492). Now an
   option, see "Single Bezier curves as arcs" below.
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

## Joints of curves

The set used from here on is 364 pairs (the 14 solids as before, with the generator's later sheets:
70 each for `occtswift-0.1`, `occtswift-0.01`, CoreGraphics and cairo, and 42 each for Inkscape and
LibreOffice). The 336-pair snapshot the tables above are from was lost from the working folder, so
each figure below is a before and after on the 364, and the before of the first rows is the build
the section above ends at. The recall of the unchanged kinds is the same on both sets to a tenth of a
point.

The turn at a joint of two curves that were drawn as one smooth curve, by producer (joints of
curves that turn by under `cornerDeg`; the allowance `CurveJoints` gave a subpath with no grid was
1e-9 rad, and the one it gives one at the noise floor is `1.5 * 0.0017 mm * sqrt(1/h1^2 + 1/h2^2)`
for handles of length `h1` and `h2`):

| producer | joints | exactly aligned | turn p50 / p99, degrees | within the floor's allowance | within a 0.007 mm grid's |
|---|---|---|---|---|---|
| occtswift (both) | 438 | 100% | 0 / 0 | 100% | 100% |
| CoreGraphics | 8,102 | 37.7% | 0.002 / 0.47 | 99.3% | 100% |
| cairo | 8,094 | 19.8% | 0.035 / 1.53 | 99.3% | 100% |
| Inkscape | 4,581 | 18.9% | 0.031 / 1.47 | 99.2% | 100% |
| LibreOffice | 12,750 | 19.7% | 0.285 / 8.05 | 51.9% | 99.6% |

So a writer that rounds to a float or a hundredth of a point leaves a joint that a coordinate noise
at the floor explains, and LibreOffice's rounding is several times that: its joints turn as a
rounding to 0.007 to 0.01 mm would turn them, which the file's own grid does not show.

What changed:

- **The step a joint is read over** is the noise model's grid, or `JointPrecision.scatter` where
  that is coarser: the middle of `turn / sqrt(1/h1^2 + 1/h2^2)` over the page's smooth joints, as a
  grid step (a rounding of that step turns a joint by 0.41 step in its standard deviation, and
  the middle of an absolute normal variable is 0.6745 of that), from 30 joints, and no coarser than
  0.09 mm. It is read from the file's own joints, so it follows the writer and not a table of
  writers, and it is not used where the caller gave `coordinateNoise`. A corner is still a turn over
  `cornerDeg`, which `CurveJoints` caps the allowance at.
- **Healing a joint** (`CurveJoints.healed`) sets the tangent to the mean of the two handles'
  directions weighted by the squares of their lengths, so that no control point moves by more than
  the turn times the shorter handle. Before, the plain mean of the two moved the end of a short
  handle by as much as the turn times the longer one.
- A subpath of one curve, or of fewer than eight coordinates, shows no grid of its own; the joints
  around it on the page do.

Measured on the 364 pairs, recall as the same kind, per cent of truth length, before (the build of
the previous section) and after:

| truth kind | producer | before | after |
|---|---|---|---|
| ellipse | cairo | 87.3 | 100 |
| ellipse | Inkscape | 89.8 | 100 |
| ellipse | LibreOffice | 0.0 | 77.0 |
| ellipse | all producers | 84.5 | 97.3 |
| elliptical arc | CoreGraphics | 46.8 | 69.6 |
| elliptical arc | cairo | 18.0 | 69.5 |
| elliptical arc | Inkscape | 20.0 | 69.3 |
| elliptical arc | LibreOffice | 9.3 | 45.0 |
| elliptical arc | all producers | 42.0 | 66.7 |
| spline | all producers | 65.7 | 63.6 |
| arc, line, circle | all producers | 98.2, 100, 100 | the same |

`occtswift` (exact coordinates) does not move. Arc precision rises as the false arcs over elliptical
arcs become ellipses and chains of curves: CoreGraphics 44.7 to 46.0 per cent, cairo 36.7 to 44.9,
Inkscape 33.7 to 41.2, LibreOffice 19.5 to 25.9. The elliptical arcs that come back are right: their
precision stays at 96 to 97 per cent (LibreOffice 100 to 95.8), and whole ellipses are 100.
Spline recall falls 2 to 5 points per writer and spline precision from 100 to 94 to 97 per cent
(CoreGraphics, cairo; LibreOffice 47.1 to 71.4): a chain of Beziers that lies on an elliptical arc
under the 100 degree floor is now one spline where it was two or three false arcs. Of the truth's
corners none is rounded off (0 of 4,842, and 0 of 3,102 for Inkscape and LibreOffice, for every
producer). Recovered splines and Beziers straying over the tolerance: 0 of N for every producer
(CoreGraphics 0 of 2,921).

On the real drawings (the TECS pairs and the PDFs folder), before and after:

| | before | after |
|---|---|---|
| TECS `arc-pairs`, all: fits / matched / unmatched | 257,760 / 246,231 / 3,687 | 257,730 / 246,228 / 3,660 |
| TECS, Distiller: matched / unmatched | 190,704 / 2,075 | 190,699 / 2,075 |
| TECS, MicroArts: matched / unmatched | 26,213 / 544 | 26,215 / 517 |
| TECS, PDFWriter, Ghostscript, PDF-XChange | | unchanged |
| TECS `ellipse-census`: elliptical arcs and ellipses fitted | 232 | 261 |
| PDFs folder, `arcs`: arcs, chains of curves, ellipses | 15,256, 717, 3,020 | 15,255, 796, 3,025 |
| TECS `smooth-census`: runs of chords smoothed, with a corner over 25 degrees | 2,844, 7 | the same |
| PDFs folder, `arc-pairs` (no reference) | | identical |

This is a trade in three drawings and it is stated as one. In `en12`, `es11` and `es18` (Distiller,
on a 0.0212 mm grid) five circle arcs the reference has were matched before and are not after: they
lay in three chains of curves that are now read as one elliptical arc each (maximum residuals
0.014, 0.007 and 0.007 mm, axis ratios 0.34, 0.69 and 0.45, and each lies wholly on the
reference's circles, `onCircle` 1.00). Against that, 29 elliptical arcs are new in all (26 in
MicroArts drawings, `hk60000`, `hkpc2`, `c3000x` and others, lying on the reference's lines, which
is how the reference holds those ellipses, and 3 in Distiller drawings, the ones above), and the 27
arc fits there that matched nothing are gone. The change is kept in the default for the net: five
real arcs of 246,231 (two other matches are gained) against 27 false fits and 26 ellipses, with the
three false ellipses as the cost. They are probably two arcs of different radii that meet smoothly,
which are an ellipse within the noise of a coarse grid; telling the two apart needs a test of the
pair of arcs against the ellipse, which was not written.

LibreOffice is the producer this does not finish. Its ellipse recall is 77 per cent and its arc
precision 26, because the circle and ellipse tests still run at the noise floor (0.0005 mm) and
its coordinates are rounded to about 0.008 mm. Feeding the joints' scatter into the noise itself,
and not only into the joint allowance, is the next step; it was not done here.

A limit of the estimator: it takes the middle of the page's joints' turns to be rounding. On a page
where more than half the smooth joints are real kinks of under `cornerDeg` it would read them as
rounding (and a coarser grid than 0.09 mm is never taken).

## Single Bezier curves as arcs

A single Bezier curve of an elliptical arc or a spline, a few tens of degrees long, lies within the
arc tolerance of a circle as easily as a curve drawn as an arc does, and was taken for one: for
cairo 3,185 of the 3,456 false arcs over elliptical arcs are one curve. A curve drawn as an arc is
off its circle by a known amount, so the test can be tighter than the tolerance without a sweep
floor: the usual approximation (handles four thirds of the tangent of a quarter of the sweep) is
off by `2/27 sin^6(s/4) / cos^2(s/4)` of the radius (0.027 per cent at a quarter turn), and the
coordinates add their noise. `ArcRecovery.singleCurveBound` is that error plus 3.5 standard
deviations of the noise (`CoordinateNoise.sigma`), and with `singleCurveNoises` set a single curve
over the bound is no arc, in arc recovery and in the circle test of chains. A test written by hand
checks that a piece of an ellipse of 100 and 80 (0.0116 mm off its circle, the old tolerance
0.017) is no arc under it, that an arc drawn as one is one, rounded to 0.001 point or not, and that
the piece is an arc again for a writer whose noise is 0.01 mm.

Measured on the 364 pairs, before (the build of the section above) and with it on:

| | before | after |
|---|---|---|
| arc precision, CoreGraphics | 46.0 | 57.6 |
| arc precision, cairo | 44.9 | 57.7 |
| arc precision, Inkscape | 41.2 | 57.8 |
| arc precision, LibreOffice | 25.9 | 30.6 |
| arc precision, `occtswift` (both) | 97.4, 97.1 | the same |
| arc recall, every producer | 98.2 all | the same |
| spline recall, all producers | 63.6 | 64.6 |
| spline precision, CoreGraphics, cairo, Inkscape, LibreOffice | 95.4, 96.9, 93.7, 71.4 | 94.0, 93.6, 89.9, 62.7 |
| recovered arc length, CoreGraphics (mm) | 8,451 | 6,754 |

The false arcs that go are mostly read as splines now (that is where the precision of splines goes:
a chain of curves lying on an elliptical arc under the 100 degree floor is a spline, and an exact one).
Truth corners rounded off: 0 for every producer. The same bound on runs of two curves, and of three
or more, was measured on the 336-pair snapshot: it rejects 1,403 of 1,711 false 2-segment arcs and
also 34 of 485 true ones, and 53 of 706 true arcs of three segments or more (LibreOffice and
CoreGraphics circles written in pieces), so the bound is for one curve only.

On the real drawings it is a trade, and it is why the option is off by default:

| | before | with the bound |
|---|---|---|
| TECS `arc-pairs`, all: fits / matched / unmatched | 257,730 / 246,228 / 3,660 | 257,376 / 245,992 / 3,542 |
| Distiller: matched / unmatched | 190,699 / 2,075 | 190,606 / 2,075 |
| MicroArts: matched / unmatched | 26,215 / 517 | 26,189 / 400 |
| Ghostscript (one file): matched / unmatched | 255 / 21 | 198 / 21 |
| PDF-XChange (one file): matched / unmatched | 289 / 30 | 229 / 29 |
| PDFWriter: matched / unmatched | 28,770 / 1,017 | the same |
| PDFs folder, `arcs`: arcs, chains of curves | 15,255, 796 | 15,135, 839 |
| TECS `ellipse-census`: elliptical arcs and ellipses fitted | 261 | 264 |
| TECS `smooth-census` | 2,844 runs | the same |

It loses 236 real matched arcs (0.10 per cent) and removes 118 unmatched fits (3.2 per cent). The
lost ones are single curves with a maximum residual of 0.002 to 0.008 mm in drawings whose noise
the model reads as the floor, 0.0005 mm (a bound of 0.0018 mm): the writer's real rounding is
coarser than anything the file shows (Distiller 93 arcs, the two single Ghostscript and
PDF-XChange files 57 and 62 of their 255 and 289, MicroArts 26). The false fits removed from the
MicroArts drawings have the same residuals (median 0.0028, 90th percentile 0.0045 mm), so no bound
on the residual alone tells them apart. Feeding the page's joints' scatter in as the noise of the
bound (the estimate of the section above) was built and run: the output for the TECS pairs and the
PDFs folder was identical, and it lowered LibreOffice's arc precision on the synthetic pairs (30.6
to 27.3), so it was dropped. In the PDFs folder, where the writers are exact (Quartz) and the true
arcs have a residual near 0.0003 mm, the bound removes 120 of 15,255 arcs and the worst residual
of the arcs of many files falls (0.0097 to 0.0036 mm, say); there is no reference to say which of
the 120 were false.

`--single-curve <noises>` in `pdfprobe arcs`, `arc-pairs`, `arc-misses` and `typed` sets it (3.5 is
the bound above).

### The floors, not changed

`EllipseTest.minimumSweep` (100 degrees) and `minimumEllipseSize` (100 units) were left as they are.
Measured on the 364 synthetic pairs with the bound on, and not on the real drawings:

- Lowering the size floor to 50 or 25 changes nothing: the output is identical.
- Lowering the sweep floor to 70 degrees raises elliptical-arc recall from 66.7 to 71.3 per cent over
  all producers (`occtswift-0.1` 71.7 to 80.5, `occtswift-0.01` 69.7 to 79.1, LibreOffice 45.0 to
  51.3, the others 0.6 to 2 points), lowers elliptical-arc precision by about 0.4 points for the
  chord and Bezier writers (it stays 96.3 to 100), and costs 0.5 points of spline recall. No truth
  corner is rounded off. Whether the real drawings give back the false ellipses that the 100 degree
  floor was set against is not measured.

## A piece of a longer curve as an arc

Issue #26: on the writers of Bezier curves one smooth curve comes back as several pieces, some of
them arcs. The false arcs were looked at one by one, with what stands at each end of the run. Most
of them are Bezier curves of an elliptical arc or a spline that the next curve carries on: for
CoreGraphics, of 4,488 mm of false arc, 2,575 mm has at one end a curve that meets it with the same
tangent and the same curvature (within 5 per cent and the rounding) and then leaves the arc's
circle. That curve is the next of the subpath or, as often, the first of another subpath that
ends at the same point: these writers stroke each entity of the drawing on its own and cut a curve
where it turns from visible to hidden. Of the 3,983 mm of true arc, none has such a neighbour: an
arc ends at a corner, on a line, or on a curve of another radius. Part of the rest is single
curves between lines, which nothing at their ends tells from a fillet; that is what
`singleCurveNoises` is for.

So the judgment is one of context, and `curveContinuation` makes it. A run of curves that one
circle fits, and that is no whole circle, is given back to the curve it is a piece of where a curve
carries it on off its circle (`CurveContinuation`, with `SubpathEnds` for the curves other subpaths
start and end with). It then joins the chain it belongs to, which becomes one ellipse or one spline.
There are two strengths. `always` is the rule as said. `changing` also asks that the curvature at
the ends of the run's own Bezier curves change by 15 per cent or more along the run: a curve drawn
as an arc has its circle's curvature at both ends.

Measured on the 364 pairs as regenerated on 2026-12-24 (the truth now has the circles and arcs of
four solids as CIRCLE and ARC where it had SPLINE, so these figures are not to be compared with the
tables above), before (main at 37e20fb, and `never`, which gives the same output byte for byte)
and with each strength. Per cent of length:

| | before | `changing` | `always` |
|---|---|---|---|
| arc precision, CoreGraphics | 46.7 | 53.0 | 67.6 |
| arc precision, cairo | 45.6 | 54.4 | 70.0 |
| arc precision, Inkscape | 41.8 | 50.6 | 66.6 |
| arc precision, LibreOffice | 24.8 | 26.9 | 28.4 |
| spline recall, CoreGraphics | 76.2 | 78.5 | 91.6 |
| spline recall, cairo | 76.0 | 78.5 | 91.5 |
| spline recall, Inkscape | 75.9 | 78.2 | 90.8 |
| spline recall, LibreOffice | 76.0 | 76.6 | 77.8 |
| spline on an ellipse, recall, the same four | 82.7, 80.4, 81.5, 77.8 | 83.2, 80.8, 82.1, 77.8 | 93.0, 93.0, 93.0, 83.5 |
| spline precision, the same four | 94.1, 95.6, 92.7, 69.9 | 94.3, 92.2, 89.0, 64.5 | 94.8, 92.9, 90.5, 61.3 |
| arc recall, the same four | 99.2, 99.2, 93.7, 99.2 | the same | the same |
| elliptical arc recall, the same four | 70.1, 70.1, 70.0, 47.2 | the same | the same |
| line, circle and ellipse recall; elliptical arc precision | | the same | the same |
| `occtswift` (both), every figure | | the same | the same |
| recovered arcs, CoreGraphics (entities; the truth has 1,227) | 3,920 | 2,988 | 2,760 |
| truth corners rounded off | 0 | 0 | 0 |

The splines lose precision where a chain of curves on an elliptical arc under the 100 degree floor
is now one spline and was arcs (the same effect as in the section above). On the drawing the issue
names (`revolved-spline/first-std-plain`, CoreGraphics; 12 truth splines since the truth was put
right, 16 before): 41 splines, 31 arcs and 3 elliptical arcs before; 40, 28 and 3 with `changing`;
24, 10 and 3 with `always`. What is left there is splines cut at small real kinks (#34) and
elliptical arcs cut across strokes (#33).

On the real drawings both lose arcs the reference has, which is why the option is `never` by
default. TECS `arc-pairs --exclude-layer ADD_LINE`, 326 pairs, the same placements:

| | before | `changing` | `always` |
|---|---|---|---|
| all: fits | 257,730 | 257,609 | 257,177 |
| all: matched | 246,229 | 246,177 | 245,858 |
| all: unmatched | 3,661 | 3,592 | 3,479 |
| Distiller: matched / unmatched | 190,702 / 2,074 | 190,680 / 2,074 | 190,526 / 2,072 |
| MicroArts: matched / unmatched | 26,212 / 520 | 26,194 / 451 | 26,137 / 340 |
| Ghostscript (one file): matched / unmatched | 255 / 21 | the same | 208 / 21 |
| PDF-XChange (one file): matched / unmatched | 290 / 29 | 278 / 29 | 217 / 29 |
| PDFWriter: matched / unmatched | 28,770 / 1,017 | the same | the same |

`changing` loses 52 matched arcs (0.02 per cent) and removes 69 unmatched fits (1.9 per cent):
22 in 15 Distiller files (one or two a file), 18 in 4 MicroArts files (12 in one), 12 in the one
PDF-XChange file. They are small (median radius 0.6 mm, sweep 65 degrees), 35 of the 52 are one
curve, and the Bezier curves they are drawn with do not have one curvature: from the largest at
an end of a curve to the smallest it falls by 24 per cent or more, and for 44 of the 52 by more
than half. The reference has an arc within the matching bound of each; for 32 of them its radius
or centre is more than 5 per cent of the radius (or 0.03 mm) from the fit. `always` loses 371 matched arcs net (425 gone, 54 new ones where another run
took the place of a released one) and removes 182 unmatched fits. What it loses is of two kinds. One is two
arcs that meet with one tangent and nearly one radius: the Ghostscript file draws a circle as
arcs of 269 and 87 degrees whose radii differ by 3 per cent (1.801 and 1.854 mm), and each then
carries the other on off its own circle. The other is a true arc that a curve of the same
curvature at the joint runs on from, a transition curve or a blend: nothing at the joint tells
that arc from a piece of the curve. Asking for a neighbour that is no arc itself would keep the
first kind; it was simulated on the tables, not built, and still loses about 49 matched arcs (45
MicroArts arcs of the second kind) while removing about 5 unmatched fits, a worse trade than
`changing`, so it was not taken. Asking that the run's own curvature change is `changing`.

Of arcs joined across strokes only the stroke that is carried on is given back, and the others
are joined again without it: in these drawings that keeps 3 arcs under `changing` and 11 under
`always` that giving the whole joined arc back would lose. The curve that carries a run on is
not asked for the run's layer or colour (a curve is cut where it turns from visible to hidden).
Asking for them, as the joining of arcs does, was measured under `changing`: not one fit changes,
in the TECS pairs or in the synthetic ones.

In the PDFs folder, which has no reference, `changing` takes 5 of 15,255 arcs and makes 797
chains of curves where there were 796; `always` takes 31 and makes 808. `pdfprobe arcs` over that
folder (47 files) takes the same time before, at `never` and at `changing` (15.5 to 16.2 s of
processor time in two runs of each, on a busy machine), and at `never` the index of subpath ends
is not built and the output is the same byte for byte.

A subpath closed on its own first point is read through the closing point: its last curve can
carry its first on. Where the close adds a line, that line ends the run. A curve drawn with `v`
or `y` has no handle at one end and so no curvature there (it grows without limit towards that
end), and nothing is read at such a joint.

`--continuation never|changing|always` and `--continuation-curvature <fraction>` in `pdfprobe
arcs`, `arc-pairs`, `arc-misses` and `typed` set it.

## Dashed and solid arcs on one circle

Until 2026-12-24 (issue #36) arcs that met on one circle were joined by layer and colour alone, so
a circle whose outline is hidden in part, drawn as a dashed stroke between solid ones, came back as
one `CIRCLE`. The scoring here does not look at line types (see "Line types"), so recall by kind
did not show it: an arc of the truth that lies under a joined circle counts as read. The join now
stops at a change of dash pattern (`StrokeStyle`), and each fit says how it was dashed
(`PDF.ArcFit.dash`). Over the 364 pairs, before and after:

| producer | circles found | arcs found | truth arc length under a joined circle | recovered arc length, on a truth arc |
|---|---|---|---|---|
| occtswift-0.1 | 264 to 264 | 965 to 965 | 43.9% to 43.9% | 4,651 mm, 97.1% (unchanged) |
| occtswift-0.01 | 280 to 264 | 990 to 1,026 | 52.4% to 43.9% | 4,465 mm, 96.7% to 5,269 mm, 97.2% |
| coregraphics | 284 to 264 | 3,920 to 3,960 | 58.2% to 43.9% | 8,337 mm, 46.7% to 9,694 mm, 54.1% |
| cairo | 284 to 264 | 4,047 to 4,087 | 58.2% to 43.9% | 8,526 mm, 45.6% to 9,883 mm, 53.1% |
| inkscape | 116 to 106 | 2,493 to 2,513 | 49.8% to 36.2% | 5,249 mm, 41.8% to 5,927 mm, 48.5% |
| libreoffice | 140 to 132 | 4,207 to 4,225 | 51.5% to 41.7% | 9,581 mm, 24.8% to 10,071 mm, 28.5% |

Recall as the same kind is unchanged for every kind and producer (arcs 97.1 per cent over all), and
so is every other row of the tables above: lines, ellipses and splines are not joined across
strokes. The circles that are left over the truth's 100 on the 70-pair producers (164) are solid
arcs that meet, which the DXF cuts at 0 degrees and the read joins. occtswift-0.1 does not change:
it had no such circle joined before, and why was not looked into.

On the pair of the issue the circle of radius 22 mm is now a solid arc from 320.39 to 272.74
degrees (the two solid strokes, which meet at 0 degrees) and a dashed arc from 272.73 to 320.39,
where the DXF has two `VISIBLE` arcs and one `HIDDEN`.

## Line types

Since 2026-12-24 (issue 37) every stroked entity of `drawing()` and `fittedDrawing()` has a line
type, from the dash pattern of its path. The truth DXF has its view geometry on `VISIBLE`
(`CONTINUOUS`) and `HIDDEN` (`DASHED`, 3 drawn and 2 skipped) and its centre lines on `CENTER` (8,
2, 2, 2), all `BYLAYER`, and all six writers pass the pattern on as a dash array. `pdfprobe
line-type-pairs` matches each entity of `fittedDrawing()` with the DXF geometry it lies along
(geometry of one line type within 0.2 mm of 80 per cent of it, placed by the manifest's transform,
the DXF's block references expanded) and compares the two line types, the DXF's resolved through
its layer. No entity is partial (on two line types, neither along enough of it) and none lies on
a line type the DXF has no record of, so those two counts are left out of the table:

| producer | pairs | entities | matched | both solid | both dashed | disagree | ambiguous | unmatched |
|---|---|---|---|---|---|---|---|---|
| cairo | 70 | 20,442 | 17,941 | 9,504 | 8,437 | 0 | 2,501 | 0 |
| coregraphics | 70 | 20,364 | 17,858 | 9,454 | 8,404 | 0 | 2,506 | 0 |
| inkscape | 42 | 12,547 | 10,930 | 5,631 | 5,299 | 0 | 1,617 | 0 |
| libreoffice | 42 | 14,533 | 12,672 | 6,543 | 6,129 | 0 | 1,861 | 0 |
| occtswift-0.01 | 70 | 19,959 | 17,340 | 9,053 | 8,287 | 0 | 2,619 | 0 |
| occtswift-0.1 | 70 | 19,978 | 17,370 | 9,087 | 8,283 | 0 | 2,608 | 0 |
| all | 364 | 107,823 | 94,111 | 49,272 | 44,839 | 0 | 13,712 | 0 |

No entity is solid where the DXF is dashed or dashed where it is solid, for lines, arcs, circles,
ellipses and splines alike, recovered or not. Every one of the 44,839 dashed matches has a pattern
of the DXF's shape and, taken on the paper, of its length (the period over the DXF's is 1.000 at
the middle and at both ends of the range): `PDF_3000_2000` on `DASHED` and
`PDF_8000_2000_2000_2000` on `CENTER`, under every writer, which is what a name made from the
pattern alone is for. The ambiguous 13,712 (in 148 of the pairs) are entities with a solid and a
dashed DXF entity both along them: a hidden edge that a projection puts under a visible one, or a
centre line through one, which the DXF draws twice and the comparison does not settle. Nothing is
unmatched.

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

Layers; text and dimensions; line types in the scoring itself (recall by kind does not ask whether
a hidden arc came back hidden; "Line types" above compares them entity by entity); how curves are split into
entities (a circle in ten arcs scores full marks); doubled or overlapping entities; anything smaller
than the tolerance; and nothing is compared with the solid.

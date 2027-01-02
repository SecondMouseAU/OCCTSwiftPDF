---
type: component
title: Components index
resource: https://github.com/SecondMouseAU/OCCTSwiftPDF
tags: [index]
description: Public modules and API surfaces exposed by OCCTSwiftPDF.
timestamp: 2026-12-26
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
    `PDF.Document.inMemoryURL`: not a file URL, and nothing loads from it. It keeps the bytes, which
    is what recovering shape text renders.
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
    painted path became (`p1:op120:0`, via `Fm0#1`). Each entity also carries its line type
    (`entityLineTypes`, one name for each entity, as a DXF read has them), from the dash pattern
    its path was stroked with, and the drawing's `lineTypes` table has a record for each name in
    use; "Line types" below has the rules. Filled-only paths, images, text with no
    characters and a closed rectangular outline on the crop box's edge (a page border) are counted
    in `skipped`, and by layer in `skippedByLayer` (an image has no layer and is filed under `0`).
  - `PDF.Page.fittedDrawing(_:)` is the typed read of a page, the one a reader that builds
    geometry (OCCTSwiftIO's `DrawingLoader`) takes with the default options: it is `drawing()`
    with each smooth stretch that is a circle, an arc, an ellipse or an elliptical arc, or a
    smooth curve, replaced by that one entity: a circle or an arc, an `ELLIPSE`, or ONE spline
    (the next paragraphs say how each is decided). It returns a `PDF.FittedDrawing`: the drawing,
    `fits`, `chains` and `ellipses` (below), `dashedLines`, `dashedArcs`, `dashedEllipses` and
    `dashedStrokes`
    ("Dashed lines drawn as strokes", all empty unless asked for), and the counts of curves and lines replaced. Each
    `PDF.ArcFit` is one circle or arc (shape, centre, radius, angles, the largest and RMS residual in
    millimetres on the paper, what the run was made of, the operators that drew it, the stroke
    width and, in `dash`, the dash pattern it was stroked with (that of the stroke drawn first, as
    its shortest period), in millimetres on the paper and empty for a solid line: with the entity's
    line type, which is `PDF.lineTypeName(ofDash:)` of it, this is what tells a hidden arc
    from a visible one). `PDF.EllipseFit` and `PDF.CurveChain` have the same `dash`. The provenance is `FITTED` (`PDF.ArcFit.provenance`), and the entity's identity locator
    ends in `:FITTED` (`p1:op120:0:FITTED`). `drawing()` itself is unchanged: curves are still
    one spline each.
    A run is taken only if one circle passes within `PDF.ArcFitting`'s tolerance of every vertex
    and of points sampled along every curve (0.01 mm on the paper for a run with curves, or 0.0004
    of the radius if that is larger; 0.003 mm for a run of chords only) and it sweeps at least 25
    degrees if it is curves only (`minimumCurveSweepDeg`) and at least 45 if it has chords. A run
    of both that stays under 45 gives up its chords and its curves are judged alone, so a short
    stub beside an arc does not lose the arc. With `singleCurveNoises` set (off by default, `nil`;
    `--single-curve 3.5` in the tools) one curve is held to a tighter bound than the tolerance, the
    error of the usual Bezier approximation of an arc plus that many noises
    (`ArcRecovery.singleCurveBound`), in arc recovery and in the circle test of chains: a piece of
    an elliptical arc or of a spline passes the tolerance as easily as an arc does. It lifts the
    precision of arcs on the synthetic pairs and loses true arcs of writers whose rounding the file
    does not show on real drawings, which is why it is off; the numbers are on the experiment page
    `okf/experiments/typed-pairs.md`. With `minimumSagitta` set (0 and off by default;
    `--min-sagitta` in the tools) no arc, circle or ellipse of the typed read bows less than
    that from the chord between its ends, in millimetres on the paper (a circle, and an arc of a
    half turn or more, bows by its radius; a whole ellipse by its semi-minor axis). It is asked
    where a shape is made (`ArcRecovery.isTooFlat`): of the whole a run or a join makes in arc
    recovery, short runs included; of what the calibrated test takes in a chain of curves, a
    closed stroke of curves or of chords, and a run of chords; of the driver's circle of one
    unit; of an ellipse or elliptical arc; and of a dashed circle, arc or ellipse. The two rules
    that close an arc into a circle (the grid gap and the bridged circle) do not ask it: their
    arc has passed it and is 340 degrees or more, so the circle bows by the same radius. A
    spline is no arc. An arc refused for its bow still counts as taken for the closed-stroke
    rule of curves (`ArcPlan.refusedAsFlat`), so a circle is not lost because its arcs bow too
    little. One case places an arc that bows less: parts of one circle in different dash
    patterns are asked of the whole they make, as the sweep minimum asks them.
    `PDF.ArcFitting.traced(pixel:)` (`--traced <pixel mm>`) is the options for a page traced
    from a picture: tolerances of a pixel, a radius of five and a bow of three and a half at
    least, the limits on chord steps lifted, the grid allowance and ellipses off, and the rules
    for a CAD writer's or a driver's rounding off (`gridMaximumChord` `.infinity`;
    `closedCurveCircles`, `gridGapCircles` and `bridgedCircles` false). The README's "Traced
    drawings" says what it recovers and what it can not. With `curveContinuation` set
    (`PDF.ArcFitting.Continuation`; `never` by default, `--continuation changing|always` in the
    tools) a run of curves that is no whole circle is given back to the longer curve it is a
    piece of, and is no arc, where
    another curve carries it on: the next curve of its subpath, or one of another subpath that
    ends where it does (`SubpathEnds`), meets it with one tangent and one curvature (within
    `continuationCurvature`, 5 per cent, and what the rounding does) and leaves its circle
    (`CurveContinuation`). `changing` also asks that the curvature at the ends of the run's own
    curves change by 15 per cent or more, as that of a curve drawn as an arc does not; `always`
    does not ask. The run then goes to the curves of its subpath, in arc recovery and in the
    circle test of chains; of arcs joined across strokes only the stroke carried on goes, and the
    rest are joined again. A curve with no handle at the joint (`v`, `y`) carries nothing on. Both lift the precision of arcs on the synthetic pairs and lose arcs the
    reference has on real drawings, which is why it is off; the numbers are on the same page.
    A run of chords also needs at least 7 of them (`minimumLineSegments`; 8 until issue 65),
    each subtending at most 24 degrees,
    the largest no more than 1.5 times the smallest, and the polyline must not carry on in the
    same curve past either end: that keeps ellipses, spirals and freehand curves from being cut
    into arcs. Arcs that meet end to start on one circle, in one layer, colour and dash pattern, are joined
    across subpaths and strokes and fitted again as one, because DraftingCAD through Quartz draws a
    circle as two half circles in two strokes, with different pens.
    The key is the stroke's style (`StrokeStyle`): the layer, the colour as the entity has it and
    the dash array as what it draws: its shortest period (`[3]` is `[3 3]`, `[3 2 3 2]` is
    `[3 2]`), solid where it has no gap (`[3 0]`), no length above zero, or a length that is not
    one (negative, not finite, or beyond a billion units); the phase is not read. Two patterns are
    one where their lengths agree to a millionth of the period (`DashClasses`), so the same dash
    under two transforms joins. The width is left out on purpose, since those two pens differ in it. So the hidden,
    dashed part of a circle and its visible parts are entities of their own, each with its dash in
    `PDF.ArcFit.dash`, and two solid strokes that meet are still one arc. Each part is fitted by
    its own points but held to the minimum sweep by the whole the parts make when the dash is not
    looked at (`ArcJoining.wholeSweeps`), so a dashed piece of 15 degrees beside the rest of its
    circle is still an arc. A part that `curveContinuation` gives back as a piece of a longer
    curve is part of no whole: the part beside it is judged without it. Joining is the only recovery that makes one entity of several strokes: runs,
    chord circles, ellipses, spline chains and smoothed chords are each found inside one subpath,
    which has one layer, colour, width and dash. (`curveContinuation` looks at the strokes that
    meet an arc whatever their style, but only to give the arc back; it joins nothing.)
    A run of chords gets a larger tolerance where the writer rounded its coordinates to a coarse
    grid: Acrobat PDFWriter flattens a circle to chords at the device resolution, so every vertex
    is off the circle by up to 0.71 of a step, which is more than 0.003 mm where the step is 0.042
    mm (600 dpi) or 0.085 mm (300 dpi, Jw_cad). The step is found from the subpath's own
    coordinates (`CoordinateGrid`; `PDF.ArcFit.gridStep`), and where it is between
    `gridLineMinimumStep` and `gridLineMaximumStep` (0.04 to 0.09 mm, the two measured), the
    circle has a radius of `gridMinimumRadius` steps (10) or more, and the chords average between
    `gridMinimumChord` and `gridMaximumChord` steps (1.5 to 3, what a driver draws), the run is
    held to `gridLineTolerance` steps (1) instead, and its step ratio limit allows for what two
    points that far off the circle make of a chord. `gridLineTolerance = 0` turns it off. A run
    that passes at 0.003 mm is judged as before. A run held to the grid also takes in a chord
    next to either end that is no longer than its longest, no other arc took, keeps it going the
    same way round, and moves the radius by no more than a step (`ArcEndChords`,
    `gridAbsorbEndChords`): the driver's last chord is shorter, and the rounding can push it past
    the step ratio, which would leave the arc a chord short. The step ratio is not asked of the
    longer run, so the chord is marked (`RecoveredArc.endChords`), and where the arc is joined
    to another across strokes the join asks the ratio twice: of all the chords against their
    limit, as it always did, and where that fails of the chords it was asked of in the
    members, against the limit of those chords, the marked ones left out of both. Either will
    do, so a mark never takes a join away (the limit of the chords asked can be the lower of
    the two, where a marked chord is shorter than the average). Without the second question
    a circle drawn as two half circles of chords stayed two arcs, each over the limit that
    the two together were then held to (a limit that falls as the chords grow longer, and an
    end chord of such a half is a long one).

    What the tolerances leave is typed by `Curves/Page+CurvePlan.swift`, in this order, each
    switchable on `PDF.ArcFitting` and on by default. The noise of the file's coordinates comes
    from `coordinateNoise` if the caller sets one (it wins), else from the grid the subpath
    lies on (`CoordinateGrid`, sigma the step over the square root of 12), else the grid most
    subpaths of the page share, else the producer's table (Acrobat PDFWriter 0.0353 mm, Distiller
    0.0212 mm), else 0.0005 mm; `PDF.NoiseSource` names which. Every `PDF.ArcFit` has a
    `radiusSigma` from it, and `decidedBy` (`.gates` for the tolerances above, `.test` for the
    calibrated circle test below).
    Where one curve meets the next, the turn the rounding explains is read over the step that
    noise says (a step is the square root of 12 noises), or over the rounding the page's own
    joints show where that is coarser (`JointPrecision`: the middle of the turns of the page's
    smooth joints, each over the lengths of its two handles, from 30 joints, as a step of a grid;
    not read where the caller gave the noise). A writer that rounds in a step it then writes in
    other units, or whose subpath is too short to show its grid, leaves no grid in the file, and a
    turn of a few hundredths of a degree at every joint would otherwise end the stretch.
    - `ellipses`: a stretch of curves, or of 12 or more chords, that runs smoothly (no turn over
      `cornerDeg` between curves, or over `maximumLineStepDeg` between chords, with what the
      rounding explains) is fitted by a direct least-squares ellipse (Halir and Flusser, then a
      Levenberg-Marquardt step on the distance) and taken for an `ELLIPSE` (`PDF.EllipseFit` in
      `FittedDrawing.ellipses`: centre, major axis, ratio, start and end parameter in radians,
      counterclockwise from the major axis as a DXF has them) only if the ellipse leaves nothing the
      noise does not (a chi square for chords, the tolerance for curves), the best circle leaves
      much more (`ellipseImprovement`, 25), the ratio is between 0.25 and 0.97, the semi-minor axis
      is at least `minimumEllipseSize` (100) units of 1.5 noises (smaller, an oval is not told from
      a squarer shape), and it sweeps 100 degrees or closes. A circle is therefore never an
      ellipse. The arcs the tolerances took out of the stretch are released if each lies in it.
    - `chainCircles`: a run of chords on a coarse grid (0.04 to 0.09 mm), whose chords average at
      least one step, or a chain of curves, that `CircleTest` takes for a circle at the file's
      noise, becomes a circle or arc with `decidedBy == .test`.
      **A subpath of chords that closes on itself** is asked whole, with no search
      (`CurveClassifier.closedChordCircle`, issues 80 and 74): the run it would be is known. It
      is asked after the tolerances' arcs and the ellipses and before the test's own search.
      That search grows a run from its first chords, and the tolerances before it take eight or
      so chords of a circle under ten grid steps in radius as an arc of a larger one (the
      grid's tolerance starts at ten steps of radius, and a piece of such a circle fits one of
      ten), which cuts the stretch the test is given: thirty chords were arcs of 153, 91 and
      109 degrees. The whole is one `CIRCLE` where one circle is within 3.5 noises of every
      vertex, it goes once round one way, its chords average a grid step or more, and its
      vertices are those of a circle a driver cut (below). It needs at least
      `minimumLineSegments` chords and no fewer than eight, though that never binds at the
      defaults: the mean step, which the rounding does not change, is held to
      `maximumLineStepDeg`, so the circle has 15 chords or more at 24 degrees.
      **A stroke of fewer** (a mean step over `maximumLineStepDeg`: 7 to 14 chords at the
      default) is asked the same where it has seven chords or more and carries two marks of
      a turn the driver cut (`CurveClassifier.isDriverTurn`, issue 90). They are asked
      because the vertices do not say: a regular polygon is a circle stepped by one angle,
      so the question below takes an octagon or a twelve-sided symbol of any size. First,
      its chords are of the length a driver cuts: the chord of the turn over their number,
      on the stroke's circle, is `gridMinimumChord` to `gridMaximumChord` grid steps (1.5 to
      3), which is what the tolerances already ask of a run the grid's tolerance lets
      through. A driver cuts to the device and not to an angle (on the paired sheets every
      circle is cut in steps of 1.86 to 2.12 grid steps of arc, whatever its radius), so a
      circle of 2.1 to 4.6 steps in radius has 7 to 14 chords, and a polygon of the size
      of a symbol has sides of many steps. Second, its first vertex is written twice, as
      the one driver measured begins every circle and ellipse it draws (608 circles and 6
      ellipses of the reference on the paired sheets, and no stroke the reference has as
      lines). The reading, inferred from that output alone: a routine that steps round a
      turn and draws to the place of each step from where it moved to, the step of no
      angle included, begins with a segment of no length, and a stroke written vertex by
      vertex does not. A stroke with both marks is asked from seven chords whatever
      `maximumLineStepDeg` is set to, so a larger step reads no less. Each chord of such a
      stroke is held to its own mean step and the allowance below. What neither mark
      tells: a polygon or a small rounded square in chords of that length that does start
      so is read as the circle through its corners, which it stands off by 0.35 of a grid
      step at most (the largest is fourteen sides of 6.7 steps: 13.5 grid steps across,
      1.14 mm at 300 to the inch); and an ellipse, since the driver's ellipses start so
      too (a hand-built oval of 3.0 by 2.6 grid steps is a circle at 33 placements of 40,
      one of 4.5 by 4.0 at 22). A stroke of fifteen chords or more is asked without the
      marks, whatever its first vertex. Each chord, and not one of them, is held
      to that step and what two ends moved by the tolerance add to its angle (22 degrees more
      at 5.3 steps of radius, 29 more at 4), where the search holds every chord to 24 degrees
      and reads a circle of 5.7 steps in radius, cut into eighteen chords of 20 degrees that
      the rounding makes up to 28.6, as one or two arcs or none. A step that wide lets in
      strokes that are no circle, so one thing is asked of the vertices over the whole turn
      (`CircleTest.SteppedCut`, issue 94): whether some circle, stepped round by one angle
      from some first angle, has a place within half a grid step, in x and in y, of each
      vertex in turn. That is what a driver's rounding leaves of a circle it stepped round,
      and it is a bound and not a statistic, so it holds wherever the centre is on the grid.
      For one step the best centre, radius and first angle are a linear programme
      (`MinimaxFit`, the fit that makes the largest error least), and the step is searched
      from the turn over the number of vertices to the turn over one fewer: the chord that
      closes the stroke is what the steps leave, no more than a step. Failing that, the step
      is searched down to the turn over one more, with a further place that must round onto
      the first vertex (the driver made a vertex the rounding put there). The search is exact
      to a ten-thousandth of a grid step: a change of the step moves no place by more than
      the radius times the number of steps times the change, so a stretch of steps is ruled
      out from its middle or halved (1 to 300 programmes for the strokes measured; at 20,000
      the search is given up and the stroke refused). The test's chi square is not asked of a stroke that
      passes: it takes the errors of rounding as independent, and round a circle centred on
      a grid point or half a step from one they repeat with the grid's symmetry. The rule
      costs the circles a driver did not cut in equal steps: in chords of 1.41 grid steps
      of the circle or more they stay the arcs of their pieces or their chords, the search
      asking the same of a whole turn, and in finer chords the search does not ask and they
      can still be a circle by the test. Measured on hand-built circles of 5 to 9 grid steps
      (issue 105): 139 of 160 are read where the steps are within 5 in 100 of their mean, 76
      within 10 and 16 within 20, and from ten grid steps the tolerances read all of them.
      No closed stroke of the paired sheets is a circle cut so, and the question asked
      without the one angle (a circle through the rounding of each vertex) reads 295 of 440
      hand-built ovals where this one reads 59, so it stays as it is. The circle is fitted to the vertices once each: the last
      is the first again and is one measurement, in the fit, the test and the radius's sigma.
      **A stroke that passes all of that in chords longer than a driver cuts is a polygon**
      (`ClosedChordTurn.polygon`, `CurveClassifier.isLongChord`, issue 108). The vertices of
      a regular polygon are exactly those of a circle cut in equal steps, so the question
      above takes one of any size, and at fifteen sides or more nothing else was asked. What
      tells them is the length of the chords: where the chord of the turn over their number,
      on the stroke's circle, is over `gridMaximumChord` grid steps (3), the stroke is no
      circle. It is the number the tolerances ask of a run the grid's tolerance lets through
      and the rule above asks of a stroke of 7 to 14 chords, and on the paired sheets every
      closed stroke the rule reads as a circle is in chords of 1.64 to 2.24 grid steps (510
      strokes of 7 to 557 chords, one application through one driver). A polygon of 16
      sides has sides of over three steps from a circumradius of 7.7 grid steps, one of 20
      from 9.6, of 24 from 11.5 and of 32 from 15.3. It is asked last, so only a stroke that
      would have been a circle is a polygon, and its stretch is marked in the plan
      (`CurvePlan.polygons`): the arcs the tolerances took of its sides are released, its
      chords stay as they are, and what comes after (the test's search, the short runs, the
      splines of chords) does not read a run of its sides as an arc or a spline. The same
      mark is put on a run of the search that goes all the way round in such chords (below),
      which is the turn alone and not a line that leads to it, and on a whole circle that
      the tolerances made of such chords on a coarse grid (`planToleranceTurns`: rounding
      leaves the corners of a polygon within the tolerance of one circle only where the grid
      happens to hold them, twenty sides of 20 steps at 2 placements of 40), which is given
      up. What this does not reach: a closed stroke one arc of which is also drawn in
      another subpath is left as it was read; where a polygon's stroke does not close and
      the tolerances took an arc of a few of its sides, the search does not see the turn
      whole and the arc stays (hand-built with a lead, 20 of 1,040 strokes, as before the
      rule); and on a finer grid, or at full precision, the tolerances read a regular
      polygon of sixteen sides or more as a circle (issue 130). Two limits of the rule
      itself. A polygon in sides of three grid steps or fewer is within
      0.16 of a step of the circle through its corners, which is under the rounding, and is
      read as that circle. And a true circle that a writer cut into chords of over three
      steps has a polygon's vertices and is read as one; `gridMaximumChord = .infinity`
      reads every such turn as a circle again.
      **A run of the test's own search that goes all the way round** (it ends where it
      started, or within a degree of a whole turn), in chords of the square root of two
      grid steps or more on average, is asked the same question (`CurveClassifier.isCut`,
      issue 89) and is no circle where the answer is no: over a whole turn the test's chi
      square sees little of an oval, or of a square or a hexagon with rounded corners, and
      took them. Where the answer is yes the chi square is not asked of the run either. Such
      a run in chords of over `gridMaximumChord` grid steps passes as a regular polygon does, and
      the plan gives it up and marks its stretch (`CurveClassifier.isLongTurn`, issue 108), as
      a closed stroke in such chords is none.
      Shorter chords are not asked: two places of a cut less than the diagonal of a grid
      square apart can round to one vertex, and a driver that writes it once leaves a run
      that is not the places of the cut in turn. So the shapes that are no circle are still
      read as one where they are drawn that finely: an oval of 8 grid steps by 7.6 in 40
      chords at 26 placements of 40 (28 before), and a square of half-side 8 with corners
      of 6 in 41 to 44 chords at 30 (30 before). The steps are counted over the vertices
      once each, so a repeated vertex does not make a stroke finer. A run that stops short of a whole turn is
      read by the test as before, and the circles the tolerances find are not asked.
      The arcs the tolerances took of the subpath's chords are
      released, as an ellipse releases them, provided each lies wholly in it. A subpath an
      ellipse took chords of, one that is a circle already, one with an arc that is joined to
      an arc of another subpath, one with a curve in it, and one on a finer grid are left as
      they were read.
    - `closedCurveCircles` (on by default; off also where `chainCircles` is off): **a subpath
      of curves that closes on itself**, where the tolerances took arcs of it, is
      asked whole as well (`CurveClassifier.closedCurveCircle`,
      `Curves/Page+ClosedCurveCircle.swift`, issue 98), on any grid and after the ellipses. A
      writer that rounds to a grid leaves a circle of a few steps in radius further from any
      circle than the tolerance: Distiller's circle of 4 steps of 0.021 mm in six curves is
      0.0135 mm from its best circle, where 0.01 mm is allowed. The search from the left then
      takes the longest run that does fit, and what is left is an arc of another circle: four
      curves over 270 degrees at 0.086 mm and one over 106 at 0.056, which is 376 degrees of a
      stroke that goes once round, or two over 165 and three over 195 where the same stroke
      starts at its other joint. And a stroke that starts on a curve too small to be an arc
      (the step or two a driver puts between two halves) is an arc of all its curves but that
      one, a degree or two short of the turn. The whole is one `CIRCLE` with
      `decidedBy == .test` where it is within the tolerance, or 3.5 noises where that is more,
      of every vertex and of the points sampled along every curve, and goes once round one
      way with no part drawn twice (no point falls behind the furthest point reached by more
      than the noise of two points). The points that close the stroke are its first again and
      are given once. **Where 3.5 noises are at least the tolerance in force** (the larger of
      `tolerance` and `relativeTolerance` times the radius: at the defaults, a grid of
      0.0099 mm or coarser and a circle of up to 2,526 grid steps in radius, which on
      Distiller's grid of 0.0212 mm is 53.5 mm on the paper), the stroke must also leave
      nothing a circle does not: its distance from the circle, by the angle about the centre,
      is regressed on the second to the sixth harmonic, which are what an oval and a polygon
      of three to six sides with rounded corners leave, and the ten coefficients together
      must be under 23.21 (`TurnHarmonics`; the stroke above has 14.8, a square of ten steps
      with corners of three 99.6). The angle of a point is its own, so the answer does not
      depend on where the writer started the stroke and the cost is that of one fit (the
      test of chains reads a residual against the length from the start of a stretch, and
      gives the stroke above 8.7 from one joint and 0.4 from another, issue 119).
      **Otherwise** (numbers finer than Distiller's, a circle of over 53.5 mm on its grid, a
      caller's `tolerance` of 0.0215 mm or more there) nothing more is asked, as arc recovery
      asks nothing more of a run, and a rounded square within the tolerance of a circle all
      the way round is one. The harmonics cannot be asked always: the five circles of the
      pairs that pass by the tolerance would all be refused, at their own noise and at the
      noise the tolerance stands for. The arcs are released as above. A stroke the
      tolerances took no arc of (its stretches go to the test and the splines as before),
      one with a chord in it, one of which an ellipse or a spline took a part, one that is a
      circle already, one that stops short of its start, goes twice round or backs up, and
      one with an arc that goes on in another subpath are left as they were read.
      **The level is nominal.** 23.21 is the 1 per cent point of chi square with ten degrees
      of freedom, which the statistic does not follow: the eight points sampled along a
      curve are taken as eight measurements and are weighted means of its few stored points.
      It errs towards refusing, the more the more curves a circle is in: of true circles
      rounded to a grid it is over the limit for none in 4 curves, 6 per cent in 6, 22 in 8,
      47 in 12, 56 in 16 and 66 in 32, and those stay the arcs and splines they were. A
      statistic with the stored points' covariance is calibrated (0 to 2 per cent to 16
      curves) and was not taken up, since it reads nearly twice the rounded hexagons as
      circles (the experiment page has both).
      **The limit**, at 40 placements on the grid of hand-built shapes of half-width a (the
      experiment page has every figure). Under 3 grid steps, on a grid coarse enough for the
      shape to be read at all (0.085 mm; on Distiller's nothing so small is read, a circle
      included), nearly every rounded shape is a `CIRCLE`: a square with corners of 0.6 a or
      more at 39 or 40 of 40, a triangle with corners of 0.8 a at 22 to 32, an obround a
      quarter longer than wide at 25 or 26, a hexagon at 9 to 21; those taken are up to 0.7
      of a step from their circle. From 3 steps: a square with corners of 0.8 a at 40, 34 and
      33 for 3, 4 and 5 steps and at none from 6; one with corners of 0.6 a at 14 of 40 at 3
      steps (40 on Distiller's grid, 38 of them by 0.16.0's own test) and at none from 4
      but one; a hexagon with corners of 0.8 a at 12 to 34 at every size to 12 steps; an
      obround a tenth longer than wide at 15 to 34 up to 6 steps; a triangle at 6 of 40 at
      3 steps. An obround of 4 steps by 5 on the grid of 0.085 mm was two arcs of 199
      degrees in 0.16.0 and is a `CIRCLE` now.
      **The cut** (`closedCurvePieces`, on by default; `Curves/ClosedCurvePieces.swift`,
      issue 125) is asked first, whatever the noise, and takes some of the shapes above
      away. A writer cuts a circle into curves of one sweep, and the driver of the pairs
      puts a piece of one device step where each of its two halves ends: all 422 circles of
      the rule on the pairs are four curves of 70 to 92 degrees and two such pieces. So the
      stroke may have two *hooks* at most (a curve whose chord is no more than 1.5 steps of
      the file's rounding, or three tolerances where that is more, and under a third of the
      stroke's longest chord; one curve of no length is not counted), and its other curves
      must each sweep the same angle about the centre, to within twice the bound on a point
      over the radius. A polygon with rounded corners has a side between every two corners:
      a third hook where rounding left the side a step, a curve of another sweep
      where it is longer. And where the tolerance decides and not the noise, the stroke must be within
      a fifth of a per cent of the radius of its circle, with 3.5 noises and half its
      longest hook more, which is what refuses a rounded shape in exact numbers. A stroke
      that is refused is read as with `closedCurveCircles` off: an `ARC` for each run the
      tolerances took and a `SPLINE` for each stretch between. On hand-built shapes on the
      0.085 mm grid the squares read as circles by the rule go from 268 to 210 of 1,760,
      the hexagons from 250 to 95 of 1,320, the octagons from 379 to 131; in exact numbers
      from 135 and 269 to none. **What it does not separate:** a shape with no sides a
      few steps across (an ellipse, four curves with long handles, a lens, an obround a
      tenth longer than wide), and a polygon with rounded corners while it is small: its
      sides are curves over a third of the longest chord, so no hooks, and their sweep
      differs from the corners' by less than the rounding of two ends allows. Hand-built
      at 40 placements, the largest half-width at which any is a `CIRCLE` on grids of
      0.085, 0.042 and 0.021 mm: a square with corners of 0.8 of its half-width 0.42, 0.2
      and 0.2 mm (5, 4.7 and 9.4 steps), a hexagon 0.75, 0.3 and 0.3 mm (8.9, 7.1 and 14.2
      steps), a pentagon 0.3, 0.2 and 0.3 mm, a triangle 0.2, 0.1 and 0.075 mm, an octagon
      2.5 (the largest tried), 1.0 and 0.75 mm, an obround a tenth longer than wide 0.75,
      0.3 and 0.2 mm. On the 0.085 mm grid, not turned, a hexagon with corners of 0.6 is a
      circle at 31, 22, 8 and 9 of 40 at 3, 4, 5 and 6 steps and at none at 8 and 12, and a
      square with corners of 0.8 at 25 and 13 at 4 and 5 and at none from 6. Each is within
      about half a step of the outline. **What it costs:** a true circle whose curves round to
      chords of nothing, one step and two stays arcs: on the 0.085 mm grid 32 of 3,600
      hand-built circles of 2 to 300 steps of radius, all in 16 or 32 curves at 2 to 5 steps,
      and 34 of 1,164 of 0.05 to 2.5 mm, all in 8 or 12 curves at 1.2 steps of radius or less;
      none on the 0.021 mm grid. A true circle cut into curves of unequal sweep is refused
      too where the difference is over what two moved ends add, and stays the arcs the
      tolerances had made of it; none was found. A polygon whose sides are written with `l` and
      rounded to nothing is not refused for those sides (issue 160: a rule for it was measured
      and not adopted). **The loop of `bridgedCircles` is asked the same** (below).
      `closedCurvePieces = false` gives the read of 0.22.0. The property is not a parameter
      of the initialiser: set it on a value.
    - `gridGapCircles` (on by default; it needs none of the others): **a stroke of curves
      alone that goes once round and ends half a step of the page's grid from where it
      starts** is a `CIRCLE` and not an `ARC` (`Arcs/Page+GridGapCircle.swift`, issue 138).
      It is the last stage of the plan, in `Page+Drawing.swift`, after all of the above, and
      it fits nothing: it reads the arcs the plan has. Acrobat PDFWriter draws a circle as
      four curves that end on a half device unit and writes the `m` they start from as a
      whole number of units, half a unit along the circle, so the run sweeps 341.3 to 359.7
      degrees with its ends 0.021 mm apart (600 to the inch) or 0.042 (300), and the closing
      test of arc recovery (359 degrees, ends within twice the tolerance) reads an arc with
      a gap that is in no drawing. **The grid is read from the page** (`PageGrid`): the
      greatest step, in thousandths of a point, that the start of every stroked subpath and
      the end of every straight segment is a whole number of, as differences from the
      first. The points of curves are not asked (their inner control points keep four
      decimals and their ends lie on half units), nor are paths that are only filled. Every
      position must lie on the step. Fewer than 32 positions, a step under 0.01 point or one
      over 0.09 mm on the paper leave the page with no grid, and so does one stray position
      unless it is off by a fraction of the step: half a step off leaves a grid of half the
      step, of which the driver's gap is a whole step, so the rule finds nothing on that
      page. A stray position can only turn the rule off, and no page of the corpus has
      one. One case is not a stray position (issue 147): a grid whose offset along one axis
      falls on half a thousandth of a point is written, at three decimals, with two
      remainders a thousandth apart, and the divisor of the two axes together is then a
      thousandth. So where that divisor shows no grid, the step is the divisor of one axis
      alone, where it is a grid by the same bounds and every coordinate along the other axis
      has one of two remainders of it that are a thousandth apart. Both axes split so, a
      third remainder, or two that are further apart, is no grid; neither is a page whose
      split axis lies on a finer step than the other (x on 0.12 point and y on 0.06 with the
      rounding), which no page of the corpus is. Distiller's sheets are found by this (121
      of its 173 paired sheets; on them no stroke is within reach of either rule below, so
      no read changes by it; `PDF.Page.deviceStep` is this step, so the spike's scoring
      has one on 289 of the 326 paired sheets where it had 168). **The rule**: an arc that is all its
      subpath draws, every segment of it a curve, is a circle where the subpath's start and
      end are within 0.51 of a step of each other as a distance (the driver's start is half a
      step along one axis in every case, and the hundredth is for the thousandth of a point
      the grid is read to) and the sweep it lacks of the turn is no more than 1.1 times what
      that gap subtends on its circle (so it goes once round, and is no short arc between
      two near points) nor than 20 degrees (the driver's smallest such circle, in a box of
      three units, lacks 18.7; without the bound an arc of about 305 degrees a tenth of a
      millimetre across would close). The circle is the arc's own fit, over all its points, the rounded start
      among them; `decidedBy`, the residuals, `radiusSigma` and the identity are what the
      arc had, and the entity is in the arc's place. No entity is left over: the stroke has
      no operator for the gap. A page that shows no grid is read as before (the 0.02 mm
      test stands), as is an arc joined across strokes, one with a chord in it and one
      whose subpath draws anything else. A stroke closed by `h` or `s` is outside the rule
      and needs none: its closing line of half a unit is a segment, the run of four curves
      and that chord ends where it starts, and it is a `CIRCLE` by the closing test already
      (`drawing()` has a `LINE` of half a unit there, the typed read none). **The limits**: a
      real ring with a gap of half a step or less across, and of 20 degrees or less, on such
      a page is read as a circle; and a small rounded shape that the tolerances read as one
      arc is a circle where its ends are so placed (hand-built with the driver's start, only
      at sizes where the stroke that closes is a circle already; with the start moved to the
      nearest grid point also 2 of 40 squares with corners of 0.3 of the half width, 0.085 mm
      across on a grid of 0.06 point, where the closed stroke is no circle). No device at that resolution shows such a gap, and none was found on the
      paired or the unpaired sheets; a gap of one step or more stays an `ARC` at every size
      and placement tried. The circle of one device unit (issue 139) is not read by this:
      the tolerances take two of its four curves as an arc and the rest is a spline, so no
      arc is the whole of its subpath; the next rule reads it. One driver and one family of
      sheets; the experiment page has the census ("Whole circles a driver started half a
      unit along").
    - Under the same option, and after it: **a stroke of four curves whose start the driver
      rounded is read from where it ends** (`Arcs/Page+GridStartCircle.swift`, issue 139).
      On the driver's circle in a box of one device unit the rounded `m` is a whole radius
      off the circle: the four curves as written are 0.013 mm from their best circle at 300
      to the inch, arc recovery takes two of them as an arc of 107.8 degrees at 0.056 mm
      and the rest is a spline, and at 600 to the inch nothing is over `minimumRadius` and
      the four are one spline. The closed curve circle rule refuses at its first question
      (the stroke does not end on its start) and the gap rule has no arc that is the whole
      subpath. **The rule**: on a page with a grid (`PageGrid`, as above), a stroked,
      searched subpath that is four curves and nothing else, whose start is off the end of
      its last curve by no more than 0.51 of a step, is asked with the first curve's start
      replaced by that end (`ArcRecovery.evaluate` over the four, with no smallest radius).
      It is a `CIRCLE` where that read is feasible and a whole turn that closes, every point
      is within 0.002 of the radius of the circle (`gridStartRoundness`: a quarter drawn as
      one curve is 0.00027 off, the driver's strokes at most 0.0009; a bound in millimetres
      would pass an oval or a square with rounded sides at 0.02 mm), and the circle's box is
      a whole number of steps across to 0.02 of a step (`gridStartBoxSlack`) and one step at
      least. **The least radius here is half a step of the page's grid, not
      `minimumRadius`**: 0.042 mm at 300 to the inch and 0.021 at 600, which is the one
      place a fit may be under that option's default of 0.05. That holds while the option
      is at its default or under it; a caller's value over the default is passed to
      `ArcRecovery.evaluate` as it is, so a stroke whose circle is smaller is left as read
      (the gap rule's circle is an arc the tolerances took, of which the option was asked
      already). The arcs the plan took inside the subpath are
      released (`ArcPlan.release`), the curve plan's splines of it are dropped, and the
      circle is added in their place (`ArcPlan.add`) with `segments` 4, `decidedBy`
      `.gates` and the identity `p1:op<n>:0:FITTED`; its centre and radius are fitted over
      the stroke read from its end, so the rounded start is no point of it. A subpath that
      is a circle already, one an ellipse took a part of, one with an arc that goes on into
      another subpath, and one whose curve plan holds anything but splines are left as
      read. On the 326 paired sheets it reads 6,204 strokes on 41 sheets (1,907 at 300 to
      the inch, 4,297 at 600), 6,128 of them on a reference `CIRCLE`. **The limits**: one
      driver and one family of sheets; the radius is the file's, half a unit to a unit and
      a half under the drawing's; a real stroke of four quarters round a circle of whole
      steps with its `m` up to half a step off its end is read as the circle. Four curves
      in a box of no whole number of steps are left as read by intent: the grid does not
      say that their start was rounded. Where the path has more subpaths after such a
      stroke at 300 to the inch, their piece numbers fall by one, the arc and the spline
      having become one entity. The experiment page has the trace and the negatives ("The driver's
      circle of one device unit, read from where its stroke ends").
    - `bridgedCircles` (on by default; a stored property set on a value, not an argument of
      the initialiser): **an arc whose strokes close on themselves in the file, with only a
      piece of curve one step of the page's grid long between its two ends, is a `CIRCLE`**
      (`Arcs/Page+BridgedCircle.swift`, issue 148). It runs last, after the two rules above,
      and fits nothing. Acrobat Distiller draws some circles as two half strokes that meet
      exactly; one of the two starts and ends with a `c` operator one device step long
      whose control points lie on its ends (or one step past an end, along the chord's
      line). Arc recovery takes the piece at the end of that stroke into its arc and not
      the one at its start, `ArcJoining` joins the two strokes' arcs into one run that is
      short of the turn by that piece, and its closing test (`ArcRecovery.closed`: 359
      degrees, ends within twice the tolerance) reads an `ARC` of 357.8 to 359.1 degrees
      whose ends are 0.021 mm apart, with the piece left over as a spline. The decision
      sits in `ArcJoining.refit`, which sees the points of the arcs and not the segments
      beside them, so the rule is a stage of its own over the plan. **The rule**: on a page
      with a grid (`PageGrid`), an arc with no chord in it is a circle where the subpaths it
      has segments in end on each other exactly (every end of one is, to the last decimal,
      an end of one other, or its own other end, and they are one ring: one closed loop);
      one segment of those subpaths and only one is not the arc's, a curve that no arc and
      no ellipse took, of some length and no longer than one step plus the thousandth of a
      point a coordinate is written to, with both control points within a thousandth of the
      line of its chord and no further than that reach past its ends; that piece runs from
      one end of the arc to the other (the same points of the file); and the arc is short
      of the turn, by no more than 20 degrees (`gridGapMaximumLacking`). The piece's ends
      are then points the circle was fitted over and the sweep lacking is what the piece
      subtends, so neither is asked again; a notch or a spur of several pieces between the
      ends is more than one segment and is left as read. The
      arc becomes a circle with the fit it had, the piece becomes its segment (`owner`,
      `segments` and `arc.curves` count it) and the curve plan's spline of it is
      dropped, so no entity is left over: the spline's piece number is gone, the pieces after
      it in its path are numbered one lower, and the circle is one of them where the piece
      came before the arc. With `closedCurvePieces` on, **the loop must also be cut as a
      circle is cut** (issue 164): its strokes are put in the order of the ring, one drawn
      the other way being turned round, and `ClosedCurvePieces` is asked about the arc's
      circle with the grid's step as the rounding, so the one piece must be a hook (under
      a third of the loop's longest chord), there are two hooks at most and the other
      curves are of one sweep. A refused arc stays an arc and its piece a spline. Of
      7,040 hand-built polygons on the 0.021 mm grid 18 were a `CIRCLE` by this rule and 2
      are; the price is 9 of 47,970 hand-built circles, all of 14 to 32 curves at 3 to 6
      steps of radius, and every one of the 19 on the pairs is kept. A straight segment
      between the ends is a flat and
      fails the rule whatever its length, as does a piece of two steps, a loop that does
      not close in the file, and any page without a grid. On the 326 paired sheets it reads
      19 fits on 7 sheets, each on two reference `ARC`s of 180 degrees about one centre.
      **The limits**: one writer and one family of sheets; a real flat of one step (0.021,
      0.042 or 0.085 mm on the three grids) drawn as a `c` curve between the arc's ends is
      read as part of the circle, at most 0.044 of a step off it at the smallest radius the
      20 degrees allow (2.9 steps); the rule says nothing of a
      flat drawn by `l` inside the arc's own stroke, which arc recovery takes into a mixed
      run and closes where it lies within the tolerance (a `CIRCLE` in 0.20.0 already,
      issue 153); and the option turns off this rule and not the grid it reads, which the
      two rules above also ask (`gridGapCircles`). The
      experiment page has the strokes, the reference at each and the negatives ("A circle
      in two half strokes, one step short of the turn").
    - `splineChains`: each chain of two or more Bezier curves that no circle, arc or ellipse took,
      cut where a joint turns by more than `cornerDeg` (10) plus what the rounding explains, is ONE
      spline, exactly the curves (`BezierChain`: a double knot where two meet with one tangent;
      where the joint is smooth to within the rounding the handles are first set along one
      tangent, the mean of the two weighted by the square of each handle's length, so that no
      control point moves by more than the turn times the shorter handle, reported as
      `adjustment`). `FittedDrawing.chains` (`PDF.CurveChain`) lists it.
    - `smoothChords`: a run of 24 or more distinct chord vertices that no arc or ellipse took,
      without a corner (read over windows of ten grid steps) and turning 20 degrees or more, is
      one spline within three noises of every vertex (`CurveChain.input == .lines`), and nowhere
      between them further off a chord than that and the chord's sagitta (`ChordStandOff`); a run
      whose spline would swing further stays chords. `maxError` bounds its distance from the
      chords over its whole length.
    A real polyline with corners stays lines, and a single Bezier curve stays one spline.
    **A point a subpath repeats** (issues 56, 61, 62, 66 and 67). Writers put a `lineto` to where the
    pen already is inside a subpath that draws more: Distiller before a curve and between the
    two halves of a circle, PDFWriter wherever two vertices of a flattened curve round to one
    place on its grid, the first and last of a circle among them. `drawing()` has a `LINE` of
    no length for one that lies beside a curve (a curve ends the run of vertices it is in),
    and a doubled vertex in the polyline otherwise. It is a vertex written twice, and the
    typed read reads the subpath as if it were written once. The searches for runs
    (`ArcRecovery.recover`, and the stretches of `CurveRuns`) look in the elements that have
    length (`DrawnElements`, `ArcElement.isPoint`) and put what they find back among all of
    them. So the point is one sample of a fit and no segment of a run (`ArcFit.segments`,
    `EllipseFit.segments`, `CurveChain.curves`, `curvesReplaced` and `linesReplaced` do not
    count it), and no line between two curves: a circle, an ellipse or a chain goes across
    it, and a corner at it is a corner still. Nor is it one of the 8 points a subpath needs
    to show its grid (`CoordinateGrid.step`): two curves are seven points with it and without,
    and take their noise from the page. One thing is still read from the points: how
    long the driver's chords were. Where a run of chords is asked whether its chords are long
    enough against the grid for the grid's tolerance or the calibrated test to apply
    (`gridMinimumChord` in `ArcRecovery.verdict`, one grid step in
    `CurveClassifier.chordRuns`), the points between its chords count as chords, since a
    vertex written twice is a chord the rounding left no length and the vertices that remain
    are never under a step apart. The least number of chords (`minimumLineSegments`, 7)
    counts the chords that have length, so a run of six chords with a doubled end vertex,
    which was taken while the point counted as a segment and eight was the least, is no arc.
    The arcs of eight chords or more are found first, as if eight were the least
    (`ArcRecovery.firstRun`): the search from a start grows a run from eight chords and takes
    one that does not fit not to fit at any greater length, and the circle of the first seven
    chords of a small circle on a coarse grid is not the circle of them all. The whole read
    with eight comes before any shorter run: those arcs with all that `arcPlan` does to them
    (which is given no fewer than eight as the least, whatever the options say), then the
    ellipses, then the circles and arcs the calibrated test takes in the chords left
    (`CurveClassifier.chordRuns`). Only then does `curvePlan` look for the runs of fewer
    chords, in the chords none of these took (`ArcRecovery.shortRuns`): by the tolerances
    (`planShortRuns`), and then by the test, off the chords of a longer run it refused. The
    splines come after all of these. Nothing found before a short run is looked at again, so
    every circle, arc and ellipse of the read with `minimumLineSegments: 8` is in the read
    with 7 as it is there, and a run of seven chords never stands on the chords of a longer
    arc (issue 78: the first or last seven chords of an arc ten steps in radius fit a circle
    a tenth larger within the grid's tolerance, and taking them left the test a shorter arc
    of another radius, or none). There is one exception, and it makes an arc longer: short
    runs that meet on one circle are joined with one another first, as arcs are, and what
    they make is then joined to an arc the tolerances took that it carries on, which is
    fitted again over both (a stroke of ten chords and one of seven on its circle are one
    arc of seventeen). Two arcs of the read with 8 are joined only through a short run
    between them (a join that would put two of them end to end is left out), and a short
    run changes nothing else that was found: no join of that read is
    undone, no ellipse is refused for it, and no run with a curve keeps chords it gave up.
    What the two reads may differ in beyond that is the splines, since a short run takes
    chords that a spline of chords would have had. A short run is tried from a
    chord only where the eight from there do not fit one circle evenly, or the stretch has
    fewer left: where they do, the run is the first search's to judge. Where the least is
    six or under, a short run of fewer than seven chords gives way to one of more chords
    that starts on one of its chords. A circle or arc has in
    its range the points between its segments and next to it, an ellipse or a spline those
    between its segments, and what carries a run of curves on (`CurveContinuation.isPiece`) is asked of its end
    curves, past the points. The points no run has are left out where `Page+Drawing.swift`
    puts a run of vertices in the drawing: a run that is one point repeated in a subpath that
    has length (`isOnePoint`, `hasLength`) is no entity, takes no piece number, and no count
    has it. A subpath that is only such a point (`m` and `l` to one place) is still a `LINE`
    of no length in both reads, which is what "Strokes of no length" below reads. A run of
    lines that has more than the point gives up the copies of it at a joint (`joined`): where
    the run starts on the end of a curve or a recovered entity the copies of its first vertex
    go, and where one starts on its end those of its last, so the polyline has the joint as
    one vertex and three vertices of which two are the joint are a `LINE`, as they are in a
    path that writes the joint once. An arc or a circle already has the points next to it in
    its range; this is for an ellipse, a spline and a curve that stays as it is. A vertex
    doubled anywhere else in a polyline (between two lines, or where the subpath starts or
    ends with no curve beside it) stays in it, and `drawing()` is unchanged.
    See [the experiment](../experiments/option-1-spike.md), "Typed recovery".
  - **Line types.** `drawing()` and `fittedDrawing()` give every stroked entity a line type name
    in `DXF.Drawing.entityLineTypes` (index for index with `entities`, as `identities` is), and
    the drawing's `lineTypes` table a record for `Continuous` and for each dashed name in use, in
    the order the entities first have it. They arrive as a DXF's do, so
    `effectiveLineType(ofEntityAt:)`, `lineType(named:)` and `LineType.isContinuous` work on a
    PDF's drawing. The differences from a DXF read: the name is always written on the entity
    (never `BYLAYER`; a layer's own line type is always `Continuous`, since a PDF's optional
    content group has none), a text has `nil` (it has no stroke, and resolves to `Continuous`
    through its layer), and the pattern is at its size on the paper, with no line type scale to
    apply.
    - **A solid stroke** is `Continuous` (`PDF.continuousLineType`, SwiftDXF's own spelling for a
      layer's default): no dash array, or one that draws no gap (`[3 0]`), or one that is no
      pattern (`StrokeStyle.pattern(of:)`, as for arc joining).
    - **A dashed stroke** is named from its pattern alone by `PDF.lineTypeName(ofDash:)`: `PDF_`
      and the lengths of one period, drawn then skipped, in whole micrometres on the paper, so
      `[3 2] 0 d` at 72 points to the inch is `PDF_1058_706`, and a chain line `[12 3 2 3]` is
      `PDF_4233_1058_706_1058`. Nothing but the pattern goes into the name (not the page, the
      file, the layer or the order of drawing), so the same pattern has one name on every page
      and in every read, and a consumer may key on it. Letters, digits and `_` only, which every
      DXF version takes in a symbol name. The record's `pattern` is the DXF's form of it (a dash
      positive, a gap negative, a dash of no length a dot, `0`), in millimetres on the paper, each
      length a whole number of micrometres; `patternLength` is the period; its identity is
      `LTYPE:<name>`. Name and record are both `PDF.lineTypePattern(ofDash:)`, so neither depends
      on which stroke of a pattern was met first.
    - **The canonical pattern** (`PDF.lineTypeSteps`) is made on the lengths rounded to a
      micrometre, in this order: a gap of nothing joins the dashes either side of it (`[3 0 2 1]`
      draws `5 1`); a pattern left with no gap, or whose lengths all round to nothing, is
      `Continuous`; the period is the shortest the rounded lengths repeat in (`[3]` is `3 3`,
      `[3 2 3 2]` and `[3 2 3.0002 2]` are `3 2`, `[1 2 3]` is six lengths); and it is read from
      its longest dash (the start whose lengths come first in descending order), so `[2 3 12 3]`
      and `[12 3 2 3]` are one line type. `StrokeStyle.pattern(of:)` has already read the array
      to a millionth of its period, for arc joining; the name does not rest on that.
    - **A dash of no length** is kept as a dot. With a round or square cap it shows and with a
      butt cap it does not; the line cap (`J`) is not read, so the drawing cannot say which.
    - **A long period.** More than 12 dashes and gaps is more than a DXF `LTYPE` record takes
      and would make a name of any length, so such a pattern is named `PDF_H` and sixteen
      hexadecimal digits, an FNV-1a hash of its rounded lengths; the record has them all. No
      name is over 255 characters.
    - **The phase** (the second operand of `d`, how far into the pattern the stroke starts) is
      not read and is in no name or record. A DXF's `LTYPE` has no phase either: where the
      dashes fall along an entity is the renderer's to decide. Two strokes that differ only in
      phase are one line type, and that is also why the start of the period is not kept.
    - **The scale.** The dash array is in the units of the transform in force when the path is
      stroked; the interpreter multiplies it by the square root of the transform's determinant
      (exact for a uniform scale, the mean of the two for an uneven one) and the drawing has it
      in millimetres on the paper, as it has the geometry. So the same dash under two transforms
      is one line type, and a sheet printed at 1:50 has its dashes at the paper's size, not the
      model's: nothing is scaled, as nothing of the geometry is.
    - **Rounding.** Two patterns whose lengths round to the same micrometres have one name and
      one record. `DashClasses` (arc joining) tells patterns apart to a millionth of the period,
      which is finer, so two arcs it keeps apart can share a name. A length on a half micrometre
      goes up, and one within a millionth of a micrometre of a half is taken to be on it: 4.5
      points is 1587.5 micrometres, which arithmetic leaves a hair to one side or the other
      depending on the transform, and would otherwise give one pattern two names. One file of
      the corpus has such a length (`[12 4.5]`, three strokes; `pdfprobe line-types` lists
      them). The edge is now a millionth of a micrometre under the half, where no round number
      of points lies; that is reasoned, not counted.
    - **One entity, one pattern.** Every recovery but arc joining works inside one subpath, which
      has one dash; arc joining keys on the pattern. So no entity is made of strokes of two line
      types, and a fit's `dash` and its entity's line type agree.
    - **Not read:** a dash set through `gs` (`/ExtGState /D`), which the interpreter does not
      follow (issue 40; no file of the corpus has one), a page's `/UserUnit` (a unit is taken as
      1/72 inch for the geometry and the dashes alike; none of the corpus's 2,426 pages sets
      one), and, unless `dashedLines` asks for it (next), a dashed line a writer draws as many
      short solid strokes, which is `Continuous` stroke by stroke. `Arrowheads.workingDrawing`
      keeps the line types beside the entities when it adds its points, which have none.
  - **Dashed lines drawn as strokes** (`PDF.ArcFitting.dashedLines`, a `PDF.DashRecovery`; off
    by default, issues 41 and 44). Some writers, the two Acrobat printer drivers most of all,
    write no dash array: each dash of a hidden or centre line is a short solid stroke of its
    own, and each dash of a hidden circle a chord or a few. With `dashedLines` set to `.merged`
    or `.marked`, `fittedDrawing(_:)` takes a run of such strokes for the one dashed line,
    circle or arc it is. `drawing()` never does, and neither does `fittedDrawing()` with the
    default options. The next points are the line; "Circles and arcs" after them says what
    differs for a curve.
    - **What a run is.** Straight solid strokes (a `LINE`, or an open polyline whose vertices
      all lie on one line, which is how a driver writes the last dash: with its end point
      doubled, or a device step beside it) that are entities one after another in the drawing,
      with nothing painted between them (no other entity, and no fill, image or text, which
      are not among the entities or come after them: `DashRun.interrupted` goes by the operator
      indexes), in one layer, colour and line width and reached through the same Form XObjects
      (a form's strokes do not carry the page's on, so a merged line has one `via`), each ahead
      of the one before along one line (every stroke end within the tolerance of the line from
      the start of the first to the end of the last), and each gap within the tolerance of the
      others. A gap that differs ends the run and the stroke starts the next, so two dashed
      lines drawn one after the other along one line are two runs. A dash is at most
      `maximumDash` long (30 mm) and a gap at most `maximumGap` (10 mm). The search is linear in
      the strokes (`DashRun.Search` keeps the directions a line from the run's start may still
      take, and does not look at the run again for each stroke), so a row of any length costs
      what its strokes do. It is greedy: a run takes each stroke that carries it on, so strokes
      that happen to lie before a dashed line on its own line, in its style, at its own gap,
      are taken with it or take its first dash; the pattern test and the free ends are what
      stand against that, and no case was looked for in the corpus.
    - **What makes it a line type** (`DashPattern.read`). At least `minimumDashes` strokes (3).
      Their lengths repeat in a period of at most four dashes that has at most two lengths (plain
      dashes; long and short dashes in an order that repeats, which is nearly always one long
      dash and one or two short ones, though `L L s` passes as `L s` does), where the first stroke and the last may
      each be shorter than the period says, a line type being cut where its line ends. The run
      must show one of the period's lengths twice: a pattern is free to choose its distinct
      lengths and how short each cut end is, so the strokes that are not cut must number more
      than the lengths. Three strokes are then a line type as `L s L`, `L s s`, `s s L`,
      `d d d`, or two whole dashes and a cut one (`d d c`, `c d d`: 5, 5 and 2 mm), with two
      equal gaps, and not as three lengths that only happen to have equal gaps, nor as one
      whole dash between two cut ones. A run of three that is a short stroke each side of a
      long one is refused (a line broken twice; a chain line starts and ends on its long dash),
      "longer" being by the same comparison as every other length, so 10, 10.3 and 10 mm are
      three dashes of one length. The gap is between `minimumGapRatio` and
      `maximumGapRatio` of the longest stroke (0.12 to 1.5): a long line with a small break in
      it is not a dash, and neither are ticks far apart.
    - **The ends of dashes are free** (`DashedLineRecovery.endsFree`). A run is refused where
      half or more of the stroke ends inside it (every end but the first and the last) have
      geometry of another entity within the tolerance. The pieces of a line broken where other
      lines cross it, the rungs of a ladder laid along its rails, and the sides of a row of
      boxes all end on something; dashes end on nothing. Geometry that lies along the run's own
      line does not count: the same dashed line drawn twice, or a solid line under the dashes.
    - **The tolerance** is `tolerance` (0.02 mm), or `gridSteps` (2.2) steps of the grid the
      page's coordinates are rounded to where that is more (the grid most of the page's
      subpaths show, else the producer's, `CoordinateNoise.gridStep`: 0.047 mm for Distiller's
      1200 to the inch, 0.19 mm for a sheet at 300; it is what the file shows, and a noise the
      caller gives for the curves in `coordinateNoise` does not move it), and two lengths are one where
      they differ by no more than that plus 3 per cent of the longer.
    - **`.merged`** puts ONE `LINE` in place of the strokes, from the start of the first to the
      end of the last, where the first stroke was among the entities, in their layer and colour.
      Its identity is the first stroke's with `:FITTED` added (`p1:op1168:0:FITTED`), with its
      `via` and `blocks`, which are those of every stroke. `:FITTED` says what it says on any
      entity: the typed read put this in place of what the file drew. It does not say the
      entity has an `ArcFit`: a circle or arc has its report in `fits`, an ellipse in
      `ellipses`, a spline in `chains`, a merged dashed line in `dashedLines`, a merged dashed
      circle or arc in `dashedArcs` and a merged dashed ellipse in `dashedEllipses`, each found by
      its `entityIndex` or `entities`. The counts and the `entityIndex` of every fit, chain and
      ellipse follow the merge. This is what the
      reference drawing holds and what a kernel wants: one edge. Where the line ends in a gap
      the entity stops at the last dash, so it can be shorter than the line by up to a gap.
      **`.marked`** leaves every entity and identity as it is and only writes the line type on
      each stroke.
    - **The name** is `PDF.lineTypeName(ofDash:)` of the measured period, so a recovered line
      type is named as one read from a dash array is, and has its record in `lineTypes` the same
      way. The period is the middle length of each dash among the strokes that are not at an
      end, each followed by the mean gap, and each length is taken to two significant figures
      (`DashPattern.twoFigures`): a few strokes rounded to a writer's grid give no more.
      `L s L` at 3.19, 0.64 and gaps of 0.64 mm is `PDF_3200_640_640_640`. A measured name is
      therefore near, not equal to, the name a dash array of the same line would give, and a
      writer that scales a pattern to each line (the TECS sheets do: one period to a segment,
      whatever its length) gives a name for each size; the experiment page has the counts. The
      number of lengths in the record's `pattern` (2, 4, 6) still says plain dash, chain or
      two-dot chain whatever the size.
    - **The report** is `FittedDrawing.dashedLines`, one `PDF.DashedLine` for each line in the
      order of their entities: the entities it is (`entities`, one for `.merged` and the
      strokes for `.marked`), `start` and `end`, the identity of each stroke as the drawing
      names it without the recovery (`strokes`: what a merged line replaced), the stroke lengths
      (`dashes`), the `gap`, the period as `measured` and as named (`pattern`), the `lineType`
      and the `lineWidth` (millimetres on the paper, the width under the transform it was
      stroked with, as `ArcFit.lineWidth` is). Nothing is added to `skipped`: the strokes are drawn, as the line.
    - **Circles and arcs** (`ArcDashRun`, `ArcDashStroke`, `CircleMoments`; on unless
      `DashRecovery.arcs` is `false`). A writer that flattens its curves draws a dash of an arc
      as a `LINE` or an open polyline of a few chords, and a dash of a few degrees does not say
      which circle it is on: the circle comes from the run as a whole, and the arc recovery,
      which fits one stroke at a time, leaves every such dash the line or polyline it is. A run
      is strokes that are entities one after another, in one style, with nothing painted
      between them, as for a line, where each stroke starts a gap on from the end of the one
      before (within the tolerance of the run's other gaps, and at most `maximumGap`) and its
      vertices lie within two tolerances of the circle through the run so far and itself. That
      circle is an algebraic one from sums kept as the vertices arrive (`CircleMoments`), so
      the search is linear in the vertices; it is rough, which is why its bound is two
      tolerances and why nothing is decided by it. When the run ends, one geometric circle is
      fitted to every vertex (`Circle.fitting`) and the run is kept only where every vertex
      and the middle of every chord lie within the tolerance of it (a straight side of a
      polygon ends on the circle and its middle does not), the vertices go one way round and no
      further than once (`ArcRecovery.walk`), and the run is seen to bend: where it sweeps less
      than a quarter turn it rises more than three tolerances off the line through its ends, and
      the radius is three tolerances or more. Then the standard error of the radius
      (`RadiusUncertainty`, from the page's grid and where the vertices lie) must be at most
      `maximumArcRadiusError` of the radius (0.02), and the lengths and gaps measured along the
      circle must pass the same `DashPattern.read` as a line's, with at least
      `minimumArcDashes` dashes (4, where a line needs 3: three dashes of a line lie on many
      circles; it is a bound of its own and does not follow `minimumDashes`). The free ends
      are asked as for a line, geometry along the run's own circle not counting: a segment is
      along it where both its ends and its middle are within the tolerance of the circle, so a
      flat that joins two lands of a round, which is a chord of their circle, meets their ends
      and the lands stay solid.
      - *Strokes that meet are one dash.* A stroke that starts exactly where the run ends (to
        1e-6 mm: the same numbers) is more of the last dash and not a new one. Distiller draws
        a circle in pieces and cuts the dash that lies across a seam in two; joined, the two
        are the dash the pattern has. Where a run with such a joint shows no pattern it is read
        again cut at its joints (`ArcDashRun.pieces`), since a writer that fits a pattern to
        each half ends one half and starts the next on a whole dash.
      - *Where a run starts and ends.* A stroke that does not carry the run on ends it and
        starts the next. Where the run that ended is not kept, its last stroke starts the next
        one too (the first dash of an arc can be taken with the straight dashed line that runs
        into it). A stroke is taken on the looser test of two tolerances and the run must pass
        at one, so a run can start or end on a stroke or two that are not its circle's: the
        last dash of the line before it, the first dashes of the line it runs into. A run that
        is no circle's whole is therefore tried once more without them
        (`ArcDashRun.Search.trimmed`): a circle is fitted to the run less two dashes at each
        end (fewer in a short run), the dashes at either end that have a vertex or the middle
        of a chord off it by more than the tolerance go, two at most in all (`ArcDashRun.shed`),
        and what is left is checked as any run is. A stroke is in two runs at most and a run is
        fitted three times at most, so the search stays linear. Only the first stroke of a run
        is turned to face the next: where the first two strokes meet and the third lies beyond
        the far end of the first, the run ends there, and at worst a dashed arc drawn in that
        order is missed.
      - *A line or an arc* (`DashedLineRecovery.settled`). A few dashes of a wide arc lie along
        one line as well as on their circle, so both searches can take the same strokes. An
        arc keeps its strokes where every line that shares one with it lies wholly within it,
        and those lines are dropped; where a line reaches past the arc, the line is kept and
        the arc dropped. The lines are therefore what they are with `arcs` off, less those
        that are pieces of an arc.
      - *Merged*, the strokes become ONE `CIRCLE` where what is left of the circle after the
        last dash is no more than two gaps of the pattern and the tolerance
        (`DashedLineRecovery.circleGaps`: one gap is what a pattern that closes leaves, and a
        dash cut away at a seam leaves up to two; the experiment page has the measurement, and
        an arc truly open by less than two gaps is taken for a circle), and otherwise ONE `ARC` from the start of
        the first dash to the end of the last, counterclockwise whichever way it was drawn.
        The identity, the counts and the `entityIndex` of fits, chains and ellipses are as for
        a merged line. No fit is made or lost: a stroke the arc recovery made an arc of is no
        longer a line or polyline when this pass looks.
      - *The report* is `FittedDrawing.dashedArcs`, one `PDF.DashedArc` each: `entities`,
        `shape`, `center`, `radius`, `startDeg`, `endDeg`, `sweepDeg`, `length`, `maxResidual`,
        `radiusSigma`, and `strokes`, `dashes`, `gap`, `measured`, `pattern`, `lineType` and
        `lineWidth` as a `DashedLine` has them, with the lengths along the circle (a dash of
        two strokes that meet is one entry of `dashes`). It is a list of its own and not more
        `dashedLines` or more `fits`: a `DashedLine` is a start, an end and a straight length,
        and an `ArcFit` reports what these have not (what the run was made of as an
        `ArcFit.Input`, a step ratio, the segments replaced) and is switched over by readers
        that take every case; `PDF.compareDashedArcs` compares them with a reference's circles
        and arcs by the same rules as `compareArcs`.
    - **Dashed ellipses** (`DashRecovery.ellipses`, `true` by default, and nothing where
      `arcs` is `false`; issue 57). A dashed circle seen at an angle is drawn as dashes round
      an ellipse, and three or four of them lie within the tolerance of one circle, so the
      search for circles alone gives circular arcs that are not in the drawing.
      - *The search* (`EllipseDashRun.find`) gathers strokes that follow one another in the
        file in one style with nothing painted between them, each starting within the longest
        gap of the end of the one before and by a gap within `EllipseDashRun.gapGrowth` (1.5)
        and the tolerance of the gap before it; a stroke that starts where the last ended is
        more of its dash, and a stroke of no length ends the run. Whether the strokes lie on
        one ellipse is asked when the run ends (and once more without up to
        `ArcDashRun.shed` dashes at its ends that are off the ellipse of its middle, where
        that leaves `minimumEllipseDashes`), and not of each stroke. `Ellipse.fitting`, the
        fit the solid curves use, gives the ellipse.
      - *Where a run starts and ends* (`EllipseDashRun+Find.swift`). A stroke is taken by the
        gap before it alone, so the dashes of an ellipse join the run of whatever was drawn
        before them a matching gap away (a dashed circle, the dashes of a line), and the run
        goes on past the ellipse's last dash. The ellipse is found in such a run by where its
        dashes come back to. A run has come round where the end of its last dash is within a
        gap of the start of an earlier dash (`gapGrowth` times the last gap and the
        tolerance), there are `minimumEllipseDashes` dashes or more from that one on, and
        the direction of the dashes has turned at least `EllipseDashRun.leastTurn` (1.1
        half turns) between the two and no more than once round (a whole turn and
        `turnSlack`). The turn is asked as well as the distance because a flat ellipse
        passes within a gap of its own other side half way round. Two earlier dashes are
        asked, so the work per stroke is fixed: the first dash of the last turn of the
        directions, and the dash after the first corner of the run (a turn of more than
        `EllipseDashRun.corner`, 0.5 radians, from one dash to the next). Where a later dash
        leads away again (it ends out of reach of that start, and its direction is a whole
        turn from that dash's or has turned back: a dash that is still on its way round the
        end of the major axis does neither), the dashes from that earlier one to where the
        run had come round are kept where they are one ellipse's, those before them
        likewise, and the rest starts the next run. Where they are none (a dashed circle
        comes round and is a circle), the run goes on and the dash it had come back to is
        looked for after them, so a run that is no ellipse's is cut where the next shape
        begins. A stroke that does not carry a run on starts the next together with what
        the run left: the dashes a kept run was cut back by at its end, or the last DASH of
        a run that was not kept, all its strokes (a stray stroke before the first dash makes
        a run of two with it, which the second dash ends, and the first dash, drawn as one
        stroke or as several that meet, then starts the ellipse's run). A run that ends and
        is no ellipse's, whole or cut back, is asked once more where it had come round and
        no dash had led away since, and once more from the dash of its last turn that its
        last dash ends nearest. So two ellipses drawn one after the other are two runs
        however near the second starts, and an ellipse is lost neither to a dashed line
        that starts a gap from its end, nor to a dashed circle or the dashes of a line
        drawn before it. The search is linear in the vertices: a stroke is in two runs at
        most, a run that ends is fitted a fixed number of times, and the dashes fitted
        where a run has come round to one of the two dashes and is no ellipse's are not
        fitted for that one again (the tests count the fits and do not time them). Not
        covered: an ellipse BETWEEN other dashes of its style that run into its first dash
        within `corner` of its direction and carry on from its last (nothing says where it
        begins before the run has left it), and more than `ArcDashRun.shed` strokes that
        are not the ellipse's at either end of a run that does not lead away from where it
        began.
      - *A run is one ellipse's* (`EllipseDashRun.init`) where the ellipse passes within the
        tolerance of every vertex and of the middle of every chord; the best circle through
        the vertices does NOT (that run is the search for circles' to take); the minor axis
        is between 0.25 and 0.97 of the major (`EllipseDashRun.ratios`) and
        `ArcDashRun.leastRadius` (3) tolerances or more; and the vertices go one way round,
        no further than once.
      - *The pattern* is read from the lengths and gaps measured on the circle the ellipse is
        a squashed copy of (the parameter swept times the semi-major axis;
        `DashedEllipse.Spacing.parameter`), with the tolerance over the axis ratio, since a
        vertex off by the tolerance is off by that much more there. A circle drawn dashed and
        then scaled along one axis is even in this measure and not along the curve: its dashes
        and gaps shorten towards the ends of the major axis by the axis ratio. Where that
        shows no line type the lengths along the strokes are read (`.length`). The run must
        have `minimumEllipseDashes` (6) dashes and go ALL the way round: what is left after
        its last dash is no more than `DashedLineRecovery.circleGaps` gaps
        (`DashedLineRecovery.isWhole`). An arc of an ellipse is not taken (below). The free
        ends and the line type's name are as for a line.
      - *Which run keeps a stroke* (`DashedLineRecovery.settled`, by
        `Taken.Shape.rank`: a line 0, a circle or arc 1, an ellipse 2). An ellipse keeps its
        strokes where every arc and line that shares one lies wholly within them, and those
        are dropped; an arc or line that reaches past it is kept and the ellipse is not
        taken. Every arc AND every line on a stroke is looked at, a line under an arc
        included: the dashes of a finely dashed ellipse are taken three at a time by lines
        that lie across the place where one arc ends and the next starts. Then the arcs that
        are left against the lines that are left, as before. After it no stroke is in two
        runs, whatever the runs: each search leaves no stroke in two of its own, and were two
        runs of one rank to share one, the run that starts first stands. A run is not dropped for
        a run that is then dropped itself: an ellipse that gave way to an arc which gave way
        to a line is kept where the line leaves its strokes free, the run that says most
        first, so every run that is dropped shares a stroke with one that is kept. In the search with strokes of no length
        (`extended`) a run of a lower rank never takes the place of one of a higher.
      - *The stroke of no length* that follows the last dash in the file, on that dash's end
        or on the start of the first dash, is an entity of the ellipse where
        `zeroLengthStrokes` is on (`EllipseDashRun.closing`): the writer's mark of where the
        entity ends.
      - *Merged*, the strokes become ONE `.ellipse` entity, whole (parameters 0 to two pi),
        with the identity, counts and line type as for a merged arc. *The report* is
        `FittedDrawing.dashedEllipses`, one `PDF.DashedEllipse` each: `entities`, `center`,
        `majorAxis`, `semiMajor`, `semiMinor`, `ratio`, `maxResidual`, `circleResidual` (how
        far the best circle is from a vertex), `spacing`, and `strokes`, `dashes`, `gap`,
        `measured`, `pattern`, `lineType` and `lineWidth` as a `DashedArc` has them, in the
        measure `spacing` names; `point(atParameter:)` gives a point of it. It is a list of
        its own for the reason `dashedArcs` is. `PDF.compareDashedEllipses` gives a
        `PDF.DashedEllipseMatch` for each against a reference: the distinct ends of the
        reference lines that are chords of the ellipse (both ends within 0.05 mm of it, no
        longer than its semi-minor axis), their largest and median distance from it, the
        widest stretch of its parameter with none, and the reference's own `ELLIPSE` of the
        same centre and axes if it has one; `isConfirmed` is eight ends or more with no
        stretch over 90 degrees bare, or such an `ELLIPSE`.
      - *A circle refused* (`ArcDashRun.isBetterAnEllipse`). A run that the search for
        circles takes is not a circle or arc where an ellipse fits its distinct vertices
        markedly better: there are `ArcDashRun.ellipsePoints` (10) or more of them; the
        ellipse leaves no more than the noise (the sum of squares over the square of
        `EllipseTest.chordNoiseFactor` times the page's standard deviation is within three
        standard deviations of its degrees of freedom); the circle leaves at least
        `ArcDashRun.ellipseImprovement` (25, the default of `ArcFitting.ellipseImprovement`)
        more in the same measure; and the ellipse's axis ratio is 0.97 or less. Such a run
        is `Taken.Shape.dashes`: its strokes take the run's line type and stay the entities
        they are in BOTH modes and nothing is put in their place, since the run is dashes of
        something and of no one circle. Such a run ranks as an arc does against lines and
        ellipses. *Its report* is `FittedDrawing.dashedStrokes`, one
        `PDF.DashedStrokes` each (issue 72): `entities` (the strokes themselves in both modes,
        at their indices after any merge before them), `strokes`, `reason`
        (`.ellipseFitsBetter`, the one case), `circleCenter`, `circleRadius` and
        `circleResidual` (the circle refused, which `dashes` and `gap` are measured along and
        which is no claim about the shape), and `dashes`, `gap`, `measured`, `pattern`,
        `lineType` and `lineWidth` as a `DashedArc` has them. A run found with strokes of no
        length that holds such a run is one too (`extended`), and is reported with its
        points. No shape is given: an arc of an ellipse is not recovered (below).
        *The rule a caller reads by*: every entity whose line type the pass wrote is in one
        report of `dashedLines`, `dashedArcs`, `dashedEllipses` or `dashedStrokes`, and one
        only, so a line type on an entity in none of them is the one the file states. From
        0.9.0 to 0.10.1 these runs had no report and were the exception to it. Where the page's noise is the floor and the vertices are further
        than that from any ellipse (a page on a fine grid with flattening error) the test
        says nothing and the circle stands.
      - *Why no arcs of ellipses.* With arcs let in on the pairs the search took 9 beside the
        48 whole ellipses it then found, and at least 4 of the 9 were wrong (a matched circular arc, two
        runs of a line into a small arc, a polygon of lines) and 2 more had axes off the
        reference's by 0.05 to 0.2 mm: five parameters through a few dashes of part of an
        ellipse are not fixed by them. An arc would need its own bounds, and a reference
        that confirms it.
    - **Strokes of no length** (`DashRecovery.zeroLengthStrokes`, `true` by default, issue 50).
      These writers draw a stroke of no length (`m` and `l` to one point; a `LINE` whose ends
      are one point in the drawing, or a polyline of one repeated vertex) where a dashed entity
      ends, whether its pattern stops there in a dash or in a gap, and for a dash that the
      page's grid rounds to nothing. `DashStroke.isPoint` and `ArcDashStroke.isPoint` say a
      stroke is one. Such a stroke that follows a run in the file, in its style and on its line
      or circle, is an entity of the run:
      - on the end of the run's last stroke (within `ArcDashRun.meeting`) it is more of that
        dash (`DashRun.Placed.joined`; for an arc a stroke of the same dash), and the run may
        go on past it;
      - ahead of the run by its gap, within the tolerance, it is a dash of length 0, and the
        run goes on: a dot of a chain line, a dash rounded to nothing, or the last dash cut to
        nothing. The period is read with it, so a line type whose dots are drawn so has a `0`
        in its record and its name, as `PDF.lineTypeName(ofDash:)` names a dash of no length
        in a dash array;
      - nearer than a gap ahead, or on the start of the run's first stroke, it is where the
        line or arc ends (`DashRun.closing`, `ArcDashRun.closing`): the run ends there, nothing
        carries it on, and the merged `LINE` or `ARC` reaches to the point (for an arc only
        where the point is within the tolerance of the fitted circle and further round than
        the last dash).
      It starts no run. A line needs two strokes that have length and three strokes of the
      pattern, so two dashes and a point their gap past them are a dashed line; two dashes
      with a point on the end of the second, or nearer than their gap past it, are not, since
      such a point is no stroke of the pattern; and a row of points is not one, with or
      without a stroke at its start. A circle or arc needs `minimumArcDashes` dashes that have length,
      and is a circle or an arc by what is left open after its last dash that has length. The
      recovery searches twice, without such strokes and with them (`DashedLineRecovery.extended`):
      a run found with them is taken only where every run found without them that shares an
      entity with it lies wholly within it, and a line never takes the place of a circle or
      arc, so every stroke that has a line type with `zeroLengthStrokes: false` has one with
      it `true`, in the same run or a longer one. A run that is one run of the first search
      and points after it keeps that run's pattern and name. Both searches are linear.
    - **Upgrading from 0.8.0.** `ellipses` is `true` by default, so a caller that already sets
      `.marked` or `.merged` sees this differently: `.merged` puts `ELLIPSE` entities in the
      drawing (56 on the pairs, from 837 strokes) and `.marked` writes a line type on their
      strokes, 517 of which were `Continuous`; the 44 circles and arcs and 23 lines that 0.8.0
      made of pieces of those ellipses leave `dashedArcs` and `dashedLines`, their strokes now
      part of the ellipse and carrying its line type, which is another name (320
      strokes); 11 more runs that 0.8.0 gave as a circle or arc are not in `dashedArcs`, an
      ellipse fitting them markedly better, and with `.merged` their strokes are in the
      drawing again in place of the `CIRCLE` or `ARC`, with the line type; and a dashed
      entity can have its report in `dashedEllipses` alone, or up to 0.10.1 none (in
      `dashedStrokes` since). No stroke that had a
      line type loses it. `ellipses: false` gives what 0.8.0 gave, to the byte on the pairs.
      With the option off nothing changes.
    - **Upgrading from 0.7.0.** `zeroLengthStrokes` is `true` by default, so a caller that
      already sets `.marked` or `.merged` sees this differently: with `.marked` the strokes of
      no length that belong to a run carry its line type, where they were `Continuous`, and
      with `.merged` they are replaced with the other strokes, where they stayed in the
      drawing as `LINE`s of no length beside the merged entity (1,281 of the 4,314 on the
      pairs); a merged `LINE` or `ARC` can end on such a point, later than its last dash;
      314 strokes that have length are part of a run and were not (two dashes and a point,
      or a run a point carries on); 6 strokes have another line type name, a dot
      having joined their pattern; and `PDF.DashedLine.strokes` can hold more entries than
      `dashes`, as `PDF.DashedArc.strokes` already could. No stroke that had a line type loses
      it. `zeroLengthStrokes: false` gives what 0.7.0 gave, to the byte on the pairs. With the
      option off nothing changes.
    - **Upgrading from 0.6.0.** `DashRecovery.arcs` is `true` by default, so a caller that
      already sets `.marked` or `.merged` gets the circles and arcs without asking: `.merged`
      puts `CIRCLE` and `ARC` entities in the drawing and `.marked` writes a line type on
      strokes that 0.6.0 left `Continuous`; a line that 0.6.0 recovered from a few dashes of
      what is an arc leaves `dashedLines`, its strokes now part of the arc and carrying the
      arc's line type, which can be another name (615 lines of 1,856 strokes on the
      pairs); and a dashed entity can have its report in `dashedArcs` alone, so a reader that
      keeps only `[PDF.DashedLine]` has dashed entities with no report and should read
      `dashedArcs` too. `arcs: false` gives what 0.6.0 gave, to the byte on the pairs. With
      the option off nothing changes.
    - **Not recovered:** a dashed line of one stroke, or of two with no point their gap past
      them, and
      a dashed circle or arc of fewer than four dashes, dashes along an arc of an ellipse or
      along a spline (they stay strokes, with a line type where one circle fits them within
      the tolerance), a dashed ellipse of fewer than six dashes or with a minor axis under
      three tolerances, a dash
      drawn as a curve and not as chords (a `SPLINE`, or an `ARC` the arc recovery made of it),
      dashes that go round a circle more than once,
      dashes with something else painted between them in the file, a dashed line whose dashes
      are in more than one Form XObject, and a dotted line whose every dot is a stroke of no
      length (a run needs two strokes that have length). 4,160 entities of the pairs are
      strokes of no length, in 181 of the 326 sheets, beside the 1,548,657 `line-type-pairs`
      counts, which leaves them out;
      an earlier count of none was wrong, having been read from a comparison that skips
      them. (They were 4,314 in 183 sheets until issue 56: 154 were points a subpath
      repeats, which the typed read no longer has, and none of those was part of a run.)
  - `PDF.Page.recoveringDimensions(_:)` (opt-in, `drawing()` is unchanged) rebuilds the page's
    dimensions from its loose pieces, without any flag in the file, and infers the scale from the
    values against the drawn lengths. It returns a `PDF.DimensionRecovery`: the sheet's scale
    (`sheet`, `scale`: the real value per millimetre on the paper, `80` for 1:80) with how many
    values support it and how many do not; the dimensions, each a SwiftDXF `DXF.Dimension` with its
    `rebuilt` set (the mark that says it was recovered, not stored: the pieces it was built from and
    the scale it was explained at); and per view (`views`, a `PDF.DimensionView`) the supporting and
    contradicting counts, each value text no dimension explains as a warning with its reason, and,
    where the view's own values strongly favour another scale, an `alternative` with the
    dimensions that scale would give. Nothing is scaled and nothing that the evidence does not
    settle is applied: the caller reads `scale` and the evidence, then multiplies. `rebuild` gives
    the result as SwiftDXF's `DimensionRebuild`, and `applied(to:)` adds the dimensions to a
    drawing. `PDF.DimensionOptions` takes the number convention (a Jw_cad PDF writes `1,829` for
    1829: `.commaSeparatesThousands`), a tolerance, a forced scale, the range of credible scales
    (default 10:1 to 1:300), whether arrowheads and views are used, and the gap that parts views.
    The rebuild itself is SwiftDXF's
    ([SwiftDXF#37](https://github.com/SecondMouseAU/SwiftDXF/issues/37)).
  - `PDF.Source` is where something came from: page, operator index, Form XObjects.
  - The library builds for macOS 15, iOS 18 and visionOS 1, as OCCTSwiftIO does.
    Vision (`ShapeText/`) is on all of them, behind `#if canImport(Vision)`; recovering text
    throws `PDF.RecognitionError.unavailable` where there is none.
  - `PDF.Image` is an image placed on the page: its `corners` and `bounds` in page coordinates,
    `transform` (the matrix it was placed under, from its unit square to the page), its size in
    pixels and `pixelsPerUnit`, its own pixels for each page unit along the denser side (`nil` for
    an inline image, whose size is not read).
  - `PDF.Document.raster(ofPage:area:pixelsPerUnit:)` and `PDF.Document.raster(of:onPage:)` give a
    part of a page as pixels, a `PDF.PageRaster`: an 8-bit grey `CGImage` (white where nothing is
    painted), the `area` it covers, and `toPage` and `toPaper`, which take a pixel position (from
    the top left corner, y down) to page coordinates and to millimetres on the upright sheet, as
    `drawing()` has them. The second is the part an image covers at that image's own density: for
    an image whose sides lie along the page's (upright, mirrored or turned by a quarter) the
    picture has the image's own count of pixels each way, even where they are not quite square on
    the page, as a scan's often are not; for one at any other angle it covers the image's `bounds`
    in square pixels at `pixelsPerUnit`. Nothing reads the pixels: this is what lets a caller
    trace or recognise a scanned drawing itself and put the result on the sheet. The page's
    content stream is rendered by CoreGraphics, so what is painted over an image is in the picture
    and annotations are not, and the document is opened again, from its bytes or its file. `nil`
    for a page not among `pages`, an area with a side under `PDF.PageRaster.minimumSide` (a
    millionth of a page unit), or more than `PDF.PageRaster.maximumPixels` (48 million).
  - `PDF.Document.recoveringShapeText(options:)` and `PDF.Page.recoveringShapeText(from:options:)`
    (opt-in; the only place Vision is called) recover text a writer drew as shapes (filled outlines
    or strokes), by OCR, where the result agrees with the geometry. They return the document with
    the accepted text added to each page's `texts` as runs decoded `.ocr` (`TextDecoding.ocr`, with
    the recogniser's `TextRun.confidence`; text read from the file has no confidence), and a
    `ShapeTextReport` for each page: the clusters of shapes found, how many were accepted, and the
    rest by rejection reason (`ShapeTextRejection`), with a `ShapeTextDecision` for each cluster:
    its box, the string read (also where it was refused), the outcome, and in `attempts` a
    `ShapeTextAttempt` for each reading made (the pixels it was rendered at, whether the shapes
    were turned the other way round for it, its string, its own outcome), so the strings that an `inconsistent` cluster's readings disagreed on are there.
    `ShapeTextOptions` holds every tolerance. `drawing()` draws the OCR text with an identity ending
    in `:ocr` and its place among the OCR text (`p1:op5:ocr0`); the filled shapes it came from stay in
    `skipped["FILL"]` and the stroked ones (`TextRun.shapes` says which) are not drawn and are
    counted in `skipped["OCR TEXT"]`, since they are the text now, and `fittedDrawing` looks for no
    circle or arc in them. `PDF.read` and `drawing()` on a page not recovered are unchanged. A
    document read from a file is rendered from that file, so it must still be there.
  - `PDF.readReference(at:)` (spike tooling, macOS only) reads the drawing to compare with from a
    DXF, or from a zip holding exactly one entry, a DXF, through `/usr/bin/unzip`.
  - `PDF.compare(_:with:tolerance:)` (spike tooling) places a reference drawing of the same sheet
    on the paper, by a similarity transform fitted robustly to the texts that occur once in each
    (the pair of anchors most others agree with) and refined on the geometry, and reports how much
    of each drawing lies within the tolerance of the other, with the reference's uncovered
    geometry by layer and entity type. The result's `placement` (`PDF.Placement`: scale, rotation,
    translation) is where the reference lies on the paper. Where the share of the PDF and
    the share of the reference that this placement leaves uncovered add to a tenth or more
    (5 per cent of each is enough), up to five other agreements of the texts
    (at least three anchors and half as many as the first, somewhere else by 0.5 mm) are
    refined too, and one is taken where it covers more of each drawing and a tenth more of
    the two shares added (`PDF.ReferencePlacer`, `Similarity.agreements`; issue 142: a cluster
    of twelve texts had outvoted eleven over the sheet on `dd20-1.pdf`). `placementsTried`
    and `placementTaken` say what was done. The refining is six passes and is not run until
    it settles, which leaves `dt71.pdf` placed wrongly
    ([the experiment](../experiments/option-1-spike.md), "The placement of a reference,
    asked of the geometry").
  - `PDF.compareArcs(_:with:placedBy:within:onCircle:)` (spike tooling) matches a
    `FittedDrawing`'s circles and arcs with the reference's, placed by that transform: each fit to one of the reference
    circles and arcs within the bound in centre and radius
    whose circle the fit is on and, for a reference arc, that the fit lies along, with the radius, centre and endpoint errors.
    Whether a fit lies along an arc is asked from the arc's centre (`PDF.lies(_:along:onCircle:)`,
    `ArcAlong`; issue 126), by the angles the fit's points are at from there (the span of
    `ArcStretch`, a walk of the fit in steps of 5 degrees, for each reference whose circle the
    fit is on), since a short fit's own centre is loose and its own angles can meet those of an
    arc it lies past the end of and miss those of the arc it is on. It lies along the arc in
    three cases: half of the shorter of the two is in both (half of the fit inside the arc, or
    the fit over half of a shorter arc); no more than 0.05 mm of the fit's length is outside
    the arc and the fit is no more than 0.05 mm from the arc along its circle, the noise of
    one end, which is the end piece a writer draws of a small arc, over the end of its arc
    or wholly past it by that little; or the fit as seen from there is within `onCircle` of the arc along its circle and half
    of the shorter is in both by the fit's own angles, which is the arc itself where the
    reference is placed off by more than the fit's radius (a fit of 0.1 mm against a sheet
    placed 0.15 mm off is seen from the placed centre across the circle). A fitted circle is
    asked the first two of an arc and not the third, since it has every angle about its own
    centre and would be along any arc it is within `onCircle` of the end of; a circle of
    the reference has every angle. Before, an arc
    was asked only that its own angles and the reference's met, and a fitted circle nothing. A fit is on a
    circle where every point of it is within `onCircle` of it, which is
    `PDF.onCircleTolerance` (0.2 mm on the paper) unless the caller gives another figure, as
    one whose reference is placed worse than the paired sheets must; it is measured by
    `PDF.farthest(of:fromCircleAt:radius:)` (`ArcOnCircle`; issue 99), and the result's
    `onCircle` holds the figure used beside its `bound`. `PDF.compareDashedArcs` takes the
    same two parameters and applies the same rule to the circles and arcs recovered from
    dashes. The
    centre and the radius alone say too little both ways: a short arc fixes them loosely (an
    arc of 28 degrees fitted at 7.47 mm lies within 0.011 mm of its reference's circle of
    7.89 mm, whose centre is 0.42 mm away), and a circle 0.3 mm inside another about one
    centre is within the bound in both and nowhere on it. The 0.2 mm is what the same circle
    is found apart by on the paired sheets: the worst placement of a reference with the error
    of a radius ([the experiment](../experiments/option-1-spike.md), "A fit on the circle of
    its reference"). A fit may be on several circles of the reference, and each may hold
    several arcs. Where one or more reference arcs have both ends within 0.05 mm
    (`PDF.endNoise`) of the fit's two ends, the choice is among those arcs alone. Such an
    arc must also be on the circle the fit's points are nearest of all its candidates,
    within 0.01 mm (`PDF.ownCircleTolerance`), and have more than half of itself under
    the fit and more than half of the fit within it as seen from its centre, since ends
    that near say little of a fit or an arc not much longer than the noise; a reference
    `ARC` of a whole turn is not asked (issue 122:
    the rest of the order goes by the fit's own centre and angles, which are loose for a
    short fit. On the 326 pairs 78 fits have another reference by it: 71 leave an arc of
    a nearer circle for an arc with their own ends and a smaller end error, 5 leave a
    whole circle for such an arc, and 2 that were on their own arc and its neighbour as
    one go to a whole circle, wrong before and after until the cover of arcs laid end
    to end was asked from their centres, below; [the experiment](../experiments/option-1-spike.md), "A fit on the arc its two
    ends are at"); where none has, among all. Among those, the fit is paired with the one it lies along for the greatest length, in
    millimetres measured on the fit so that it says the same of two radii; of those within
    0.1 mm of the greatest (the noise of two ends, so an end a little past its arc does not
    give the fit to a circle under it), with one of the circle nearest its own in centre and
    radius (arcs are of one circle where their centres and radii are within 0.0001 mm on the
    paper, which is what single precision in a reference leaves of one circle written twice);
    of the arcs of that circle, with the one whose angles correspond best to its own, measured
    as the angles in both over the angles in either (`PDF.ArcSpan`, internal); and of those
    that correspond alike, with the first in the file. The length is asked before the circle
    (issue 110: before, the nearest circle was taken whatever its angles, so a fit could be
    paired with an arc elsewhere on the nearer of two circles and be charged that arc's
    ends), and the nearest circle still decides where two have as much of the fit, as for a
    fitted circle on two circles about one centre. The 0.1 mm is a length and no share of the
    fit, which is a limit: a fit shorter than it (2,517 of the 249,985 matched on the 326
    pairs, 975 of them on two or more circles) has the nearest circle whatever the angles, as
    before issue 110, and so has any fit between two references whose lengths along it differ
    by less. A window that is a share of the fit was measured and gives more fits to a wrong
    reference than it takes off one ([the experiment](../experiments/option-1-spike.md), "A
    fit shorter than the 0.1 mm"). A circle counts as 360 degrees, and so does a reference `ARC` whose two angles are
    equal, as `missedArcs` reads it. A reference may draw one arc as two or more laid end to
    end (an arc cut where it crosses 0 degrees), which a PDF of the same sheet may draw as one.
    So reference arcs of one circle that meet end to end (the end of one within 0.001 mm on the
    paper of the start of the next, and no third arc of the circle ending or starting there;
    `PDF.ArcChains`, internal; an arc drawn twice, which is the same circle and the same two
    ends within those figures, is no third arc: the first in the file stands for both, and the
    other stays an arc on its own, issue 120; copies are grouped through one another, so
    which arcs are copies and what follows them does not depend on the order of the file) and that the fit covers, which is to lie along more than half of
    each as seen from that arc's own centre (issue 134: the fit's own angles were asked
    before, by which a short fit with a loose centre covers an arc it is beside and a
    fitted circle every arc; [the experiment](../experiments/option-1-spike.md), "Arcs laid
    end to end, covered as seen from their centre"), are one arc to pair with: `ArcMatch.references` lists them in order along the circle,
    `reference` is the one of them the fit lies along for the greatest length, and the endpoint
    error is from the start of the first and the end of the last. Arcs that together close a
    circle (their sweeps add to a turn) and are all covered are a whole circle
    (`referenceIsCircle`): an arc that covers them all is an arc on a circle, with no endpoint
    error however much it leaves out, as on a reference `CIRCLE`. An arc of a whole turn, an
    arc no longer than the 0.001 mm, and arcs end to end that together pass a turn are in no
    chain. The runs of a chain are found once for each fit, in one pass. An arc of the chain
    that the fit does not cover stays an arc on its own, so arcs with a gap between them are
    never joined, and a fit on one piece of an arc drawn in pieces is scored against that
    piece (issue 91: before, a fit over two such arcs was charged the length of one). A fit has
    one reference; a reference arc that several fits lie on is matched by each,
    and each one's endpoint error is measured against the whole reference arc, so a piece of a
    longer arc reports what it leaves uncovered (issue 68: before, the first arc in the file
    was taken, and an endpoint error could be another arc's length). Two different fits that
    lie along the same stretch of one reference are parted where the reference has another
    place for one of them (issue 127; `ArcParting`, internal): after every fit has its
    reference, each fit that shares its stretch with a different fit is offered its other
    references (those it could have been paired with) that are free, which is those no fit
    has, on them or on a copy of them where the reference draws a circle or arc twice, and
    on which the fit is no more than 0.05 mm worse, by the end error where it has one on
    both and by its distance off the circle where it has none on one. The offers of the
    whole sheet are then taken in order, the least worse first, of two alike the one with
    the smaller end error on its new reference (issue 122), and of two alike in that the one
    whose fit, and then whose reference, comes first by its centre, radius and angles as
    numbers, so the result does not depend on the order of the fits, and on the order of
    the reference's file only between two references with the same numbers. An offer is
    taken where its fit has not moved, still shares its stretch with a fit that has not
    moved, and its reference is still free. A fit moves once and none loses its reference.
    Fits that are one stroke drawn twice are not parted from one another: they move
    together, to a reference each may have, or stay. The reference a fit leaves keeps the
    other fit; where the moved fit had two arcs laid end to end and the other fit one of
    them, the second arc is left without a fit and is listed among the unmatched
    references, and it is given to no later move, which would make a chain of moves that
    hangs on their order. Only a free reference is taken: where the next arc has a fit
    that would itself have to move on, the pair is left. "Matched" is a weak
    word for a small fit and for a fit from chords, so a match also says what lets a reader
    doubt it, and none of it changes who is matched but the sharing of a stretch, which the
    parting above goes by before it is counted (issues 115 and 121;
    [the experiment](../experiments/option-1-spike.md), "What "matched" does not say" and "A
    small fit, and what can be asked of it"): `ArcMatch.radiusRatio` is the fit's radius over
    the reference's; `ArcMatch.sharing` is the number of other fits matched with the same
    reference that lie along the same stretch of it (more than half of the shorter of the two
    stretches, each the angles the fit's points are at from the reference's centre, is in
    both, a circle or arc the reference draws twice being one reference for this, so that a
    fit on one copy and a different fit on the other share; the pieces of one long arc lie end to end and are not counted, and of the fits that
    are the same stroke drawn again one fewer is counted for each further copy of the circle
    or arc the reference draws, copies being grouped through one another so that the count
    does not depend on the order of the file; `ArcSharing`, internal; what shares after the
    parting above is a stroke drawn twice where the reference has it once, or a pair with
    no free reference within 0.05 mm); `ArcMatch.along` is the share of the
    fit that lies within the reference's angles as seen from the reference's centre, 1
    against a whole circle (under a half it is one of the three cases above other than half
    of the fit inside); `ArcMatch.radiusErrorSteps` and `ArcMatch.followsLayout` are of a
    sheet a driver laid out in whole device units (issue 140;
    [the experiment](../experiments/option-1-spike.md), "The scoring on sheets laid out in
    device units"): `compareArcs(_:with:placedBy:within:onCircle:deviceStep:)` takes the
    page's device step in millimetres on the paper (`PDF.Page.deviceStep`, what the
    reader's `PageGrid` finds, 0 for none; the overload without it compares as with 0),
    gives the radius error of a fitted circle on a whole reference circle in steps, and
    asks the sheet's whole turns of curves whether they show a layout
    (`PDF.DeviceLayout`, in `ArcComparison.layout`: five or more turns, four in five
    within 0.06 unit of a whole number of units and a half, and those of three different
    radii; a reference may be 0.05 unit past the end of the range a rule allows; the rule, the reference's
    radius with its fraction dropped, rounded to the nearest unit, or either, is read
    from the turns with one reference circle in reach, where turns of three different radii
    say it, and not from the writer's name).
    On such a sheet a turn of `k - 1/2` units is drawn up to a unit and a half inside
    its reference and may be nearer the next circle in, so of the reference's whole
    circles about one centre (within the on-circle tolerance) those the layout does not
    give for the turn's radius are left out where it gives exactly one (and never one of
    the turn's own radius within 0.06 unit, an accurately drawn circle's). A turn is also on
    the reference `CIRCLE` the layout gives for its radius where the distance between the two
    centres and the difference of the two radii add to no more than 2.5 units
    (`DeviceLayout.farthestUnits`; for a turn round the centre that is its farthest point
    from the circle) and to no more than the bound, which is past the default on-circle
    tolerance of 0.2 mm only on a grid coarser than 0.08 mm, at 300 to the inch (0.212 mm; issue 151: a ring 1.2 units inside its circle
    and 1.3 off its centre was on the next circle in). `followsLayout` says
    that the turn is drawn as the layout draws its reference, which is no error of the
    reader's; `ArcMatch.radiusIsDoubtful` (a radius over twice or under half the
    reference's, the flag `r` of `pdfprobe`) is false for such a turn, as for the
    driver's circle of one unit, half a unit for a reference of 1 to 2. This is the one place where the step changes who is paired with what: six
    rings on the 326 pairs. With the reader of 0.20.0, which reads the driver's circle
    of one unit, 6,127 such circles follow the layout and the radius flag is on 585
    matched fits for 6,695 ([the experiment](../experiments/option-1-spike.md), "The
    three scoring rules on the reader of 0.20.0"); and `ArcComparison.sides` has, for each fit that came from chords
    whether matched or not, the reference's `LINE`s and straight polyline sides with both
    ends on the fit's circle that are about one chord long (`PDF.ReferenceSides`: `count`,
    the `share` of the fit's chords that have one, and `isPolygon` over a half), which is
    how a polygon read as a `CIRCLE` shows though it is matched with the circle inside it.
    `ArcFit.width` is the greatest distance between two points of a fit. The bound (`within:`,
    0.5 mm) is the reach of the search and no measure of a match: a fit no wider than the
    on-circle tolerance is within it of every circle through any of its points, and a fit up
    to twice as wide of every circle through its middle, so for such a fit the
    reach is most of what says which circle it may have, and a wider one matches it with circles
    of several times its radius ([the experiment](../experiments/option-1-spike.md), "The
    reach of the search", issues 111 and 121). It also gives
    the circles centred on a reference `POINT` (Jw_cad prints
    points as small circles): fitted circles with no reference circle or arc whose centre is
    within `onCircle` of the point, which is what a reference is placed apart by, whatever
    the reach (before issue 111 the reach was asked of points too); the fits with no reference circle or arc; the reference's that no
    fit matched (an arc of a chain has a fit where one covers it); and for each fit the fraction of its length within 0.1 mm of any reference
    geometry.
  - `PDF.coveredShare(of:with:placedBy:tolerance:)` (spike tooling) gives a `PDF.CoveredShare`
    for a reference that is already placed: the share of the PDF drawing's length that the
    reference has within the tolerance (0.2 mm) and the share of the reference's that the PDF
    has, each sampled every 0.25 mm, with the numbers of samples. They are the `pdfCovered` and
    `referenceCovered` of `PDF.compare`, which computes them through the same code
    (`CoveredShare.swift`), without the placing. A reference that has much less than the PDF
    leaves fits with no reference that the reader read rightly (issue 149).
  - `ArcComparison.inReach` (spike tooling) has, for each fit, how many circles and arcs of
    the reference are within the reach of the search (centre and radius both within the bound
    of the fit's), and `ArcComparison.unmatchedClasses(of:on:)` the class of each unmatched
    fit (`PDF.UnmatchedFitClass`, `Arcs/ArcUnmatchedClass.swift`): `referenceLacks` where the
    file strokes the fit as one closed subpath of curves (`PDF.Page.strokesAsOneClosedSubpath`:
    a circle from curves alone, one operator, whose stroked path is one subpath of as many
    curves as the fit replaced and nothing else, ended with `h` or at the point it starts at,
    so no distance is asked) and nothing round of the reference is within reach (`inReach` and
    `otherRoundsInReach`, the second counting an `ELLIPSE` whose axes are equal within a
    thousandth and the bulged segments of polylines, `Arcs/ReferenceRoundEntities.swift`),
    `referenceLacksUnclosed` where the same holds of a subpath that does not close in the file
    (`PDF.Page.strokesAsOneSubpath` asks all but the closing: the driver's turn that starts
    half a unit along, which the reader closes by the grid, so the circle is its reading),
    and `undecided` for every other. The class is as the reference is
    placed: a reference placed more than the reach off lacks everything. Neither changes
    which fits are matched.
  - `PDF.compareLineTypes(_:with:placedBy:within:coverage:)` (spike tooling) matches each stroked
    entity of a page's drawing with the reference geometry it lies along (points every 0.25 mm
    along it, each asked which reference entities pass within 0.2 mm) and gives, for each match
    (`PDF.LineTypeMatch`), the two line types and patterns, the reference's resolved through its
    layer where it says `BYLAYER`. An entity is matched where 80 per cent of its points have
    reference geometry of ONE line type by them and every line type that covers it so is of one
    kind, solid or dashed; with both kinds it is counted `ambiguous` (the reference draws one
    over the other), where the covering line type has no record in the reference's table
    `unknownReference`, where reference geometry lies along it but no one line type along enough
    `partial`, and otherwise `unmatched`. Only the reference's `entities` are read, so it is
    given with its block references expanded. `PDF.strokeLengths(of:)` is the length of each
    entity. All of it is measurement tooling, public only because `pdfprobe` is another module.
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
  number its codes. The pairing of a page holds `FontServiceGate` (`FontServiceGate.swift`), a
  process-wide lock: PDFKit's first selection makes CoreGraphics load the page's fonts, and for a
  font it rejects or the file does not embed it asks `fontd` for a substitute over a synchronous
  XPC call. With every thread of a pool in such a call at once in a process `fontd` had not yet
  answered, no reply arrived and the process sat at 0% CPU (issue 23; the Swift concurrency pool
  stopped at ten tasks asking on a 10-core machine and not at nine, the Dispatch global queue at 64
  blocks and not at 60). One asking at a time does not stop, and a single lookup first on a worker
  thread did not prevent it, so the lock is held for every pairing. The page drawing of the shape
  text renderer holds it too, for the same fonts.
- **Shape text** (`ShapeText/`): text drawn as shapes, recovered by OCR. A seam of four steps, each
  its own file, so the rules can be tested without Vision:
  1. **Find** (`ShapeTextPieces.swift`, `ShapeTextRegions.swift`): the small painted subpaths of a
     page (at most 64 page units), grouped into glyphs (the hole of an `O` joins its outline), into
     blobs by nearness, and each blob into lines along the direction (the page's x axis, its y axis
     or the blob's principal axis) that gives the longest lines. A line is a `ShapeTextRegion`: its
     ink box measured along its reading direction, with the baseline where most glyphs stand. A line
     already under a text run of about its size (`TextCoverage.swift`, a grid of points tested
     against the run's own box, so a run across the page covers only what it crosses) is skipped, or
     recognised for comparison. Shapes on a layer that is off are not looked at (they are not
     rendered), and a frame or balloon round a line (a stroked shape that goes all the way round and
     whose box holds two of its glyphs side by side, or an upright rectangle that holds one) is not
     part of it, so it stays in the drawing. A rectangle filled and stroked takes no holes, so that
     the text on a label's box is not joined to it. A frame drawn as separate strokes, or not closed,
     is not recognised as one.
  2. **Render** (`ShapeTextRenderer.swift`): the page rendered by CoreGraphics (`CGPDFPage`) in
     tiles at the scale that makes a line a wanted number of pixels high, and each line cut out
     upright with a margin; a line is read at each of `ShapeTextOptions.readingPixels` (40, 64
     and 96).
  3. **Recognise** (`TextRecogniser.swift`, `TextRecogniser+Vision.swift`): a protocol, with
     `VNRecognizeTextRequest` (accurate, no language correction) behind `#if canImport(Vision)`, one
     request in flight in the process at a time (parallel requests deadlock inside Vision). A line
     is read first the way the page as shown reads, left to right or upward; a reading that fails by
     direction, or of a line up or down the page, is tried the other way round. Which way a line
     runs cannot be told from its shapes, so text that runs against that convention (right to left,
     or downward, as shown) can be read upside down, and where the upside-down reading also passes
     (`86` and `98`) it is accepted wrong. What is read only the other way round is refused where
     every character of it could be a look-alike from that side
     (`ShapeTextValidator.halfTurnLookalikes`): Vision can take `666` the right way up for `999`
     upside down, with full confidence. The same holds on a line within 30 degrees of straight down,
     where a small error in the angle has turned an upward line over. Only letters and digits are
     evidence of which way up: `#`, `±` and `>` read as something from either side.
  4. **Validate** (`ShapeTextValidator.swift`): the recognised line is accepted only if its
     confidence, characters (a letter or digit, no replacement character, nothing outside the
     Unicode blocks a drawing's text is in, no Latin and Cyrillic in one word), box (intersection over union with the shapes' box), direction (within 8 degrees),
     height (0.6 to 1.8 of the shapes'), count (a third, or a sixth for strokes, to 1.3 of the glyph pieces and one more) and length per
     character (0.2 to 1.8 of its height) fit the shapes, and every reading gives the same
     characters.

  The accepted text is placed by the shapes, not by the recogniser's box.

  Its tests draw text as outlines themselves (`OutlineText`, CoreText glyph paths as path
  operators), so nothing depends on the corpus. `InkRecogniser` reads the ink in a crop and says
  what a test tells it, so the geometry round the recogniser is tested on every platform. The
  Vision tests are gated on `VisionAvailability.reads` (Vision asked alone, on text drawn as text)
  and assert agreement rules on those fixtures, never strings from the corpus: Vision's output
  differs by OS version. The first Vision call after a boot can take tens of seconds.
- **Text assembly** (`TextAssembly.swift`): joins runs that continue one another along a baseline,
  since some writers show one character per operation.
- **Arc recovery** (`Arcs/`): `CircleFit` (a least-squares circle, Kasa then Gauss-Newton on the
  geometric distance, so the radius is not biased), `ArcRecovery` (from the left of each subpath,
  the longest run of segments one circle fits, grown while it stays feasible), `DrawnElements`
  (a subpath's elements without the points it repeats, and where each is among all of them: the
  searches for runs read the elements through it), `ArcJoining` (arcs
  that meet on one circle in strokes of one `StrokeStyle`, fitted again over all their points),
  `StrokeStyle` (what two strokes must share to be joined: layer, colour and dash pattern, not
  width), `DashClasses` (the dash patterns of a page, numbered, a rounding apart being one), `CoordinateGrid` (the step of the
  grid a subpath's coordinates lie on, the greatest common divisor of their differences in
  thousandths of a point), `PageGrid` (the step of the grid the pen positions of a whole page
  lie on, which a driver that lays out in device units leaves, also where three decimals
  split its offset along one axis in two) and `Page+GridGapCircle` (an
  arc that ends half such a step from its start is a circle), `Page+GridStartCircle` (four
  curves whose start was rounded to that grid are a circle in a box of whole steps, read
  from where they end), `Page+BridgedCircle` (an arc whose strokes close in the file with a
  piece of curve one such step long between its ends is a circle), `ArcEndChords` (the chord a driver leaves at the end of a flattened
  arc, taken into it), `Page+ArcPlan` (what the page's
  paths hold, across subpaths and strokes, before anything is put in the drawing) and
  `ArcComparison`, `ArcOnCircle`, `ArcAlong`, `ArcSpan`, `ArcChains`, `ArcSharing`, `ArcParting`, `ArcDeviceLayout`, `Page+DeviceStep`, `ReferenceSides`, `ArcFit+Width`, `ArcMisses` and `PieceEnds` (the spike tooling above: which reference arcs went
  unrecovered, and what the page draws along them and at their ends). `Page+Drawing.swift` puts the plan in the
  drawing. An arc of Bezier curves only is taken from `minimumCurveSweepDeg` (25 degrees), where
  one of chords, or of chords and curves, needs `minimumSweepDeg` (45); the first is never larger
  than the second.
- **Line types** (`LineTypes/`): `PDF+LineTypeName` (the name and the period of a pattern),
  `LineTypeTable` (the names a page's strokes take while `Page+Drawing.swift` builds the drawing,
  and the records of those in use), and the spike tooling `PDF+CompareLineTypes`,
  `LineTypeComparison` and `LineTypeMatch`.
- **Dashes** (`Dashes/`): `DashRecovery` (the option and its bounds), `DashStroke` (a straight
  solid stroke of the drawing and the style a run shares), `DashRun` (the strokes that follow
  one another along one line with one gap), `ArcDashStroke` (a solid line or open polyline, by
  its vertices), `ArcDashRun` (the strokes that follow one another round one circle with one
  gap, and the search for them), `CircleMoments` (the sums that give a circle through points as
  they arrive), `DashPattern` (the test of the lengths, and the
  period and its rounding), `DashedLineRecovery` (the pass `Page+Drawing.swift` runs over the
  finished entities: runs of both kinds, patterns, the free ends, which of a line and an arc
  keeps a stroke, then marking or merging), `EllipseDashRun` (the strokes that follow one
  another round one ellipse, and the search for them), `ArcDashRun+Ellipse` (whether a run on
  one circle is better an ellipse), `DashedLine`, `DashedArc`, `DashedEllipse` and
  `DashedStrokes` (the reports)
  and the spike tooling `DashedArcComparison` (`PDF.compareDashedArcs`),
  `DashedEllipseComparison` (`PDF.compareDashedEllipses`) and `DashedEllipseMatch`.
- **Curves** (`Curves/`, the curve spike): `BSpline2D` (a clamped cubic B-spline: points,
  derivatives, curvature, arc length), `BSplineFit` (a least-squares spline through ordered
  points by sampling, knots added where it is farthest off; the study uses it), `CircleTest`
  (the best circle through points, the cubic and quartic terms of what is left as chi square and as
  a change of curvature, and the radius's sigma; over a whole turn, `CircleTest.SteppedCut`:
  whether the vertices are a circle stepped round by one angle and rounded to the grid),
  `MinimaxFit` (the linear fit that makes the largest error least, by the simplex method on
  its dual), `RadiusUncertainty` (the covariance of the
  circle fit), `DistinctPoints` (a vertex that repeats the one before is taken out, before a fit
  or a test reads the chain), `BezierChain` (a chain of Bezier curves as one exact B-spline),
  `Ellipse` and `EllipseFit` (the ellipse, and its direct fit), `EllipseTest`, `CoordinateNoise`,
  `CurveJoints`, `JointPrecision` (the rounding a page's joints show), `CurveContinuation`
  (whether another curve carries a run on off its circle, and whether the run's own curvature
  changes), `SubpathEnds` (the curves subpaths start and end with, by place), `CurveRuns` and
  `CurveClassifier` (the stretches to type, the corner rule and the classification),
  `ClosedChordTurn` (what a closed stroke with the vertices of a cut circle is, a circle or a
  polygon, and the length of chord that tells them),
  `ChordStandOff` (how far a spline stands off the chords it replaces, over its whole length), `Page+CurvePlan` (the plan `fittedDrawing` follows), `CurveChain` and
  `EllipseReport` (what it reports), `CurveStudy` and `EllipseStudy` (circle against ellipse, and
  ellipse against shapes that are none, drawn as curves or as chords, on a writer's grid). `ArcMisses`
  reads each missed run of chords through `CircleTest` (`MissedArc.run`). The tools: `pdfprobe
  curve-study`, `pdfprobe curve-census`, and the run columns of `arc-misses`;
  `Scripts/curve-summary.py` makes the tables.
- **Dimension rebuild** (`Dimensions/`): `PageDimensions.swift` runs SwiftDXF's
  `rebuildingDimensions(_:)` on a working drawing, once for the whole sheet (the scale and the
  dimensions) and once with each view on a layer of its own (to say where a view disagrees).
  Every entity is moved onto the sheet's or the view's layer first, since a PDF's layers say
  nothing about scale and SwiftDXF looks for a dimension's pieces on the layer of its text. A scale
  outside `scaleRange` is not used. `Arrowheads.swift` adds the tip of each arrowhead, a filled
  triangle that is a path's only subpaths and is narrow like an arrow, as a point (SwiftDXF's mark
  at the end of a dimension line), and only where no piece meets the line near the
  tip: an arrowhead beside an extension line says nothing new, and extra marks gave the rebuild
  more spans to explain a value by chance. `Views.swift` splits the drawing into views by 8-connected
  cells of twice the median text height, so views are told apart by a gap of one to two cells.
  `DimensionRecovery.swift` holds the public result and option types.

  It is the one inference built on `drawing()`, and it is opt-in. The rebuild itself is SwiftDXF's
  (`DXF.Drawing.rebuildingDimensions`, shared with Jw_cad exports, so a rebuilt dimension is marked
  by `Dimension.rebuilt` and not by a convention of this package). Do not widen what is applied
  without the corpus numbers (`pdfprobe dimension-pairs`): on the TECS sheets a scale taken from a
  view's own few values was wrong more often than right, and so was every scale above 1:300.
  `SegmentIndex` (comparison support) is also used here, to ask whether a piece passes near an
  arrowhead. In the tests `DimensionSheet` (`DimensionFixtures.swift`) draws dimensions on a
  hand-built PDF in millimetres on the paper, appending a statement at a time since one long literal
  can fail to type-check on the CI's older Swift.
- **Comparison support** (`Comparison+Sampling.swift`, `Similarity.swift`, `SegmentIndex.swift`):
  drawings as straight segments sampled at a fixed step, the similarity fit (least squares, and
  robust with a fixed-seed sampler so results repeat), and a grid index for nearest-segment queries.
  Spike tooling, not part of the reader: `pdfprobe` and the corpus tests are its callers.
- **Typed comparison** (`Sources/TypedScoring/`, a target that depends on SwiftDXF only and is not a
  product): scores a recovered `DXF.Drawing` against a typed DXF by coverage of length.
  `TruthDrawing` (which of the DXF is view geometry, from the pair's `PairManifest`, and which
  splines lie on a circle or, by `EllipseThrough`, an ellipse), `RecoveredCurve` (the recovered
  curves moved by the stated `SheetTransform`), `PairScorer` (recall by truth kind, precision by
  recovered kind, conic parameters, splines, corners), `ProducerTolerance` and
  `DeviationHistogram`. A score keeps its lengths by outcome in dictionaries, whose order differs
  from one run of the program to the next, so every total of them is added from the least to
  the greatest (`sumInOrder`, in `OrderedSum`) and is the same number each time (issue 92):
  `PairScore`'s `truthLength`, `share`, `scoredLength`, `falseLength` and `wrongLength` (the
  "on another kind" column of the report), and the two lengths `PairScorer` asks of one
  recovered curve (`Lie.onGeometry`, `Lie.onSplines`). Its
  caller is `pdfprobe typed`; `TypedScoringTests` and `OrderedSumTests` hold the hand-built
  cases ([the experiment](../experiments/typed-pairs.md)).
- **`pdfprobe`** (executable): `pdfprobe [--detail] <file-or-folder>...` reports what each PDF is
  made of; `pdfprobe arcs [--detail] <file-or-folder>...` counts the circles and arcs recovered
  per producer (`--tolerance`, `--line-tolerance`, `--relative`, `--min-sweep`,
  `--min-curve-sweep`, `--max-step`, `--min-lines`, `--max-ratio`, `--min-radius`,
  `--max-radius`, `--grid-line-tolerance`, `--grid-min-step`, `--grid-max-step`, `--grid-radius`,
  `--grid-chord`, `--grid-max-chord` and `--grid-end-chords 0|1` set the options; `--detail` prints each fit with its grid
  step);
  `pdfprobe typed [--tsv <dir>] <folder>` scores `fittedDrawing` against synthetic pairs by kind
  (the times of the run go to standard error, so that the report is the same bytes each time);
  `pdfprobe arc-pairs [--detail] [--bound <mm>] [--on-circle <mm>] [--table <file>] <folder>`
  compares them with the circles and arcs of each PDF's DXF or JWW by coordinates (`--bound`
  and `--on-circle` are the `within:` and `onCircle:` of `PDF.compareArcs`, 0.5 and 0.2 mm;
  the summary counts the matched fits that are doubtful, by sharing a stretch of their
  reference, by lying under half along it, by a radius over twice or under half the
  reference's and by a polygon of the reference on a fit from chords, and gives the radius
  ratio by the width of the fit; `--table` has a row for each fit, whose columns after
  `grid` are `radiusRatio`, `sharing`, `sides`, `sideShare`, `width`, `reference`,
  `centreX`, `centreY`, `along` and `doubt` (the letters `s`, `a`, `r` and `p` of those
  flags), added at the end so that the columns before them are where they were, and after
  those `step`, `layoutRule`, `radiusSteps` and `layout` for a page with a device step
  (issue 140; the flag `r` is not raised for a whole turn that follows its sheet's layout
  in device units, and the summary counts those turns; and after those `pdfCovered`,
  `referenceCovered`, `inReach` and `unmatchedClass` (issue 149): the line of a sheet ends
  with the share of the PDF's length its reference has and the share of the reference's the
  PDF has, the summary counts the unmatched fits by class and gives the unmatched fits and
  the reference circles and arcs with no fit on the sheets whose reference has under 90 % of
  the PDF and on the others, beside the totals, and `--detail` ends the line of an unmatched
  fit that the reference lacks with those words);
  `ArcMatchQuality.swift`, `ArcSheetCoverage.swift`)
  (`PDFPROBE_PLACEMENTS=<file>` keeps the placements between runs: each is the one a fresh run
  makes, to the bit, until `drawing()`, `PDF.compare` or a file of the pair changes, which the
  file's key does not see, so it is deleted then; a run with `--exclude-layer` places the
  reference by what is left and is another measurement, issue 113); `pdfprobe arc-misses
  [--bound <mm>] [--on-circle <mm>] [--misses <file>] [--fits <file>] <folder>` writes a row for each reference arc
  no fit matched, and for each fit, with what the page has along and at the ends of it (it takes
  the options of `arcs`, uses the placements `arc-pairs` kept and makes the missing ones, and
  `--look <pdf> --refs <n,...>` prints the geometry round chosen arcs instead; a fit row has the
  `grid` step of its subpath). A miss row has a
  `shadowed` column: how many fits lie on that reference arc (centre and radius within the bound,
  every point within `--on-circle` of its circle, along it as the pairing asks) but were paired
  with another reference arc, as happens where a reference is
  drawn twice or arcs are concentric; `Scripts/arc-misses-summary.py misses` gives the table
  without them. The run columns measure the longest run of chords on the arc's circle, and of
  runs of one length the first in the page's drawing, so two runs of the command write the
  same rows (issue 73);
    `pdfprobe curve-study [<file>]` writes the synthetic study of how far a circle is told from an
  ellipse (a row for each shape, sweep and grid); `pdfprobe ellipse-study [<file>]` the one of how
  often an ellipse, a circle and a squarer shape are taken for an ellipse; `pdfprobe
  curve-census <folder>` counts the circles, arcs, ellipses and splines the references hold, by
  producer; `pdfprobe ellipse-census <folder>` lists the references' ellipses with whether
  `fittedDrawing` found each, and every ellipse it found with what the reference has there;
  `pdfprobe smooth-census <folder>` lists each smoothed chord run with what the reference has along
  it and whether a corner; `arcs` and `arc-pairs` also take `--noise <mm|producer>`, `--corner`,
  `--continuation never|changing|always`, `--continuation-curvature`,
  `--no-spline-chains`, `--no-chain-circles`, `--no-closed-curve-circles`, `--no-ellipses` and
  `--no-smooth-chords` (`arc-pairs
  --table` then has the `radiusSigma`, `decided` and `grid` of each fit);
  `pdfprobe line-types <file-or-folder>...` counts each PDF's stroked entities and length by line
  type, over every page's `drawing()`, with the runs of short solid lines that look like dashes
  drawn one by one (`DashRuns`: four or more `LINE`s in a row along one straight line, evenly
  spaced), by producer; `pdfprobe line-type-pairs [--detail] [--examples <n>] [--bound <mm>]
  <folder>` compares the line type of each entity of `fittedDrawing()` with that of the reference
  entity it lies along (`PDF.compareLineTypes`), for the pairs `pairs` reads in the folder and
  for the synthetic pairs under it, by producer, with examples of each kind of match under
  `--detail` (it takes `--exclude-layer`, and `PDFPROBE_PLACEMENTS`); `arcs`, `arc-pairs`,
  `typed` and `line-type-pairs` take `--dashes off|marked|merged` (`PDF.ArcFitting.dashedLines`),
  and `line-type-pairs` then counts the dashed lines recovered, their strokes and their names,
  and the dashed circles and arcs and their strokes,
  and under `--detail` prints each recovered line, circle or arc that has an entity on solid
  reference geometry (`recovered on solid`, `recovered circle on solid`, `recovered arc on
  solid`), which is every case the recovery may have taken wrongly; with `--dashes`,
  `arc-pairs` also compares the circles and arcs recovered from dashes with the reference's
  (`DashedArcPairs.swift`: how many match one by the rule of the fits, centre and radius
  within the bound and every point on the reference's circle, how many of those in shape
  and ends, and the reference circles and arcs that neither a fit nor one of these matches),
  with a row for each under `--dashed-table <file>`, and the ellipses recovered from dashes
  with the chords the reference has round each (`DashedEllipsePairs.swift`: how many are
  confirmed, and under `--detail` a line for each); `--no-dashed-arcs`, `--no-zero-length`,
  `--no-dashed-ellipses`, `--min-arc-dashes <n>`, `--min-ellipse-dashes <n>` and
  `--arc-radius-error <fraction>` set `DashRecovery.arcs`, `zeroLengthStrokes`, `ellipses`,
  `minimumArcDashes`, `minimumEllipseDashes` and `maximumArcRadiusError`;
  `pdfprobe digest` prints a
  hash of each page's `drawing()`, to show that a change left it alone;
  `pdfprobe compare <pdf> <dxf-or-zip>` and `pdfprobe pairs <folder>` compare PDFs with
  the DXFs of the same drawings, or with their JWWs where the DXF is missing (read through
  SwiftJWW at full size, without Jw_cad's auxiliary lines and colours, number 9);
  `--exclude-layer <name>` leaves a DXF layer out, and `pairs` ends with the figures the experiment
  page reports; `pdfprobe debug-text <pdf> <text>` shows where
  this reader and PDFKit each put a text; `pdfprobe ocr [--compare] [--detail] [--pages N]
  <file-or-folder>...` recovers text drawn as shapes and reports each page's clusters found,
  accepted and rejected (with why), and with `--compare` checks the accepted text against the text
  the page already has there, by string and by position. `pdfprobe raster [--page N] [--dpi D] <pdf> <png>` writes a page's
  pixels as a PNG (the page's largest image at its own density, or the whole page at `--dpi`) and
  prints the transform from a pixel position to the sheet. `pdfprobe dimensions [--detail] [--numbers
  thousands|decimal|plain] [--scale N] [--scale-range LOW HIGH] [--tolerance MM] [--no-views]
  [--view-gap MM] [--no-arrowheads] <file-or-folder>...` reports the dimensions, the scale and the evidence of each
  PDF's first page; `pdfprobe dimension-pairs <folder>` rebuilds the dimensions of each PDF and of
  the DXF (or JWW) beside it and compares them by text and by the place of both ends, and the scale
  with the one the geometry fit found
  ([the experiment](../experiments/dimensions-and-scale.md)).

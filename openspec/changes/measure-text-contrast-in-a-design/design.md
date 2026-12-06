## Context

`collectFacts` runs in the page and must stay self-contained
(`structure.mjs:6` to `:12`); pixels are read in node by pure functions
(`alignedDiff`, `cropRows`). Contrast needs both: the colours come from the
page, the composited background behind imagery from the screenshot.

## Decisions

### D1 Page side: walk up for a flat background

For a text fact, composite `st.bg` of the box and its ancestors (alpha over
the next) until an opaque colour or the root. If any element on the way has
`bgi` (image or gradient), or a canvas, video or image box overlaps the
text box, the fact is marked `bgx` (sample) and carries no flat colour.

### D2 Node side: sample the screenshot

A pure `effectiveBackground(shot, box)` takes the median RGB of the box's
pixels after dropping the pixels nearest the text colour; with fewer than a
set number left it returns null (unmeasured). Median over mean: a gradient
across the box measures its middle, a photo its dominant tone.

### D3 Ratio and floor

WCAG 2.x: `(L1 + 0.05) / (L2 + 0.05)` with relative luminance. Floor 4.5;
3 when the computed font size is at least 24 px, or 19 px with weight at
least 700.

### D4 Finding, not refusal

A finding is data for the product's layout check and the build. The
recorder never fails a capture over it.

### D5 Fixtures

Three fixture pages as images and facts: plain text, text over an image,
text over a canvas, each with a known ratio the test computes from stated
colours, not from the function under test.

## Enforcement

`structure.test.mjs`, run by `node --test`; the recorder's boot test for
the output.

## Risks / Trade-offs

A median over a photograph can misjudge text on a busy region; the finding is context, never a refusal.

## Forward review

### Related changes

`mix gatehouse.openspec.related` hits: none for contrast. Axonn `design/FR-422` is the layout check that adopts the findings.

### Options

Two-way door: a finding is a new record beside the facts; removing it removes nothing the capture depends on.

### Load and time budget

One pass over the pixels of each text box under imagery per width. Baseline not yet measured; the fixtures time it.

### Complexity

O(text boxes x box pixels) in node, per width; boxes are capped by `MAX_ELEMENTS` (1500).

### Resource bounds

Memory is the screenshot already held for the diff; no new process or file.

### Recursion and re-entry

None: pure functions over facts and one image.

### Failure and degraded mode

An unreadable box is unmeasured and counted; the capture never fails on a finding.

### Security and tenancy

`n/a:` pages are the product's own designs; no tenant data crosses.

### Public interface

New fields in the structure output: findings and the unmeasured count; existing fields unchanged.

### Observability

The unmeasured count per capture and findings per design in the recorder's output.

### Second and third step

Non-text contrast and APCA can reuse the sampled background; at 10x boxes the cap bounds the work.

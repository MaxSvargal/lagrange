## Why

Owner, 2026-12-06 (translated): "Yes, I accept all the proposals and specs,
implement them." And 2026-12-07: "Yes, take them all. Some already have
specs; update them and take them into work." This answers the
orchestrator's proposals; the lane that was to write this one on 2026-12-06
(`lg-contrast-1206`) never ran.

Axonn production, read 2026-12-06: the layout check records only `overlap`
and `overflow` faults (`design_variants.layout_findings`, Axonn
`design/FR-422`). Contrast is never measured. Nine of the ten
canvas-bearing designs completed since 2026-11-30 carry overlap or overflow
faults, so a design whose text cannot be read is accepted as long as
nothing overlaps.

The structure facts the recorder already takes hold the text colour and the
element's own background, not the colour a visitor sees behind the text:

- `packages/lagrange_browser/priv/template-recorder/structure.mjs:289` takes
  `st.c` (text colour) for a text box; `:247`, `:293` and `:294` take `st.bg`
  and `st.bgi` (`"image"` or `"gradient"`) of the element alone.
- Text over an image, a gradient or a canvas has `bgi` or a canvas
  sibling and no readable background colour at all.

## What Changes

- **The structure facts give each visible text box its effective
  background (`testing/FR-2046`).** For each text fact at each measured
  width, the script reports the text colour and the colour composited
  under the box. A plain ancestor background is composited in the page
  (`collectFacts`). When an image, a gradient or a canvas lies behind the
  box, the colour is sampled from the screenshot taken at that width, the
  median of the pixels in the box outside the glyph rows (new pure function
  in `structure.mjs`, run in node).
- **A text box under WCAG AA yields a `contrast` finding
  (`testing/FR-2047`).** The ratio is WCAG 2.x relative luminance with the
  box's colour and background; the floor is 4.5:1, and 3:1 for text of at
  least 24 px, or 19 px bold. The finding has the shape of an `overlap`
  finding: the element, its box, the width, and the ratio with the floor.
  A box whose background could not be sampled yields no finding and is
  counted as unmeasured.
- **The finding set is part of the recorder's output
  (`testing/FR-2048`)**: the shoot step writes the `contrast` findings with
  the other structure facts, so the product's layout check merges them.

## Non-Goals

- The layout check's own table (`design_variants.layout_findings`) and its
  fault text: Axonn adopts this after a pin bump, a follow-up Axonn task,
  not this change (task 3.1).
- APCA, non-text contrast and focus rings.
- Fixing a design's colours. The finding says where.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-2046`, `testing/FR-2047`, `testing/FR-2048`.

## Open changes matched

None matched. Searched `openspec/changes` and `openspec/specs` for
`contrast`: only unrelated hits (design bytes, a served page's text), and for
`structure.mjs`: only archived dangling-citation lists.

## Impact

- `packages/lagrange_browser/priv/template-recorder/structure.mjs` (and
  `structure.test.mjs`), `shoot.mjs`.
- `packages/lagrange_browser/api.snapshot` unchanged: the recorder is a
  `priv` script, not a module.

## Consumers

- `packages/lagrange_browser/priv/template-recorder/shoot.mjs`, the template
  recorder's shoot step: it writes the findings with its structure output.
  Cost: one pixel read per text box under imagery, per measured width.
  Escape hatch: an unreadable background is unmeasured, never a failure.
- Axonn's layout check: gains a source of `contrast` findings at its next
  pin bump.
  Cost: designs that fail AA now report a fault; the build step sees more
  findings.
  Escape hatch: a finding is context for the build, not a refusal (the
  product rule); the layout check's existing fault handling applies.

## Metric

`designs_with_unmeasured_contrast`: designs whose structure facts carry no
contrast measure. All of them on 2026-12-06; target 0 for designs with a
visible text box.

## Evidence

Dated 2026-12-06 (Axonn production, the orchestrator) and 2026-12-07
(Lagrange `server/main` 92362cdaa6).

| What | Where |
|---|---|
| Layout check records `overlap` and `overflow` only | Axonn `design_variants.layout_findings`, `design/FR-422` |
| Nine of ten canvas-bearing designs since 2026-11-30 carry one | production read, 2026-12-06 |
| Text colour and own background only | `structure.mjs:247`, `:289`, `:293`, `:294` |
| Facts run in the page; pixels in node | `structure.mjs:1` to `:25` header, `alignedDiff` |
| Pure node tests with a stub DOM | `structure.test.mjs:1` to `:40` |

## Open Questions

1. The exact fields of an `overlap` finding are Axonn's (`design/FR-422`);
   the draft assumes element index, box, width and a text reason. The
   Axonn task list confirms them at adoption.

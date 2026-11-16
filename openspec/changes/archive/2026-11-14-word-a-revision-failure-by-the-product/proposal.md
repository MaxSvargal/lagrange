## Why

Axonn's VetinOS BUG-090 (board `axonn/yura`): a revision that failed at its
time ceiling told the person, in a Russian session, the Russian for "The revision failed.
This design did not change." followed by "the lane was still working at its 30-minute ceiling
and was ended". The transcript presenter appends a failed revision's stored
`reason["detail"]`, which is internal English prose, and nothing tells the
person how to try again. BUG-079 has the same shape for a revision whose
producer was lost. Axonn's change `settle-revisions-that-stall` words both.

## What Changes

- `web-shell/FR-441` (new): a failed revision's sentence takes the product's
  words for its failure subtype (`Panes.label/2` with
  `{:revision_failure, subtype}`) before the stored detail.

## Non-Goals

- No kit wording for any subtype: the product owns the words and the locale.
- No change to how the stored detail reads when the product words nothing.

## Impact

- `packages/lagrange_web_kit/lib/lagrange_web/shell/transcript/presenter.ex`.
- Capability: `web-shell`.

## Consumers

- Products with revision transcripts (Axonn): a pane `label/1` may answer
  `{:revision_failure, subtype}`. Cost: none for a pane that does not.
  Escape hatch: answer `nil` to keep the stored detail.

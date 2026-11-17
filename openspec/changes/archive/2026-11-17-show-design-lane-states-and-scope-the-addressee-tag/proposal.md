## Why

Two Axonn bugs on the VetinOS board `axonn/slava-ux-mvp` come from shell code in the kit.

- BUG-049: when a design finished, the last row in its lane still read "Thinking" (in Russian). The presenter drew no row for a completed `variant_ended`, and a harness event had no designer as its speaker, so it did not fold with that designer's thinking row. The owner wants compact states, for example a final "Design ready".
- BUG-055: the composer drew an addressee tag in every phase. The owner wants it only in the design phase, worded "To: Design 1".

The Axonn side is the change `keep-design-content-and-status-visible`.

## What Changes

- The transcript draws a `variant_ended` harness notice for every outcome. A complete or stopped ending asks the product's panes for its words, with generic kit words as the fallback.
- A harness event's speaker carries the designer named in its payload. A design's lifecycle notices then fold into that designer's progress row, which shows the latest one.
- The composer draws the addressee tag only when the product gives it a label. The tag reads "To: …" in English and its translation in Russian. With no label the form still posts the addressee.

## Capabilities

### Modified Capabilities

- `web-shell`: adds `web-shell/FR-442` (design-lane endings in the transcript) and `web-shell/FR-443` (the addressee tag is drawn only with a label).

## Impact

- `packages/lagrange_web_kit/lib/lagrange_web/shell/transcript/presenter.ex`, `shell/wording.ex`, `shell/composer.ex`, and the kit's gettext catalogues.
- A product whose chip returns a label for every addressee keeps its tag. A product returning a nil label loses the tag but keeps the address.

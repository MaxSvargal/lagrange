## Why

The guide panel draws "Don't show again" beside the action buttons and cannot say what it hides, so on a narrow panel it overlaps "Reject" and a person cannot tell how to bring a window back. Axonn VetinOS bugs BUG-043 and BUG-061 (board `axonn/slava-ux-mvp`), owner comments of 2026-11-10: put the buttons in one row, move the tick below them, explain it, and drop it from a panel that must always show.

## What Changes

- The guide panel's footer stacks the action row above the "Don't show again" row, with more space between title, body and footer.
- A panel can omit the tick (`mutable`) and can add a note under it (`mute_note` slot) saying what it hides and where it is switched back on.

## Capabilities

### Modified Capabilities

- `web-shell`: `web-shell/FR-440`.

## Impact

- `LagrangeWeb.Shell.UI.GuidePanel`, `LagrangeWeb.Shell.Guide.panel/1`. Existing callers keep today's tick and gain the new layout.

## Non-Goals

- The words of the note and the settings link: the product's.

## Consumers

- `packages/lagrange_web_kit/lib/lagrange_web/shell/ui/guide_panel.ex`: Axonn, whose guide panels gain the new layout and may pass a `mute_note`.
- Reelsberry's guide panels gain the same layout and keep today's tick.
- Cost: none for a caller that names neither `mutable` nor `mute_note`; the actions stack above the mute row.
- Escape hatch: a panel sets `mutable` false to omit the tick.

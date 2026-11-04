## Context

`LagrangeWeb.Shell.UI.GuidePanel`'s colocated hook writes the region's `getBoundingClientRect()` into `--guide-region-*` in `place()`, and the product's CSS positions the panel from them. `place()` ran on a `ResizeObserver` of the region, on window `resize` and on `updated()`. A `translate` on an ancestor moves the region without resizing it, so none fires.

## Decisions

### D1. Follow while an animation can move the region

`transitionrun` and `animationstart` bubble to the document. When the event's target contains the region, the hook starts one `requestAnimationFrame` loop that calls `place()` and continues while `document.getAnimations()` holds an animation whose effect targets the region or an ancestor. The frame where none is left calls `place()` once more after the motion has ended, so the resting rect is the last one written. A second event while the loop runs starts nothing. `destroyed()` removes both listeners and cancels the frame.

Rejected: `transitionend` and `animationend` alone. The panel would hold the old rect for the whole slide and then jump. Rejected: a loop for as long as the panel is open, which reads layout every frame when nothing moves.

### D2. The sheet from layout widths

`region.offsetWidth <= el.offsetWidth`. Both are rounded layout widths, which a transform does not change, so a frame mid-slide decides as a frame at rest does. The old comparison set a fractional transformed width against a rounded one.

### D3. No test

Whether the panel rests inside its region after a slide is a question of rects and frames. Lagrange tests behavior only, so the fix ships without a test, and Axonn checks it on the phone tier at its pin (task 2.1).

## Reuse

- `ResizeObserver`, window `resize` and `updated()` keep placing the panel as before; the motion loop only adds frames between them.

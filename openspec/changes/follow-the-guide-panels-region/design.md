## Context

`LagrangeWeb.Shell.UI.GuidePanel`'s colocated hook writes the region's `getBoundingClientRect()` into `--guide-region-*` in `place()`, and the product's CSS positions the panel from them. `place()` ran on a `ResizeObserver` of the region, on window `resize` and on `updated()`. A `translate` on an ancestor moves the region without resizing it, so none fires.

## Decisions

### D1. Follow while an animation can move the region

`transitionrun` and `animationstart` bubble to the document. When the event's target contains the region, the hook starts one `requestAnimationFrame` loop that calls `place()` and continues while `document.getAnimations()` holds an animation whose effect targets the region or an ancestor. The frame where none is left calls `place()` once more after the motion has ended, so the resting rect is the last one written. A second event while the loop runs starts nothing. `destroyed()` removes both listeners and cancels the frame.

Rejected: `transitionend` and `animationend` alone. The panel would hold the old rect for the whole slide and then jump. Rejected: a loop for as long as the panel is open, which reads layout every frame when nothing moves.

### D2. The sheet from layout widths

`region.offsetWidth <= el.offsetWidth`. Both are rounded layout widths, which a transform does not change, so a frame mid-slide decides as a frame at rest does. The old comparison set a fractional transformed width against a rounded one.

### D3. The test opens the compiled hook in Chromium

The kit has no browser suite; a product's runs `phoenix_test_playwright`. The test reads the hook the LiveView compiler wrote under `_build/<env>/phoenix-colocated`, imports it into a page in headless Chromium and mounts it on a panel over a region whose column slides. `test/support/evaluate_in_chromium.mjs` drives the page over the DevTools protocol with Node's own `WebSocket`, so the kit takes no npm dependency. The binary is the newest `chromium_headless_shell` in Playwright's machine-wide registry. The suite turns `:playwright` on when one is there (`LagrangeWebKit.Chromium.path/1` as the tier's probe) and skips it otherwise.

### D4. Enforcement

| Rule | Mechanism |
|---|---|
| The panel rests inside its region after an ancestor slides | `web-shell/FR-412/S1`, the rect assertion |
| The sheet holds through the slide | `web-shell/FR-412/S1`, the per-frame `data-sheet` samples |

## Reuse

- `phoenix_test_playwright` (in `lagrange_test_kit_web`): needs the Playwright npm driver, which no Lagrange package installs. Not used.
- Axonn's `BrowserCase.await_motion/2`: the same wait on `getAnimations()`'s `finished`, written in the page here because the test has no session.
- `LagrangeWebKit.PasskeyJSTest`: the pattern of an ExUnit test running a Node script.
- `LagrangeTestKit.start_platform/1`'s `probes:`: the tier switch.

## Why

On a phone, Axonn's studio slides the workspace column that holds the canvas with a `translate` transition of about 280 ms. The `.GuidePanel` hook copies the region's rect only on a resize of the region, a window resize and a LiveView patch, and a translate is none of those. The panel keeps the rect from before the slide, or from a patch that arrived mid-slide, until an unrelated patch arrives. Sampled in Axonn: after the slide the canvas sat at left 656 and the panel at 558, and after a tap to the canvas layer the panel stayed about 133 px off and ran past the screen edge.

The same function decides the sheet by comparing the region's fractional transformed width with the panel's rounded `offsetWidth`, so a mid-slide placement could drop `data-sheet` and float the panel for a frame.

## What Changes

- The hook listens for `transitionrun` and `animationstart` on the document. When the event's target contains the region, it places the panel on each animation frame while an animation targets the region or one of its ancestors, and once more when none does.
- The sheet is decided from `region.offsetWidth` against the panel's `offsetWidth`, both layout widths.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-shell`: where a guide panel lies while its region moves.

## Impact

- `lagrange_web_kit`: `LagrangeWeb.Shell.UI.GuidePanel`'s hook; a browser test under the `:playwright` tier that opens the kit's compiled hook in headless Chromium.
- Axonn: the panel follows the canvas on the phone tier at its next pin. No code change.
- Reelsberry: no code change.

## Non-Goals

- Following a region that moves for any other reason without resizing: a scroll of an ancestor, or a sibling's layout change that shifts it.
- Moving the guide panel's placement CSS into the kit. It stays with the product.
- A browser harness for the whole kit. The test drives one page over the DevTools protocol.

## Consumers

- Axonn.
  Cost: none; it takes the pin.
  Escape hatch: not needed.

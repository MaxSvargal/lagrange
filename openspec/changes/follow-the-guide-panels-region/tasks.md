## 1. The hook

- [x] 1.1 Follow the region while an animation targets it or an ancestor, and decide the sheet from layout widths, in `packages/lagrange_web_kit/lib/lagrange_web/shell/ui/guide_panel.ex`. Verify: `mix test test/lagrange_web/shell/ui/guide_panel_test.exs` in `packages/lagrange_web_kit` passes. The placement itself has no test.

## 2. Axonn

- [ ] 2.1 Take the pin in Axonn; verify on the phone tier below 48rem that after the workspace column slides and its motion ends, the guide panel lies inside the canvas.

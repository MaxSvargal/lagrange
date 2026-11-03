## 1. The hook

- [x] 1.1 Follow the region while an animation targets it or an ancestor, and decide the sheet from layout widths; verify `web-shell/FR-412/S1`; oracle: the region's rect read in headless Chromium after the slide's animations finish.
      Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/shell/ui/guide_panel.ex -- the `transitionrun` and `animationstart` listeners removed, so only a resize or a patch places the panel
      Caught-by: packages/lagrange_web_kit/test/lagrange_web/shell/ui/guide_panel_motion_test.exs:73 -- "the panel follows its region when an ancestor slides without resizing"
      Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/shell/ui/guide_panel.ex -- the sheet decided by `box.width <= el.offsetWidth` again
      Caught-by: packages/lagrange_web_kit/test/lagrange_web/shell/ui/guide_panel_motion_test.exs:77 -- "the panel follows its region when an ancestor slides without resizing"

## 2. Axonn

- [ ] 2.1 Take the pin in Axonn; verify on the phone tier below 48rem that after the workspace column slides and its motion ends, the guide panel lies inside the canvas.

## 1. A per-call admission wait

- [x] 1.1 `Lagrange.Hosting.Beam.Placements.admit/3` takes `wait_ms:` over `:admission_wait_ms`. Verify: `sandbox/FR-310/S1` in `packages/lagrange_hosting/test/lagrange/hosting/beam/placement_sweep_test.exs` passes: with a 15-minute configured wait, `wait_ms: 0` refuses in under 5 s and `wait_ms: 600` refuses after at least 600 ms.
- [x] 1.2 `LagrangeBrowser.BrowserSandbox.open/2` passes `:admission_wait_ms` to the admission module as `wait_ms:`; `LagrangeBrowser.Render.Browser` passes it on, capped at its remaining budget. Verify: `sandbox/FR-310/S2` in `packages/lagrange_browser/test/browser_sandbox_test.exs` passes, and Axonn's `apps/axonn/test/axonn/design/port/browser_room_test.exs` passes through the real engine against this tree.

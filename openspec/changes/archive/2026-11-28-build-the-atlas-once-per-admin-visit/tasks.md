## 1. One build per visit

- [x] 1.1 Write a test first in `packages/lagrange_admin_kit/test/lagrange_admin_web/live/atlas_first_paint_test.exs`: the first HTML of `/agents/map` (through `get/2` and `html_response/2`) holds "Building the atlas…" and no Mermaid source, and the connected view shows the map after `render_async/1`. It is red because the first HTML holds the built map. Then build the atlas in `map.ex`, `flow.ex` and `inspector.ex` through `assign_async/3` with `<.async_result>`, and bring `atlas_map_test.exs` and `atlas_feed_test.exs` to `render_async/1`. Verify `cd packages/lagrange_admin_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_admin_web/live/atlas_first_paint_test.exs test/lagrange_admin_web/live/atlas_map_test.exs test/lagrange_admin_web/live/atlas_feed_test.exs`. {tokens: 40000}
  Fault-injection: made `Shared.assign_view/2` build synchronously and assign the result; the map, flow and inspector first-HTML cases went red (3 failed), then reverted.
  Caught-by: `packages/lagrange_admin_kit/test/lagrange_admin_web/live/atlas_first_paint_test.exs`.
- [x] 1.2 Write a test first in `packages/lagrange_admin_kit/test/lagrange_admin_web/live/atlas_first_paint_test.exs`: the first HTML of an agent's profile holds "Building the atlas…" in place of its stage line, and the connected view shows the stage count after `render_async/1`. It is red because mount builds the atlas for the first HTML. Then move `agent_profile_live.ex`'s atlas read into `assign_async/3`. Verify `cd packages/lagrange_admin_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_admin_web/live/atlas_first_paint_test.exs`. {tokens: 25000}
  Fault-injection: assigned `atlas_overview/1`'s result in mount again; the profile first-HTML case went red, then reverted.
  Caught-by: `packages/lagrange_admin_kit/test/lagrange_admin_web/live/atlas_first_paint_test.exs`.

## 2. Gates

- [x] 2.1 Run `mix gatehouse.openspec.task_commit build-the-atlas-once-per-admin-visit --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}

## Why

A LiveView runs `mount/3` and `handle_params/3` twice on a visit: once for the first HTML and once when the socket connects. The admin's atlas pages build the whole atlas both times:

- map, flow and inspector through `Shared.load/2` (`packages/lagrange_admin_kit/lib/lagrange_admin_web/live/atlas_live/map.ex:23`, `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/atlas_live/flow.ex:18`, `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/atlas_live/inspector.ex:21`), which calls `Atlas.build/1` (`packages/lagrange_admin_kit/lib/lagrange_admin_web/live/atlas_live/shared.ex:40-46`);
- an agent's profile through `Atlas.build/0` in mount (`packages/lagrange_admin_kit/lib/lagrange_admin_web/live/agent_profile_live.ex:85`).

The operator sees the first build, then waits for the second before the page answers a click.

## What Changes

- The four pages build the atlas through `assign_async/3` and render it with `<.async_result>`. The first HTML shows "Building the atlas…" in place of the diagram, and the connected page builds once and shows it.
- A patch on a connected page (another plan, pipeline or layer) rebuilds through the same async assign.

## Non-Goals

- The other admin pages that read twice on a visit (home, models, tiers, caps, experiments, replays, prompts, runs, permissions, observability, the agent matrix, passkeys). Each read is one query, and the first HTML shows its data at once.
- Caching the atlas between visits.

## Impact

- `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/atlas_live/`: `map.ex`, `flow.ex`, `inspector.ex`, `shared.ex`.
- `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/agent_profile_live.ex`.
- `packages/lagrange_admin_kit/test/lagrange_admin_web/live/atlas_map_test.exs`, `atlas_feed_test.exs`, and a new `atlas_first_paint_test.exs`.

## Consumers

- RESHER: its operators open the atlas in the admin mounted through `config/config.exs`; it answers after one build.
  Cost: none, no call change.
  Escape hatch: none needed.
- Axonn: the same pages, the same change.
  Cost: none.
  Escape hatch: none needed.

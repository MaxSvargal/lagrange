## Why

The pass store lives under each clone's git common directory, so a gate run
on one seat never sees the passes another seat recorded for the same tree.
The check host's lane-gate seats are separate clones, and the router does not
send a rerun back to the seat of the first run:

- `Gatehouse.Tests.Store.default/2` joins the git common directory with
  `tests: [store:]` (`packages/gatehouse/lib/gatehouse/tests/store.ex:14-18`).
  `Path.join/2` drops the leading slash of an absolute right side, so even
  `store: "/srv/passes"` lands at `<common dir>/srv/passes`. The setting is
  read as given (`packages/gatehouse/lib/gatehouse/tests/settings.ex:139`,
  default `"gatehouse-test-passes"` at `:67`).
- `Lagrange.Loop.Gate.Route.choose/2` picks the seat by the expected finish
  time of the run (`packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:22-35`,
  through `Gatehouse.HeavyRun.Route.decide/4`); the tree is not an input.

RESHER change `220-rerun-only-unpassed-test-files-on-the-same-tree`,
design.md D4 (request P2), measured on 2026-11-23 that the seats
`~/lane-gate/resher` to `resher-8` on the check host each have their own
`.git`, holding only `gatehouse-test-durations`. A rerun routed to another
seat reruns the whole selection; 220's task 3.1 waits for this. 38 reruns of
the same tree in five days cost 42.2 h of ExUnit (220, design.md, Context).

## What Changes

- `tests: [store:]` that is an absolute path or starts with `~` names the
  store directory itself, expanded, outside any git directory
  (`testing/FR-1533`). A relative name keeps today's place under the git
  common directory. The files beside the store (skips, failures, durations,
  steady files, step keys) follow it, as `Store.beside/2` already places
  them.
- `mix gatehouse.durations --store` prints the resolved store directory, so
  a seat's operator can see which store a run used.

## Non-Goals

- Sending a rerun to the seat of the first run. It would fight the
  finish-time choice of `testing/FR-1347`, which approved
  `route-heavy-gates-by-their-duration-at-the-seats-load` (`draft/gaps-1123`)
  and `stop-the-route-fallbacks-a-ready-seat-does-not-need`
  (`land/drafts-1123`) refine.
- Sharing a store across hosts. Keys hold the environment fingerprint
  (`tie-a-recorded-test-pass-to-the-lane-environment`), so a pass from
  another host would rarely match anyway.
- Seeding the seats' builds (`seed-each-lane-gate-seat-from-a-warm-build-of-main`,
  `land/drafts-1123`); that change shares `_build`, not passes.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1533`, a store path outside the git directory.

## Impact

- `packages/gatehouse/lib/gatehouse/tests/store.ex` (`default/2`),
  `packages/gatehouse/lib/mix/tasks/gatehouse.durations.ex`.
- A product sets `tests: [store: "~/.cache/gatehouse/<product>-test-passes"]`
  in `.gatehouse.exs`; every clone of that user on that host then shares it.

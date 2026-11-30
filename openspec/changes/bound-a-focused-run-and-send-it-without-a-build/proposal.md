## Why

The orchestrator asked on 2026-11-25 that a lane run its focused tests and
its compile on the check host 178.172.172.255, so that the loop host
130.17.17.61 carries agents and git only. The change
`route-a-focused-test-and-a-compile-to-the-check-host` (draft on
`lane/ciroute-1125`, approved on `land/train36-1125`, not on main) adds the
gates `test:PATHS` and `compile`. Main refuses both
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:89`).
That change is not enough for the goal. Design.md, `## Evidence`, has the
measurements and the four gaps:

1. A focused run has no CPU bound: `mix test` on 32 cores runs 64 cases and
   32 schedulers, and each lane sends several.
2. A focused run takes a precommit's seat, and the precommit floor refuses
   it. On 2026-11-25 178 read load 22, 56, 160 and 135 within 20 minutes, so
   `--place` gives the run back to the loaded loop host.
3. `compile` runs without `MIX_ENV=test`, so it fills a `_build/dev` no
   later focused test uses.
4. The client is a Mix task. It compiles `gatehouse` in the lane's worktree
   on 130, which is the load and the disk this goal removes.

## What Changes

- **`deployment/FR-599`: a focused run and a compile are bounded.** Both
  run with `+S N:N`, N the focused cores of the host (default 4), and a
  compile runs with `MIX_ENV=test`.
- **`deployment/FR-600`: focused runs have their own seats.**
  `LANE_GATE_FOCUSED_SEATS` (default 0, today's behaviour) names how many
  clones only `test:` and `compile` gates take.
- **`deployment/FR-601`: a focused run on its own seat is admitted by its
  own cores.** It needs N idle cores, not the precommit floor.
- **`testing/FR-1554`: the client needs no build.** A shell script,
  `lagrange-lane-run`, bundles the worktree's tree, uncommitted edits
  included, pipes it to the seat, waits a bounded time on a busy seat and
  never runs the gate on the calling host.

## Non-Goals

- A second placement queue: `testing/FR-1533` keeps the Mix client. The
  script is the form for a worktree with no build.
- The warm build of a seat (`deployment/FR-1523`) and the per-seat test
  databases (`deployment/FR-540`), both approved and not built.
- The precommit floor on 178, which stays the owner's setting.
- Moving the commit hook's gate: `judge-an-agents-commit-on-the-check-host`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-599`, `deployment/FR-600`,
  `deployment/FR-601`.
- `testing`: ADDED `testing/FR-1554`.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`:
  the bound, the focused seats and their admission. Reaches a host by a
  `loop_host` converge.
- `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:140`,
  `packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-gate.env.j2:7`
  and `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/lane_gate.yml:13`:
  the two settings and the focused seats' clones.
- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/checkouts.yml:24`:
  the new script, installed beside the entry.
- Tests: `packages/lagrange_host/test/loop_host_lane_gate_focused_seats_test.exs`
  and `packages/lagrange_host/test/lane_run_test.exs` (both new).

The app touched is `lagrange_host`.

## Consumers

- A lane on 130.17.17.61, through `lagrange-lane-run`.
  - Cost: a bundle's send, the seat's `deps.get` and the compile of the
    files that differ from the seat's last tree.
  - Escape hatch: `mix test FILE` as before.
- The check host 178.172.172.255, through the lane gate.
  - Cost: one more clone, with its `deps` and `_build`, per focused seat, and
    N cores while it runs.
  - Escape hatch: `lagrange_loop_lane_gate_focused_seats: 0`.

## Metric

| Item | Baseline (MEASURED 2026-11-25) | Target |
|---|---|---|
| Cores of 130 held by dev1's BEAMs outside `loops` | 4.2 over 1190 s | under 1 |
| Cores one focused run may take on 178 | 32 | 4 |

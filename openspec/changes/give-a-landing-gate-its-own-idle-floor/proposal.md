## Why

A landing's fast static check never runs on a busy check host. `lagrange-lane-gate` refuses every light gate whose
host has fewer idle cores, the cores less the one-minute load, than `LANE_GATE_FLOOR` (`deployment/FR-370`), read from
`lane-gate-REPO.env` (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-gate.env.j2:8`) and applied in
`refusal()` of `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`. The same floor decides
the read-only `seats` line (`coding-loop/FR-1920`).

## Evidence

- 2026-12-04, host 178: 64 cores, load about 51 for hours, so 12 idle cores against `LANE_GATE_FLOOR=16` in
  `~/.config/lagrange/lane-gate-{resher,lagrange}.env`. Heavy gates fill the host up to their ceiling.
- A landing's fast tier is one `mix:SPEC` gate (`deployment/FR-1677`), `mix do format --check-formatted + credo
  --strict FILES + resher.lint.cyrillic`: about one core for about a minute. It exits 75 "the host is busy" and the
  landing falls back to a full precommit that waits for a seat, so credo and Cyrillic reds that the fast tier finds in
  a minute are found an hour later.
- The owner, 2026-12-04 (translated): "there have to be fast checks".
- 2026-12-10, orchestrator readings on 178 and 130: Lagrange's `affected` step is mostly queue wait, and a healthy
  RESHER prepush holds a heavy seat about 3000-3700 s, so a landing queued behind lane prepushes waits up to an hour.
  `deployment/FR-2308` of `cut-the-prepush-wall-to-a-third` keeps a heavy seat for landings beside this change's
  light-gate floor.

## What Changes

- **`deployment/FR-2027`: a landing gate's own idle floor.** A light gate of `--class land` (`coding-loop/FR-1970`),
  urgent or not, may start while the idle cores are at or over `LANE_GATE_LAND_FLOOR`, default 2 and never above
  `LANE_GATE_FLOOR`; every other light gate keeps `LANE_GATE_FLOOR`. The refusal names the floor that refused, by its
  setting's name. `seats --class land` counts with the landing floor; `seats` alone keeps its line and its floor.
- The role renders `LANE_GATE_LAND_FLOOR` from `lagrange_loop_lane_gate_land_floor`, default 2.

## Non-Goals

- No change to a heavy gate's load ceiling, to the seat that heavy gates leave to light runs (`deployment/FR-527`), or to
  the class order of the queue.
- No new seat class and no reserved seat for landings: a landing still needs a free seat.

## Impact

- `packages/lagrange_host`: `lagrange-lane-gate`, `lane-gate.env.j2`, the role defaults and
  `test/loop_host_lane_gate_test.exs`. Reaches 178 through its next converge after landing.

## Consumers

- Every product whose landing sends its fast tier to a check host with `--class land`, through `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix` and the
  land queue (`coding-loop/FR-1970`): its fast check starts on a busy host instead of falling back to a full precommit.
  - Cost: none; the env file gains one line at the next converge.
  - Escape hatch: `lagrange_loop_lane_gate_land_floor` set to the floor gives a landing the old floor.
- The health pass reading `lagrange-lane-gate REPO seats` (`coding-loop/FR-1920`): unchanged, it passes no class.

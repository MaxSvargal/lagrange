## Why

The owner, 2026-12-18: «Можем запустить больше продуктовых задач?» (can we run more product turns?). Standing grant 26: 130.17.17.61 is the fallback CI when the own host is overloaded, admitted while its CPU busy share (steal counted) is under 80%, never past 85%. Grant 24: raise lane caps by measured resources.

Evidence, gate@178, 2026-12-18 15:30 Minsk: 64 cores, load 173/157/123, 29 of 62 GB available. The watch log: "the machine's limit of 40 turns: 33 in boot or turn, 7 of 40 in gate or wait, memory bound of 37"; changes 195, 166 and 211 were refused a start for that limit. By user, `gate` used 4575% CPU, about 11 `lagrange-lane-gate-resher-N` units running precommit, readonly and task_ledger steps at 150-250% each; the agent turns are light. Gate checks, not agents, fill the host and its memory bound.

Today (see Evidence below, `packages/gatehouse/lib/gatehouse/heavy_run/route.ex:44` and `packages/lagrange_loop/lib/lagrange/loop/watch.ex:906`):

- `/etc/lagrange/heavy-seats.exs` on 178, derived from the fleet (`LagrangeHost.Fleet`), names one seat per product, `check-178`, the host itself. When it is over its load ceiling or refuses the claim (every seat busy, exit 75), `Lagrange.Loop.Gate` runs the gate in the worktree on 178 (`overflow: no seat has room`, `route: ... refused the run; running here`). 130 is not a seat, so the overflow lands on the host already at its limit.
- `lagrange-lane-gate` already refuses a `--fallback` claim while its CPU is 80% busy or more, steal counted (`coding-loop/FR-1919`), and runs an admitted one under a `CPUQuota` that keeps the host at `LANE_GATE_FALLBACK_CPU_MAX_PCT` (85, `testing/FR-9162`); `lagrange-lane-run` already spills to a next host with `--fallback`. The loop's own route sends no `--fallback` and has no fallback seat.
- The watch counts a loop whose gate runs on another host as a local unit in gate or wait, against the turn limit and the memory bound (`coding-loop/FR-724`), although it holds only an ssh client here.
- The start order (`coding-loop/FR-934`) is rank, priority, most waiting, id: a tooling change can take the last free turn before a product change of its priority.

## Evidence

- `/etc/lagrange/heavy-seats.exs` on 178 (2026-12-18): `lagrange`, `resher` and `ash_sdui` each name the one seat `check-178`, `gate@178.172.172.255`.
- `packages/gatehouse/lib/gatehouse/heavy_run/route.ex:41` on base 839b7e06459: the seat with room and the most free cores, else `overflow` here; no seat kind.
- `packages/lagrange_loop/lib/lagrange/loop/gate.ex:420` on the same base: a refused seat runs the gate here, `route: SEAT refused the run; running here`.
- `packages/lagrange_loop/lib/lagrange/loop/watch.ex:902` on the same base: `limit_room` counts every unit against the limit and the memory bound.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1819` and `:2740`: the `--fallback` refusal at the CPU ceiling and the quota under `LANE_GATE_FALLBACK_CPU_MAX_PCT`.

## What Changes

- **`testing/FR-9184`: a fallback seat.** A fleet check row with `fallback: true` comes last among a loop host's seats and its seats-file entry carries `fallback: true`. The route takes a fallback seat only when no other seat has room, the line saying `(fallback: no other seat has room)`; a seat's refusal sends the loop's gate once to the fallback seat before it runs here. A claim on a fallback seat carries `--fallback`, so the fallback host's entry admits it only under its CPU ceiling and runs it under its quota. The fallback host is declared in the fleet file and converged through `lagrange_host`; nothing is deployed, signed or pushed from it.
- **`coding-loop/FR-10185`: only local runs count.** While its gate runs on a remote seat a loop's phase is `remote`; the turn limit and the memory bound count neither it nor its memory, and the wait line names them (`N gating on a remote seat`). The seat's target (`coding-loop/FR-561`) already raises the loops one per calm tick up to `lanes` and lowers it under load without stopping a running turn, so the freed share is taken by measurement.
- **`coding-loop/FR-10186`: product first.** Within one priority, a change whose `.openspec.yaml` `level` is `product` starts before one of any other level (`process`, `platform`, `structure`). `level` is already required of every change (`Gatehouse.OpenSpec.Consumers`); no field is added.

## Non-Goals

- A second memory admission: lane lgauto-1218 owns admission by memory; this change only stops counting remote gates in the figure the watch already uses.
- Gate-verdict classification and slot warm/heal (lane lgfinish-1218).
- Converging 178 and 130 and adding 130's row with `fallback: true` to the estate's fleet file: the orchestrator's act after landing.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-9184`.
- `coding-loop`: adds `coding-loop/FR-10185` and `coding-loop/FR-10186`.

## Impact

`packages/gatehouse/lib/gatehouse/heavy_run/{route,remote}.ex`, `packages/lagrange_loop/lib/lagrange/loop/{gate,gate/route,limits,watch,runner,store/loop}.ex`, `packages/lagrange_host/lib/lagrange_host/fleet.ex`, the `loop_host` role's `heavy-seats.exs.j2` and defaults.

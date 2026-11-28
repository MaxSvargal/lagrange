## Why

Lane `lgcompile-1128` built `coding-loop/FR-764` (a routed gate sends its tree as a bundle while the loop host is over its floor) and `coding-loop/FR-824` (a loop gate names a refusal of its own host and retries it once) of `route-every-heavy-gate-to-the-gate-host` and `automate-the-orchestrators-routine-found-on-1123`, on `lane/lgcompile-1128` at 03222598d (pushed, landed as a hotfix by the orchestrator, not on main at this branch's base e54eca443). Its report (`~/lanes/lgcompile-1128.md`, "Risks, as draft texts" D1 to D3, and "Open items") leaves four follow-ups. They share the bundle route of `Lagrange.Loop.Gate.Bundle` and the host profile, so they share one change.

- **D1, a pack moves the node's working directory.** `Gate.Bundle` packs under `File.cd!` (`lagrange@03222598d:packages/lagrange_loop/lib/lagrange/loop/gate/bundle.ex:33`), serialized only against itself by a `:global.trans` lock (`lagrange@03222598d:packages/lagrange_loop/lib/lagrange/loop/gate/bundle.ex:32`), because Offload runs git in the VM's working directory (`lagrange@03222598d:packages/gatehouse/priv/mix/gate_slot.exs:1415`). `Gatehouse.HeavyRun.Remote` packs a landing's run the same way with no lock (`lagrange@03222598d:packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:337`), and the watch VM starts landings (`lagrange@03222598d:packages/lagrange_loop/lib/lagrange/loop/watch.ex:2011`). Any code in that VM that reads a relative path during a pack reads the other checkout.
- **D2, a pack error blames the seat.** A pack that fails on this host returns `is not asked: its mirror (...) holds no commit of this branch's history` or `is not asked: the bundle failed` (`lagrange@03222598d:packages/gatehouse/priv/mix/gate_slot.exs:1089`, `:1136`); the route logs it as `route: check-178 is not asked: ...; running here` with the seat in the route map, though the seat was never asked. FR-824 removed the same blame for the Mix route (`lagrange@03222598d:packages/lagrange_loop/lib/lagrange/loop/gate.ex:352`).
- **D3, the staging prepush skips the floor.** `Lagrange.Loop.Staging` grades with a bare `Gate.check/4` (`lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/staging.ex:346`), outside `Gate.on_host/2`, which is where FR-764 adds `route_floor:` (`lagrange@03222598d:packages/lagrange_loop/lib/lagrange/loop/gate.ex:178`). A staging prepush on a loaded loop host boots Mix there.
- **Open item, no `route_floor` row.** The host profile template renders `load_per_core` (`lagrange@e54eca443:packages/lagrange_host/priv/ansible/roles/loop_host/templates/host_profile.exs.j2:12`) and no `route_floor`, so every host takes the default (`lagrange@03222598d:packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:21`) and a person cannot set it by a converge.

Open drafts and approved changes checked first: `route-every-heavy-gate-to-the-gate-host` and `automate-the-orchestrators-routine-found-on-1123` (approved, the source requirements; this change cites them and does not edit them); `route-each-loop-gate-to-the-seat-that-finishes-first` and `bound-every-gate-wait` name `File.cd!` for other callers (a test's cwd and a wait bound), not the pack; `settle-the-lane-gate-route-follow-ups` (draft, `coding-loop/FR-1634` to `FR-1636`) is the seat side of the lane gate, not the bundle. None covers these four.

## What Changes

- **`coding-loop/FR-1641`: a pack runs git in the worktree it packs, without moving the node's working directory.** `Gatehouse.GateSlot.Offload.snapshot`, `base` and `bundle` take the directory as an argument and pass it to each git call as `cd:`. `Remote.pack/3` and `Gate.Bundle` call them with it; both `File.cd!` calls and the `:global.trans` lock of `Gate.Bundle` go.
- **`coding-loop/FR-1642`: a pack error is a local refusal.** On the bundle route, a pack error records `route: %{"place" => "local", "seat" => nil, "reason" => "not ready here: ..."}` and logs `route: not ready here: REASON; running here`; the seat is named only when it was asked.
- **`coding-loop/FR-1643`: the staging prepush is graded under the host's floor.** The default grade of `Lagrange.Loop.Staging` is `Gate.on_host(&Gate.check/4, profile)` with the loop host's profile, so a staging prepush over the floor sends a bundle.
- **`deployment/FR-1618`: the host profile renders `route_floor`.** A row's `route_floor` (a number, 0 or more) is written into `host_profile.exs`; a row without it writes nothing, so the default stays `load_per_core`.

## Non-Goals

- The seat side of the lane gate (`settle-the-lane-gate-route-follow-ups`).
- Changing the floor's value or the route's choice of seat.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1641`, `FR-1642` and `FR-1643`, beside `coding-loop/FR-764` and `coding-loop/FR-824`.
- `deployment`: adds `deployment/FR-1618`, beside `coding-loop/FR-523` (the profile's `load_per_core`).

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/gate.ex`: every routed precommit and prepush of the loop runner and the staging grade.
  Cost: one argument more on three Offload calls; a staging prepush on a loaded host waits for a seat like the runner's gate does.
  Escape hatch: `route_floor: 0` in the host profile keeps today's route through `mix gatehouse.remote`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/templates/host_profile.exs.j2`: each loop host's converge.
  Cost: one optional row key; a host file that takes effect after a converge.
  Escape hatch: leave the row without `route_floor`; the profile then uses `load_per_core` as today.

## Metric

| Item | Baseline | Target |
|---|---|---|
| `File.cd!` calls around a pack (lgcompile-1128 tip) | 2 | 0 |
| Route lines `check-178 is not asked` from a local pack error | not counted (D2) | 0; each is `not ready here` |
| Staging prepush runs that boot Mix on a loop host over its floor | every one | 0 |

## Impact

- `packages/gatehouse/priv/mix/gate_slot.exs` (Offload), `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex`, `packages/lagrange_loop/lib/lagrange/loop/gate/bundle.ex`, `packages/lagrange_loop/lib/lagrange/loop/gate.ex`, `packages/lagrange_loop/lib/lagrange/loop/staging.ex`, `packages/lagrange_host/priv/ansible/roles/loop_host/templates/host_profile.exs.j2` (a host file: it takes effect after a converge).

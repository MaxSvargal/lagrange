## Why

Measured on host 178, loop store `lagrange_loop_gate`, 2026-12-19:

- 19437 `alert` items in 24 h with 18939 distinct keys; about 3500 items open (769 `wait`, 639 `notice` to the person, 556 `raised`, 257 `handback` alerts, 242 health alerts, 148 `hold:overdue`, 125 `failed`). Some alert keys carry a time, a day or a hash of their text (`stall:TIME`, now `packages/lagrange_loop/lib/lagrange/loop/health.ex:79`, `gate_env:CLASS:DAY`, now `packages/lagrange_loop/lib/lagrange/loop/health_pass/gate_env.ex:41`, `agents-host:build:HASH`, now `packages/lagrange_loop/lib/lagrange/loop/invariants.ex:448`), so a repeat opens a new item instead of updating one.
- The two alerts that named the day's stall, `pin:main` "the loop settings on main are not readable by the running code" (03:32Z) and `land_ratio:resher` "0 landed of 15 converged in 6 h" (04:08Z), were raised and drowned among the rest; nobody read them for hours.
- Items addressed to the person (a filed change request, `finish` questions, `blocked` asks, `archive`) wait days although the owner's standing grant 13 lets the orchestrator decide them as the person; the loop refuses `--by orchestrator` on them (`packages/lagrange_loop/lib/lagrange/loop/decide.ex:369`).
- The orchestrator's `lagrange-loop` MCP server on the owner's workstation answered from a stale local store ("lacks the migration 20261212070604_wait_a_hold_on_an_event") instead of the host 178: `packages/lagrange_loop/lib/lagrange/loop/mcp.ex:136` ran every tool in its own process.

## What Changes

- **`coding-loop/FR-10300`: one item per alert class and subject.** A repeat counts `seen` and `last_seen_at` on the open item; the health pass counts its repeats in one update and closes an alert when its check passes. `stall:idle`, `gate_env:CLASS` and `agents-host:build` replace the keys with a time, a day or a hash.
- **`coding-loop/FR-10301`: a `severity` on every item**, computed in the store from the key: `critical` for `pin:`, `land_ratio:`, `stall:` (with the flow floors of lane lgflow-1219), `alert:stuck:`, `alert:idle:` and `alert:delivery:lag:`. `inbox --critical`, `inbox --wait N --critical` and a first `critical:` part in `brief`.
- **`coding-loop/FR-10302`: the estate's `person_delegate: [to: :orchestrator, grant: N]`** lists the person's items for the orchestrator and accepts its decisions on them as `orchestrator (delegated, grant N)`.
- **`coding-loop/FR-10303`: `wait`, `notice` and `run_ended` items expire after 48 hours**, in one update per health pass; the first pass cleans the backlog.
- **`coding-loop/FR-10304`: the MCP server runs its tools on the host entry over SSH**, and says plainly when the host cannot be reached instead of answering from the local store.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-10300, coding-loop/FR-10301, coding-loop/FR-10302, coding-loop/FR-10303, coding-loop/FR-10304 (added).

## Non-Goals

- New flow floors: the output, seat and finish-park floors are lane lgflow-1219's `stall:REPO` alert; this change only marks that key critical.
- Setting `person_delegate` on 178's estate: the owner's or the orchestrator's act once this lands.

## Metric

- Open orchestrator items on 178: about 3500 on 2026-12-19; target under 300 after the first health pass. Alerts opened per day over distinct subjects: 19437 over 18939 keys; target at most 1.2 items per key.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/store/item.ex`, `inbox.ex`, `health_pass.ex`, `health.ex`, `health_pass/gate_env.ex`, `invariants.ex`, `decide.ex`, `orchestrator.ex`, `mcp.ex`, `commands.ex`, `mix/tasks/lagrange.loop.ex`; `packages/gatehouse/lib/gatehouse/estate.ex` (the repository key `person_delegate`).
- Tests: `packages/lagrange_loop/test/carry_the_signal_in_the_orchestrator_inbox_test.exs`, `packages/lagrange_loop/test/lagrange/loop/health_pass_gate_env_test.exs`.

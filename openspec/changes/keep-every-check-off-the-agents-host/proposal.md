## Why

The owner, 2026-11-29 (translated): "They must run every check on the CI server; this is a rule and a law."
At 05:47Z the loop host 130.17.17.61 sat at load 80 on 16 cores while the check host 178.172.172.255 had idle
bursts. Agents on 130 still run checks on 130, by four paths:

- **The route keeps a run here whenever the local estimate wins.** `Gatehouse.HeavyRun.Route.decide/4`
  (`packages/gatehouse/lib/gatehouse/heavy_run/route.ex:43`) picks `:local` when the local seat finishes first or no
  seat knows a duration, and `Lagrange.Loop.Gate.Route.choose/2`
  (`packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:24`) and the heavy queue
  (`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:1026`) take that choice as it is. No host setting forbids it.
- **A refused, busy or lost seat runs the check here.** The loop gate's precommit and prepush route
  (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:328`, `coding-loop/FR-723`, `coding-loop/FR-729`), the focused
  tests of `mix lagrange.focus` (`Lagrange.Loop.FocusedTests`, `here/3`,
  `packages/lagrange_loop/lib/lagrange/loop/focused_tests.ex:123`, `coding-loop/FR-1660`) and the heavy queue
  (`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:1092`) fall back to "running here".
- **The commit hook's precommit runs here.** The plugin's gate worker runs `mix gatehouse.run precommit --json` in a
  shadow worktree on the agent's host
  (`packages/gatehouse_openspec/priv/claude_plugin/scripts/gate-worker.sh:80`), and `mix precommit` is the same task.
- **The scoped-test hook runs `mix test` here** on every edit of a test file
  (`packages/gatehouse_openspec/priv/claude_plugin/scripts/scoped-tests.sh:50`).

This change adds a host setting and does not edit `route-every-heavy-gate-to-the-gate-host` (approved, which
names a local refusal and records the route, `coding-loop/FR-824`) or `route-heavy-runs-to-the-seat-that-finishes-first`
(`testing/FR-1347`).

## What Changes

- **`testing/FR-1616`: an agents-only host.** The host profile key `checks:` (`:anywhere`, the default and today's
  behaviour, or `:gate_host`) in `~/.config/lagrange/loop_host.exs`, the file `Lagrange.Loop.HostProfile` reads
  (`packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:66`), with `GATEHOUSE_CHECKS=gate_host|anywhere` over it.
  `Gatehouse.HeavyRun.GateHost` reads it. On an agents-only host with a remote seat, `Route.decide/5` never decides
  `:local`; the heavy queue takes no local seat for a run a seat can take; `mix gatehouse.run precommit|prepush`
  (and so `mix precommit` and the commit hook's gate worker) runs on the seat; the scoped-test hook runs nothing.
  A refused or busy seat is asked again every 60 s for up to 120 min (the lane gate's own load wait), a lost
  connection is retried at most twice, and then the run fails naming the seat. Only `GATEHOUSE_LOCAL_ONLY=1` or no
  seat at all runs here.
- **`coding-loop/FR-1891`: the loop's checks follow it.** The task gate (precommit and the routed prepush) and
  `mix lagrange.focus` decide the remote seat on an agents-only host, wait on a refusing seat, retry a lost one at
  most twice and then end `environment` (exit 75) naming the seat; nothing falls back here. The coder prompt's
  `<long_jobs>` block says focus runs on the gate host only there.

## Non-Goals

- Setting the knob on a host. The orchestrator sets `checks: :gate_host` through the dev-server-host role.
- Changing the lane gate's floor, seats or wait on 178.
- Routing a light step that is not a check (format, compile of a mix task, `mix openspec.check`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1616`.
- `coding-loop`: adds `coding-loop/FR-1891`.

## Metric

- Check runs on an agents-only host while a seat is configured: 0 (MEASURED 2026-11-29 05:47Z: 130 at load 80 on 16
  cores with checks running there).

## Impact

- `packages/gatehouse/lib/gatehouse/heavy_run/gate_host.ex` (new), `packages/gatehouse/lib/gatehouse/heavy_run/route.ex`,
  `packages/gatehouse/lib/gatehouse/heavy_run/queue.ex`, `packages/gatehouse/lib/mix/tasks/gatehouse.run.ex`.
- `packages/lagrange_loop/lib/lagrange/loop/gate.ex`, `packages/lagrange_loop/lib/lagrange/loop/gate/route.ex`,
  `packages/lagrange_loop/lib/lagrange/loop/focused_tests.ex`, `packages/lagrange_loop/lib/lagrange/loop/host_profile.ex`,
  `packages/lagrange_loop/lib/lagrange/loop/prompt.ex`.
- `packages/gatehouse_openspec/priv/claude_plugin/scripts/scoped-tests.sh`.
- Packages `gatehouse`, `lagrange_loop`, `gatehouse_openspec`. No app, resource or contract change.

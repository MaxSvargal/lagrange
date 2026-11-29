## Context

Routing exists for the loop's precommit (`coding-loop/FR-723`), its staging and landing prepush (`coding-loop/FR-729`),
the heavy queue (`testing/FR-1347`) and focused tests (`coding-loop/FR-1660`). Each keeps a run here when the local
estimate wins and falls back here when the seat refuses or drops the run. The owner's rule of 2026-11-29 makes that
wrong for a host that only runs agents.

## Evidence

- MEASURED 2026-11-29 05:47Z (orchestrator): 130.17.17.61 at load 80 on 16 cores; 178.172.172.255 with idle bursts.
- `Gatehouse.HeavyRun.Route.decide/4` returns `:local` with no known duration and on a lower local finish
  (`packages/gatehouse/lib/gatehouse/heavy_run/route.ex:43`).
- The fallbacks: `packages/lagrange_loop/lib/lagrange/loop/gate.ex:328`,
  `packages/lagrange_loop/lib/lagrange/loop/focused_tests.ex:123`, `packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:1092`.
- The commit hook's gate: `packages/gatehouse_openspec/priv/claude_plugin/scripts/gate-worker.sh:80`.

## Decisions

### D1. One knob in the host profile, read by gatehouse

`checks: :gate_host | :anywhere` joins the closed key list of `Lagrange.Loop.HostProfile` (default `:anywhere`).
gatehouse cannot depend on `lagrange_loop`, so `Gatehouse.HeavyRun.GateHost.on?/0` reads the same file (the path of
`LAGRANGE_LOOP_HOST`, else `$XDG_CONFIG_HOME/lagrange/loop_host.exs`), the key `checks` only, with
`GATEHOUSE_CHECKS` over it. gatehouse already reads a host file under `$XDG_CONFIG_HOME/lagrange` for its seats.

### D2. The decision never says local while a seat is named

`Route.decide/5` with `gate_host: true` keeps a remote choice, and turns a local one into the remote seat that
finishes first, else the answered seat with the most free cores, else the first seat named. The route line ends
`(checks: :gate_host, never local)`. No seat (`GATEHOUSE_LOCAL_ONLY=1` included) stays local.

### D3. One wait, `GateHost.call/3`

A refusal or a busy or below-the-floor seat is asked again every 60 s up to 120 min, the lane gate's own
`LANE_GATE_LOAD_WAIT_S` for an attached run that waits (`deployment/FR-560`). A lost connection is retried at most
twice. Then the call fails with a line naming the seat. The loop gate ends such a run `environment: :unreachable`,
exit 75, and a local refusal still standing after the one retry of `coding-loop/FR-824` `environment: :not_ready`;
focus exits 75; `mix gatehouse.run` exits 1 with the line. The heavy queue re-asks a refusing seat after its 60 s
pause instead of marking the ticket local, takes no local seat, and retries a lost run twice.

### D4. The commit hook routes through `mix gatehouse.run`

The gate worker and `mix precommit` both run `mix gatehouse.run precommit`. The task hands an agents-only run to
the first seat by `Gatehouse.HeavyRun.Remote.start/4`, so no hook script changes. The scoped-test hook is a shell
script; it greps the profile for `checks: :gate_host` and stands down.

## Risks / Trade-offs

- **A down gate host stops every check of an agents-only host for up to 120 min**, then the run fails loud. That is
  the owner's rule; `GATEHOUSE_LOCAL_ONLY=1` is the person's escape hatch.
- **`mix gatehouse.run` on the seat ignores `--base`, `--since` and `--all`**: the lane gate runs its own gate on the
  sent tree.

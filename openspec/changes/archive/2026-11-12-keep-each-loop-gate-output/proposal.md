## Why

When a gate the loop runs fails, `Lagrange.Loop.Gate.check/4` keeps only
the findings it parses from the `--json` lines and throws the rest of the
output away. A RESHER loop was refused because "the base ... is red"
(`coding-loop/FR-021`) with one finding, `/usr/local/bin/mix:7 (file)`.
Nobody could see why `prepush` failed, and the scratch worktree it ran in
was already deleted. The loop also records no event for a gate run, so
`mix lagrange.loop log` shows a refusal or a park with nothing behind it.

## What Changes

- **Every gate run keeps its whole output** (`coding-loop/FR-263`): the
  check writes stdout and stderr to a file under the profile's `root`,
  outside any worktree, named by run, gate and short sha, and carries
  `log: path`.
- **Every message that cites a failed gate names that file**
  (`coding-loop/FR-264`): refusals, parks, hand-back findings and events.
  When no finding parsed, the message carries the last 20 lines of output
  in place of a bare "failed".
- **Every gate run is one run event** (`coding-loop/FR-265`) with the
  gate, the exit status, the duration and the log path, so
  `mix lagrange.loop log` shows the trace.

## Non-Goals

- A new config key, a log rotation policy or a log shipping path. The
  profile's `root` already holds the loop's per-run files (`turns/`,
  `worktrees/`); the logs sit beside them under `gates/`.
- Changing which findings block, how `--json` is parsed, or the gates.
- Server-side proof logs of `lagrange-green` (`coding-loop/FR-238`).

## Assumptions

- A gate run with no host profile (a test, a plan run without one) writes
  its log under `System.tmp_dir!()/lagrange-gates`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-263` to `coding-loop/FR-265`.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Gate` (writes the log, the
  tail), `Lagrange.Loop.HostProfile` (`gates_dir/1`), `Lagrange.Loop.Runner`
  (passes the run and the log directory, records the event, names the log
  in park and fix messages), `Lagrange.Loop.Preflight` and
  `Lagrange.Loop.PlanRun` (name the log in a refusal line, a line or two).

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/preflight.ex`: its base-red refusal names the failed gate's log.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: its parks and fix prompts name the log.

Cost: one log file per gate run and one event.
Escape hatch: delete the files under the profile root's `gates/`; nothing reads them back.

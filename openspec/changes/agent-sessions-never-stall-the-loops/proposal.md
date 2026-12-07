## Why

On 2026-11-29 the agent CLI on host 130 refused new sessions for the 5-hour usage limit and everything that runs agent sessions stopped at once. Three Lagrange loop slots hung for more than 90 minutes after "coder session started" with no agent process (units 03128728, 12d82544 and 4b891faa); orchestrator lanes needed a hand bridge to resume. The hang is the approved wait of `coding-loop/FR-013`: after a refusal `Lagrange.Loop.LimitHold.guard/5` calls the turn again (`packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:139`) and the next attempt sleeps inside the turn until the hold lifts (`lagrange@48c361e05:packages/lagrange_loop/lib/lagrange/loop/accounts.ex:276`), while the run stays in the state the progress line `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2368` printed. A CLI that only prints its limit line and exits was read as a harness fault, since non-JSON lines were dropped (`lagrange@48c361e05:packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:390`).

The same day's usage shows why the limit came: weighted agent session usage on 130 (cache writes, plus cache reads over 10, plus output times 5) was 64% the RESHER 1C stand conveyor, a second developer's workload (`resher-stand.service` of dev1, running headless `claude -p` sessions from `/home/dev1/stand-screens/screens/_tools/stand_auto.py` outside the platform), 32% orchestrator lanes and 4% the product loops. Nothing on the platform saw it. Owner order of 2026-11-29 (translated): "The second developer overdid it. Handle such situations at the platform level, so that this is never a surprise." See design.md, Evidence.

## What Changes

- **A refused session ends the turn at once (`coding-loop/FR-013`, modified).** A coder, reviewer or planner session the CLI refuses holds its account as before, then ends the turn at once: the run is parked on `limit refused: <until>`, its slots are freed and no session waits in place. A CLI that prints its limit line as plain text reads as a refusal. The watch's settle pass runs one probe session while such a run waits and retries the runs once a probe is accepted (`Lagrange.Loop.Probe`, `Lagrange.Loop.Settle`).
- **One agent session scheduler per host (`coding-loop/FR-1954`, design only in this change).** Every headless agent session on the host takes a seat: loop turns through `Lagrange.Loop.Accounts`, lanes and foreign workloads through the wrapper `lagrange-agent-seat WORKLOAD -- claude ARGS`. The loops keep a reserved share and get the first seats back after a refusal.
- **A host usage watch (`coding-loop/FR-1955`).** The health pass reads the session records of every account home it may read, attributes usage per working directory to loop, lane or a foreign workload (its directory and systemd unit), and raises `agent-share:<workload>` when a foreign workload takes 25% or more of the last two hours, or `agent-share:loops` when the loops fall under their reserved share. The `lagrange_host` role grants the loop's user read access to those records. It reports only.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-013` (modified), `coding-loop/FR-1954` and `coding-loop/FR-1955` (added).

## Non-Goals

- Changing the stand conveyor: it is a second developer's workload; the platform names it and reserves the loops' share, it never stops, edits or throttles it.
- Resuming lane sessions after a limit: `coding-loop/FR-1885` already does.
- Changing `session_tokens` or `batch_tasks`: the lane measured them (design.md, Evidence) and leaves the choice to the person.

## Metric

- Minutes a loop slot stays held by a refused session: 90+ on 2026-11-29 (3 slots). Target: under one watch tick.
- Hours a foreign workload held more than 25% of the host's agent usage with no alert: the whole of 2026-11-29. Target 0: the alert opens within one health period.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/accounts.ex`: the in-turn hold wait is deleted; a turn whose accounts are all held answers `{:error, {:limited, text}}`.
- `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex`, `runner.ex`, `reviewer.ex`, `settle.ex`, `watch.ex`; new `probe.ex` and `agent_share.ex`.
- `packages/lagrange_host` loop host role: a read ACL task.
- Tests: `test/lagrange/loop/subscription_limit_test.exs` rewritten for the new rule, `limit_refused_cli_test.exs`, `settle_test.exs`, `agent_share_test.exs`.

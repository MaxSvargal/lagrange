## Why

The owner asked on 2026-11-21 that the workstation stop running gates while
a check host is free. Today:

- **The commit gate never leaves the workstation.** An actor's commit,
  `mix gatehouse.openspec.task_commit` and `mix gatehouse.openspec.approve
  --commit` included, runs `mix gatehouse.run precommit --tree SHA` from the
  `pre-commit` hook (`packages/gatehouse/priv/githooks/pre-commit:142`,
  `testing/FR-1344`). `Gatehouse.CommitGate.run/3` runs the steps in the
  checkout or a shadow worktree (`packages/gatehouse/lib/gatehouse/commit_gate.ex:40`);
  the offload of `testing/FR-1247` wraps only the plain `mix precommit`
  alias. On 2026-11-21 the workstation's load stayed above its cores for
  hours while 5 to 7 agents committed, and the orchestrator's person scripts
  waited in `until` loops for the 15-minute load to drop under 14 before
  running `mix precommit`, while the check host 178.172.172.255 (32 cores)
  had seats free.
- **A busy seat is given up at once.** `lagrange-lane-gate` exits 75 when
  every seat is held or the load is over its ceiling
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:45`).
  The offload then runs locally (`packages/gatehouse/priv/mix/gate_slot.exs:1058`)
  and `mix gatehouse.remote` exits 1 (`packages/gatehouse/lib/mix/tasks/gatehouse.remote.ex:47`):
  a caller that wants the host has to write its own retry loop.
- **No one command an agent can be allowed.** Sending a tree to a check host
  takes `cd` into the checkout, then `mix gatehouse.remote`, or a hand-built
  `git bundle` piped to `ssh gate@HOST lagrange-lane-gate REPO GATE`. The
  permission classifier refused agents' `ssh` to the check host, so the
  orchestrator ran every agent's check by hand.

## What Changes

- **A remote run waits out a busy seat within a bound** (`testing/FR-1455`).
  `Gatehouse.HeavyRun.Remote.submit/4` asks the seats in order; a seat that
  answers exit 75 before it starts the run is asked again every `ci:
  [retry_s:]` (30) until `ci: [busy_s:]` (600) has passed, one line per wait
  naming the seat and its reason. A seat that does not answer or refuses is
  passed over. When no seat started the run, the result names each seat's
  last reason.
- **The commit gate goes to a check host first** (`testing/FR-1456`). With
  `ci: [first: true]` in `.gatehouse.exs`, `Gatehouse.CommitGate` sends the
  staged tree, as a commit on HEAD, to the `ci:` seats through
  `testing/FR-1455`. The host's green records the tree's pass with the seat's
  name and the commit goes on without a local step; its red records the red
  verdict and refuses the commit. A host that cannot be reached, stays busy
  past the bound or loses the connection mid-run gets one line, and the gate
  runs locally as today. Inside a shadow, under `GATEHOUSE_LOCAL_ONLY=1`, or
  with no `ci:` seat, nothing changes.
- **One command for agents** (`testing/FR-1457`). `lagrange-ci DIR GATE
  [REF]`, a script `mix gatehouse.ci.install` links into `~/.local/bin`,
  checks its arguments, enters the checkout `DIR` and runs `mix
  gatehouse.remote GATE [REF] --wait`, which sends the tree through
  `testing/FR-1455`, streams the host's output and exits with the gate's
  status, 75 when no seat took the run within the bound. The owner adds one
  permission rule for it (design D5); this change edits no permission file.
- **Lagrange's workstation takes it** (task 4.1): `ci: [first: true, seats:
  [check: [host: "gate@178.172.172.255"]]]` in `./.gatehouse.exs`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1455` to `testing/FR-1457` (added).

## Impact

- `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex`: `submit/4`,
  `ci_seats/1`, a busy result of `start/4`.
- `packages/gatehouse/lib/gatehouse/commit_gate.ex`: the check-host branch.
- `packages/gatehouse/lib/mix/tasks/gatehouse.remote.ex`: `--wait`.
- `packages/gatehouse/priv/bin/lagrange-ci` and `mix gatehouse.ci.install`
  (new).
- `packages/gatehouse/lib/gatehouse/config.ex`: the `ci:` key.
- `./.gatehouse.exs`: the `ci:` section.

## Non-Goals

- Splitting the precommit into local and host steps:
  `keep-heavy-gate-steps-off-the-workstation` (`testing/FR-1447`, approved on
  `lane/auto-1121`). That split can take its host and busy bound from this
  change once both are in main.
- The plain `mix precommit` alias: its offload of `testing/FR-1247` stays as
  it is; `CLAUDE.md` names it a dry run.
- Which remote seat finishes first (`testing/FR-1347`, `testing/FR-1445`):
  the `ci:` seats are asked in their listed order.
- Writing the workstation's seats file (`deployment/FR-484`) or any host
  role: the check host already runs `lagrange-lane-gate`.
- Claude permission files: the owner adds the rule.

## Metric

`workstation_commit_gate_local_runs`, lower: commit gates per day that ran
their steps on the workstation, from the precommit verdicts without a
`seat`. Falsified if, a week after task 4.1, more than a tenth of the
workstation's commit gates ran locally while the check host answered.

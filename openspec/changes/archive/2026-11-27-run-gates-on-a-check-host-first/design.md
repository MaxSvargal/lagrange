## Context

`Gatehouse.HeavyRun.Remote.start/4` (`testing/FR-1446`) already bundles a
tree over the newest base its seat's mirror remote holds, pipes it to
`ssh HOST lagrange-lane-gate REPO GATE [--detach]`, streams the output and
returns `{:ran, status}` or `{:refused, reason}`. `Gatehouse.CommitGate`
(`testing/FR-1344`) judges a staged tree for the `pre-commit` hook and
records its verdict in `Gatehouse.Verdicts`. The check host's entry exits 75
for a busy seat and 2 for a bundle it cannot take, and runs the gate with
`GATEHOUSE_LOCAL_ONLY=1`.

## Goals / Non-Goals

**Goals:** a commit on the workstation runs no gate step there while a check
host takes the run within the bound; one command sends any gate to the host
and can be allowed by one rule.

**Non-Goals:** those of the proposal.

## Decisions

**D1. One submit loop for every caller.** `Remote.submit(seats, root, gate,
opts)` takes the seats in order and calls `start/4` on each with `busy:
true`, under which `start/4` returns `{:busy, reason}` for an exit 75
before the seat line, so the loop can tell busy from refused; without the
option its results stay as they are, which the lander of
`land-a-green-lane-without-the-orchestrator` matches on. A round asks every seat; the first that starts
the run ends the loop with `{:ran, status, seat}` (or `{:detached, id,
seat}`). After a round with a busy seat and less than `busy_s` waited, it
prints `ci: SEAT is busy (REASON); asking again in R s (W of B s waited)`
and waits `retry_s`. A round without a busy seat, or the bound reached, ends
with `{:unavailable, ["SEAT: REASON", ...]}`. `busy_s` and `retry_s` come
from `ci:` in `.gatehouse.exs`, 600 and 30 by default; a test passes 0.
*Alternative:* a retry loop in each caller (the hook, the script). Rejected:
three loops would drift, which is how the person scripts got theirs.

**D2. The `ci:` seats.** `Remote.ci_seats(root)` is `ci: [seats: [NAME:
[host:, repo:, remote:]]]` read as `heavy: [seats:]` is, else
`Remote.seats(root)`; none under `GATEHOUSE_LOCAL_ONLY=1`. Lagrange names
the check host there, so the commit gate does not depend on the seats file
`deployment/FR-484` writes.

**D3. The commit gate's host branch.** In `CommitGate.run/3`, when no
verdict stands on the tree, `ci: [first: true]` is set, the run is not in a
shadow and `ci_seats/1` is not empty, the gate builds the commit of the
tree on HEAD (the shadow's `commit_tree/2`) and submits `precommit` for it.
`{:ran, 0, seat}` appends `%{tree:, gate: "precommit", status: "ok", seat:}`
and prints `precommit: passed on SEAT for tree T`. Any other status but 255
appends a red verdict with `failed: [%{step: "precommit", finding: "red on
SEAT (exit N); its output is above"}]` and raises, so the hook refuses the
commit as it refuses a local red. 255 (the connection lost after the start)
and `{:unavailable, reasons}` print `precommit: no check host ran tree T
(REASONS); running it here` and run the local path unchanged.

**D4. `lagrange-ci DIR GATE [REF]`.** A bash script in
`packages/gatehouse/priv/bin/`. It refuses, exit 2, any other argument
count, a gate other than `precommit`, `prepush` or `step:NAME` (NAME of
`[A-Za-z0-9_.-]`), a REF starting with `-`, and a DIR without `mix.exs` and
`.gatehouse.exs`; then `cd DIR` and `exec mix gatehouse.remote GATE [REF]
--wait`. `--wait` makes the task call `submit/4` over `ci_seats/1` (or the
`--seat` named), exit with the gate's status, and exit 75 after printing the
reasons when no seat took the run. The repository name the host sees is the
seat's `repo:` as `testing/FR-1437` derives it, so DIR is any worktree of
`lagrange` or a product. `mix gatehouse.ci.install [--bin DIR]` links
`~/.local/bin/lagrange-ci` (or `DIR/lagrange-ci`) to the script's resolved
path in the checkout it runs in, replacing an older link and refusing to
replace a file that is not a link.

**D5. The permission rule.** The owner adds, in the Claude settings the
agents run under, the allow rule `Bash(lagrange-ci:*)`. Every call has the
form

    lagrange-ci /abs/path/to/worktree precommit|prepush|step:NAME [REF]

with no `cd` before it and nothing after it, so the rule's prefix matches the
whole command and nothing else runs under it. The script passes REF to git
as one argument, never through a shell.

## Risks / Trade-offs

- [The check host's mirror lags the base's mirror] -> a fresh base gives
  exit 2 ("a bundle over a commit the mirror does not hold"); the seat counts
  as refused and the commit gate runs locally, said in one line.
- [Every commit pays an `ls-remote`, a bundle and an SSH round trip] ->
  seconds, against a local precommit of minutes on a loaded workstation.
- [The host's verdict is trusted for the workstation's commit] -> the host
  runs the same tree and gate; the verdict names its seat, so a person can
  find it.

## Forward review

### Related changes

- `detach-a-remote-gate-run-and-attach-by-id` (depends: `mix
  gatehouse.remote`, `Remote.start/4`, `testing/FR-1446`).
- `route-heavy-runs-to-every-check-host-of-the-fleet` (depends: the user
  seats file of `testing/FR-1444`, read by `ci_seats/1` without `ci:
  [seats:]`).
- `keep-heavy-gate-steps-off-the-workstation` (on `lane/auto-1121`,
  compatible): its host half can call `submit/4`.
- `run-loop-checks-on-a-check-host` (the host's seats, unchanged).
- `run-person-steps-from-a-runbook` (its `check` step can name
  `lagrange-ci`).
- `land-a-green-lane-without-the-orchestrator` (on `lane/auto-landing-1121`,
  compatible): its proof loop over `Remote.start/4` keeps its results and
  can call `submit/4` instead.

### Options

Two-way door: one `.gatehouse.exs` section and one new command; removing
`ci: [first: true]` restores today's commit gate.

### Load and time budget

Workstation per commit: one `git ls-remote`, one bundle of the lane's
commits over the base, one SSH session for the run's length. The gate's
CPU moves to the check host.

### Complexity

O(seats x rounds), rounds at most `busy_s / retry_s` + 1 (21 by default).

### Resource bounds

One `ssh` at a time per caller, one bundle file removed after each attempt,
one temporary commit object outside every branch.

### Recursion and re-entry

The host runs the gate with `GATEHOUSE_LOCAL_ONLY=1`, so `ci_seats/1` is
empty there and the host never submits again. A shadow never submits.

### Failure and degraded mode

Unreachable, busy past the bound, refused or lost: one line, then the local
gate as today. `lagrange-ci` has no local fallback; it exits 75 and the
caller decides.

### Security and tenancy

The tree goes over SSH to a host the owner cleared for checks (standing
permission 18); no secret is sent. The script runs only `mix gatehouse.remote`
in the named checkout.

### Public interface

New: `Remote.submit/4`, `Remote.ci_seats/1`, `ci:` settings, `mix
gatehouse.remote --wait`, `lagrange-ci`, `mix gatehouse.ci.install`.
Changed: `Remote.start/4` takes `busy: true`; without it, nothing changes.

### Observability

The verdict row's `seat`; the `ci:` wait lines in the commit log
`.git/gatehouse-commit.log`.

### Second and third step

`keep-heavy-gate-steps-off-the-workstation` keeps compile and format local
and sends the rest through `submit/4`; a second check host is one more `ci:`
seat.

### Grounding

`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:290`,
`packages/gatehouse/lib/gatehouse/commit_gate.ex:24`,
`packages/gatehouse/priv/githooks/pre-commit:142`.

## Reuse record

- `Remote.start/4`, its bundle and stream (`testing/FR-1446`): reused.
- `CommitGate`'s `commit_tree/2` and `Gatehouse.Verdicts.record/2`: reused.
- `Remote.seats/1` and the seat shape (`testing/FR-1437`): reused for the
  `ci:` seats.
- `Gatehouse.Seat`'s link-into-home pattern: reused for the install.
- Candidates not taken: `Gatehouse.GateSlot.Offload` (the alias path, no
  compiled code), `Gatehouse.HeavyRun.Queue` (local tickets, not a remote
  seat).

## Enforcement

The rule is enforced by the code path: the `pre-commit` hook already runs
`CommitGate` for every actor's commit, and the host branch is inside it.

## Why

Most of the loop host's gate time goes to reds that no coder turn can
move. MEASURED 2026-11-17 on the dev1 loop host, from the loop database's
events of the last 24 hours:

- Lagrange loop gate runs: 194 green (17.5 h of gate wall time), 94 red
  (29.8 h) and 12 that ended at the gate time cap with exit 75 (12.6 h).
  71% of the gate wall time went to red or capped runs.
- RESHER loop gate runs: 54, none green (20.2 h). 37 of them were red only
  because a contract check could not find a browser binary
  (`requires:chrome - the environment does not provide the required
  chrome`, exit 3) for changes the lane did not touch. The host was fixed
  around 12:30 MSK by putting chromium on PATH.
- Coder turns: 252, of which 181 made no edit (55 h of 105 h of turn wall
  time).
- In 58 of the last 400 Lagrange gate logs the only failing step was
  `registries` over its memory baseline (`registries peaked at 197 MB
  against its baseline of 17 MB; mix gatehouse.memory --write accepts
  it`). The loop's check recorded these as "the gate failed (exit 1) and
  named no finding" (28 such checks in 24 h), so the coder got no finding
  to act on and the watch asked for another turn. Only a person may raise
  a baseline.
- One RESHER loop ran precommit on the same commit `d5636d2` six times in
  17 minutes (12:11 to 12:28), each red.

Each of these reds is one of three kinds: a red only a person can clear,
a red the check could not name, or a red the machine produced and a rerun
on the same tree reproduces. None of them is the coder's to fix, and the
loop spends gates and turns on them anyway. The evidence and its reading
against the code are in design.md, `## Evidence`.

## What Changes

- **A red carries its owner** (`gates/FR-035`). A gate step's result says
  whether an agent or a person clears it. The memory hold of
  `verification/FR-905` ends the step failed, owned by a person, with the
  measured value and the command that accepts it, and `--json` prints the
  step's line again after the hold, so a reader of the JSON lines sees the
  red the summary reports.
- **A person-owned red parks at once** (`coding-loop/FR-524`). A check
  whose only reds are person-owned parks the task with one ask naming the
  step, the measured value and the command, before any coder turn, and
  sends no coder a finding it cannot clear.
- **A red that names no finding is classified** (`coding-loop/FR-525`).
  When the JSON lines name no failing step, the check reads the gate's
  summary line (`precommit: N failed, M skipped: <steps>`) and names those
  steps; a compile failure is a `compile` finding; any other unnamed red is
  a harness fault the runner parks on, not a coder's finding.
- **No gate reruns on an unchanged tree** (`coding-loop/FR-526`). Each
  `gate_run` event records its tree, base and environment fingerprint. A
  check on a tree, base and fingerprint that already hold a red verdict
  reuses that verdict instead of running the gate, and a task whose stalled
  run ended on that same verdict parks with one ask instead of starting
  another coder turn.
- **A missing capability on an untouched change warns** (`verification/FR-1309`).
  The platform contract verifier, run for a gate with a base, reports a
  change it cannot grade on this host only for a missing capability as a
  warning when the diff touches neither the change nor anything its
  contract names, and exits 0 for it.
- **Gate time by outcome, every day** (`coding-loop/FR-527`). The watch's
  daily pass records the previous day's gate wall time by outcome (green,
  red by owner, harness fault, capped) and the share of coder turns that
  made no edit, and `mix lagrange.loop status` prints it.

## Non-Goals

- Changing how a memory peak is measured or bounded. The in-flight change
  `judge-tests-by-work-not-host-speed` moves the peak to the largest heap
  after a garbage collection, and `gates/FR-024`
  (`fix-seven-loop-and-lane-gaps-found-on-1116`) confirms a peak under
  load; this change only says who owns the red that remains.
- Letting an agent raise a baseline, or accepting a person-owned red
  without a person.
- Editing RESHER's own contract checker. RESHER's red came from its own
  `mix resher.contract.verify`; the rule lands in the platform verifier,
  and RESHER takes it when it moves to that verifier (design D6).
- Retrying exit 75 runs differently. A capped or environment run is never
  reused as a red verdict; its waits stay those of `testing/FR-1059`.
- A dashboard. The figures are one event and one status line.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: a person-owned red parks at once; an unnamed red is
  classified from the summary; a red verdict on an unchanged tree, base and
  environment is reused; the watch reports gate time by outcome each day.
- `gates`: a step's red carries its owner, and the memory hold's red is
  printed as a JSON line owned by a person.
- `verification`: the contract verifier, run for a gate, warns on a change
  it cannot grade only for a missing capability when the diff does not
  touch it.

## Impact

- `packages/gatehouse`: `Gatehouse.Gates` (the memory hold and the
  summary), `Gatehouse.Result`, `Mix.Tasks.Gatehouse.Run` (the JSON line's
  `owner`).
- `packages/lagrange_loop`: `Lagrange.Loop.Gate` (parse), `Lagrange.Loop.Runner`
  (judge, start check, `gate_run` event), `Lagrange.Loop.Watch` (daily pass),
  `Lagrange.Loop.Status` (the status line).
- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.AshVerify` and its
  Mix task (`--base`).
- Products: the owner arrives with a product's next gatehouse release; until
  then the summary line of `coding-loop/FR-525` names the step, owned by
  the agent.

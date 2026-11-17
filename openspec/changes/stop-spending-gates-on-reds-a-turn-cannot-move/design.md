## Context

See proposal.md, "Why", for the figures. This section reads them against
the code on `server/main` at `e01dbc732`.

## Evidence

MEASURED 2026-11-17 on the dev1 loop host, loop database events of the
last 24 hours (the figures in proposal.md, "Why"). What the code says
about each:

1. **The memory red the check could not name.** `mix gatehouse.run
   --json` prints a step's JSON line as the step lands
   (`Mix.Tasks.Gatehouse.Run`, `on_result: &print/1`). The memory hold of
   `verification/FR-905` runs later, in `close/4` of `Gatehouse.Gates`,
   where `held/2` turns a passed step over its bound into `:failed`. No
   JSON line follows, so the JSON says `passed` while the summary says
   `precommit: 1 failed, 0 skipped: registries` and the exit is 1.
   `Lagrange.Loop.Gate.parse/2` sees no failing step and writes its one
   generic finding, "the gate failed (exit 1) and named no finding; its
   last 20 lines". The coder gets a red with nothing to fix, and only a
   person may raise the baseline (`mix gatehouse.memory --write`).
2. **The same commit six times.** `start_check/2` of
   `Lagrange.Loop.Runner` reuses the last check only while it is in the
   run's memory (`last_check`), and every park sets `last_check: nil`.
   The next task's start check, or a new loop for the same change, runs
   the gate again on the same tree. This is the likely reading of the six
   red precommits on `d5636d2` in 17 minutes; the events show the reruns,
   not which path took each.
3. **The browser red.** RESHER's precommit runs RESHER's own contract
   checker (`ResherGates.ContractVerify`, `mix resher.contract.verify`)
   over its changes, and a missing `chrome` makes it exit 3 for any
   change that requires it, touched or not. Until chromium was put on
   PATH every RESHER gate was red; a rerun on the same tree and the same
   PATH could only reproduce it.
4. **Turns with no edit.** 181 of 252 turns made no edit. Each was
   followed by a full gate run on the unchanged tree before `ladder/8`
   stalled it as "the turn moved no line".

## Existing requirements this change extends

- `coding-loop/FR-003` (the check after each turn) and `coding-loop/FR-264`
  (a red with no finding carries the output's tail): FR-525 keeps the tail
  and adds the classification before it.
- `coding-loop/FR-265` (one `gate_run` event per gate run): FR-526 and
  FR-527 add fields to that event; the event stays one per run.
- `coding-loop/FR-033` S5 (no check again on the same tree inside one
  session's batch): FR-526 makes the same rule hold across parks, tasks
  and loops, and for red verdicts.
- `coding-loop/FR-476` to `coding-loop/FR-479` (a stalled change waits for
  its base to move): FR-526 S5 is the task-level form of the same wait.
- `coding-loop/FR-484` (the daily adherence pass): FR-527 adds a second
  daily pass of the same shape.
- `testing/FR-1059` (exit 75 and environment kinds, in
  `keep-lanes-from-filling-the-disk`): FR-525 adds the kind `harness`.
- `verification/FR-905` (the memory bound): FR-035 says who owns its red.
  `gates/FR-024` (`fix-seven-loop-and-lane-gaps-found-on-1116`) and the
  in-flight `judge-tests-by-work-not-host-speed` change how a peak is
  measured; this change does not.
- `verification/FR-1078` and `verification/FR-1079`
  (`move-the-ash-contract-verifier-into-the-framework`, whose verifier
  code is on `main`): FR-1309 adds one exit rule under `--base`.

## Goals / Non-Goals

**Goals:**

- No coder turn and no gate run is spent on a red that only a person, the
  machine or nothing can move.
- Every red check names a step, or says it is the harness's.
- One figure a day says where the gate time went.

**Non-Goals:**

- A new store or table: the figures are fields of existing events.
- Reclassifying the host verdict stream of `act-on-every-red-verdict-at-once`.

## Decisions

### D1 - the owner travels with the step result, not with a message pattern

`Gatehouse.Result` gets `owner: :agent | :person` (default `:agent`). A
step's fix gets one more kind, `{:person, command}`, which `fix_text/1`
prints as "a person runs `command`" and which makes a failed result
`:person`. `held/2` sets the held result's fix to `{:person, "mix
gatehouse.memory --write"}`. Alternative: have the loop match the text
"`mix gatehouse.memory --write` accepts it". Rejected: a second product
or a reworded message would silently turn it back into an agent's red.

### D2 - the held results are printed again

`close/4` calls the run's `on_result` once more for each result whose
status `held/2` changed, so `--json` prints a second line for that step.
`Lagrange.Loop.Gate.parse/2` keeps the last line per step name.
Alternative: apply the hold before the first print. Rejected: the peak is
known only when the step's process has ended, and moving the hold earlier
would delay every step's line by the slowest step's measurement.

### D3 - the summary line is the fallback, the compile marker second, the harness last

`parse/2` reads, in order: failing JSON lines; else the summary line
`^(\w+): (\d+) failed, (\d+) skipped: (.+)$` and, for each named step, the
block the gate printed after `STEP failed:` up to the next blank line;
else a compile failure (`== Compilation error`, `(CompileError)`, `could
not compile dependency`) as step `compile`; else environment `:harness`.
The summary owner is `:agent`: it carries no owner, and a product on an
older gatehouse release gets the step name now and the owner with its
next release. The harness kind reuses the environment path of `judge/8`,
so the runner parks `waiting` without a repair, with `machine/2`'s text
naming the log and the output's last line.

### D4 - the environment fingerprint

`Gatehouse.Environment.fingerprint/1` hashes the OTP release, the Elixir
version, the system architecture, the PATH value, each PATH directory's
modification time, and the gate environment the loop passes minus the
per-run names (`LANE`, `CHANGE`, `TASK`, the model, the effort and the run
id). Putting chromium on PATH changes either the PATH value or a PATH
directory's time, so the RESHER case reruns once after the fix. A check
on a profile's `verify_host` runs elsewhere and has no local fingerprint:
it is never reused. Alternative: the test fingerprint of `testing/FR-1179`
(`tie-a-recorded-test-pass-to-the-lane-environment`, a draft not on
`main`). It covers the shell only; when it lands, D4 adopts its inputs
as a subset rather than keeping two hashes.

### D5 - the reuse key is read from the loop database

The runner reads the newest `gate_run` of the change and gate whose
`tree`, `base` and `env` equal the current ones. Reuse applies only to a
red with an exit other than 75; a green is not reused here (green skips
stay with `testing/FR-1113`). The stall rule of FR-526 S5 reads the
task's last run: when it ended `stalled` and its last check is the reused
`gate_run`, the task parks with one ask keyed `red-unmoved:<change>:<task>`.

### D6 - the contract warning belongs to the platform verifier

The red RESHER saw came from RESHER's own checker, which Lagrange does not
edit. The rule is the platform contract-verify runner's:
`mix gatehouse.openspec.ash_verify --base REF` reads the diff by
`Gatehouse.Base.changes/2` and the module sources by
`Module.__info__(:compile)[:source]`. RESHER gets it when its contract
step moves to the platform verifier (owner rule of 2026-11-15, platform
tools over custom); that move is RESHER's own change. Until then FR-526
limits the RESHER reruns to one per tree, base and environment.

### D7 - the daily figures

`gate_spend` is one event per repository and UTC day, written by a pass of
`Lagrange.Loop.Watch` shaped like `prompt_adherence/2` (a marker event
keeps it to once a day). `Lagrange.Loop.Status.gate_spend/1` is a pure
function over the day's `gate_run` and `turn` events (`turn` already
records `edited` and `wall_ms`). `status` prints the newest one.

### Reuse record

- `Lagrange.Loop.Gate.parse/2`: extended (D2, D3), not replaced.
- The environment kinds of `testing/FR-1059` and the runner's park on
  them: reused for `harness`.
- `Lagrange.Loop.Runner.start_check/2` and `last_check`: kept; D5 adds the
  database lookup behind it.
- `Lagrange.Loop.Stalls` (`coding-loop/FR-476`): its base-moved test is
  the model for S5; not called, since it works per change and S5 per task.
- `Lagrange.Loop.Watch.prompt_adherence/2` and `Lagrange.Loop.Status.adherence/1`:
  the shape D7 copies.
- `Lagrange.Loop.Inbox.open/2` with a `key`: the one-item rule of FR-524
  and FR-526.
- `Lagrange.Loop.VerdictClass` (`coding-loop/FR-354`): classifies host
  verdict rows into `env`, `load` and `code`. Not adopted: it reads the
  host stream's reports, not a loop check, and has no owner.
- `Gatehouse.Gates.held/2`, `report/2` and `fix_text/1`: extended (D1, D2).
- `Gatehouse.Base.changes/2` and `Gatehouse.OpenSpec.AshVerify`'s
  `capabilities/2`: reused by D6.
- `Worktree.snapshot_tree/1`: the tree of the key.

### Enforcement

Each requirement is enforced by its scenarios, listed in `contract.yaml`
and run by the package suites in `prepush`. FR-525's "no check carries
'named no finding'" is held by a test that greps `packages/lagrange_loop/lib`
for the phrase and fails on a match.

### Split

The change fits one lane of five groups. If it runs over its budget, group
5 (FR-1309, `gatehouse_openspec` only) and group 4 (FR-527) leave as their
own changes, `warn-on-a-contract-the-diff-does-not-touch` and
`report-gate-time-by-outcome-each-day`; groups 1 to 3 depend on each other
(owner, parse, reuse) and stay together.

## Risks / Trade-offs

- [A product's gate prints no summary line in this shape] -> its unnamed
  reds become harness parks instead of coder turns. Mitigation: the park
  names the log, and the daily `harness` hours make the count visible.
- [A PATH directory's time changes for an unrelated install] -> one extra
  gate run on the same tree. Accepted: it is a rerun, never a wrong reuse.
- [A reused red hides a flake] -> a flaky red on T, B and F is not
  retried. Mitigation: a flake is a red with an agent's finding, so the
  coder's next edit moves the tree; a stalled task's ask names the log for
  a person to rerun.
- [A person-owned red caused by the diff] -> the task waits on a person
  for what the coder made heavier. Accepted: the ask names the measured
  value, and the person may answer to send it to the coder.

## Migration Plan

No data migration: the new fields are added to new events; old events
count by their exit (FR-527 S3). Rollback is a revert; the extra event
fields are ignored by older code.

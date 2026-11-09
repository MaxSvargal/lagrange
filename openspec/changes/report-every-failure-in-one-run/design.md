## Context

The gate decides, per run, whether to show one failure or all of them, and
what it records about the run. Today the first is a flag (`GATEHOUSE_KEEP_GOING`)
nobody sets on the machines where rounds are dear, and the second is a log a
person reads. The loop reads the gate's `--json` step lines
(`Lagrange.Loop.Gate.parse/2`) and gives the coder the blocking findings; it
counts a repair every time a check fails again after a coder turn.

Related changes, and what each leaves to this one:

- `speed-up-the-dev-loop` (`testing/FR-1073`): the stop rule and its escape.
  D1 narrows the rule by environment, with a new requirement.
- `spend-fewer-heavy-runs` (`testing/FR-1006`): the alone-rerun and the
  `passes alone` wording. D4 classifies on that rerun, with the same words.
- `keep-one-flake-ledger-and-owned-quarantines` (`testing/FR-1083` to
  `FR-1085`): the event, the owned quarantine, the landing rule. D4 reuses the
  event and finds the owner the tag needs.
- `name-the-load-flakes-and-fix-them-at-their-causes` (`testing/FR-1047`):
  `mix gatehouse.flake` on demand. D3 is the scheduled form on a reference run.
- `run-every-gate-in-one-reference-environment` (`GATEHOUSE_REFERENCE`):
  the marker that turns on D1 and D3. Its `gates/FR-018` names the keyless
  full run of `gates/FR-010` as the daily run and adds no nightly run.
- `turn-each-fixed-failure-into-a-guard` (same series): reads the kept
  reports of D2 as its history of failure classes.

### Measurements

None. The rounds on `dev1` are the reported evidence in the proposal. Task
6.1 reads the loop's repair events and the first reference runs' reports and
writes `MEASURED` rows in `docs/agents/measurements.md`.

### Reuse record

| Need | Existing piece | What this change adds |
|---|---|---|
| Stop or keep going | `Lanes` (`keep_going` option, `GATEHOUSE_KEEP_GOING`, the `:atomics` stop flag) | the mode comes from the loop and reference markers as well |
| A step's findings for the loop | `Lagrange.Loop.Gate.parse/2` (step lines, `step_findings`) | the report's path line and its entries |
| The seed of a failed lane and the rerun alone | `SuiteChecks.seeded_runs`, `testing/FR-079`, `testing/FR-1006` | the configuration of the failing run, kept in the rerun |
| A flake event keyed by test | `testing/FR-1083` (`Flake`, `Store.record`) | one call, no new store |
| An open owner | `testing/FR-1084` (archived-owner refusal) | a lookup of the open change that names the file |
| Test key form | `testing/FR-1083` (80 bytes, hash form) | used as is |
| Repair count | `Lagrange.Loop.Runner` (`a.repairs`, `config[:repairs]`) | the strict-subset rule |
| Database facts | the kit's tuned server (`fsync` off, superuser) | `LagrangeTestKit.Database.describe/1`, `SHOW` of four settings |
| Machine facts | `System.schedulers_online/0`, `:erlang.system_info/1` | read at report time |

Candidates looked at and not taken: appending to the lanes' per-lane logs
(a machine-readable record belongs in one file, not in text a loop parses);
writing the report as a git note (the full-run note is per head; this record
is per run on a worktree and must not leave it); a new event type in the
journal (the journal is for lessons; D2's history is what it can read).

## Decisions

### D1. The mode is decided once, from the environment

`Gatehouse.Tests.Lanes` reads the keep-going option, then
`GATEHOUSE_KEEP_GOING` (`"0"` forces the stop, `"1"` forces going on), then
whether `GATEHOUSE_LOOP` or `GATEHOUSE_REFERENCE` is `"1"`, and otherwise
stops. The same function is used where the gate decides to start a step: a
step with a failed prerequisite is `not_run`, named, in every mode; a step
without one starts in keep-going mode. The `environment` end is unchanged:
it comes before any lane (`testing/FR-1059`), so nothing here runs on a
machine that cannot run.

Alternatives: make keep-going the default everywhere (a person with one
broken file waits for the whole suite; rejected, the owner's rule is
experience first); a flag on `mix gatehouse.run` only (a loop run goes
through `Lagrange.Loop.Gate.check/4`, which already sets `GATEHOUSE_LOOP`,
so the variable reaches it with no change to the loop's call).

### D2. One report module, written at the end of every run, from data the run already holds

`Gatehouse.FailureReport.build/1` takes the run's lane results (name, app,
status, failing tests with seeds), the not-run list, the mode and the machine
facts, and returns a map; `write/2` encodes it with `JSON`, writes it to a
temp file in `tmp/gatehouse/`, renames it over `failures.json`, copies it to
`failures/<UTC time>-<tree hash>.json` and removes all but the newest twenty
by name. Rename makes a reader see the old or the new file whole. The
seed of a lane is the seed ExUnit printed for it (`Randomized with seed N`),
read where `Lanes` already reads the lane's log for the failing file list;
the test key is the key `Gatehouse.Tests.Flake` already builds. The database
settings come from `LagrangeTestKit.Database.describe/1` on a server the run
used, by four `SHOW` statements, and are absent when the run used none.

`tmp/` is ignored by git (`/tmp/`), so the report never reaches a commit, and
a worktree has its own, so two lanes do not share a history. The twenty
reports are the history that `turn-each-fixed-failure-into-a-guard` reads:
a failure class present in report *n* and absent in report *n+1* of one
worktree is a fixed class.

Alternative: print the report only (a loop would parse text); keep it in a
global store (two lanes would write one file).

### D3. The variants are positions in the same N runs

`Tests.Repeat.packages/4` already takes `runs`. With the reference or nightly
marker, run *i* (counting from 0) takes variant `rem(i, 2)`: the small
configuration (`ELIXIR_ERL_OPTIONS=+S 2:2`, `--max-cases 2`) or the full one
(online schedulers, `--max-cases` of twice that). The cost does not change.
`SuiteChecks.differing/1` compares outcomes across all runs, so a test that is
steady on 2 and racy on 16 now differs; the report names the variant of the
failing run, and the rerun of `testing/FR-079` takes both the seed and the
variant. Alternative: a full grid of seeds and variants (cost multiplied);
rejected until the run's measured duration (task 6.1) shows room.

### D4. Class comes from a rerun, owner from the open changes

The class rule is the one rerun `testing/FR-1006` already makes, with the
failing run's seed and variant added to it: passes on every rerun is `flake`,
fails on any is `fail`. The step is `warned` for flakes (`FR-1006` says so).
The owner is the first open change, in name order, whose `tasks.md` names the
test's file path; `openspec/changes/archive/` is not read. `null` is a
fact the report states; the loop acts on it (D5). The tag line is text in
the report. Writing it into the test is a lane's work, so no gate step
changes a tracked file.

### D5. The loop spends a repair only when the failing set did not shrink

`Gate.check/4` returns `failing_keys`: the sorted `fail` keys of the report,
or the step findings' `{step, file}` pairs when the report cannot be read.
`Runner.repair/6` compares the keys of the check before the coder turn with
those after: a strict subset leaves `a.repairs` as it was. Each round still
increments `rounds` for the log, and the lane's total of turns stays bounded
by the existing turn limit, so the free rounds end: a strictly shrinking
finite set cannot shrink forever. Alternative: raise the repair limit; it
buys more rounds for a lane that is stuck and for one that progresses alike.

## Enforcement mechanism

- Mode and report: tests of `Lanes` and `FailureReport` under both markers;
  the report's schema is checked by one test that reads a real report from a
  fixture run, so a field that is renamed breaks it.
- Class: the rerun is `FR-1006`'s; the test asserts the report's class and
  the single event.
- The loop: `Runner` tests with a fake check that returns scripted failing
  sets, so the free-round rule is graded without a gate.
- Drift: `Gate.parse/2` and the report's reader share one decode function, and
  a test feeds the report of a real fixture run to `Gate`, so the two sides
  cannot disagree about a field name.

## Risks / Trade-offs

- A keep-going run costs the whole suite when the first lane fails. On a
  reference host that is the point; in a loop it spends the lane's gate time
  once per round instead of several rounds. The proposal's metric watches it.
- The strict-subset rule could let a lane that swaps one failure for another
  of equal count loop; it does not, because equal size is not a strict
  subset, and the turn limit bounds any case the rule misses.
- The owner lookup reads every open change's `tasks.md` by file path; a path
  named in many changes yields the first by name, which may not be the right
  owner. The report names the choice so a person can correct it.

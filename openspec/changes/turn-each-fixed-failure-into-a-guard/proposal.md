## Why

The first server `prepush` on `dev1` (Ubuntu, 16 cpu, PostgreSQL 18) took
several 25-minute rounds to go green on 2026-11-07, while the Mac was green
throughout. Two sibling drafts remove the machine (`run-every-gate-in-one-
reference-environment`) and the one-failure-per-round view
(`report-every-failure-in-one-run`). What is left is how a failure, once
seen, is fixed:

- **Fixes went file by file, not by class.** One migration's unregistered
  `@contraction` was fixed; two more migrations failed the next run, and the
  next. Each round fixed the instance the gate named and left the class.
- **Rules landed on a tree that violated them.** `precommit` runs a source
  rule on the diff only (`testing/FR-053`), so new rules (`test_put_env`,
  `OneGitCallSite`) merged while the tree held hits, and the hits surfaced
  later on another machine. `verification/FR-1157` (in
  `route-each-task-to-the-platforms-command`) makes a rule change run on the
  whole tree; it does not make a fix to a failure add a rule.
- **A fix leaves no trace that the class existed.** The lane that fixed the
  contraction closed with the migration edited and nothing in the tree that
  would fail a fourth migration with the same flaw.
- **The journal groups by exact signature.** `learn-from-each-incident`
  (`openspec/changes/archive/2026-11-15-learn-from-each-incident/specs/verification/spec.md:3`,
  `verification/FR-1013`, `FR-1015`) promotes a signature after three rows;
  a signature is the step and the first error line with numbers and paths
  scrubbed, so three migrations give three signatures that differ in a file
  name, and none reaches three.

The recorded rounds are the owner's report from the run; none is a `MEASURED`
row (task 6.1 records what the kept reports show).

## What Changes

- **A class has a key** (`verification/FR-1167`). `Gatehouse.Lessons.class_key/1`
  masks the file names, module names and quoted spans a signature still holds,
  so three migrations with one flaw are one class. The journal promotes a
  class after three rows in 14 days. No stored column changes; the key is
  derived.
- **A lane that clears a class leaves a record** (`verification/FR-1168`).
  `mix gatehouse.handback` reads the lane's kept failure reports
  (`gates/FR-020`), finds the classes that failed earlier and not in the
  latest, and refuses the lane unless a commit carries `Failure-class:`,
  `Swept:` and `Sites:` for each, with every site found also fixed.
- **A record has a guard or a reason** (`verification/FR-1169`). `Guard:` names
  a source rule, a gate step or a test the lane added or extended;
  `No-guard:` names an SCR or gives a reason of at least 40 characters. The
  hand-back refuses neither-nor, and refuses a ceiling row that excuses the
  guard's hits.
- **A guard must fail on the defect** (`verification/FR-1170`). The hand-back
  runs the guard on a copy of the merged tree with the fix's files put back to
  the base, and requires it to fail naming the class.
- **Recurrence is counted** (`verification/FR-1171`). The weekly report
  (`mix gatehouse.metrics`) lists classes fixed, guarded, unguarded with
  reason, and recurred after a guard.

## Already Covered, Not Repeated

- `learn-from-each-incident` (approved; `verification/FR-1013` to `FR-1018`)
  owns the journal, the ledger, the weekly cap of printed drafts and the
  `guarded` status a change writes at archive (`FR-1016`, which needs a
  requirement id). This change adds the class key over the signature and the
  lane-level record for a fix that adds no requirement. A change that does
  add one still uses `FR-1016`.
- `route-each-task-to-the-platforms-command` (`lane/task-routing`,
  `verification/FR-1157`) makes a diff that changes a rule run that rule on
  the whole tree. This change relies on it for a rule guard and restates
  nothing: the sweep of a rule guard is that run.
- `hand-back-a-lane-after-a-trial-merge` (`testing/FR-1034`) and
  `fit-every-package-under-its-complexity-ceiling` (`coding-loop/FR-208`) own
  the hand-back and its first refusal on a worse limit. This change adds a
  second refusal beside it, run after the whole-tree checks pass.
- `report-every-failure-in-one-run` (`gates/FR-020`) writes the failure
  reports this change reads. It carries the `signature` of each failure for
  this purpose.
- `report-cost-speed-and-quality-each-week` (`verification/FR-1133`) owns the
  weekly report; this change adds one section.
- `docs/agents/testing-evidence.md` owns the fault-injection record of a
  ticked task and the `# guards: <sha>, <defect>` line of a regression test.
  A guard that is a test uses that line; the record here is for a fix made
  outside a task.
- `keep-one-flake-ledger-and-owned-quarantines` owns flakes; a `flake` class
  in a report is not a class here.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1167` to `verification/FR-1171`. Ids
  were allocated 2026-11-07 above the highest id any local branch holds.

## Non-Goals

- Writing the guard for the lane. The lane writes it; the hand-back checks it.
- Guarding every failure. A failure whose class cleared with no commit of the
  lane (a flaky network, a fixed fixture of another lane) is not the lane's.
- Rewriting history to add trailers. The record is in the lane's commits as
  written; a missing one is added in a new commit.
- A new store. The key is derived and the record is in the commits; the ledger
  and journal keep their six columns.
- Checking that a guard is the best guard. It must exist, be the lane's, fail
  on the defect and cover the sites found.

## Assumptions

- `learn-from-each-incident` has not landed on `lane/land-2`; its text was read
  from its change directory, and tasks that edit `Gatehouse.Lessons` wait for it.
- `report-every-failure-in-one-run` lands first; its reports carry `signature`
  and are kept per worktree.
- `mix gatehouse.handback` can run a source rule, a gate step or a test file on
  a throwaway copy of the merged tree (`Gatehouse.Handback` already makes one).

## Impact

- `packages/gatehouse`: `Gatehouse.Lessons.class_key/1`,
  `Gatehouse.Handback` (the record check and the guard proof),
  `Gatehouse.FailureRecord` (new, the trailer parser).
- `packages/gatehouse_openspec`: the metrics section and the
  `lagrange-lane-protocol` skill's paragraph on the record.
- `docs/agents/gates.md`: one paragraph on the record.

## Metric

- Failure classes that failed again after a guard: not measured yet. Target:
  0 per month, because a guard is proven to fail on the defect.
- Gate rounds spent on one class: 2026-11-07, three rounds for the
  `@contraction` class, reported and not measured. Target: one, because the
  sweep fixes every site and the guard fails the next one at `precommit`.
- Classes cleared with neither guard nor reason: target 0, held by the
  hand-back.

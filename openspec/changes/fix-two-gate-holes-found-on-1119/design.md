## Context

- `packages/gatehouse/priv/githooks/pre-push` (the hook of
  `testing/FR-1190`, named by `core.hooksPath`) runs, for a main push,
  `mix gatehouse.passed prepush SHA` for each pushed head and nothing
  else. `mix prepush` includes `openspec.check`, whose whole-tree checks
  include `openspec.ids.check` (`Gatehouse.OpenSpec.Ids`) and
  `openspec.status.check` (`Gatehouse.OpenSpec.Status`). A pass can also
  arrive by import from another host (`Gatehouse.PassImport`; the main
  checkout's `_build/prepush.passed` holds many rows `from:dev1@...`), and
  a spec check with `paths:` passes on its content key
  (`testing/FR-1290`). Yet `main` at `b335cd8f8` fails both checks. The
  path that let it through is not known.
- origin has two push URLs, GitHub first, then the dev server mirror.
  A refusal must come before either URL takes the push, so it belongs in
  `pre-push`, which runs before any ref moves.
- `packages/gatehouse/test/test_helper.exs` already deletes
  `GATEHOUSE_HOST_HEAVY_RUNS` and `GATEHOUSE_HOST_HEAVY_PORT` one by one.
  Every package's helper reaches `Gatehouse.Tests.Recorder.attach/0`,
  directly or through `LagrangeTestKit.start_platform`
  (`lagrange_test_kit.ex:616`). `Gatehouse.Base` reads `GATEHOUSE_BASE`
  at call time, so a test that builds its own repository sees the
  caller's base.

## Goals / Non-Goals

**Goals:**
- `main` cannot take a tree whose ids or statuses fail, whatever the pass
  record says.
- A suite's result does not depend on the gate or loop variables of the
  shell that started it.

**Non-Goals:**
- Fixing the findings now on `main` (lane `hosting-base-findings`).
- Running the whole prepush in the hook again (`testing/FR-1190` keeps
  that cost out of a push on purpose).
- A pre-receive hook on the mirror (row 6 of the standing permissions
  covers pushes to it, not its hooks; and a refusal there after GitHub
  took the push would split the two remotes).

## Decisions

### D1: check the pushed commit, not the working tree

`mix gatehouse.openspec.tree_check SHA` extracts `openspec/` of SHA with
`git archive SHA openspec | tar -x -C TMP` into a temp directory and runs
`Gatehouse.OpenSpec.Ids.collisions/1` and the status findings of
`Gatehouse.OpenSpec.Status` on `Gatehouse.OpenSpec.Tree.load(TMP)`. Both
are whole-tree reads already; only the root changes. The hook calls it
after `mix gatehouse.passed`, so the cheap pass read still fails first.
The task reuses the printers of the two tasks, so findings read the same.

Alternative: `--rev SHA` on `ids` and `status`. Rejected for the hook:
two calls, two temp trees. The task may call them so if their code makes
that simpler.

### D2: the root cause is measured, then guarded where it is

Task 1.1 reads the reflog of the mirror and GitHub's push events for the
commits that brought `c6291cbc9` and the second FR-1378 claim to `main`,
and the prepush rows of those trees, to name the path: an imported pass,
a content-key skip, a push without the hook, or a finding classed as the
base's. The hook check of D1 stands whatever the answer; when the answer
is a gate bug, task 1.1 writes it as a finding for its own change rather
than fixing it here.

### D3: clear by prefix, keep by list

`Gatehouse.Tests.CallerEnv.clear/0` deletes every `GATEHOUSE_` and
`LAGRANGE_LOOP_` variable not in its list `@kept`, and
`Gatehouse.Tests.Recorder.attach/0` calls it first. The list starts as
the names the gate's suite runners put into a suite's environment:
`GATEHOUSE_TEST_PASSES`, `GATEHOUSE_TEST_CASES`, `GATEHOUSE_TEST_LANES`,
`GATEHOUSE_TEST_PARTITIONS`, `GATEHOUSE_TIER_SCENARIOS`, `GATEHOUSE_TIERS`,
`GATEHOUSE_MUTANT`, `GATEHOUSE_MUTANT_CATCH`, `GATEHOUSE_SCRATCH_PROJECT`,
`GATEHOUSE_HEAP_CAP`, `GATEHOUSE_VM_CEILING`, `GATEHOUSE_VM_SCHEDULERS`,
`GATEHOUSE_CLOSURE`, `GATEHOUSE_MACHINE_SLOT` and the heavy-run handle
the gate hands a suite. Task 2.2 settles it from the code: the list test
(S3) collects each `{"GATEHOUSE_...", _}` and `{"LAGRANGE_LOOP_...", _}`
tuple in the env arguments of `Gatehouse.Tests.Lanes`,
`Gatehouse.Mutation.Runner`, `Gatehouse.Tests.ReachReplay` and
`Gatehouse.Tests.Risk`, and of any other module that starts `mix test`.
`LAGRANGE_PREPUSH` and `LAGRANGE_TEST_*` have other prefixes and stay.
The two deletes in the gatehouse helper move into the clear.

Alternative: a list of names to delete. Rejected: the gate reads more
than forty `GATEHOUSE_` names, and a new one would leak until someone
saw a red suite.

## Risks / Trade-offs

- [A test relies on a variable the caller sets] → it fails once; it
  then sets the variable itself, as the requirement says. Task 2.2 runs
  every package's suite with the variables set to find these.
- [`LAGRANGE_LOOP_DATABASE_URL` cleared in the loop's own suite] → the
  test database comes from `config/test.exs`, read before the helper
  runs; task 2.2 confirms it.
- [A main push gets slower] → one archive of `openspec/` and two tree
  reads; task 2.1 measures it.

## Migration Plan

None for data. The hook is a file of `packages/gatehouse/priv/githooks`,
so every clone takes it with the merge. Rollback: revert the commits.

## Open Questions

- Write the hook check as an SCR to `testing/FR-1190` instead of a new
  requirement? Recommended: a new requirement; `testing/FR-1190`'s text
  stays true, and its tasks are all ticked.
- Clear by prefix with a kept list (D3) or delete a named list?
  Recommended: by prefix with the kept list.

### Reuse record

- `Gatehouse.OpenSpec.Ids.collisions/1` and `Gatehouse.OpenSpec.Tree.load/1`:
  reused on the extracted tree.
- The status findings of `Gatehouse.OpenSpec.Status` (no `--fix`): reused.
- The `pre-push` hook of `testing/FR-1190`: extended by one call.
- `Gatehouse.Tests.Recorder.attach/0`: the one place every suite reaches;
  the clear goes there instead of 25 helpers.
- `Gatehouse.PassImport`: checked; not changed, because D1 makes the
  record no longer the only guard.

## Forward review

### Related changes

- `stabilize-the-loop-and-main-gate` (approved): `testing/FR-1190`, the
  hook extended here.
- `catch-landing-failures` (draft) and
  `rerun-only-load-sensitive-steps-on-overload` (approved): the two
  claimants of FR-1378; not changed.
- `fix-three-loop-host-silences-found-on-1119` (draft): the same day's
  other gaps and the overlap record.

### Options

Check in the hook (chosen), in the landing only (misses a person's
push), or on the mirror (would split the remotes). Clear by prefix
(chosen) or by name.

### Load and time budget

`git archive` of `openspec/` (a few MB) and two in-memory tree reads per
pushed main head; expected a few seconds, not yet measured (task 2.1).
The clear is a scan of the environment at suite start.

### Complexity

Linear in the files of `openspec/` and in the environment's size.

### Resource bounds

One temp directory per pushed head, removed when the task ends.

### Recursion and re-entry

None: the task runs no hook and pushes nothing.

### Failure and degraded mode

A commit the repository lacks, or an archive that fails, fails the task
and so the push, naming the error.

### Security and tenancy

The task reads objects of the local repository only. The clear removes
variables; it reads no secret and prints no value.

### Public interface

New task `mix gatehouse.openspec.tree_check SHA`; new module
`Gatehouse.Tests.CallerEnv` with `clear/0` and `kept/0`.

### Observability

The hook prints `pre-push: mix gatehouse.openspec.tree_check SHA` before
the check, as it does for the pass read.

### Second and third step

Second: the landing calls the same task before it merges, so a refusal
comes before the merge commit. Third: the hand-back classes a finding
`tree_check` reports on the base as a base finding by name.

### Grounding

Read on `origin/main` at `b335cd8f8`:
`packages/gatehouse/priv/githooks/pre-push`,
`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.ids.ex`,
`gatehouse.openspec.status.ex`, `packages/gatehouse/test/test_helper.exs`,
`packages/gatehouse/lib/gatehouse/tests/recorder.ex:28`,
`packages/lagrange_test_kit/lib/lagrange_test_kit.ex:632`, `ops/lib/gates.ex`.

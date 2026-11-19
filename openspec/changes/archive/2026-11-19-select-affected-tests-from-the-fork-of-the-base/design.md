## Context

Lines below are from `land/1118e` at `21f913435` (2026-11-18).

- `Gatehouse.Tests.Affected.select/3` parses `--since`, `--explain`,
  `--dry-run`, `--prune` and `--part`
  (`packages/gatehouse/lib/gatehouse/tests/affected.ex:17`). `choose/3`
  selects by the pass store without `--since` and by `since/2` with it
  (`packages/gatehouse/lib/gatehouse/tests/affected.ex:253`). `chosen/3`
  prints `N of M test files selected` and, under `--explain` or
  `--dry-run`, one line per file
  (`packages/gatehouse/lib/gatehouse/tests/affected.ex:77`).
- `since/2` takes `git diff --name-only --no-renames REF` plus the untracked
  files, reads each deleted `.ex`/`.exs` at `REF` to seed its removed
  modules, and calls `Closure.affected_in/3` with `base: REF`
  (`packages/gatehouse/lib/gatehouse/tests/affected.ex:272`). In `node` mode
  that base is where a changed file's function hashes are read from
  (`packages/gatehouse/lib/gatehouse/tests/closure.ex:523`); with no base
  every node of a changed file seeds the selection.
- `Gatehouse.Tests.Lanes.affected/2` hands its arguments, less `--gate`, to
  `select/3` (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:183`), so a
  new switch reaches the lanes without a change there.
- `Gatehouse.Base.resolve/1` picks the base from the scoped `--base` of
  `mix gatehouse.run`, then `GATEHOUSE_BASE`, then `base:` in
  `.gatehouse.exs`, then `main` (`packages/gatehouse/lib/gatehouse/base.ex:41`).
  `Gatehouse.Base.fork/2` checks the ref names a commit, takes
  `git merge-base REF HEAD` (with `MERGE_HEAD` during a merge), and moves to
  the nearer fork of `REF@{upstream}` or a merge of both when one exists
  (`packages/gatehouse/lib/gatehouse/base.ex:496`). It returns
  `{:error, reason}` for a missing ref and for an unrelated history.
- The loop runs `mix gatehouse.run <gate> --base <base> --json`
  (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:91`). A product whose
  `precommit` is a mix alias runs in a child process of its bridge, where
  the scoped `--base` does not reach; RESHER's bridge sets its base in the
  environment
  (`resher@487d6c112:openspec/changes/203-pick-precommit-tests-by-the-diff/tasks.md:18`).

## Goals / Non-Goals

Goals: a product's static alias can name a selection by the lane's own
diff; the base comes from the one place every diff check reads it; a
checkout with no fork still runs the tests.

Non-Goals: see proposal.md. In short, `--since REF` and the prepush step
keep their behaviour, and no `--base` flag is added to this task.

## Decisions

### D1 - a flag on `mix gatehouse.affected`, not a new task or a shell alias

`--since-base` is a boolean switch in `@switches`. `choose/3` gets a third
clause: with `since_base: true` it resolves the base and the fork and calls
`since/2` with the fork sha in place of `REF`. `since/2` already does the
rest (the diff, the untracked files, the removed modules, the closure's
`base:`), so one sha changes all four inputs together and none can drift
from the others.

### D2 - the base is `Gatehouse.Base.ref/1`, the fork `Gatehouse.Base.fork/2`

The task calls `Gatehouse.Base.ref(root)` and
`Gatehouse.Base.fork(root, base)` with the `root` `select/3` gets. Inside a
gate run the scoped `--base` decides; in a product's child process
`GATEHOUSE_BASE` or `base:` does. No new variable and no `--base` flag on
this task: either would be a second way to name the base that the other
diff checks do not read. The fork includes the upstream rule of `fork/2`,
so on a branch whose base has an upstream the fork can be a synthetic merge
commit of both forks, not the output of `git merge-base`; the fork line
names whatever commit the diff starts from.

### D3 - the fork line

One line, before the count line: `base: <base> (fork <sha>)`, the base as
`Gatehouse.Base.ref/1` returns it and the full 40-character sha. Full, so a
script or a person can compare it with `git merge-base` or pass it to
`--since` and get the same selection. `Gatehouse.Base.describe/1`'s
`(from SOURCE)` is not repeated: the gate's own base line already prints
it once per run (`testing/FR-1215`).

### D4 - without a fork, every test file

`fork/2` returning `{:error, reason}` makes `choose/3` return every test of
the graph with the cause `no fork`, after one line
`base: <base>, no fork: <reason>`. It does not fall back to the pass store:
a fresh loop worktree has an empty store for a product that never runs
`gatehouse.lanes --full`, and the store's selection is the prepush step's,
not a precommit's. It does not raise: the product asked for a fallback, and
a red precommit for a missing ref would stop a lane that could still be
proved. Passes recorded by this run are keyed by closure content as in any
other run, so recording them is as safe as a full run's.

### D5 - `--since` with `--since-base` is a usage error

`select/3` checks the parsed flags before `--prune` and before the graph is
built, and raises `Mix.raise("--since and --since-base each name the diff;
pass one")`. The two flags name different starting points; letting one win
silently would select by the one the caller did not mean.

### D6 - on the base branch the fork is HEAD

When the checkout is on the base branch, `fork/2` returns HEAD, and the
selection is what the working tree changes against HEAD, untracked files
included. `Gatehouse.Base.skip/2`, which turns a diff gate's step into
`skipped` there, is not applied: a person running `mix precommit` on `main`
before a commit gets the tests the edit reaches, and an empty edit selects
nothing, as `--since HEAD` does today.

## Risks / Trade-offs

- A branch that merged the base after the fork: `fork/2` returns the merge
  base, which is the merged base commit, so the commits the merge brought in
  are not selected again. That is the same answer every other diff check
  gives, and the prepush run still covers the merge.
- The full fallback costs the whole suite. It only happens when there is no
  fork, which a loop worktree cut from its base never has; a mistyped base
  shows its reason in the first line of the step's output.
- `fork/2` may write a synthetic merge commit object (D2) when the base's
  upstream and the base diverge. It writes no ref, as for every other diff
  check.

## Migration Plan

Additive: no caller passes `--since-base` today. RESHER's change 203 (task
3.1) raises its Lagrange pin to the landing commit and replaces
`test --stale` with `gatehouse.affected --since-base`. Rollback is a revert
of the landing commit; RESHER's alias would then fail on the unknown switch,
which its pin prevents.

## Forward review

### Related changes

Searched 2026-11-18 with `grep -l` over `openspec/changes/*/proposal.md`
and `design.md` for `gatehouse.affected`, `--since`, `Base.fork` and
`merge-base`. Extends `testing/FR-002` (the `--since` selection, unchanged)
and reuses `testing/FR-1214` and `testing/FR-1215` (base resolution and its
line). Builds on `select-tests-by-the-functions-they-reach` (approved; the
`node` mode whose `base:` this change sets to the fork) and
`fix-three-load-and-selection-holes-found-on-1109` (approved; owns other
selection holes of the same task, none about the diff's start).
`stabilize-the-loop-and-main-gate` scopes prepush by `--since origin/green`
on `mix gatehouse.run`, a different task. No open change edits
`Gatehouse.Base` or `Gatehouse.Tests.Affected.choose/3`; the contract-draft
guard work running beside this lane touches write guards only.

### Options

Two-way door: a switch and about 40 lines, reverted by one commit.

Criteria, in order: (1) the selection never includes base commits after the
fork; (2) a product needs no code of its own; (3) lines added.

| Option | Cost now | Risk | Lines |
|---|---|---|---|
| A. `--since-base` on `gatehouse.affected` (D1) | one switch, one clause | none beyond D4's full fallback | about 40 |
| B. `--since` takes a revision `@fork` suffix | a parser for refs | a ref named `x@fork` changes meaning | about 50 |
| C. The product computes the fork in its alias, `cmd sh -c` with `git merge-base` | none here | untested shell in a product; no upstream rule; no fallback | 0 here |
| Choice: A | as A | as A | about 40 |

B fails criterion 3 and adds a parse rule every ref must survive. C fails
criterion 2 and was rejected by RESHER's design for the same reasons.

Switch if: a second consumer needs a fork from a base other than the
resolved one; then `--since-base REF` would take an optional value.

### Load and time budget

One `git rev-parse`, one or two `git merge-base` and the diff `--since`
already runs: under 100 ms on this repository. The graph is built as today.

### Complexity

O(changed files) for the diff, as `--since`.

### Resource bounds

No new process, file or table.

### Recursion and re-entry

n/a: the task reads git and runs tests; it starts no gate, commit or hook.

### Failure and degraded mode

No fork: every test (D4). A git failure after `fork/2` succeeded (the diff)
raises as `--since` does today; it means a broken checkout.

### Security and tenancy

n/a: reads this checkout's history only.

### Public interface

New: the `--since-base` switch of `mix gatehouse.affected` and its two
output lines. RESHER's `mix precommit` reads them through its alias. No
module signature changes; `Gatehouse.Base` stays `tier: :internal`.

### Observability

The fork line names the base and the commit every selection started from,
in the step's log. The no-fork line names why the whole suite ran.

### Second and third step

Next: RESHER's change 183 moves its precommit onto `Gatehouse.Steps`; a
`:"test.affected"` step for precommit could then pass `--since-base` itself,
and products would drop the alias line.

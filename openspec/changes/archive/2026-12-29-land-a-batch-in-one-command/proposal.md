## Why

Landing a batch is still a hand sequence of git and gate commands. The
failure catalog of 2026-11-13 counts 55 batch merge conflicts from 11-04 to
11-12 (kind 2). The hot files were `tasks.md` (11), `api.snapshot` (8),
`docs/agents/gates.md` (6), `config.ex` (5), `.openspec.yaml` (5),
`lagrange_kernel.upgrade.ex` (4), and an SCR file, `roadmap.md` and
`measurements.md` (3 each). On 2026-11-13 a conflict over the `oom_killed`
metric rows was resolved by hand by a sonnet agent, by union (decision rows
732 and 733). Importing the host's pass needs a clean checkout at the
commit (`pass_import.ex:78`, `check_clean/3`, kind 16): 18 landings needed
48 `git worktree add` calls, 1 refusal and 2 hand `record_commit` runs.
Rehearsals that were stale or missing turned 6 prepush or land runs red
(kind 3), and the git sequence by hand met the one-HEAD-change-per-call
guard 15 times (kind 11).

`mix lagrange.land` (`Ops.Land.run/3`, `coding-loop/FR-249`, `FR-251`,
`FR-255`, `FR-266`) already merges, rehearses, runs one prepush and returns
a push command. It merges blind, stops at the first conflict, runs the
prepush inline outside the heavy-run queue, and leaves the import and the
push to the caller.

## What Changes

- **A conflict forecast and batch packing** (`coding-loop/FR-357`). Before
  any merge, `git merge-tree --write-tree` tests every lane against the
  mirror's main and every pair of lanes. Lanes whose changed paths overlap
  outside the merge-driver paths go to different batches; `--plan` prints
  the batches and the paths.
- **Merge drivers for the hot files** (`coding-loop/FR-358`): `union` for
  append-only ledgers (`docs/agents/measurements.md`, the metric rows), a
  `tasks` driver that keeps the ticked side of a line that differs only in
  its checkbox, and a `regenerate` driver that reruns the writer of a
  generated file (`api.snapshot`).
- **One command to land** (`coding-loop/FR-359`). `mix lagrange.land
  BRANCH... --batch NAME` rehearses every pending change in one turn, queues
  the prepush through the heavy-run queue and waits on it by id, and on
  green imports the pass and, with `--push`, moves `main` and `green` by
  compare-and-swap from a throwaway detached worktree. On red it bisects as
  `testing/FR-1221` says and lands the passing half.
- **Import a pass by tree** (`testing/FR-1233`). `mix gatehouse.passed.import`
  records a pass for a commit whose tree equals the remote row's tree, read
  with `git rev-parse COMMIT^{tree}`, with no clean checkout at that commit.
- **Derived files are checked before a seat is taken**
  (`coding-loop/FR-440`, amended 2026-11-14). On 2026-11-14 two prepush runs
  of about 40 minutes each went red on checks that take seconds locally: a
  stale ash-derived contract section (`mix openspec.ash.sync`) and pending
  Ash code generation (`mix ash.codegen --check`). The product declares such
  checks in `derived:`; the landing runs them after the merge and before the
  enqueue, regenerates purely regenerable files in a commit of its own, and
  only reports a `:reviewed` one (a generated migration needs a reviewer).
  The writers at commit time stay with
  `tighten-ratchets-and-produce-derived-files` (`testing/FR-1037`); this is
  the landing path, which has no commit hook.

## Non-Goals

- Changing who may push. `--push` is given by the person or by a session
  that holds the grant (standing permission 4); without it the command
  prints the push.
- Choosing `k` or the bisection order; both are `testing/FR-1221`.
- Merging prose conflicts (`docs/agents/gates.md`, code). Those lanes land
  in separate batches or go back to their lane.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-357` to `FR-359`, and `coding-loop/FR-440` (added).
- `testing`: `testing/FR-1233`.

## Metric

- Prepush runs that went red on a derived-file check: 2 on 2026-11-14
  (land/1114h, about 40 minutes each); target 0 per week, falsified by one
  prepush verdict whose failed step is a declared derived check
  (`coding-loop/FR-440/S2`).
- Minutes from `mix lagrange.land` to the first derived-file failure:
  about 40 on 2026-11-14; target under the declared caps (default 60 s).

## Impact

- lagrange_ops: `Ops.Land` and `mix lagrange.land` (forecast, packing,
  queued prepush, import, push, bisection); `.gitattributes` and the
  drivers' registration in `mix setup`.
- gatehouse: `Gatehouse.PassImport` (`import_pass/5` without
  `check_clean/3` when the tree matches), and the drivers' scripts beside
  the existing `bookkeeping` driver.
- gatehouse_openspec: the `tasks` driver reads the `tasks.md` checkbox
  grammar from `Gatehouse.OpenSpec`.
- Depends on `queue-heavy-runs-and-wait-on-them-by-id`,
  `judge-every-verdict-against-the-mirror` and
  `schedule-gate-work-by-measured-cost` (`testing/FR-1221`). The draft
  `pack-the-operator-steps-into-tasks` (`coding-loop/FR-334`) names a loop
  entry to the same landing; it calls this one.

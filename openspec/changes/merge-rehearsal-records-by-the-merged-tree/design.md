## Context

`Lagrange.Loop.Rehearsal` writes `rehearsal.txt` whole after a converged
turn: `cli:`, `model:`, `tree:` (the tree hash of
`packages/lagrange_loop/lib`), `outcome:` and a status report
(`packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex:328`). Every
reader judges it by the `tree:` line against the working tree:
`Lagrange.Loop.Rehearsal.stale/1`
(`packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex:67`),
`Ops.LoopRehearsal` for the `loop.rehearsal` step
(`lagrange@c5bd47342e:ops/lib/loop_rehearsal.ex:130`, `lagrange@c5bd47342e:ops/lib/loop_rehearsal.ex:277`), and
the train's rehearsal set on dev2. The drivers of `coding-loop/FR-358`
cover `tasks.md` and snapshots (`.gitattributes:21`,
`.gitattributes:22`), not records.

## Evidence

- The trainq events log on dev2, line 616 (outside this repository):
  `2026-11-26T10:12:38Z RED train46-1126:
  openspec/changes/free-the-loop-from-idle-waits/rehearsal.txt
  openspec/changes/notice-a-loop-host-idle-behind-asks/rehearsal.txt`;
  line 626: livefix8 requeued by hand, "train46 red was a generated
  rehearsal.txt conflict, not a code red". train46 was formed on the
  speculative train45 at 08:59:07Z and rehearsed both changes there;
  train45 landed its own rehearsal of them (`91445a416`).
- trainq merges each lane with a plain `git merge -q --no-edit` (trainq.sh
  line 629 on dev2) and names the conflicted files. It then computes the
  rehearsal set on the merged tree by the `tree:` line (trainq.sh line
  572). So a record kept from either side is judged on the merged tree.
- `git -C ~/loops/lagrange config --get-regexp '^merge\.'` as dev2 printed
  nothing on 2026-11-26: that clone has none of the drivers, `tasks` and
  `bookkeeping` included.
- A probe repository on dev1 (git 2.43.0): during `git merge side` a merge
  driver runs at the top of the work tree with `HEAD` at ours and
  `GITHEAD_<sha of side>=side` in its environment.
- No open change covers it: `mix gatehouse.openspec.related "rehearsal
  record merge driver conflict gitattributes"` names
  `judge-a-merge-by-the-lanes-own-changes` (which changes are judged
  during a merge, not how a record merges) and `union-merge-append-only-logs`.

## Goals / Non-Goals

**Goals:** two rewritten records of one change never conflict; the merge
keeps a record that is fresh on the merged tree when either side has one;
a stale record never passes.

**Non-Goals:** a rehearsal inside the merge; a new record format.

## Decisions

- **D1. Pick a side, never write a tree.** The merged record is one side's
  text verbatim. Whatever is picked, the readers compare its `tree:` line
  with the merged tree, so the worst pick is a stale record that the train
  rehearses, never a silent pass. *Alternative:* `merge=regenerate`
  (`cp %O %A`) with a writer. Rejected: the base side is always stale and
  the writer of a record is a whole coder turn.
- **D2. The merged subtree from the three commits.** The driver reads the
  other commit from `GITHEAD_<sha>`, the merge base with `HEAD`, and the
  tree of the `record-tree` path in each. Equal on both sides, or changed
  on one side only, gives the merged tree; changed on both gives none, and
  the driver keeps `HEAD`'s record. *Alternative:* keep `HEAD`'s record
  always. Rejected: when only the lane changed the loop and main
  rehearsed again (S1), it re-rehearses a record that was fresh.
- **D3. The path is an attribute.** `record-tree=packages/lagrange_loop/lib`
  in `.gitattributes`, so `gatehouse` names no product package and another
  generated record keyed by a tree can reuse the driver.
- **D4. Loaded from source.** The script requires the module's source file,
  which uses only Elixir's standard library, so a train or merge worktree
  with no `_build` still resolves the record. The `tasks` driver falls back
  to a text merge there instead.
- **D5. Installed by the existing command.** Two rows of
  `Gatehouse.MergeDrivers.config/1` and of the root `mix setup`, so
  `mix gatehouse.merge_driver` installs it with the others.
- 2026-11-27 02:02Z train69 went red on add/add conflicts in 12 `openspec/changes/*/rehearsal.txt` (`merge=record`) because the train base clone had only the `tasks` and bookkeeping drivers registered; registered by hand at 02:10Z (trainq events log on the lander host, outside this repository). The host-side registration and the check before a merge are drafted in `openspec/changes/register-every-merge-driver-in-train-and-loop-clones` (`coding-loop/FR-1574`).

## Risks / Trade-offs

- [A clone without the driver] -> git warns on an unknown driver and
  falls back to a text merge. That is today's behaviour, no worse.
- [A rebase or cherry-pick names no other commit] -> `HEAD`'s record is
  kept; the step judges it.
- [Two records name the same tree with different `cli:` or `status:`] ->
  `HEAD`'s is kept; both are fresh.

## Migration Plan

Land, then run `mix gatehouse.merge_driver` once in each clone that
merges trains or lanes (dev2 `~/loops/lagrange`). Rollback: revert; an
unregistered driver falls back to git's text merge.

## Open Questions

None.

## Reuse record

- `Gatehouse.MergeDrivers.config/1` and `register/2` (`coding-loop/FR-358`).
- The record's `tree:` line and the existing stale checks, unchanged.

## Forward review

### Related changes

- `install-git-hooks-from-gatehouse-only`: it adopts
  `Gatehouse.MergeDrivers.config/1` as the one source and drops the root
  `mix.exs` copy; whichever lands second keeps the `merge.record` rows.
- `judge-a-merge-by-the-lanes-own-changes`: it decides which changes a
  merge judges; this change decides what record they hold. Independent.

### Options

None open. Two-way door.

### Load and time budget

One `elixir` start and five `git` calls per conflicted record, about 1 s.

### Complexity

O(record lines).

### Resource bounds

None stored.

### Recursion and re-entry

None.

### Failure and degraded mode

A `git` call that fails gives no merged tree, and `HEAD`'s record is kept.

### Security and tenancy

n/a.

### Public interface

The `record` driver name and the `record-tree` attribute. Compatible.

### Observability

The record names its tree; the step names a stale one.

### Second and third step

Other tree-keyed records can declare `merge=record` with their own
`record-tree`.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex:67`,
`lagrange@c5bd47342e:ops/lib/loop_rehearsal.ex:277`,
`packages/gatehouse/lib/gatehouse/merge_drivers.ex:30`,
`.gitattributes:29`.

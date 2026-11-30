## Context

`Gatehouse.Handback` (`packages/gatehouse/lib/gatehouse/handback.ex:24`) already merges the base into a throwaway worktree, renumbers colliding draft ids and records a verdict of the merged tree. The lane protocol keeps lanes from running it because its checks are the heavy prepush. The gap is a cheap mode that a lane may run.

## Evidence

MEASURED 2026-11-25 on 130.17.17.61, read only. Sources: `/home/dev2/orch/trainq/events.log` (from 2026-11-24T15:33Z), `trainN.out`, `trainN-check.log`, `prepush-trainN.log`, the fix lane reports in `/home/dev2/orch` and `/home/dev1/lanes`. Trains before 2026-11-24T15:33Z have logs only, so their hours are from the first log line to the red line. Lagrange trains (RESHER's are counted apart in the lane report):

| class | trains | flight hours lost |
|---|---|---|
| openspec.check sub-steps | 23 (`citations`), 30 (`cited ids`), 33 (`docs.rules`, `bookkeeping.attributes`, `bookkeeping.debt`) | 4.8 |
| `format` alone | 7c | 0.1 |
| `deps.audit`, new advisories on the base's own locks | 9, 10, 25, 27 | 1.8 |
| `loop.rehearsal`, records of changes the merged diff names | 12, 24 | 1.2 |
| compile in a package build left stale by a lock move | 14, 28 | 3.4 |
| dependency build of the train's own copy | 11, 20, 21, 22, and 26 in its rehearsal | 0.6 |
| `sobelow`, hidden from the lane by a `loop.rehearsal` red | 29 | 2.4 |
| tests | 7, 7b, 7d, 8, 33x | 4.0 |
| gate fault: an overload red blocks the steps that need it | 31 | 1.8 |

A red train also holds its entries until a repair lane requeues them: 1.2 h for train23, 1.1 h for train30.

Of the reds, the cheap classes (openspec.check sub-steps and `format`) are 4 of 24.

- train33: formed 09:01:42Z, red 11:12:57Z. All three failed steps come from one lane, `lane/derive1-1125`, commit 96f309ace: it added `packages/lagrange_kernel/test/derived.lock` and `access.matrix` and `kinds:` globs for them in `./.gatehouse.exs`, but not the `.gitattributes` lines or the `derived.lock` ratchets entry, and a docs rule that names a file that is not tracked.
- train30: `packages/lagrange_loop/test/lagrange/loop/claim_derivation_test.exs` wrote two fixture ids outside the `fixture-` namespace (commit 8b01304cd, `lane/derive2-1125`). Its report (`~/lanes/derive2b-1125.md:58`) says the green precommit gate did not see it.
- train23: `lane/lggq-1124` moved `packages/gatehouse/lib/gatehouse/seat.ex`, cited by a change that had landed after the lane forked; "alone it was green" (`~/lanes/t23fix-1125.md:8`). Only a merge with the current main shows it.
- The same reports: 104 lane reports of 2026-11-24 and 2026-11-25 in `/home/dev2/orch`; 46 name `mix gatehouse.openspec.check`, 9 name `mix openspec.check`. The protocol names the first.
- `/home/dev1/lanes/lagrange-base/.git/hooks` holds only `*.sample` files; `git config core.hooksPath` is unset. The same is written in `~/lanes/t23fix-1125.md:29`.

## Decisions

### D1. A cheap mode of the one hand-back command

`mix gatehouse.handback --cheap` uses the same slot, trial merge, renumbering and report as today, with the product's `cheap:` list as its command. It runs no seed repeat and starts no heavy run, so a lane may run it. `mix gatehouse.handback` without `--cheap` is unchanged and stays the orchestrator's.

### D2. Every check runs, each red prints its fix

No cheap check waits for another, and the run ends with one line per red step: step, first finding, and the fix of the step (`Gatehouse.Step` `fix:`). An agent fixes all of them in one pass, as the owner asked.

### D3. The verdict is the push's

The row is `gate: handback-cheap` in the verdict record with `tree` and `base`. The push fetches the base, and a `base` that is not its current tip makes the verdict stale. A conflict in the trial merge is a red that names the paths.

### D4. One name in the prompts

The skills name `mix gatehouse.handback --cheap` and no check of their own. The orchestrator's brief template drops the bridge line, and the lane protocol drops line 83's three commands.

## Risks / Trade-offs

- [A base that moves during a lane's last minutes makes the verdict stale] -> the push prints the command; the second run reuses cached steps and costs the changed ones.
- [The check is slow on a loaded host (110 to 348 s in the train logs)] -> `key-each-openspec-check-on-the-paths-it-reads`.

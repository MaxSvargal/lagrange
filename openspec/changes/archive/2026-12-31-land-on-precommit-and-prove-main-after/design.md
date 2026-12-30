## Context

The trunk branch of `packages/gatehouse/priv/githooks/pre-push` reads `mix gatehouse.passed prepush <head>` for each pushed head (lines 41-56 on the base), with one exception for a range that changes only `.openspec.yaml` files. `mix gatehouse.passed GATE C` reads `_build/GATE.passed` here and in sibling worktrees (`testing/FR-940`, `testing/FR-1411`). Only `mix prepush` writes that ledger (`Gatehouse.Gates`, `say_pass/5`); a green `mix precommit` records a verdict on the tree it checked in `gatehouse/verdicts.jsonl` under the common git directory, which every worktree shares (`Gatehouse.Gates.record_tree_pass/2`, `testing/FR-1113`). `mix lagrange.land` runs `mix precommit` on the merged tree before it prints the push (`coding-loop/FR-249`), so the landed head's tree carries that verdict.

## Decisions

### D1. The gate is the precommit verdict of the pushed tree

`mix gatehouse.passed precommit C` passes when the last `precommit` verdict of C's tree is `ok`. The verdict is keyed by tree, so an amend or a rebase that keeps the tree keeps it, as the commit gate already reads it. A verdict of another tree never counts, and an `inconclusive` row is skipped as `Gatehouse.Verdicts.fetch/3` does.

### D2. A prepush pass still counts

A `prepush` runs every precommit step over the whole tree, so its recorded pass of C also passes `precommit`. This keeps every product that records only its prepush today (RESHER's `precommit` is a plain alias that records nothing) pushing as before, until it appends the record step. The reverse does not hold: `mix gatehouse.passed prepush` reads only the prepush.

### D3. The precommit record step records on a dirty tree

`mix gatehouse.passed.record precommit` records `Gatehouse.Gates.record_pass/3` on `Gatehouse.Gates.tree_hash/1`, the working tree with every change, as Gatehouse's own precommit does. A precommit runs before its commit (`mix precommit`, the commit gate), so refusing a dirty tree, as `testing/FR-1191` does for the other gates, would make every such run red.

### D4. A removed package keeps the prepush gate

`testing/FR-1043` refuses a push to main whose range removes a package a product still names, and only the canary step of `mix prepush` reads the products (`ops/lib/gates.ex:308`). The hook keeps that read for a range whose `git diff --diff-filter=DR -M` names a `packages/<name>/mix.exs`, and reads the precommit for every other range. A new branch (an all-zero remote sha) has no range and reads the precommit. Removing a package is a structure change, not a task landing; the owner's rule holds for every task.

### D5. The whole proof is unchanged and asynchronous

Nothing in the proof moves: `lagrange-green` and its timers prove the mirror's tip after the push (`deployment/FR-295`, `prove-main-on-each-move`), a red proof writes `lagrange-green-failed` (`coding-loop/FR-238`) and files one repair item per sha (`coding-loop/FR-2230`). The hook never reads that proof.

## Risks / Trade-offs

- [A precommit is diff-scoped against the base, so a push carries less proof than a prepush] -> this is the owner's choice of 2026-12-10; the whole proof after the move catches the rest and files its repair.
- [A green precommit verdict on an empty diff (the base is the head itself) is a weak proof] -> the landing runs its precommit in a `land/` tree whose base is `origin/main`, so its diff is the landed range; a hand push from a checkout whose base is the head itself carries the same weak proof the commit gate already accepts.
- [A product with a plain `precommit` alias and no prepush pass is refused] -> the refusal names the alias line and the step to append (`testing/FR-1226`, `testing/FR-1286`).

## Forward review

### Related changes

- `stabilize-the-loop-and-main-gate`: required, it adds testing/FR-1190.
- `prove-main-on-each-move`, `repair-a-red-main-by-itself`: related, they
  hold the asynchronous proof and its repair.

### Options

Two-way door: the hook reads one record; returning to the prepush gate is a
one-line hook edit.

### Load and time budget

One `git rev-parse` and one verdict lookup per pushed trunk head; no suite
runs at push time.

### Complexity

O(pushed trunk heads) plus one `git diff --name-only` per range.

### Resource bounds

None new: the verdict ledger is the existing one under the git common dir.

### Recursion and re-entry

n/a.

### Failure and degraded mode

No green precommit verdict and no prepush pass: the push is refused with the
commands that record one, as today for the prepush.

### Security and tenancy

The verdict is keyed by the pushed tree, so a pass recorded on another tree
never opens the push.

### Public interface

`mix gatehouse.passed precommit <commit>`, `gatehouse.passed.record
precommit`, the alias check of the `precommit` alias. A product whose
precommit alias lacks the record step needs it added.

### Observability

The hook prints which gate it reads for each head and why; a refusal names
the commit and the missing record.

### Second and third step

The asynchronous proof of main files a repair item on red; a later step may
let the loop read the same precommit record before merging a lane.

### Grounding

`packages/gatehouse/priv/githooks/pre-push:49-70`,
`packages/gatehouse/lib/mix/tasks/gatehouse.passed.ex:1-40`,
`packages/gatehouse/lib/gatehouse/verdicts.ex:1-40`.

## Context

See proposal.md, Why. `Ops.Land.run/3` makes a `land/NAME` worktree from
`origin/main` through `Gatehouse.OpenSpec.LaneNew`, merges each branch
(halting on a conflict), refetches deps after a `mix.lock` change, rehearses
with one command per pending change, runs `mix prepush [--since
origin/green]` inline, refetches and reruns once if `origin/main` moved,
and returns an atomic leased push of `HEAD:main HEAD:green`.
`Gatehouse.PassImport.import_pass/5` checks `Gates.clean_head(root) == sha`
before it reads the remote `_build/<gate>.passed` row over ssh
(`testing/FR-1111`). `.gitattributes` has `merge=bookkeeping`
(`verification/FR-050`) and `merge=union` for changelogs (`testing/FR-942`).

## Goals / Non-Goals

**Goals:** one call from lane heads to a pushed main, with no git sequence
in the caller's hands and no conflict that a tool could have avoided.

**Non-Goals:** the queue order and `k` (`testing/FR-1221`); lane rework.

## Decisions

- **D1. Forecast with `git merge-tree --write-tree`.** It merges in the
  object store and prints the conflicted paths without touching any work
  tree or ref (git 2.38 and later), so the forecast is safe to run on every
  call. Pairs are `n(n-1)/2`; with at most 8 lanes (the `k` bound) that is
  28 cheap merges. *Alternative:* trial merges in a worktree. Rejected:
  slower and leaves state on failure.
- **D2. Packing is greedy by queue order.** Each lane joins the first batch
  where it conflicts with no member and shares no non-driver path; else it
  opens a new batch. Overlap on a non-driver path without a conflict still
  separates lanes, because a clean textual merge of two edits to one prose
  file is where semantic conflicts hide.
- **D3. Drivers declared, not guessed.** `union` for
  `docs/agents/measurements.md` and the metric ledgers (append-only rows;
  decision rows 732 and 733 resolved this way by hand). `tasks` for
  `openspec/changes/*/tasks.md`: a small script that resolves only the
  checkbox-only conflict, so a reworded task still conflicts. `regenerate`
  for `api.snapshot`: the driver writes the base side, then the landing
  runs the snapshot writer on the merged tree and commits its output in the
  merge commit. `.openspec.yaml` and code files get no driver.
  *Alternative:* `merge=ours` for `tasks.md`. Rejected: it silently drops
  the other side's ticks.
- **D4. The prepush goes through the queue.** The landing calls `mix
  gatehouse.heavy enqueue -- mix prepush ...` and `wait ID` (draft
  `queue-heavy-runs-and-wait-on-them-by-id`); on a loop host it calls
  `lagrange-prepush` with the batch branch, which takes the same queue.
- **D5. Import by tree.** `import_pass` drops `check_clean/3` when it is
  given a commit and compares the remote row's tree with
  `git rev-parse COMMIT^{tree}`. The tree is the content key (as Bazel and
  Turborepo key caches); the checkout's state is irrelevant to the claim
  "this tree passed".
- **D6. Push by compare-and-swap from a throwaway worktree.** `git push
  --atomic --force-with-lease=main:OLD --force-with-lease=green:OLDG REMOTE
  HEAD:main HEAD:green` from a `git worktree add --detach` tree, removed
  after. The lease values are the ones the command read before the merge, so
  a moved ref fails the push instead of overwriting it (`git update-ref new
  old` semantics on the remote).
- **D7. The caller's checkout is never touched.** Every git step uses the
  throwaway worktree's path with one `-C`; the command is the verb agents
  call instead of a git sequence.

## Edge cases

- **Concurrent landings:** D6's lease; a second move stops the command
  (FR-359/S2), so two landings never loop against each other.
- **Host reboot mid-run:** the queued prepush is `lost` in the verdict
  stream; rerunning the command reuses the batch branch and its merge.
- **Stale mirror:** the command fetches `+refs/heads/*:refs/remotes/origin/*
  --prune` first and plans against the fetched main.
- **Partial batch:** bisection lands the green half; the culprit returns
  with its findings; a lane removed from the plan is printed with why.
- **A driver is wrong:** the prepush judges the merged tree; a broken
  `tasks.md` fails `mix openspec.check`.
- **Notifications lost:** the verdict and landing are stream rows (draft
  `act-on-every-red-verdict-at-once`).

## Reuse record

- `Ops.Land` and `mix lagrange.land` (`coding-loop/FR-249` to `FR-266`):
  extended, not replaced.
- `Gatehouse.OpenSpec.LaneNew` for the worktree; `Ops.LoopRehearsal.pending/2`
  for the rehearsal list, run as one turn by `coding-loop/FR-351` (draft
  `rehearse-each-loop-tree-once`).
- The `bookkeeping` and `union` drivers and their `mix setup` registration.
- `Gatehouse.PassImport` (`testing/FR-1111`).
- `testing/FR-1221` for bisection and `testing/FR-1027` (draft
  `see-the-unlanded-lanes`) for the generated-file writer list.

## Risks / Trade-offs

- [Separating overlapping lanes lowers batch size] -> a separate batch costs
  one more prepush; a semantic conflict costs a red main.
- [The regenerate driver hides a real snapshot change] -> the writer's
  output is in the merge commit and the surface check still compares it
  with the baseline.

## Amendment 2026-11-14

### D8. Derived checks sit between the merge and the enqueue

`derived:` in `.gatehouse.exs` is a list of `[name:, check:, fix:, kind:,
cap_seconds:]`. The landing runs the checks in the merged throwaway
worktree, cheapest cap first, each under `timeout`. `:regenerable` (a
section a program writes completely, such as the ash-derived contract
section) runs `fix` on failure and commits the output as `Regenerate
<name>` on the batch branch, then checks again, so a second failure is a
real defect and stops the landing. `:reviewed` (code generation that may
write a migration) is never fixed or committed: a migration is code a
reviewer reads, so the landing reports the fix command and the lane. A
check over its cap is `unchecked`, not red, so a slow compile costs one
prepush at worst, never a block. RESHER declares `openspec.ash.sync` as
`:regenerable` and `ash.codegen --check` as `:reviewed`; the declaration is
the product's, not the platform's. *Alternative:* a new step at the head of
the prepush. Rejected: it would still hold a seat for the failing run, and
the landing already owns the point before the enqueue.

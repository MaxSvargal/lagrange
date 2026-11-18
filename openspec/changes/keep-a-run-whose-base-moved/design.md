## Context

See proposal.md, Why and Evidence. On `origin/main` `5169f4fe`:

- `lagrange-prepush` proves a sha in a free seat's clone (`seat_clone`),
  forces a detached checkout of the sha, runs the derive phase
  (`coding-loop/FR-389`) and then `mix prepush` or, with a queue,
  `mix gatehouse.run prepush --json`. A start cancels an active run of the
  same branch whose sha is an ancestor of the new one
  (`deployment/FR-318`), and the queue supersedes a queued ancestor
  (`deployment/FR-386`, approved).
- A lane that merges `main` to refresh its base makes a descendant, so the
  run it already holds is cancelled with exit 130 and proved again whole.
  Hand cancels of runs on a passed base after a landing add the rest of
  the 130 rows.
- `Gatehouse.Tests.Store` keeps passes under `git rev-parse
  --git-common-dir`, so each seat clone has its own store.
- `Ops.Land.Batch` merges the batch on the mirror's main, queues one
  prepush, and on a moved main merges and runs the prepush once more
  (`coding-loop/FR-359/S2`).
- `cache-a-step-pass-by-its-inputs` (`testing/FR-1186`, branch
  `lane/step-cache`) keys a step's pass by the content of the files it
  reads; with `testing/FR-003` for tests and `testing/FR-1125` for
  per-project steps, a merge whose delta touches few files re-runs few
  steps.

## Goals / Non-Goals

**Goals:** no seat minute thrown away because main moved; a moved base
costs only the steps its delta touched; one candidate for several green
heads.

**Non-Goals:** the seat count, the speculative train (D8, later stage),
and what a green verdict proves.

## Decisions

### D1. Keep the run; its verdict is a down payment

A running run is never cancelled for a moved base (`deployment/FR-408`).
Its green verdict, with its recorded keys, makes the later re-proof cheap;
its red verdict names real findings in the lane's own diff in all but the
rare case where main fixed them, and the re-proof reruns failed steps
anyway because a failure records no key. *Alternative:* cancel and
restart on the new base (the superseded draft). Rejected: on 2026-11-16 it
threw away 20 to 30 minutes of a run 19 times in 40.

### D2. A base refresh is a start that adds only merges of main

`git rev-list --no-merges S1..S2 --not <main>` empty means S2 adds no
lane work to S1. Such a start queues as the refresh of S1 instead of
superseding it, and is admitted after S1 ends, so it reuses every key S1
recorded. A start that adds a lane commit supersedes as before: the old
proof is of code the lane has replaced. *Alternative:* compare the tree
of S2 with a fresh merge of S1 and main. Rejected: a conflict resolution
in S2 differs from any fresh merge, and the refresh proves S2 anyway.

### D3. Rebuild at admission, in the seat clone, unpublished

At admission `lagrange-prepush` fetches the mirror (it already does),
and when the sha lacks `main` it runs `git merge --no-edit main` in the
detached checkout as the host account before `derive`. On a conflict it
runs `git merge --abort`, writes `base conflict` with `git diff
--name-only --diff-filter=U` in the verdict row and exits 130 without a
step. The merge commit is not pushed to the lane's branch: the lane keeps
its history, and the landing's own merge of the same parents gives the
same tree, so the verdict by tree (`testing/FR-1217`, import by tree
`testing/FR-1233`) carries over. *Alternative:* push the merge to the
lane branch. Rejected: the lane's next push would be refused as non-fast-
forward on the mirror.

### D4. One pass store per account and repository

`Gatehouse.Tests.Store` takes its root from `GATEHOUSE_PASS_STORE` when
set, else the git common directory as today. The `loop_host` role sets it
in `prepush-REPO.env` to a directory per repository beside the account's
logs, created with the role. Keys are content hashes and a pass is one
empty file, so two seats writing at once need no lock.

### D5. A re-proof is a keyed prepush, not a new gate

The re-proof is `mix prepush` on the merge, without `--all`, through the
queue with the class `reproof`. The keys do the work, so no list of
"affected steps" is computed by the landing, and a key that leaves out a
file it reads is caught by the miss guard of `testing/FR-1187` on the
nightly whole proof. *Alternative:* a landing-side diff of the steps to
run. Rejected: a second source of truth beside the keys.

### D6. Re-proofs go first, with a starvation bound

A re-proof is minutes; a whole run is about 50 CPU-minutes. Admitting the
short job first lowers the mean wait (shortest job first), and a bound of
two in a row keeps a whole run from waiting forever (`testing/FR-1299`).

### D7. Up to three re-proofs per landing

With a re-proof costing only its delta, the one retry of
`coding-loop/FR-359/S2` is too strict: two lanes landing close together
would stop each other. Three bounds a landing against a main that never
stops moving, and each round is cheap.

### D8. Option: merge train now, speculative train later

- **A. Merge train.** The landing merges `main` and every green-pending
  head into one candidate and proves it with one re-proof; on red it
  bisects (`testing/FR-1221`). Cost: one re-proof per batch. The batch and
  the bisection already exist (`coding-loop/FR-359`, `testing/FR-1221`);
  this change adds only the keyed re-proof (`coding-loop/FR-485/S3`).
- **B. Speculative train.** With 2 seats, seat 2 proves lane N on top of
  `main` plus lane N-1 while seat 1 proves N-1, so landings pipeline; a red
  in the train bisects out the red lane. Cost: seat 2 stops proving fresh
  lane work, and every speculative proof above a red one is thrown away
  (4 red of 21 finished runs on 2026-11-16, about one in five).

**Picked: A now, B as a later stage.** Once a moved base costs a re-proof
instead of a run, the gain of B (a lane already proved on its successor
base) shrinks to the re-proof's minutes, while its cost stays a whole
seat. B is drafted as its own change only when the landing rows show the
trigger: green heads waiting more than 30 minutes for a landing, with the
median re-proof under its 600 s target, over 7 days.

### D9. Supersede the cancel draft

`cancel-prepush-runs-on-a-passed-base` gets a note at the head of its
proposal, the form the repository uses for a superseded draft. Its
`deployment/FR-402` is the policy this change replaces. Its
`deployment/FR-403` (`--cancel` of a queued sha) is covered by
`mix gatehouse.heavy cancel ID` of `run-one-prepush-per-branch-and-reattach-its-wait`
(its design D6); the ids stay with that draft.

## Edge cases

- **A kept run ends red, its refresh is queued:** the refresh runs the
  failed steps again (no key) and the steps the delta touched; its verdict
  is the branch's.
- **Main moves between admission and the steps:** the run proves the
  merge it made; the landing's re-proof covers the rest (D5).
- **A merge at admission changes `mix.lock`:** the admitted path already
  runs `mix deps.get` after the checkout; the merge goes before it.
- **The landing finds a head proved by a rebuilt run:** its verdict is on
  the merge tree, so the landing's merge of the same parents gives that
  tree and the re-proof starts no step.
- **Host reboot mid re-proof:** the ticket is `lost` as any other
  (`testing/FR-1241`); the landing run again re-queues it.

## Reuse record

- `cancel_unit`, the `superseded by` note and the ancestor loop of
  `lagrange-prepush`: kept; D2 adds one test before the cancel list.
- The admitted path's fetch, checkout and `mix deps.get`: D3 adds the merge
  between the checkout and `deps.get`.
- `Gatehouse.Tests.Store` and `beside/2`: D4 adds the root override.
- `Gatehouse.HeavyRun.Queue` and its ticket states: D6 adds a class field
  and the admission order.
- `Ops.Land.Batch` merge, enqueue, compare-and-swap and bisection: D5 and
  D7 change the re-run into a keyed re-proof and its bound.
- `coding-loop/FR-253` and `Lagrange.Loop.BaseRule`: the base-conflict ask,
  unchanged.

## Risks / Trade-offs

- [A key that misses a file passes a broken merge] -> the nightly whole
  proof of `main` (`deployment/FR-258`) runs with `--all` and drops the
  key (`testing/FR-1187`); the window is one night, as today for test
  closures.
- [A kept run holds a seat that a newer base wanted] -> the run's keys are
  what make the newer base cheap; cancelling it restarts from zero.
- [An unpublished merge commit at admission] -> nothing refers to its sha
  but the run files; the tree is what the verdict and the import read.
- [Re-proofs first slow a whole run] -> at most two re-proofs, minutes
  each, before it.

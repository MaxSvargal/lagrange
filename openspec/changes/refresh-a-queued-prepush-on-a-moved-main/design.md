## Context

See proposal.md, Why. A `lagrange-prepush` unit starts in a seat clone. It
fetches every branch of the mirror into the local branches, checks out the
run's commit, runs `mix deps.get` and the derive phase (`coding-loop/FR-389`),
and then runs the gate. With `PREPUSH_QUEUE` empty, which is how dev1 has it
for both products, the gate takes its product seat and then a host seat
(`testing/FR-1231`) inside `mix prepush`, so the wait comes after the
checkout. After the seats, `Gatehouse.Gates.run_gate(:prepush, ...)` calls
`Gatehouse.Base.mirror/1`. That call fetches again when the last fetch is
older than ten minutes, and it refuses when the local base is behind its
upstream (`testing/FR-1234`). The refusal raises `prepush refused before its
first step: the base is not the mirror's`.

## Evidence

MEASURED 2026-11-16 on dev1, from `~/loops/logs` (257 prepush logs from
2026-11-14 to 2026-11-16). One run ended with the `testing/FR-1234`
refusal: a76f139a of `land/1116b`. Its unit started at 16:08 UTC, and its
log holds 38 host-seat waiting lines naming two RESHER `mix prepush` runs.
After 2,456 s it was refused, with local main `d90b69eac` and
`origin/main` `1a8fabcc1`. The log holds no failed fetch. Two more logs
(e406606a, 56b263fe) contain the refusal text, but only inside failing
`affected` test output, not as the end of the run. The relaunch c5e422fa,
the same tree plus a clean merge of `1a8fabcc1`, was still waiting for a
host seat at 17:13 UTC behind two RESHER prepush runs. One of them had
held its seat since 15:24 UTC. One event in three days is a small base,
so the saving is per event, not a rate (proposal, Metric).

## Goals / Non-Goals

**Goals:** a wait is never thrown away because main moved cleanly; what the
gate proves is what lands; a conflict is named before any step runs.

**Non-Goals:** moving the seat wait before the checkout; resolving
conflicts; ending runs that are already running when main moves
(`deployment/FR-402`).

## Decisions

- **D1. Refresh inside the seats, in a child gate.** On a behind base, the
  gate runs the unit's refresh command while it holds its seats. It then
  starts `mix gatehouse.run prepush` (the same arguments) as a child, with
  the parent's `GATEHOUSE_HEAVY_RUN` token. That token is how an admitted
  run already runs inside a seat it holds (`deployment/FR-361`). The child
  loads the merged tree's code and configuration, so no step runs on the
  old gatehouse. *Alternative:* merge in the running gate and go on.
  Rejected: the steps, the `.gatehouse.exs` and the gatehouse modules
  would be the pre-merge ones. *Alternative:* take the seats in the unit
  before the checkout. Rejected for now: the seat code would run from
  whatever build the clone last held, and it would change `testing/FR-1231`'s
  "after its own turn" order for every product.
- **D2. The gate knows a command, not git.** `GATEHOUSE_BASE_REFRESH`
  names a command, and the gate checks only its exit code and that the
  base is no longer behind. The merge, the derive phase and their order
  belong to the unit, which already owns the checkout. `Gatehouse.Base.mirror/1`
  returns `{:behind, local, upstream, message}` apart from a failed fetch,
  so a failed fetch is never refreshed.
- **D3. A reproducible merge.** The merge uses the identity
  `lagrange-prepush`, M's committer date and a fixed message, so the same
  S and M give the same commit on any seat clone with the same git
  version. The publish step still does not count on that.
- **D4. Derive again from clean.** The refresh does a forced checkout of
  S, `git clean`, the merge, `mix deps.get` and the derive phase, in that
  order, so the earlier derive's records never block the merge. The
  rehearsal turn is cheap when the merge leaves the lib tree alone: its
  log reads "nothing to rehearse" (c5e422fa).
- **D5. Publish only a green run, leased on S.** `git push origin R:refs/heads/B`
  with `--force-with-lease=refs/heads/B:S`. R descends from S, so the push
  is a fast-forward, which the server mirror accepts. A failed lease means
  that a person moved the branch, so the run keeps its verdict and leaves
  the branch alone. A red run publishes nothing, because the person's next
  push supersedes it (`deployment/FR-386`).
  MEASURED 2026-11-17 on dev1 (task 1.1, read only): the prepush units run
  as the loop account `dev1` (`PREPUSH_AS` with `-s`), and every seat clone
  (`~/prepush/lagrange`, `-2`, `~/prepush/resher`, `-2`) has `origin` at
  the mirror under `PREPUSH_MIRRORS=/srv/git`. Neither `/srv/git/lagrange.git`
  nor `/srv/git/resher.git` has an `update` or `pre-receive` hook (only the
  `.sample` files), and no `core.hooksPath` is set in the system, global or
  repository config. The only receive rule is `receive.denyNonFastForwards=true`
  in both mirrors, which a fast-forward passes. `dev1` owns
  `lagrange.git` and is in the `resher` group that owns `resher.git`
  (`core.sharedRepository=group`, refs and objects group-writable). So the
  leased fast-forward push from the loop account is accepted; the land tool
  need not read R from the verdict.
- **D6. Bounded.** At most two refreshes in one run, so a main that keeps
  moving cannot hold a seat in a loop.
- **D7. Enforcement.** `testing/FR-1316/S1` to `S4` run a fixture checkout
  with a fixture remote and a stub refresh command. `deployment/FR-416`
  and `deployment/FR-417` run `lagrange-prepush` against fixture mirrors in
  `packages/lagrange_host/test/loop_host_prepush_test.exs`, the way its
  supersede and cancel scenarios do.

## Reuse record

- `Gatehouse.Base.mirror/1` and `testing/FR-1234`: adopted. The refusal
  stays as the end of every path that cannot refresh.
- The `GATEHOUSE_HEAVY_RUN` token of an admitted run (`deployment/FR-361`,
  `Gatehouse.HeavyRun.hold/3`): adopted for the child gate.
- The derive phase of `lagrange-prepush` (`coding-loop/FR-389`): adopted,
  moved out of the unit's inline script into a function that the start
  and the `--refresh` entry share.
- `Lagrange.Loop.Land` merge of a moved main (`merge-a-moved-main-before-landing`):
  not adopted. It merges at land time in a loop worktree with the
  runner's identity, while this merge is made in a seat clone before a
  proof. The two are complementary: a refreshed branch needs no merge at
  land time.
- The supersede path of `Gatehouse.HeavyRun.Queue` (`deployment/FR-386`):
  unchanged. A refreshed run keeps its branch and S for supersede checks.
- `cancel-prepush-runs-on-a-passed-base` (draft): complementary for
  running runs, overlapping for queued runs (Open questions).

## Risks / Trade-offs

- [The proved commit is not the one the person pushed] The verdict names
  both, and the branch moves to R only on green, as a fast-forward from S.
- [A merge that is clean as text can break behaviour] The gate proves R,
  the merged tree, so that kind of breakage is what the run catches.
- [A long derive lets main move again before the first step] The child
  gate fetches and checks again, up to two refreshes in all.
- [The loop account pushes to a lane branch] Only on green, and only as a
  fast-forward from the commit the person pushed. Task 1.1 checks that the
  mirror's hooks accept a push from the loop account.

## Migration Plan

None. A unit that sets no `GATEHOUSE_BASE_REFRESH` behaves as today, so
the gate change can land first. Roll back by removing the variable from
the unit.

## Open questions

- Resolved 2026-11-17, owner pick (a): `deployment/FR-402/S2` (draft
  `cancel-prepush-runs-on-a-passed-base`) is narrowed to queued runs whose
  merge with the new main conflicts, in that draft's spec, proposal,
  design D4 and task 2.1. The change was a draft, so no SCR was needed.
  Options were: (a) narrow S2 to runs whose merge with the new main
  conflicts, (b) keep S2 and drop the queued-run refresh, or (c) let S2
  apply only with `PREPUSH_QUEUE` set. A clean merge then costs no wait,
  and a conflicting one leaves the queue as early as S2 wants.

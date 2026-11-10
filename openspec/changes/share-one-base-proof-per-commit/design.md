## Context

`Lagrange.Loop.Preflight.red_base/2` skips the finish gate when the base is
`refs/remotes/origin/green` or the finish gate's ledger
(`Gatehouse.Gates.passed?/3`, `<checkout>/_build/<gate>.passed`) records a
pass at it (`coding-loop/FR-239`). Otherwise it adds a scratch worktree
`/tmp/loop-base-N`, prepares it and runs the gate there. Three facts made
the 2026-11-10 incident:

- The gate records its commit pass (`Gatehouse.Gates.record_commit/3`) in
  the scratch worktree's `_build`, which `git worktree remove --force`
  deletes. A green preflight leaves the base unproven for the next loop.
- The green proof (`lagrange-green` through `lagrange-prepush`) runs `mix
  prepush` in the prepush clone, so its pass lands in that clone's ledger,
  and a proof scoped by `--since` records no pass at all
  (`verification/FR-1180`). The loop sees it only once the mirror's
  `green` moved and the checkout fetched it.
- The green proof's record of what it is proving is the unit
  `lagrange-prepush-<short>` and the files under `PREPUSH_LOGS`, which only
  `lagrange-prepush` knows the place of. The mirror holds its verdicts
  (`green`, `lagrange-green-failed`, `lagrange-green-full`), not its run.

The watch counts every live `Loop` row against the machine's limit
(`coding-loop/FR-012`); a loop is live from `launch/7`, before its
preflight runs.

## Goals / Non-Goals

**Goals:**
- At most one loop preflight proves a commit on a machine, and none while
  the green proof proves it.
- A dead prover frees its waiters at once.
- A verdict, green or red, reaches every loop that waited for it.

**Non-Goals:**
- The green proof deferring to a loop's preflight (proposal, Non-Goals).

## Decisions

**D1. The hold is a `TurnSlots` file named by the commit.** The preflight
takes `<profile root>/proofs/<sha>` with `TurnSlots`' exclusive create and
owner line (`os_pid erlang_pid`). A file whose owner is gone is moved aside
and checked again before it is freed, as a turn slot is, so two loops that
find one dead prover do not both take its place. `TurnSlots` gains
`take_one/1` and `held?/1` over one path; `take/2` and `count/1` are
unchanged. The profile's `root` already holds the turn slots
(`HostProfile.turns_dir/1`), so the hold is per machine for every loop that
reads one profile; `HostProfile.proofs_dir/1` names it.

**D2. A pass is recorded where `passed?/3` reads it.** After the finish
gate passes in the scratch worktree, the preflight appends
`gate<TAB>sha<TAB>tree` to `Gatehouse.Gates.ledger(gate, root)` of the
checkout, the row `record_commit/3` writes. It does not call
`record_commit/3`: that function records only a clean checkout whose HEAD
is the commit, and the loop's checkout HEAD is not the base.

**D3. A red verdict lies beside the hold.** The prover removes
`<sha>.red` when it takes the hold and writes its reasons there before it
frees the hold. A waiter that sees the hold freed reads, in order: the
ledger or green (`proven`), then `<sha>.red`, and takes the hold itself
only when neither is there. A loop that starts after the proof ended takes
the hold and proves again, so a flaky red does not refuse every later
loop.

**D4. The green proof writes `lagrange-green-proving`.** Before
`lagrange-prepush --wait`, `lagrange-green` writes `SHA<TAB>$$` to
`$mirror/lagrange-green-proving` through a temporary file and `mv`, as its
other records. It removes the file at the start of each round, so after
the verdict and the move of `green` or the marker of that round, and on
exit through a trap. The loop finds the mirror as the URL of the base's
remote when that URL is a directory, as for the `loop_host` role's
checkouts, cloned from the mirror. The remote is the one a remote branch
names (`origin` of `origin/main`); for a bare branch, as the server watch's
default `main`, it is `branch.<branch>.remote`, else `origin`. It checks the
process with `kill -0`; the loop and `lagrange-green` run as the same
account. After the record is gone the waiter reads the mirror's
`refs/heads/green` (the base is proven when it is an ancestor of green)
and `lagrange-green-failed` (red when its first field is the base); it
fetches nothing, as `coding-loop/FR-239` asks.

**D5. The watch holds starts, not loops.** `Watch.tick/2` asks
`BaseProof.prover/3` for the commit each approved change starts from
(`Git.start_point/3`, D6) unless `Preflight.proven/3` finds
it proven, and `decide/2` puts every ready change in `waiting` with that
reason while a prover exists. No hold exists yet for a commit nobody
proves, so of the lines `decide/2` would start in one tick from one such
commit (ctx `:unproven`, id to sha) it starts the first and records the
rest waiting, without a seat, on that line's loop; the next tick finds its
hold. `tick/2` asks once per start commit, not once per change. Plan runs
run no preflight and are not held.

**D6. A loop on main starts from green.** The owner's rule is that loops
take `green` only (standing permission 4). `Runner.run/3` keeps `base`
(`opts[:base]` or `Gatehouse.Base.ref/1`) for landing and the gates' diff, and asks `Git.start_point/3` where to cut the branches
and what the preflight proves: `origin/green` when the base is `main` or
`origin/main`, the checkout has `refs/remotes/origin/green`, and `git diff
--quiet origin/green <base> -- openspec/changes/<change>` holds for every
change. The last check keeps a change approved or edited on main after
green moved from starting on a tree that lacks it; such a loop proves its
base through D1. Between tasks `bring_base` (`coding-loop/FR-253`) brings
the start point, `origin/green` while the loop started from it, not the
base: merging main at once would put the coder on an unproven, possibly
red tree, and its turns would go to findings it did not cause. Main comes
in at land, which rebases onto the base and runs the land gate there. A
resumed loop computes the start point again for its change. The watch
passes its base through unchanged, so the loops it launches start from
green the same way. Landing on `green`
instead was rejected: `green` moves only after the server's prepush.

## Reuse record (Principle XI)

- `Lagrange.Loop.TurnSlots`: the exclusive owner file and its stale check,
  reused for one named file (D1).
- `Gatehouse.Gates.ledger/2` and `passed?/3`: the existing proof record,
  written by the preflight in its existing row format (D2).
- `lagrange-green`'s mirror records (`lagrange-green-failed`, `green`):
  the existing verdicts, read by the loop (D4).
- Considered and not taken: `Gatehouse.HeavyRun`'s port seats (they hold
  a run, not a commit, and a waiter on one would hold a heavy seat); the
  systemd unit `lagrange-prepush-<short>` (its logs and exit file live
  under `PREPUSH_LOGS`, which the loop does not read).

## Risks / Trade-offs

- [A hung prover holds its waiters] → its owner is alive, so they wait, as
  each would have hung on its own proof before; no timeout is added.
- [The mirror is not a directory (a Mac checkout of GitLab)] → no green
  record is read; loop-to-loop sharing still holds.
- [A process id reused by another process of the account] → the waiter
  waits until that process ends; the record is removed by the next round
  of `lagrange-green` in any case.

## Migration Plan

No data moves. The proofs directory is made on first use. Rollback:
revert; leftover `proofs/*` files are ignored.

## Context

All seven findings are MEASURED 2026-11-16 and recorded in the proposal's
table. This change plans them together because each is a few lines of
behaviour and none justifies a change of its own.

## Decisions

### D1. One schema check, run before any command but `setup` (FR-512)

`Mix.Tasks.Lagrange.Loop` asks the migrator for the pending versions
once, before it dispatches. Pending versions or a missing table give the
one-line error; a database that cannot be reached gives its own existing
error. The check reads the migrations table only, so it adds no query to
a healthy run beyond one. `setup` is exempt because it migrates. The
rehearsal database keeps `coding-loop/FR-474`, which names the missing
column and `--on HOST`.

### D2. Standard output belongs to the protocol (FR-513)

Options: (a) `mcp` starts with `--no-compile` and a prior `setup` or
deploy builds; (b) the server redirects the Mix shell to standard error
before it compiles; (c) both. Recommendation (c): the muontrap rebuild
check prints on every start because its `Makefile` target is not
up to date, so (b) alone leaves a noisy start and (a) alone fails a host
whose build is stale. Under (c) a stale build compiles with its output on
standard error, and a current one prints nothing. The first byte on
standard output is the first frame.

### D3. Repair, then remove, as the pool user (FR-514)

The cause is a tool in the turn that sets an explicit mode or creates a
directory without group write, so umask 0002 (`coding-loop/FR-240`) does
not hold. Options: (a) a shared group and umask only (already there,
insufficient); (b) a normalisation run through `lagrange-as` as the pool
user when the turn ends: group `lagrange_loop_group`, `g+rwX`; (c) a
removal fallback: when removing a worktree fails with a permission
error, run the removal through `lagrange-as` as the owner of the failing
path. Recommendation: (b) and (c). (b) keeps the tree usable for the loop
user while it lives, (c) covers a turn that was killed before (b) ran,
which `coding-loop/FR-475` already ends. The role that grants
`lagrange-as` is the `loop_host` role; this change adds no sudo rule
beyond the existing one.

MEASURED 2026-11-22 (proposal, Evidence for FR-514): (b) is not enough
for a build. Mix touches `ebin` with an explicit time and copies into
`deps/*/priv`; setting a time needs the owner, not group write. Added:
(d) a pool user's turn builds into `_build/pool-<user>` through
`MIX_BUILD_ROOT`, so the loop user's `_build/<env>` is never another
account's; (e) a gate that fails `not owner` on a foreign path under
`_build` or `deps` removes it through `lagrange-as` as its owner, the
removal of (c), and runs once more. Recommendation: (b), (c), (d) and (e).
`deps` stays shared: a pool user's `deps.get` is (b)'s and (e)'s case.

### D4. A claim at the first task commit (FR-515)

`lane.new --change` already claims. The gap is every other start. The
task commit is the one command each lane runs for each task, so it is
the place a claim cannot be skipped. It reads the change from its
argument and the branch from `HEAD`; with no branch (detached) it
refuses, as `claim` does (`coding-loop/FR-241`). A remote that does not
answer refuses the commit with `no claim taken: remote did not answer`
only when the change is approved; a draft change takes no claim.

### D5. One line per heading (gates/FR-023)

The page's row (2676) cannot hold more than a short page. A record goes
to `docs/measurements/<year>.md` under the same heading, and the page
keeps the newest line. The command does both so a lane does not touch the
page by hand. Task 3.1 cuts the page back to its row once.

### D6. Judge a memory peak against the load it was taken at (gates/FR-024)

Options: (a) widen the bound; (b) scale by load; (c) re-run once alone.
(a) hides real growth; (b) needs a model of load to memory that the
measurement does not support (17 MB to 150 MB at load 40 is one
sample). Recommendation (c): a real regression reproduces alone, a load
artefact does not. The cost is one more run of a failing step, bounded by
the step's own time. The message names the load of both samples so a
person sees why.

### D7. Spec sizes

`verification` after the move of `bring-the-other-specs-under-their-bytes-ceilings`:
180009 - 19250 = 160759 bytes, still over. The second subject is chosen
from the bytes of task 1.1, by the rule and script of
`split-the-testing-capability` (ids unchanged, text byte for byte).
`coding-loop` has no candidate in an approved change; measured on this
tree, the subject of coder sessions (FR-021, FR-022, FR-033, FR-034,
FR-051 to FR-053, FR-242 to FR-246, FR-254, FR-279, FR-283, FR-285,
FR-347 to FR-350) is 49656 bytes and would leave `coding-loop` at 114546.
Landing (FR-249, FR-251 to FR-258, FR-260, FR-261, FR-266, FR-268, FR-288)
is 20954 and staging deploy (FR-045, FR-046, FR-309, FR-320, FR-398 to
FR-400) is 12190. The owner picks in the SCR of task 1.1.

Owner picks, 2026-11-16: coder sessions leave `coding-loop`; for
`verification`, the smallest subject that brings it under the cap on the
`main` of task 1.1. For D6 the owner takes (c), one re-run alone.
Task 1.1 records these picks in its SCR instead of asking again.

## Risks

- FR-512 adds a query to every command; D1 keeps it to one read of the
  migrations table.
- FR-515 makes a task commit depend on the remote; D4 restricts it to
  approved changes and gives the failure a name.

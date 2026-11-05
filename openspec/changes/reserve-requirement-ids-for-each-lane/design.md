## Context

`Gatehouse.OpenSpec.IdNext.next/4` takes the highest id declared in the
checkout's tracked specs and changes, or cited by tracked source, and
counts on from it. Each lane runs in its own worktree, so it does not
see the drafts of other lanes. MEASURED 2026-11-05 (see
`remove-the-places-agents-get-stuck`, design row 8): 50 colliding ids
across 35 change pairs in four days of parallel lanes, 6 renumber
commits on `main`.

All lanes of an orchestration are worktrees of one clone, so they share
`git rev-parse --git-common-dir`. The catch ledger
(`verification/FR-078`) already lives there for the same reason.

## Decisions

### D1. A reservation file in the common git directory

`<git-common-dir>/gatehouse/ids.tsv`, one row per id: id, branch,
worktree path, time. Never committed. `id_next` takes an exclusive lock
(`File.open(lock, [:write, :exclusive])` on `ids.tsv.lock`, retried for
up to 5 s, a lock older than 60 s taken over), reads the file, prunes
ended reservations (D2), computes the next ids past both the declared
ids and every id reserved by another branch, appends its rows and
releases the lock.

Alternative: a git ref per reservation (rejected: refs are shared
across clones only after a push, which lanes never do, and ref writes
are slower to prune). Alternative: reserve by committing a placeholder
spec (rejected: it touches the tree and the gates).

### D2. A reservation ends on its own

A row is dropped when its id is declared on the base branch (the ref
the gate diffs against), because then the ordinary count passes it; or
when its branch no longer exists (`git show-ref --verify`), because the
lane is gone. A branch asking again gets ids past its own
reservations too, so it never gets one id twice.

### D3. `--peek` for a look

`--peek` prints what the next ids would be and writes nothing, for an
orchestrator planning lanes. Its output says the ids are not reserved.

### D4. The `ids` check is unchanged

`verification/FR-070` still compares the open changes and specs, and
its next-free value is still one past the highest declared id. Its
refusal's fix line (`remove-the-places-agents-get-stuck`, D3) names
`id_next`, which reserves.

## Reuse record

- `Gatehouse.Catches.path/1`'s use of `--git-common-dir`: the same
  directory, a sibling file.
- `Gatehouse.OpenSpec.IdNext.next/4`: kept; a reserved set is one more
  input to its maximum.
- Considered: `:global` locks (rejected: each `mix` call is its own VM).

## Enforcement

`verification/FR-1105/S1` to `S4` in `gatehouse_openspec`'s suite, over
a fixture repository with two linked worktrees.

## Risks / Trade-offs

- **Abandoned branches hold ids.** Ids are cheap and gaps are already
  allowed; a deleted branch frees its rows at the next call.
- **A reservation outlives a draft that dropped the id.** Same answer:
  a gap, which the monotonic rule already accepts.
- **Clock skew is irrelevant.** Time is for people reading the file;
  nothing compares it but the stale-lock check, on one machine.

## Open Questions

None.

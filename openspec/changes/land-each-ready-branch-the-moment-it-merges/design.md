## Context

See `proposal.md`, "Evidence". The drivers of `coding-loop/FR-358` live in `Gatehouse.MergeDrivers`; the landing
commands are `Ops.Land` (`coding-loop/FR-249`), `Ops.Land.Batch` (`coding-loop/FR-359`) and `Ops.Ship`
(`coding-loop/FR-256`).

## Decisions

- **D1. Fail closed on a catalog key.** A key both sides changed differently stays marked, even when the two sides
  differ only in `#:` reference lines. Rewriting references is `mix gettext.extract`'s job, and a driver that
  guessed would hide a real translation conflict. A side that does not parse as a catalog takes git's text merge.
- **D2. Sorted by `msgid`.** The output is sorted by `msgid`, ties by `msgctxt`, the header (`msgid ""`) first, as
  `mix gettext.extract` writes with `sort_by_msgid: :case_sensitive`. Two merges of the same three texts give the
  same bytes, whatever order the sides had.
- **D3. The driver loads from source.** `priv/po_merge.exs` requires `lib/gatehouse/merge_drivers/po.ex`, which uses
  the standard library alone, as `record_merge.exs` does, so a seat clone with no build merges catalogs too.
- **D4. Writers by glob, each run once.** `merge_writers:` is a list of `{glob, args}`; the first glob that matches
  a path names its task, and a task that owns several changed paths runs once. A built-in snapshot writer wins.
  A path with no writer fails the regeneration naming `merge_writers:`.
- **D5. Registration writes only what differs.** `Gatehouse.MergeDrivers.set/2` reads each key first, so the many
  worktrees a loop places side by side do not contend for the repository's config lock. A worktree names the
  scripts at the place gatehouse has in the loop's own project (`packages/gatehouse` or `deps/gatehouse`), so the
  shared value fits every worktree of the repository.
- **D6. Seats copy the first clone.** Only the first seat clone has a work tree, deps and a build; it runs
  `mix gatehouse.merge_driver`, and its `merge.*` keys are copied to the other seats, so the values have one source,
  `Gatehouse.MergeDrivers.config/1`. A held first seat is left to its run.
- **D7. Ship replaces its train.** The old ship (one tree, one whole prepush, one push) is removed, not kept
  behind a flag. A branch lands once it merges and compiles (owner, 2026-12-12: no landing waits on a heavy check)
  and only `main` moves; its affected tests and the precommit steps run in the queued prepush; `green` stays for the whole proof, which is queued after the last landing with
  `--branch main --sha HEAD --repo ROOT` and not waited on.
- **D8. One agent, no agent turn.** A branch conflicted after the drivers is not merged by an agent inside ship
  (`coding-loop/FR-1972`): ship lists every such branch with its paths and the one command that ships them again,
  for one agent session.
- **D9. A moved main builds once more.** A push leased on the main a branch was built on fails when another
  landing moved `main`; ship fetches and builds that branch once more on the new main. A second move names the
  branch red and goes on.

## Risks

- A catalog where both lanes shift the same entry's `#:` line numbers stays conflicted (D1). Measure it on RESHER's
  next landings before relaxing.
- A landed branch may fail a test or a precommit step; the queued prepush catches it and it is fixed forward or its
  culprit ejected (`coding-loop/FR-1586`). The cost of a red `main` for minutes is lower than a day of held branches
  (incident of 2026-12-12 in the proposal).

## Forward review

### Related changes

`land-a-batch-in-one-command` (`coding-loop/FR-358`, the drivers), `eject-a-landings-culprit-by-its-failing-tests` (land on affected tests, fix forward) and the queued prepush of the heavy-run queue. `coding-loop/FR-1972` is not used: ship starts no agent turn (D8).

### Options

One-way door: the old ship (one tree, one whole prepush, one push) is removed, not kept behind a flag (D7). Rejected: keeping both, which leaves two landing paths to keep green.

### Load and time budget

Per branch: one merge, one `mix compile` and one push, with one more build when `main` moved (D9). One whole prepush is queued after the last landing and never waited on.

### Complexity

Linear in the branches given; each is built at most twice (D9).

### Resource bounds

One throwaway detached tree at a time, removed after each branch; the caller's checkout is unchanged.

### Recursion and re-entry

None: a branch is retried once on a moved `main`, then named red (D9). A second ship of the same branches lands only what is not on `main`.

### Failure and degraded mode

A red or conflicted branch is named, with its failing step or paths, and the next branch goes on; the command exits non-zero when a branch did not land. A failed queue of the prepush is printed and does not undo the landings.

### Security and tenancy

Unchanged: pushes go to `main` alone, leased on the main the branch was built on, as `GATEHOUSE_ACTOR=orchestrator`.

### Public interface

`mix lagrange.ship BRANCH... [--log PATH]` (`coding-loop/FR-256`); `merge_writers:` in `.gatehouse.exs` (`coding-loop/FR-2691`); the `po` merge driver (`coding-loop/FR-2690`).

### Observability

One `--log` row per landed branch with the pushed sha and the undo command; the queued prepush's id is printed.

### Second and third step

Relax D1 for `#:` reference lines once RESHER's landings are measured; ship branches as they turn ready, from the loop.

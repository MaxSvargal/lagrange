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
  behind a flag. A branch lands on its affected tests (`mix gatehouse.affected --since` the main it was built on)
  and only `main` moves; `green` stays for the whole proof, which is queued after the last landing with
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
- Affected tests miss what the closure does not see; the queued full run catches it and is fixed forward.

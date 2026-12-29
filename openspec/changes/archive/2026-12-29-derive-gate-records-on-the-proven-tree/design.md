## Context

See proposal.md, Why. MEASURED 2026-11-13 on the loop host from
`~/loops/logs/prepush-*.exit` and `.log`: 98 host prepushes, 29 green, 67
red; about 27 reds on `loop.rehearsal` with a record of an older lib tree,
about 17 on `package_surface` with stale rows from `main`. Record:
`docs/agents/measurements.md`, "From the host prepush verdicts".

Two rules decide the design. The proof must be of the tree that lands,
and a lane fails only for what its diff did.

## Decisions

### D1. The records travel as a patch with the pass

The host prepush runs in a seat's clone of the mirror. Before its first
step it runs the derive phase:

1. `mix lagrange.loop rehearse --stale` (`coding-loop/FR-351`): one turn
   for every open change whose record names another lib tree.
2. For each baseline step, the step with `--write` restricted to dropping
   rows that no longer hold (`testing/FR-303/S4`).
3. `git diff --binary` of the result, written beside the exit file as
   `prepush-<short>.records.patch`, and the tree id of the worktree after
   the patch as `prepush-<short>.tree`.

The steps then run on that tree, and a green run records its pass under
that tree. `mix gatehouse.passed.import prepush SHA --patch FILE` applies
the patch on SHA in the importing checkout, commits it alone as
`Derive gate records for <short>` (trailer `Records-For: <sha>`), and
imports the pass for the new commit, whose tree equals the recorded one.

Alternative: the host commits and writes a ref to the mirror. Refused: a
host that writes refs needs push rights and a person's say, and two
landings could race on the ref.

Alternative: rehearse in the lane. Refused: the lane often has no
signed-in CLI, and the tree it rehearses is not the tree the host proves
after the base moved.

### D2. Which records the derive phase may write

Only `openspec/changes/*/rehearsal.txt`,
`openspec/changes/archive/*/rehearsal.txt` (`coding-loop/FR-252`) and the
baseline and ceiling files the steps name. A patch touching any other
path is refused at import, naming the path. A rehearsal does not change
`packages/lagrange_loop/lib`, and a dropped row changes no measured
input, so the derive phase cannot change what the steps measure.

### D3. A lane's own changes

`coding-loop/FR-390` reuses the touched scope of
`check-only-the-diffs-rehearsals-at-commit`: a change is the lane's when
the diff touches its directory or a `Change:` trailer of the range names
it. The rule then applies in every gate, `prepush` and the landing
included, with one difference: inside the host prepush the derive phase
has already refreshed every stale record, so a remaining stale record of
the lane's own change means the rehearsal turn did not converge, and the
step fails with the rehearsal's outcome (`coding-loop/FR-252`).

### D4. A finding at the base

`testing/FR-1249` runs the baseline step's finder over the base tree
(`Gatehouse.Base.ref/1`, the fork point the verdict mirror judges) from
the cached facts of `testing/FR-1052`, and subtracts. A finding is the
lane's when its key (row text, or subject and kind for a missing row) is
absent at the base. The base pass costs one cached scan, about 3 s warm
(MEASURED 2026-11-05, `testing/FR-1052`).

### D5. Where nothing derives

On a workstation or in a run with `PREPUSH_DERIVE=0`, nothing is written.
The base notes are printed as one block at the end of the run with the
commands that refresh them (`mix lagrange.loop rehearse --stale`, the
step's `--write`), and the verdict stays green when nothing else failed.

### D6. The hand-back imports the patch, the landing does not

Owner pick, 2026-11-15. `mix gatehouse.handback` reads the log path from
the `lagrange-prepush --wait` output, fetches `<stem>.records.patch` beside
it over ssh and imports the pass with that patch, so the lane branch holds
the records commit before it is landed; with no patch there it imports the
plain pass. `mix lagrange.land` imports no patch: it merges the records
commit like any other commit of the branch, and on its own tree a stale
record of another change is a base note by `coding-loop/FR-390`, so the
landing needs no derive step of its own.

The records commit is a plain commit with a `Records-For:` trailer and no
`Change:` trailer. The shipped commit hooks require no `Change:` trailer,
so they accept it; the rehearsal step's touched scope still finds the
lane's own changes from its other commits and its diff.

Alternative: the landing applies the patch too. Refused: the landing's
tree is the merged tip, not SHA, so a patch made on SHA would have to be
applied on another tree than it was proved on.

## Reuse record

- `Lagrange.Loop.Rehearsal` and `mix lagrange.loop rehearse --stale`
  (`coding-loop/FR-351`) for the one turn.
- The touched scope of `Ops.LoopRehearsal` (`coding-loop/FR-246`, as
  `check-only-the-diffs-rehearsals-at-commit` narrows it).
- `Gatehouse.Bookkeeping` and each step's `--write` for stale rows
  (`testing/FR-303/S4`).
- `Gatehouse.Base.ref/1` and the mirror judgement of
  `judge-every-verdict-against-the-mirror` for the base.
- `mix gatehouse.passed.import` (`testing/FR-1111`) for the tree-keyed
  pass.
- The cached package-surface facts (`testing/FR-1052`) for the base scan.

Enforcement: `Ops.LoopRehearsal` and each baseline step return a failure
only for lane findings; `lagrange-prepush` runs the derive phase; the
import refuses a patch outside D2's paths.

## Risks

- A rehearsal turn spends agent tokens on every host prepush after a lib
  change. One turn serves all stale changes (FR-351); the cheapest model
  runs it.
- A row a lane should have dropped and did not becomes a base note for
  the next lane instead of its own red. The derive phase drops it at the
  next host proof, so it lives one landing at most.
- Two landings importing patches for the same base: each patch applies on
  its own SHA; the second landing's merge sees the first's records and
  its own derive phase writes nothing for them.

## Open Questions

- `coding-loop/FR-360/S1` (in `judge-every-verdict-against-the-mirror`,
  not landed) has `prepush` refuse 37 stale records of other changes.
  Options: (a) a spec change request on FR-360/S1 when that change lands,
  so both run modes report the same 37 as base notes; (b) keep FR-360 as
  written and let the derive phase make the set empty before the step.
  Recommendation: (a); FR-360's point, the same verdict alone and inside
  the gate, holds under either.
- `testing/FR-303` moves to the `gates` spec in
  `split-the-testing-capability`. Options: (a) add FR-1249 now and leave
  FR-303 unchanged, as here; (b) a MODIFIED delta on FR-303 after the
  split lands. Recommendation: (a), so this change does not race the
  move (that change's SCR-001).

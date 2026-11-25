## Context

A host's heavy seats are TCP ports `Gatehouse.HeavyRun` holds; a gate run
takes one through `hold/3`, a queued run through the heavy-run queue's
`take/3`. `Gatehouse.Gates.Overload` reruns a step that failed over its
ceiling on the seat with the most room, a check host over SSH included,
by sending a git bundle of the commit over the host mirror's base. The
loop's watch and status read every change's `contract.yaml` through
`Gatehouse.OpenSpec.Contract`. The coder of a loop host may run as
another Unix account through `sudo -n lagrange-as` (`coding-loop/FR-240`)
in the runner's worktree.

## Goals / Non-Goals

**Goals:** no loop or gate waits on a machine doing no work, and no host
fault keeps a change out of the loop for good. **Non-Goals:** those of
the proposal.

## Decisions

**D1. Away, not released (`testing/FR-1448`).** `HeavyRun.away/2` closes
the run's seat sockets around the remote part and takes them again in
arrival order after; the run keeps its arrival record, so it is first in
line again, behind only what was admitted meanwhile. Releasing and
re-entering the queue would put it last.

**D2. One arrival order (`testing/FR-1449`).** A gate run records when it
began to wait (`Gatehouse.HeavyRun.Arrival`); the queue passes its head's
`enqueued` time as `since:` to `HeavyRun.admit/2`, which answers
`{:behind, label}` when an older gate run waits, and a gate run waits
for an older live queue head. Retry rates no longer decide.

**D3. A bundle over the parents (`testing/FR-1450`).** When the commit is
an ancestor of the mirror's base, `base..ref` is empty; the bundle then
holds `ref --not commit^@`, the commit alone over its parents, which the
mirror has. A seat's refusal (`{:refused, reason}`) leaves it out of the
next pick; the rerun is not counted until a seat ran it.

**D4. Parse once, keep on disk (`coding-loop/FR-666`).**
`Contract.yaml/1` keeps parsed texts by digest in the process (512
entries) and per account in `~/.cache/gatehouse/contract-yaml` as
`DIGEST-YAMLVSN.json`, kept only when it reads back equal and never
turned into a term from the file (`sobelow` refuses `binary_to_term` on
it), written through a rename, touched on a hit and pruned after 30 days once per
process. `DependencyMet` reads each change's text once per call.
MEASURED 2026-11-21 on the RESHER tree (172 changes, 97 contracts,
3.9 MB): one `Watch.read` took 28.4 s with no cache, 9.6 s with the
process cache and 7.9 s with `DependencyMet` reading each text once;
`Watch.approved` with the roadmap took 11.3 s cold and 5.3 s warm with a term cache, and 8.1 s cold and 4.1 to 5.5 s warm with the JSON one. Row in
`docs/agents/measurements.md`.

**D5. A failed placement is a failed loop (`coding-loop/FR-667`).**
`Runner.place/6` returns `{:not_placed, reason}` for any result of
`Worktree.create` or the branch adds other than `:ok`; `start/7` records
it and finishes the loop.

**D6. One build root per account (`deployment/FR-494`).** The coder's
shell sets `MIX_BUILD_ROOT=$PWD/_build/as-$(id -un)` and copies the
worktree's `_build/dev` and `_build/test` into it once, so its first
compile is not cold. Group permissions cannot fix the fault: setting a
file's times explicitly needs its owner. `Slot.switch/4` removes, after
the clean, each build tree holding a file of another account
(`find ! -user UID`), which repairs slots compiled before this change.
Running the runner's steps as the coder instead would need sudo on every
step.

**D7. Failed changes retry like stalled ones (`coding-loop/FR-665`).**
`Lagrange.Loop.Failures.held/4` reads, per approved change whose newest
code loop failed outside the refused, orphaned, stopped and
platform-crash paths, a head: the loop, the run of failed loops in a row,
and a case `:due` (base moved past the loop's commit, or
`failed_retry_hours:` passed since its last event), `:waiting` or
`:final` (more than `failed_retries:` in a row). The watch drops a due
change from `ran` and resumes it from the loop's branch; `alert/3` keeps
one person item per final head. The defaults are one retry and six
hours: one more try catches a host fault, a second failure is the
change's.

## Risks / Trade-offs

- [A retry repeats an expensive failure] -> at most `failed_retries:`
  in a row, then a person.
- [A seeded build root costs disk] -> one copy per slot and account,
  removed with the slot.
- [A kept contract goes stale] -> keyed by the text's digest and the
  parser's version.

## Reuse record

- `Lagrange.Loop.Stalls`: the head and case shape of D7.
- `Watch.resume_from/4`, `Inbox.alert/3` and `Inbox.close/3`.
- `HeavyRun.hold/3` arrival records for D1 and D2.

## Forward review

### Related changes

- `admit-every-gate-run-through-one-seat` (approved): routes every gate
  run through the queue, which makes D2's gate-run side moot once it
  lands.
- `collect-ended-loop-units-and-count-only-real-failures`
  (`coding-loop/FR-662`): unit outcomes; a failed unit's loop is what D7
  retries.

### Options

Two-way doors: health settings, a cache directory, a shell line.

### Load and time budget

D4 cuts a status read on RESHER from minutes to seconds; D7 adds one
read of loops and events per tick.

### Complexity

Linear in changes and loops.

### Resource bounds

The disk cache grows with distinct contract texts and is pruned after
30 days.

### Recursion and re-entry

A retried change is a new loop; the count stops it.

### Failure and degraded mode

An unwritable cache directory leaves the process cache; a failed seed
copy leaves a cold first compile.

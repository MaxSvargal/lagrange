## Context

`{later: REASON}` (`verification/FR-9167`) makes a task deferred: `Gatehouse.OpenSpec.DependencyMet.finished?/1` counts it done, so dependents start, and `ArchiveReady` does not count it open. The archived change keeps it with its box open, so after the archive the work has no owner, and nothing says where it goes. The archive is `Gatehouse.OpenSpec.Archive.run/3`, called by the loop's `Lagrange.Loop.Finish.archive/3`, by `ArchiveReady`'s dry run and by `mix gatehouse.openspec.archive`.

## Goals / Non-Goals

**Goals:** a waiting task names its target; the change archives in the same run and the task lands in its target.

**Non-Goals:** a command that writes `{later:}`; moving tasks of a change that still has open work; the planner, which already treats such a dependency as met.

## Decisions

- **D1. The target is the marker's first word.** An open change id or a repository file path; the rest stays the reason, so a tag reads `{later: docs/agents/measurements.md a day of 178}`. *Alternative:* a second marker `{to: TARGET}`. Rejected: two markers to keep in step on one line.
- **D2. The move lives in the archive.** `Archive.run/3` moves first and restores on a refused archive, so every archive path (loop, dry run, person) moves the same way and the move rides in the archive commit. *Alternative:* a runner step before the finish. Rejected: a person's archive would skip it.
- **D3. A moved line is ticked with `{no-behavior: moved to TARGET}`** in place of the marker, so `task_ledger`'s record rule and its refusal of a ticked `{later:}` both hold.
- **D4. Existing tags get a target** in the same commit, so the status check is green on the tree it lands on: `docs/agents/measurements.md` for a measurement, a change that owns the work where one is named, else `docs/agents/later.md`.

## Risks / Trade-offs

- [A target change is archived before the source] -> the tag no longer resolves; the status check names it and the task stays deferred as before.
- [Two lanes edit one target's `tasks.md`] -> a text merge; the archive appends at the end.

## Migration Plan

Twelve open changes' later tags gain a target. Rollback: revert; the tags still read as deferred.

## Open Questions

None.

## Reuse record

- `Gatehouse.OpenSpec.Tasks.parse/1` and `deferred?/1`, `Gatehouse.OpenSpec.Tree.changes_dir/1`, the status check's marker findings, `Lagrange.Loop.Followup`'s block reading as the pattern.

## Forward review

### Related changes

- `defer-task-depth-and-whole-changes`: required, it defines `{later:}`.

### Options

Two-way door: one marker reading and one archive step.

### Load and time budget

One read of the change's `tasks.md` and one write per target, at archive time.

### Complexity

O(lines of the change's `tasks.md` x moved tasks).

### Resource bounds

None new.

### Recursion and re-entry

A moved task is open in its target and may be deferred again; each archive moves once.

### Failure and degraded mode

An unresolved target: the task stays deferred and listed, as before. A refused archive: every written file is put back.

### Security and tenancy

The target is a relative path inside the repository; `..` and absolute paths resolve to nothing.

### Public interface

The `{later: TARGET REASON}` reading, `Gatehouse.OpenSpec.Later`. Compatible with every tag that names a target.

### Observability

The status check names each unresolved tag; the archive commit shows each moved line.

### Second and third step

A product's own docs serve as targets with no change.

### Grounding

`packages/gatehouse_openspec/lib/gatehouse/open_spec/archive.ex:1-36`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/dependency_met.ex:68-71`.

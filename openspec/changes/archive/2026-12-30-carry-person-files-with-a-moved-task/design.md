## Context

`Gatehouse.OpenSpec.Later.move/2` appends a deferred task's lines to its target and ticks the source line. It reads no file under `person/`.

## Decisions

- **D1. Copy, not move.** The archived change keeps its files, so its own ticked tasks still name what they ran.
- **D2. The next free number of the target.** The archived names start at 001 in every change, so a kept name would meet the target's own.
- **D3. One line names the origin.** A Markdown action often says "this change" or "task 4.5"; the copy ends with the change and task it came from. A patch is copied as it is.
- **Rejected: a separate command.** The move is already part of the archive.

## Risks / Trade-offs

- A task deferred to a file, not a change, keeps the source name: a file holds no `person/` folder.

## Open Questions

None.

## Forward review

### Related changes

- `verification/FR-10632` and `verification/FR-10633` (living): the marker and the move this change extends. No open change touches `Gatehouse.OpenSpec.Later`.

### Options

Two-way door: the copy is plain files in the target change, and removing the code returns to the old move.

### Load and time budget

One archive reads the person files of the source and of each target: a few files of some KB, no measured cost beside the archive's own validation.

### Complexity

Linear in the person files of the source and its targets; today at most a dozen each.

### Resource bounds

No process and no connection. A crash between two copies leaves untracked files in the target, which `git status` shows and the next run numbers past.

### Recursion and re-entry

The move runs once per archive; a second run finds the source line ticked and moves nothing.

### Failure and degraded mode

A named file that is not in the source stays as written in the moved task. When the archive refuses, `restore/1` removes the copies with the other edits.

### Security and tenancy

n/a: files of one repository, no secret and no tenant data.

### Public interface

`move/2` and `restore/1` keep their shapes; the list between them also holds the copies.

### Observability

The archive's diff shows each copied file beside the moved task. Count of moved tasks that name a missing person file: target 0.

### Second and third step

None planned: a file target keeps the source name.

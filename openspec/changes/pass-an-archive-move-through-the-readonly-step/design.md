## Context

The loop archives a converged change in one runner commit
(`Lagrange.Loop.Finish.archive/3`): `openspec archive` moves
`openspec/changes/<C>/` to `openspec/changes/archive/<date>-<C>/` and
applies the change's delta specs to `openspec/specs/**`. The readonly step
judges the branch's diff against the base path by path, a rename as a
deletion and an addition, so both halves of the move and every synced spec
are findings when their globs are read-only.

## Evidence

- RESHER runs 0b5cf230 (194) and a1edcd72 (197): `red step readonly:
  openspec/changes/archive/<date>-<change>/contract/<file>.exs`; b8ff3888
  (230): `openspec/specs/reference-data/spec.md`.
- `packages/gatehouse/lib/gatehouse/base.ex:369` diffs with `--no-renames`;
  `packages/gatehouse/lib/gatehouse/readonly.ex:61` turns every held path
  without a person commit into a finding.

## Goals / Non-Goals

Goal: a commit that is an archive passes, recognised by what it holds.
Non-goal: any switch or trailer that opens read-only paths.

## Decisions

- **D1. Recognise the archive by content, not by git's rename pairing.** A
  path passes when the working tree's archived copy has the base's blob of
  the source path. Git's `-M100%` pairs identical blobs across unrelated
  paths; comparing the two paths directly cannot.
- **D2. Specs pass only as the archive tool's output.** The base's
  OpenSpec tree is copied to a scratch directory, each archived change put
  back as the working tree holds it, and `Gatehouse.OpenSpec.Archive.run/3`
  run there; a spec path passes when its content equals that output. A
  replay that fails passes nothing.
- **D3. Gatehouse asks its extensions.** `Gatehouse.Readonly` knows no
  OpenSpec layout; the optional `readonly_written/3` callback of
  `Gatehouse.Config.Section` lets `Gatehouse.OpenSpec` answer, and a
  product's own readonly step may call `ArchiveMove.written/3` directly.

## Risks / Trade-offs

- [A contract a person changed in the lane, then archived] -> its archived
  copy differs from the base and stays a finding; the person's own commit
  rule (`verification/FR-9121`) still applies to it.
- [The replay costs an `openspec archive` run] -> only when a read-only spec
  path changed and a move is in the diff.

## Forward review

### Related changes

- `pass-a-readonly-path-only-persons-changed`: independent; it passes a
  person's commits, this passes an archive's output whoever commits it.

### Options

Two-way door: one optional callback and one module.

### Load and time budget

Two `git ls-tree` calls per step run with a read-only change; one blob
compare per held path under a moved change; one `openspec archive` run
per archived change only when a read-only spec path changed.

### Complexity

O(held paths x archived changes in the diff).

### Resource bounds

One scratch copy of the base's OpenSpec tree, removed after the run.

### Recursion and re-entry

n/a.

### Failure and degraded mode

A git, tar or archive failure passes nothing: today's findings.

### Security and tenancy

Content is compared with the base, which the agent cannot write for the
commit under check; no switch or trailer opens a path.

### Public interface

Optional callback `readonly_written/3`; public
`Gatehouse.OpenSpec.ArchiveMove.written/3`. Compatible.

### Observability

A path the archive did not write keeps its finding, named as before.

### Second and third step

A product's own readonly step calls `ArchiveMove.written/3`.

### Grounding

`packages/gatehouse/lib/gatehouse/readonly.ex:49-71`,
`packages/gatehouse/lib/gatehouse/base.ex:358-380`,
`packages/lagrange_loop/lib/lagrange/loop/finish.ex:61-110`.

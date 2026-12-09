## Context

`Gatehouse.Readonly` asks each extension's `readonly_written/3` which held
paths its tool wrote (`verification/FR-9155`). An approval commit flips
`status:` in `.openspec.yaml`, moves `proposed/contract.yaml` and the
proposed test directory beside it, and may record `guards:`; all of it
inside the approved change's directory.

## Goals / Non-Goals

Goal: an approval commit passes, recognised by what it holds, whoever made
it. Non-goal: trusting `Approved-By:` or any other trailer.

## Decisions

- **D1. The approve module is the one source of truth.** For a commit `K`
  in `fork..HEAD`, the parent tree is extracted (`git archive`) into a
  scratch directory and `Gatehouse.OpenSpec.Approve.approve/3` runs there
  on the open changes whose directories `K` touches. A path of `K` passes
  when its blob in `K` equals the replay's file, or both are absent.
- **D2. Replay as a person, with `reapprove: true`, without `narrow:`.**
  `reapprove:` only widens what is approved (an in-progress amendment) and
  writes a draft the same; `narrow: true` also removes covered files on a
  plain amendment, so it is left out and a narrowing stays a person's
  commit. `by: :person` lets the replay match an orchestrator's output
  too, the content being the same.
- **D3. Every commit that touches the path must be such an approval**, and
  the working tree must hold HEAD's copy, the shape `Ceilings.by_person/3`
  uses. An agent edit before or after the approval keeps the path a finding.
- **D4. Fail closed.** A failed extraction or replay, a raise, or a commit
  whose parent git cannot read passes nothing.

## Risks / Trade-offs

- [The replay extracts the whole parent tree] -> only for commits that
  change a held path inside an open change; approve's checks read `mix.exs`
  files and the guards list outside `openspec/`.
- [An orchestrator approval of a change the escalation list leaves to a
  person passes] -> the content is what the tool writes; the escalation
  rule stays the approve tool's to enforce.

## Forward review

### Related changes

- `pass-an-archive-move-through-the-readonly-step`: its callback
  `readonly_written/3` is the seam; this adds a second answer beside
  `ArchiveMove.written/3`.
- `pass-a-readonly-path-only-persons-changed`: independent; it passes a
  person's commits, this passes an approval's output whoever commits it.

### Options

Two-way door: one module and one line in `Gatehouse.OpenSpec`.

### Load and time budget

One `git log` per held path inside an open change; per distinct commit
that changes one, one `git archive` of its parent and one approve run
(an `openspec validate --strict` per named change). No cost when no held
path lies inside an open change.

### Complexity

O(held paths + commits that change them x changes each names).

### Resource bounds

One scratch copy of a parent tree at a time, removed after its replay.

### Recursion and re-entry

n/a: the replay writes only the scratch copy and commits nothing.

### Failure and degraded mode

A git, tar or approve failure, or a raise, passes nothing: today's findings.

### Security and tenancy

The replay reads the commit's parent and the approve module, neither of
which the judged commit can change; no trailer, author or switch opens a
path. A narrowing is not replayed.

### Public interface

Public `Gatehouse.OpenSpec.ApproveReplay.written/3`. Compatible.

### Observability

A path the approval did not write keeps its finding, named as before.

### Second and third step

RESHER moves its readonly check onto `Gatehouse.Steps.step(:readonly)`.

### Grounding

`packages/gatehouse/lib/gatehouse/readonly.ex:61-88`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex:364-398`,
`packages/gatehouse/lib/gatehouse/ceilings.ex:72-99`.

## Context

The watch builds wait lines from each change's `open` and `dangling`
dependencies (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:686-733`); a cycle ends where the `seen` set stops
it, and a dependency with no open task reads "which has no open task and
is not archived". All of this is text only. The graph check of
`verification/FR-1343` runs at approval, and `coding-loop/FR-566` reruns it
only for changes whose delta names a moved requirement.

## Goals / Non-Goals

**Goals:** a wait that can never end is found by the platform, once, at
approval when it exists then and at the next recheck when it appears later.

**Non-Goals:** fixing the edge; judging whether a dependency is wise.

## Decisions

- **D1. One rule, two callers.** The classifier lives in the graph check
  (`gatehouse_openspec`) and takes the tree and one change; the watch
  calls it for each waiting change. *Alternative:* a second classifier in
  the watch. Rejected: two rules drift, and the approval and the wait line
  would disagree.
- **D2. The kinds are structural.** Withdrawn dependency, dependency with
  no open task and not archived, a cycle through `depends_on`, a cited
  requirement neither in the living specs nor in the dependency's delta,
  and a name that matches no change. No model judgment.
- **D3. Recheck on three triggers.** Start, a timer of `never_hours`, and
  each base move. A base move is where a dependency is archived or
  withdrawn; the timer covers edits outside the base.
- **D4. Item keyed `never:<change>:<kind>`,** closed when the next recheck
  no longer finds it.

## Risks / Trade-offs

- [A dependency loses its last task on purpose, just before archiving] ->
  the item closes at the next recheck after the archive; one spurious item
  at most per change.
- [Cost on a tree with many waiting changes] -> the classifier reads the
  change index once per recheck; see Load.

## Migration Plan

Lands with no setting change; the first start rechecks every waiting
change and raises items for the waits that already can never end.
Rollback: `never_hours: 0` disables the timer and start pass; approval
keeps the kind.

## Open Questions

None.

## Reuse record

- The graph check of `verification/FR-1343` and its finding shape.
- The watch's `blockers/4` walk and its `seen` set for the cycle.
- `Lagrange.Loop.Inbox` keyed items.
- Considered and not used: `verification/FR-1012` (graph unbroken) checks
  the archived graph, not open `depends_on` edges.

## Forward review

### Related changes

- `check-a-draft-against-the-spec-graph-before-approval`: required; this
  change adds a kind to its check.
- `raise-an-unseen-item-past-its-age`: carries the item to a person when it
  waits unseen.

### Options

Two-way door: one finding kind and one item kind.

### Load and time budget

One pass over the change index per recheck, O(changes + edges); the index
is already read each tick.

### Complexity

Linear in changes and `depends_on` edges; a cycle walk visits each change
once.

### Resource bounds

At most one item per waiting change and kind.

### Recursion and re-entry

The cycle walk keeps a visited set; it ends on any graph.

### Failure and degraded mode

If the classifier fails on one change, the watch logs it and keeps the
ordinary wait line; the next recheck retries.

### Security and tenancy

n/a: spec metadata only.

### Public interface

Finding kind `unresolvable`, setting `health: [never_hours:]`, item kind
`never`, the words "can never resolve". Compatible.

### Observability

`metrics` changes in a permanent wait; the item.

### Second and third step

A permanent wait could suggest its own SCR draft; not now.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/watch.ex:686-733`,
`openspec/changes/check-a-draft-against-the-spec-graph-before-approval/specs/coding-loop/spec.md`.

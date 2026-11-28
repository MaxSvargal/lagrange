## Why

On 2026-11-19 the orchestrator found RESHER changes that had waited for
days on a dependency that could never land: a `depends_on` naming a change
that had been withdrawn, and a chain whose head waited on its own tail.
The watch printed each as an ordinary wait line ("waiting on X, which
names no change", or a chain that stops where it loops,
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:741-788`), next to
waits that clear on their own, and raised nothing. Observed by the
orchestrator, not a timed measurement.

The graph check of `check-a-draft-against-the-spec-graph-before-approval`
blocks a `dangling` edge and an unbacked `dependency` at approval
(`verification/FR-1343`), and its steward rechecks only the changes whose
delta names a requirement a base move changed (`coding-loop/FR-566`). A
wait that becomes permanent later (its dependency is withdrawn, loses its
last open task without being archived, or is approved into a cycle) is
found only when a person reads the wait line.

## What Changes

- **A permanent wait is a blocking finding at approval
  (`verification/FR-1362`).** The graph check gets the kind
  `unresolvable`: the draft depends on a withdrawn change, on a change with
  no open task that is not archived, or on a change whose `depends_on`
  leads back to the draft; or it cites a requirement that its dependency's
  delta neither adds nor modifies and the living specs do not hold. The
  finding names the edge and the reason and blocks the approval.
- **The watch rechecks every waiting change (`coding-loop/FR-572`).** At
  start, every `health: [never_hours:]` hours (default 6) and after each
  base move, the watch classifies each waiting change's blockers with the
  same rule plus its own `names no change`. A permanent blocker raises one
  orchestrator item per change and kind, with a recommended answer (drop
  the edge, restore the dependency, or split the cycle at its newest
  edge), and the wait line reads "can never resolve: REASON". `metrics`
  counts the changes in such a wait.

## Non-Goals

- Resolving the wait. The item recommends an answer; an SCR or an edit of
  the change's `depends_on` applies it.
- Waits that clear on their own: a claim, a lock, a draft dependency, a
  running loop.
- Changing `coding-loop/FR-566`; its pass stays scoped to moved
  requirements, and this rule covers every waiting change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1362` (added).
- `coding-loop`: `coding-loop/FR-572` (added).

## Metric

- Changes in a wait that can never resolve, found by a person rather than
  by the platform: 2 on 2026-11-19 on the RESHER watch (observed). Target 0.
- Hours from the event that makes a wait permanent to its item: no
  baseline; target at most `never_hours`.

## Impact

- `gatehouse_openspec`: the graph check module of `verification/FR-1343`
  gets the `unresolvable` kind.
- `lagrange_loop`: `Lagrange.Loop.Watch` (the recheck and the wait line),
  `Lagrange.Loop.Inbox` (the item), `Lagrange.Loop.Config`
  (`health: [never_hours:]`), the `metrics` task.

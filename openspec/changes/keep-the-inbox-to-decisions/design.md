## Context

See proposal.md, Why. The inbox is `Mix.Tasks.Lagrange.Loop` `inbox/0`
printing `Lagrange.Loop.Inbox.entries/2` as tab-separated lines: ask groups
(`groups/1`, keyed on change, task and `Spend.shape/1`), the repository's
open `Item` rows other than `digest` and `raised` (so every `wait` row
`Inbox.waits/2` writes each tick, every `Refusals.alert/3` row and every
`Spend.same_ask/2` alert), and the planned drafts. `Watch.dependency_reason/3`
builds a chain reason through `blockers/4`, whose `seen` set is per path,
so a change reached by two paths is described twice and a layered graph
grows exponentially. `Preflight.refusal/2` joins every line of `openspec
validate` into the reason. `--json` is a global switch that `inbox/0` never
reads.

## Goals / Non-Goals

Goals: an inbox an orchestrator turn reads whole; every reason short and on
one line; the same decision asked once. Non-Goals: see proposal.md.

## Decisions

### D1. Waits stay rows, and the inbox filters them out

`Inbox.waits/2` keeps writing its `wait` rows (the digest and `status` read
them), and `entries/2` drops `kind: "wait"` rows and every row addressed to
`none`. `Status` prints the open `wait` rows under `Waiting:`. A root blocker
item (`coding-loop/FR-421`) is computed in `entries/2` from the rows the
inbox already reads (`ended`, `dangling`, `tasks == 0`) plus the reverse
dependency count, so no new table is needed.

Alternative: stop writing `wait` rows and compute waits in `status`.
Rejected: `status` would then need the watch's whole decision context, which
only a tick has.

Enforcement: the `coding-loop/FR-421` scenarios over `entries/2` and the
`status` text.

### D2. The chain reason is a single breadth-first walk

`dependency_reason/3` walks `open` edges breadth-first from the change with
one global visited set, stops a branch at a change with no open dependency
of its own, takes the first such change in roadmap order as ROOT and counts
the other distinct visited changes as N. The reason is `blocked by ROOT
(+N)`; the direct blocker is not named (owner, 2026-11-14). Cost is linear
in the graph. The digest and `on_wait` read the same reason, so no reader
rebuilds a chain.

Alternative: keep the full chain behind `status --chain CHANGE`. Not needed:
`mix gatehouse.openspec.roadmap` already prints the graph.

### D3. Fold keys and cause keys

The per-change key becomes `{change, Spend.shape(ask)}`; inside it the runs
are grouped by task so `answer` keeps its per-task withdrawal
(`coding-loop/FR-313`). The `Spend.same_ask/2` alert and its `change:` hold
are matched to the entry by change and shape and printed as a note. The
cause key is `Spend.shape/1` of the reason after the change names of the
base and task ids (`\d+\.\d+`) are replaced, per addressee; a cause with
two or more changes prints as one item whose ID is a short hash of the
cause shape, and `inbox show ID` prints its members.

### D3a. Item IDs and `inbox show`

An item's ID is the first 8 hex characters of a hash of its fold key (an
`Item` row's key, an ask group's `{change, shape}`, or a cause shape), so it
is stable across ticks and the same in text, JSON and `show`. `inbox show
ID` rebuilds the entries and prints the one whose ID matches, with every
field `entries/2` holds; an unknown ID exits 1. The recommended answer is
`data["recommended"]` of the item, which the orchestrator brief already
prints (`Lagrange.Loop.Orchestrator`), or the newest run's recorded
recommendation for an ask group.

Alternative: group on the first line of the reason. Rejected: the 2026-11-14
overflow asks differ in their first line by a token count, which
`Spend.shape/1` already removes.

### D4. One line, and an `invalid` kind

The printer writes the seven fields of `coding-loop/FR-424` only: the
question is the first non-empty line cut at 160 bytes on a UTF-8 boundary,
the recommendation cut at 80, the age as `45m`, `3h` or `2d`. The whole
text, the evidence and the runs go to `inbox show`. `Refusals` opens the
refusal item of a `validate` failure with kind `invalid` and the reason
`CHANGE fails openspec validate --strict: FIRST`, the rest kept for `show`,
keyed by change as today, so ticks revise one row.

### D5. The cap

Items sort person first, then orchestrator, oldest first. The printer sums
the bytes of each line it would print and stops before the first that passes
`inbox_max_bytes`; the trailer counts the rest. JSON applies the same cut to
`items` and sets `more`. `--all` skips the cut. The cap is a new
`Lagrange.Loop.Config` key with default 16384 (proposal.md, Q1).

### D6. Switches the inbox takes

`inbox` accepts `--for`, `--wait`, `--json` and `--all`, and the action
`show ID`; any other parsed switch exits 1 naming it. `--full`
(`coding-loop/FR-331`, approved, not built) is served by `show`, so that
change's task should print `show` rather than widen the list line. The check sits in `inbox/0`, not in the global parser, so other
subcommands keep their switches.

## Reuse record

- `Lagrange.Loop.Spend.shape/1`: reused for the fold and the cause keys.
- `Lagrange.Loop.Inbox.groups/1` and `withdraw_group/3`: reused; only the
  grouping key and the rendering change.
- `Lagrange.Loop.Watch.dependency_reason/3`: rewritten in place; no second
  graph walker.
- `Gatehouse.OpenSpec.Roadmap`: its order is reused for direct and root;
  its graph printer covers the full chain, so no `--chain` is added.
- `Lagrange.Loop.Refusals`: reused for the `invalid` item and its key.
- `Jason`: already a dependency of `lagrange_loop` for `status --json`.

## Risks / Trade-offs

- [The orchestrator relied on `wait` lines to spot a stuck change] -> the
  root blocker items carry the count, and `status` keeps every wait.
- [A cause group hides a change that needs a different answer] -> grouping
  changes no answer, and `inbox show ID` lists each change.
- [The cap truncates the JSON a tool reads] -> `more` says so and `--all`
  lifts it.

## Migration Plan

No data migration: the `wait` rows stay. The output changes for readers of
`inbox`; the orchestrator skill's reference changes in the same change.

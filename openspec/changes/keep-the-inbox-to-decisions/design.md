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
one global visited set, records the first open dependency as direct, stops a
branch at a change with no open dependency of its own, takes the first such
change in roadmap order as root and counts the distinct visited changes
between. The reason is `waiting on D (STATE); root R (STATE), N changes
between; and K other open dependencies`, with the parts that are empty left
out. Cost is linear in the graph.

Alternative: keep the full chain behind `status --chain CHANGE`. Not needed:
`mix gatehouse.openspec.roadmap` already prints the graph.

### D3. Fold keys and cause keys

The per-change key becomes `{change, Spend.shape(ask)}`; inside it the runs
are grouped by task so `answer` keeps its per-task withdrawal
(`coding-loop/FR-313`). The `Spend.same_ask/2` alert and its `change:` hold
are matched to the entry by change and shape and printed as a note. The
cause key is `Spend.shape/1` of the reason after the change names of the
base and task ids (`\d+\.\d+`) are replaced, per addressee; a cause with
two or more changes prints as one item whose `key` is a short hash of the
cause shape, and `--cause KEY` prints its members.

Alternative: group on the first line of the reason. Rejected: the 2026-11-14
overflow asks differ in their first line by a token count, which
`Spend.shape/1` already removes.

### D4. One line, and an `invalid` kind

The printer replaces each field by its first non-empty line, appends `(+N
lines)` and cuts at 400 bytes on a UTF-8 boundary; JSON carries the whole
text. `Refusals` opens the refusal item of a `validate` failure with kind
`invalid` and the reason `CHANGE fails openspec validate --strict: FIRST
(+N lines)`, keyed by change as today, so ticks revise one row.

### D5. The cap

Items sort person first, then orchestrator, oldest first. The printer sums
the bytes of each line it would print and stops before the first that passes
`inbox_max_bytes`; the trailer counts the rest. JSON applies the same cut to
`items` and sets `more`. `--all` skips the cut. The cap is a new
`Lagrange.Loop.Config` key with default 16384 (proposal.md, Q1).

### D6. Switches the inbox takes

`inbox` accepts `--for`, `--wait`, `--json`, `--cause`, `--all` and `--full`
(`coding-loop/FR-331`, once it lands); any other parsed switch exits 1
naming it. The check sits in `inbox/0`, not in the global parser, so other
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
  changes no answer, and `--cause` lists each change.
- [The cap truncates the JSON a tool reads] -> `more` says so and `--all`
  lifts it.

## Migration Plan

No data migration: the `wait` rows stay. The output changes for readers of
`inbox`; the orchestrator skill's reference changes in the same change.

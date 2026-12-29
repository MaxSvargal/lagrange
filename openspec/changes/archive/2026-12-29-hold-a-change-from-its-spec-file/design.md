## Context

See proposal.md, Why. The watch reads each change of the base through
`Watch.read/2` (`priority`, `stream`, `status` and the rest from
`Gatehouse.OpenSpec.Metadata`) and decides starts in `decide/2` over a
context of database holds (`paused/1`, `PriorityHold`, `Spend.held/3`).
`Lagrange.Loop.Store.Hold` rows carry `target` (`change:NAME` among
others), `by`, `reason` and `lifts`. `Lagrange.Loop.Priority.set/4` writes
one metadata key in one commit with the trailer `Priority-Set-By:` and
refuses an agent and the runner. The runner checks no hold once a loop has
started. `Lagrange.Loop.Tasks.pick/2` already skips attended tasks with a
reason (`coding-loop/FR-235`). `Gatehouse.OpenSpec.Status` holds the
agent-diff approval rule (`verification/FR-1009`) and the `{operator:}`
marker findings, and reads no key list: an unknown key passes.

## Goals / Non-Goals

Goals: a hold that lives in git, reaches every host that reads the base,
and stops a running loop within one turn. Non-Goals: see proposal.md.

## Decisions

### D1. The watch mirrors a file hold into the database

On each tick, for each change whose base row sets `hold`, the watch places
(once) a `Store.Hold` row `change:NAME` with `by: "file"`, the reason
`REASON (file at SHA8, hold_by BY)` and `lifts: "commit"`; when the base no
longer sets `hold`, the watch lifts that row with `lifted_by: "file at
SHA8"`. `decide/2` holds the change on the row (the file is not read twice),
and the runner's turn check (D2) sees one kind of row whatever its source.
`resume --change` lifts only rows whose `lifts` is `resume --change`, so it
never lifts a mirror, and prints the mirror it leaves.

Alternative: the runner reads the base's `.openspec.yaml` itself before
each turn. Rejected: the runner works on the loop branch, and a second
reader of the base would race the watch's view of it.

Enforcement: `coding-loop/FR-427/S1` to `S3` and `coding-loop/FR-428/S1`.

### D2. The runner checks holds before each turn

Before it starts an agent turn, the runner reads the active `change:` holds
of its change. On one, it finishes the loop `stopped` through the finish
path of `coding-loop/FR-397` with the hold's reason and `--by` set to the
row's `by`, and keeps the claim. A turn in flight is never killed: the stop
waits for its end, so no task's uncommitted work is lost. If the amendment
of `stop-one-loop-and-hand-its-change-back` gives `pause --change` the same
stop, both use this one check.

### D3. `hold` and `unhold` reuse the priority writer

`Lagrange.Loop.FileHold` calls `Metadata.put/3` for `hold` and `hold_by`
(and a `delete` beside `put` for `unhold`), commits through the product's
hooks with the trailer, and lands as `Priority.set/4` does on a detached
checkout. The `hold_by` rule of `coding-loop/FR-429` is checked against the
base's file before anything is written.

Alternative: one generic `meta CHANGE KEY VALUE` command. Rejected: the
lift rule and the actor refusals are per key, and a generic writer would
let the orchestrator edit `status:`.

### D4. Who lifts, and how it is enforced

The command refuses the orchestrator's `unhold` of a person's hold. An
agent's or the runner's diff touching the keys or the markers is a check
finding (D5). A person, or an orchestrator chat, editing the file by hand
runs as the person actor and is not refused: the trailer and author in git
are the record, and the orchestrator skill tells the orchestrator to use
`unhold`. This is the same trust line `verification/FR-1009` draws for an
approval.

### D5. One key list, extended by the product

The dialect's list is the keys `docs/agents/conventions.md` documents plus
`hold`, `hold_by`, `guards`, `skip_specs`, `version` and `goal` (RESHER and
Axonn set `goal:` on their open changes today, so leaving it out would turn
their check red on the bump). A product adds its own through `openspec:
[metadata_keys:]`. The nearest known key is the list entry with the least
`String.jaro_distance/2` gap. The agent-diff rule sits beside
`approval_findings/3` in `Gatehouse.OpenSpec.Status` and compares the
base's text of each touched `.openspec.yaml` and `tasks.md`.

### D6. Task markers

`Gatehouse.OpenSpec.Tasks` parses `{hold: R}` and `{skip: R}` as it parses
`{operator: R}`. `Lagrange.Loop.Tasks.pick/2` takes the markers of the
base's `tasks.md` (from the watch's view) and of the run tree, unions them
by task id, stops at the first `hold` and skips each `skip`, with the
reason `held by its marker: R` or `behind the hold of 1.2`.

## Reuse record

- `Lagrange.Loop.Priority` and `Gatehouse.OpenSpec.Metadata.put/3`: reused
  for the commit, the trailer, the actor refusal and the landing.
- `Lagrange.Loop.Store.Hold` and its `change:` target: reused for the
  mirror; no new table.
- The `stopped` outcome and its finish (`coding-loop/FR-397`): reused for
  the turn check.
- `Lagrange.Loop.Tasks.pick/2` and the `skipped` event (`coding-loop/FR-235`):
  reused for the markers.
- `Gatehouse.OpenSpec.Status.approval_findings/3` (`verification/FR-1009`):
  the pattern and the base read are reused for `verification/FR-1272`.
- `Lagrange.Loop.HostProfile`'s unknown-key check: the shape of its
  message is reused; its code reads a keyword list, not YAML.

## Risks / Trade-offs

- [A hold reaches a running loop only after a tick and a turn] -> the
  database hold stays the instant path; a turn is bounded by its budget.
- [The orchestrator hand-edits a person's hold away] -> not prevented in
  the tree; visible in git by its trailer's absence, and the skill names
  `unhold`.
- [The key check turns a product's check red] -> `goal` is in the list and
  `metadata_keys` covers the rest; the finding names the setting.

## Migration Plan

No data migration. The key check lands with `goal` in the list; a product
with another key adds `metadata_keys` in its package bump.

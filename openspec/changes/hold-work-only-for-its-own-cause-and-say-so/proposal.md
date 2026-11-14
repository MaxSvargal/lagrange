## Why

On 2026-11-14 the RESHER loop host (16 cores) sat at a load of about 7 for
hours with approved work behind four silent holds (design.md, Evidence):

- Change 09 was on `main` with every task ticked and no archive. The watch
  named it in its dependents' wait reasons ("09, which has no open task and
  is not archived") and held 10, 11 and 12 behind it. No rule archives such
  a change, and nobody was told.
- The stream breaker (`coding-loop/FR-031`) held the whole streams `core`
  and `V`. Its window counts every run that did not close the same, so
  tasks parked on a missing 1C stand or on an unlanded dependency read as a
  stream that fails. It held every change of the stream, opened no inbox
  item, wrote no verdict row, and lifts only on `resume --stream`.
- `pause --unprioritized`, placed by the orchestrator at a load of 133,
  stayed for hours after the load fell to 7: a hold has no lift condition
  and no expiry.
- RESHER change 91, group 9, needs a live external system. The picker
  skips only `{person: ...}` and `(attended`, so the loop took those tasks
  and burned about 17 hours of CPU; 34 more RESHER changes hold similar
  `--stand` and `--record` tasks (orchestrator's report).

The waste is approved work on an idle host behind a cause that is not the
work's own and that nobody sees.

## What Changes

- **A landed change with nothing open is archived by the watch
  (`coding-loop/FR-441`).** The first tick that reads an approved change on
  the base with no open task and no archive starts an archive run, which
  archives it and lands the commit. The item `coding-loop/FR-421` opens for
  it names the run; a failed archive keeps the item with the first finding.
- **A park records its cause (`coding-loop/FR-442`).** The closing note
  names what blocks the task: the task itself, a dependency, a person or a
  machine. The loop checks the claim against the base, the ask's addressee
  and the declared resources, and records the cause on the park's event.
- **`{needs: RESOURCE}` (`coding-loop/FR-443`).** A task marked with a
  resource the host profile does not list is skipped like an attended task.
  Each resource gets one inbox item for the person, `waiting on resource R`,
  with the tasks and changes it holds. Such a task never runs, so it never
  parks and the breaker never counts it.
- **The breaker counts only a task's own parks and holds the change at
  fault (`coding-loop/FR-031`, modified).** Parks on a dependency, a person
  or a machine leave the window. When one change owns more than half of the
  counted parks, only that change is held. A breaker hold expires
  (`breaker_hold`, default 6 hours). After it expires, the first own park
  places the hold again for twice as long.
- **Every hold says when it lifts (`coding-loop/FR-444`).** `pause` and its
  variants take `--for DURATION`, `--until TIME` or `--until-load N`. An
  orchestrator hold without one is refused. The watch lifts a hold whose
  condition holds, and logs the lift with the value it read.
- **Every hold is seen (`coding-loop/FR-445`).** Placing a hold opens one
  inbox item and appends a `hold` row to the host verdict stream. Lifting
  it closes the item and appends `hold_lifted`. `inbox` and `status` list
  each hold with its age, its condition and how many changes it holds.

## Non-Goals

- The inbox's shape, its folding and its byte cap
  (`keep-the-inbox-to-decisions`). This change adds item kinds in the form
  that change gives a blocker only a decision moves.
- Holds in a change's spec file and the `{hold:}`/`{skip:}` task markers
  (`hold-a-change-from-its-spec-file`). A file hold lifts by the commit
  that removes it, and that commit is its condition.
- The steward (`steward-the-loop-host-by-a-written-policy`). Archiving a
  landed change is a fixed rule the watch runs, not a policy decision.
- The cost half of the breaker. A stream over `cost_ceiling` is still held
  as a whole stream, with the expiry and the visibility added here.
- The holds of an account's usage limit (`coding-loop/FR-013`). They
  already lift themselves at the refusal's reset and open no item.
- Providing a resource. Only a person adds a resource to a host's profile.

## Risks and decided questions

- **Q1. May an orchestrator hold stay until resumed?** Decided by this
  draft: no. The orchestrator holds for load or for a window, so its hold
  must lift by itself. A person's hold may stay until resumed, and so may
  the spend hold (`coding-loop/FR-282`) and the env hold
  (`coding-loop/FR-355`). Each of these has an open item, so it is never
  silent.
- **Q2. Can an agent dodge the breaker by naming a machine?** It can name
  only a declared resource that the host profile does not list. An
  unverifiable cause is recorded as the task's own.
- **Q3. Does an expiring breaker hold spend tokens again?** Decided by this
  draft: only one run. After the expiry the stream is half open: the first
  own park places the hold again for twice as long (at most 48 hours), and
  the first close re-opens the window.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: MODIFIED `coding-loop/FR-031`; ADDED `coding-loop/FR-441`
  to `coding-loop/FR-445`.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.StreamCost` (cause filter,
  change holds, expiry, half-open state), `Lagrange.Loop.Watch` (archive
  start, lifting holds by condition), `Lagrange.Loop.Tasks` (`{needs:}`),
  `Lagrange.Loop.Prompt` (closing note `blocked_on`), `Lagrange.Loop.Runner`
  (cause on park events), `Lagrange.Loop.Inbox` (`hold` and `resource_wait`
  items), `Lagrange.Loop.AskStream` (`hold` and `hold_lifted` rows),
  `Lagrange.Loop.HostProfile` (`resources:`), `Lagrange.Loop.Config`
  (`resources:`, `breaker_hold`), `Lagrange.Loop.Store.Hold` (two
  attributes and a migration), `Lagrange.Loop.PriorityHold`, and the
  `pause` switches of `mix lagrange.loop`.
- The orchestrator skill's loop reference: `pause` with a condition.

## Metric

- Hours a hold or an unarchived landed change held approved work with no
  inbox item: several on 2026-11-14. Target 0.
- CPU hours spent on tasks that need an absent resource: about 17 on
  RESHER change 91. Target 0.

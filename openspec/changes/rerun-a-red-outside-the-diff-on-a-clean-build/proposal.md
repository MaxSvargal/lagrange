## Why

On dev1 on 2026-11-20, 74 task attempts ended 35 ticked, 27 parked and 11
stalled. A common shape of the stalls: a check fails on findings the
coder's diff cannot cause, the runner resumes the coder against them, the
turn changes nothing that matters, and the task stalls after a large
spend. In loop b42073bd (change
`reserve-run-units-per-product-on-a-shared-host`, task 1.1, a diff in
`packages/lagrange_loop`) two coder turns of 766458 and 317631 weighted
tokens both ended `check failed: 3 findings (package_surface, gettext,
source_rules)`, and the task stalled as `the turn moved no line`. Every
finding sat in `packages/lagrange_hosting`, `packages/lagrange_billing` or
the build of `lagrange_kernel`, none of which depends on
`lagrange_loop`; the gettext finding was a broken dependency build in the
slot (`:expo_po_parser` not available). Tasks 2.1 and 3.1 then parked only
because 1.1 had not landed (design.md, Evidence).

No open change covers this. `probe-a-held-stream-and-skip-host-faults`
(`coding-loop/FR-499`) gives cause `host` only to environment kinds,
exit 75, lost heavy runs and refused restores; a red check with findings
is always the task's. `keep-a-product-loop-moving-in-task-order`
(`coding-loop/FR-529`) parks on a failed compile before the first turn,
not on a red check after it. `coding-loop/FR-526` S2 stalls a turn that
moved no line without a rerun. `testing/FR-1250` reruns only a test
failure at the base, inside one gate step.

## What Changes

- **A finding outside the diff's reach is foreign
  (`coding-loop/FR-627`).** The reach is the projects the diff touches
  plus every project that depends on one of them by an in-repo path,
  transitively; a diff that touches a global path (`mix.lock`, root
  `mix.exs`, `config/**` and the like) reaches the whole tree. A finding
  located only in projects outside the reach is foreign: it is not put
  in the coder's prompt and does not count toward a repair, a restart or
  a stall. A finding with no location stays the task's.
- **An all-foreign red rebuilds and reruns once, with no coder turn
  (`coding-loop/FR-628`).** The runner rebuilds the slot's dependencies
  and build cold from the offline cache, runs the same check again, and
  judges the turn again with the new check. A green rerun goes on; a red
  with own findings goes to the normal repair ladder; an all-foreign red
  goes to FR-629.
- **A foreign red that survives the rebuild is the base's or the slot's
  (`coding-loop/FR-629`).** The finish gate's verdict on the base
  commit's tree, read from the verdict record or graded once in a scratch
  worktree as the staging deploy grades a head, decides. A red base parks
  the task with cause `base` until the base moves. A green base makes it
  a slot fault: the slot is marked unhealthy, the task parks with cause
  `host`, and the watch starts it again once in another slot.
- **An unhealthy slot is taken by no loop until it is recreated
  (`coding-loop/FR-630`).** The watch recreates a free unhealthy slot,
  and `status` and the orchestrator brief show each one.
- `coding-loop/FR-526` is modified: a red whose findings were all foreign
  is never reused.
- SCR-001 on `probe-a-held-stream-and-skip-host-faults` adds cause `base`
  to `coding-loop/FR-442` and the breaker window of `coding-loop/FR-031`,
  and the slot fault to the host evidence of `coding-loop/FR-499`.

## Non-Goals

- Fixing a red base. The base park waits for the base to move; the red
  base item of `coding-loop/FR-274` stays the way a person or the
  orchestrator hears of it.
- Repairing or refreshing the warm seed (`coding-loop/FR-446`). A slot
  fault drops only that slot's build; a seed that carries a fault shows
  as a second slot fault and an orchestrator item.
- Reading what a finding means. Locations come from the finding's `file`,
  `packages/<dir>` paths and `could not compile dependency` lines in its
  message; nothing else is parsed.
- Test failures inside one gate step: `testing/FR-1250` keeps attributing
  those to the base. A test finding is foreign here only by its file.
- Letting the agent call a finding foreign. Only the platform's reach rule
  does.
- Gate findings owned by a person (`coding-loop/FR-524`), gaming findings
  and environment kinds keep their own handling, which runs first.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-627` to `coding-loop/FR-630`;
  MODIFIED `coding-loop/FR-526`.

## Impact

- `packages/lagrange_loop`: a new pure `Lagrange.Loop.Reach` (the reach
  and the foreign mark), `Lagrange.Loop.Runner` (`judge/8` order, the
  rebuild and rerun, the base or slot decision), `Lagrange.Loop.Slot`
  (the unhealthy mark, `take/2` skipping it), `Lagrange.Loop.Worktree`
  (the cold rebuild), `Lagrange.Loop.Staging` (its base-tree grade
  extracted for reuse), `Lagrange.Loop.Watch` (recreate, the restart in
  another slot), `Lagrange.Loop.Health` (the `slot_fault` item),
  `Lagrange.Loop.Status` and `Lagrange.Loop.Orchestrator` (the lines),
  `Lagrange.Loop.Config` (`loop: [reach: [global:]]`).
- `packages/gatehouse`: none; `Gatehouse.ProjectKey.path_deps/2` and
  `Gatehouse.Verdicts` are read as they are.
- No resource changes: events carry the new data; the mark is a file in
  the pool.
- The `lagrange_loop` README's configuration table and the orchestrator
  skill's loop reference.

## Metric

- Coder turns spent on an all-foreign red: 2 turns, 1084089 weighted
  tokens in loop b42073bd alone. Target: 0, counted from `foreign_red`
  events against turn events of the same task run.
- Stalls whose last check was all-foreign: target 0 of the stalls in
  a day on dev1, against 11 stalls in 74 attempts on 2026-11-20.

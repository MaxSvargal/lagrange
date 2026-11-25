## Why

The owner asked on 2026-11-20 for one event journal and one cause
vocabulary (translated from Russian; the repository holds English only):
separate stores hold decisions, measurements, the flake ledger, the
capacity ledger, verdict rows, claims and parks; each should be one typed
record of who, what, when, sha, artifact and how to undo it, and status
and reports should read from it. Every hold, park, red and overload
should carry the same fields, cause, class, sha and log, and `mix
lagrange.loop status` should show them the same way.

`record-agent-work-in-one-event-shape` already gives the journal its
file and envelope (`verification/FR-1127`, `FR-1128`): gate steps,
flakes, quarantines, waits, the loop's turns, verdicts and outcomes, and
the loop's state subjects (`observability/FR-022`) are rows of
`gatehouse/events.jsonl`. What is still outside it, read on the base
`d0d9980c1`:

- The envelope has no artifact and no undo. A row names who, what, when
  and sha, never where its evidence is or how to reverse it.
- Decisions live only in `decisions.tsv` (the orchestrator's and the
  steward's, `Lagrange.Loop.Steward.Audit`), measurements only in
  `docs/agents/measurements.md`.
- Claims (`Lagrange.Loop.Claims`), hold placements and lifts
  (`Lagrange.Loop.Store.Hold`) and the host's verdict rows
  (`Lagrange.Loop.Verdicts`) write no row; a hold appears only as a state
  subject once a minute.
- Causes use four vocabularies: the reactor's classes `code`, `env`,
  `load`, `lost` (`Lagrange.Loop.VerdictClass`), the red causes of
  `verification/FR-1351`, the park causes of `coding-loop/FR-442`, and
  free-text hold reasons. `status` prints holds, claims and red main in
  three different shapes, and a claim (`packages/lagrange_loop/lib/lagrange/loop/claims.ex:42`) writes no event; the envelope (`packages/gatehouse/lib/gatehouse/events.ex:151`) has no place for an artifact or an undo.

## What Changes

- **Every record names its artifact and its undo**
  (`verification/FR-1374`). `Gatehouse.Events.append/4` takes
  `artifact:` (a repository path with an optional `#anchor`, or a stream
  row as `stream:<id>`) and `undo:` (a key such as `revert:<sha>`,
  `resume:<target>` or `none`), both written in every row, null when not
  given.
- **Decisions and measurements enter the journal**
  (`verification/FR-1375`). `mix gatehouse.journal import` turns each row
  of a `decisions.tsv` and of `docs/agents/measurements.md` into one
  `decision` or `measurement` event, once per row, its artifact the
  file and line, its undo the row's undo column as a key. The steward's
  audit appends its `decision` event itself.
- **One reader** (`verification/FR-1376`). `mix gatehouse.journal`
  prints the journal's records, one line each with who, what, when, sha,
  artifact and undo, filtered by `--kind`, `--change` and `--since`, or
  as JSON.
- **One cause vocabulary** (`verification/FR-1377`). `Gatehouse.Cause`
  names the five classes `code`, `base`, `host`, `person` and
  `dependency`, maps every existing cause onto them, and builds the
  fields every stop carries: `cause`, `class`, and the envelope's `sha`
  and `artifact` as its log.
- **The loop journals what it holds** (`coding-loop/FR-646`). A claim
  and its release, a hold placed and lifted, a park, and each finished
  or classified row of the host's verdict stream append one event, each
  stop with the cause fields of `verification/FR-1377`.
- **Status shows stops one way** (`coding-loop/FR-647`). `mix
  lagrange.loop status` opens with a `Stops` block read from the journal:
  one line per open hold, park, red or overload with its class, cause,
  target, sha, log and age.

## Non-Goals

- Retiring `decisions.tsv`, `measurements.md`, the verdict stream, the
  loop's Postgres events or any ledger. They keep their formats and
  readers; the journal holds a typed row that points at them.
- Storing free text in the journal: a decision's what and why stay in
  its file; the event holds keys, numbers and the artifact
  (`verification/FR-1128` holds).
- Deciding a park's cause: `coding-loop/FR-442` of
  `hold-work-only-for-its-own-cause-and-say-so` does; this change carries
  the cause it records and maps it.
- Metrics and alerts: `print-the-delivery-vitals-and-alert-on-thresholds`.
- The capacity ledger's move to one host database
  (`share-one-capacity-ledger-across-a-hosts-loops`); its limit holds are
  journalled as holds here.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: the journal's envelope, import, reader and cause
  vocabulary.
- `coding-loop`: the loop's journal records and the `Stops` block of
  `status`.

## Impact

- `gatehouse`: `Gatehouse.Events` (artifact, undo), `Gatehouse.Cause`,
  `Gatehouse.Journal` and `mix gatehouse.journal`.
- `lagrange_loop`: `Lagrange.Loop.Journal`, called from `Claims`, the
  `Store.Hold` actions, the runner's park, `VerdictReact` and
  `Steward.Audit`; `Lagrange.Loop.Status` gains the `Stops` block.
- No migration, no new dependency.

## Consumers

- RESHER: `docs/agents/gates.md` names the status command whose Stops
  block this adds; `docs/agents/measurements.md` rows can be imported as
  `measurement` events. Every journal line gains `artifact` and `undo` (null by
  default), `mix lagrange.loop status` gains a Stops block, and its loop
  writes claim, hold, park and host verdict events; no call changes.
  Cost: two null keys per journal line.
  Escape hatch: readers keyed by field ignore the new keys.
- Axonn, Reelsberry: the same journal keys and Stops block; no call
  changes.
  Cost: a reader that compares whole lines by text sees the new keys.
  Escape hatch: `mix gatehouse.journal import` runs only when called.

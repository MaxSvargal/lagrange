## Context

The journal is `gatehouse/events.jsonl` under a checkout's common git
directory (`verification/FR-1127`). `Gatehouse.Events.append/4` writes
one line in a fixed key order, refuses text in `data`
(`verification/FR-1128`) and marks test rows. The loop writes its turns,
verdicts and outcomes into it from `Lagrange.Loop.Runner.envelope/4`, its
flakes from `Lagrange.Loop.VerdictReact`, and its state subjects from
`Lagrange.Loop.StateReporter`. The proposal lists what stays outside.

## Goals / Non-Goals

Goals: every record answers who, what, when, sha, artifact and undo;
decisions, measurements, claims, holds, parks and host verdict rows are
records; every stop carries one cause vocabulary; `status` reads stops
from the journal. Non-goals: the proposal's.

## Decisions

### D1. Two envelope keys, not a second store

`artifact` and `undo` join the fixed key order after `source`. Both are
written in every row, null when the writer gives none, so a reader never
tells an old row from a row with nothing to name by a missing key. Old
rows read as null. `artifact` is a path relative to the repository root
with an optional `#anchor` (`#L12`, `#row-hash`), an absolute path under
the host's state directories, or `stream:<row id>`; at most 200 bytes and
no whitespace. `undo` is a key of at most 80 bytes and no whitespace:
`revert:<sha>`, `resume:<target>`, `release:<change>`, `lift:<hold id>`,
`rerun:<gate>`, or `none` for a fact with nothing to reverse. A value
outside these bounds refuses the event like text in `data`.

### D2. Rows of a text file become events that point at them

A decision's what, why and evidence are prose, which the journal never
holds. `mix gatehouse.journal import --decisions PATH --measurements
PATH` reads each row and appends one event per row not yet imported:

- `decision`: `data` `{"what": key, "row": hash}`, where the key is the
  first word run of the what column as `Gatehouse.Events.key/1` makes it;
  `actor` from the session column (`steward`, `orchestrator`, else
  `person`); `sha` the first 7 to 40 hex run of the evidence column;
  `undo` the undo column as a key; `artifact` `PATH#L<line>`.
- `measurement`: one per table row of `measurements.md` whose first cell
  is not a header, `data` `{"what": key, "row": hash}`, `artifact`
  `PATH#L<line>`, `undo` `none`.

The event id is `Gatehouse.Events.id/1` of the kind and the row's text,
so a second import of the same file appends nothing, and an edited row
is a new event. The steward's `Steward.Audit.row/5` appends its own
`decision` event after its log row, artifact the log path and line, undo
the action's key (`revert`, `redeploy`, `rerun`, `answer`, `converge`).

### D3. One reader

`Gatehouse.Journal.records/2` reads `Gatehouse.Events.read/2` and gives
each event the six answers: who (`actor`, then `source`), what (`kind`
and `data.what` or `data.cause` when present), when (`at`), `sha`,
`artifact` and `undo`. `mix gatehouse.journal` prints one line per
record, newest last, with `--kind K` (repeatable), `--change C`,
`--since 2h|3d|ISO8601` and `--json`. The reader is the only parse of
the journal for these answers; `Lagrange.Loop.Status` calls it.

### D4. The cause vocabulary is a function, not a table in config

`Gatehouse.Cause.class/2` takes a vocabulary and a cause key and returns
one of `code`, `base`, `host`, `person`, `dependency`, or `nil` for a
cause it does not know:

| vocabulary | cause | class |
|---|---|---|
| `verdict` (`Lagrange.Loop.VerdictClass`) | `code` | `code` |
| | `env` | `dependency` when the evidence names a missing input, else `host` |
| | `load`, `lost` | `host` |
| `red` (`verification/FR-1351`) | `defect`, `flaky` | `code` |
| | `overload`, `environment`, `lost` | `host` |
| | `drift` | `dependency` |
| | `base` | `base` |
| `park` (`coding-loop/FR-442`) | `task` | `code` |
| | `dependency` | `dependency` |
| | `person` | `person` |
| | `machine` | `host` |
| `hold` (target prefix) | `load`, `slot` | `host` |
| | `breaker`, `stream` | `code` |
| | `limit` | `dependency` |
| | `base`, `red_main` | `base` |
| | `all`, `loop`, `change`, `priority`, `spend` | `person` |

A flaky test is a defect in the test, so it is `code`. The table lives
in the module because a class is a fact of the platform's own
vocabularies; a product adds no cause. `Gatehouse.Cause.fields/3`
builds `%{"cause" => key, "class" => class}` for an event's `data`; the
envelope carries `sha` and the log as `artifact`. An unknown cause keeps
its key with class null and is named by `mix gatehouse.journal --kind`
readers as `unmapped`.

### D5. The loop journals at the writer, through one function

`Lagrange.Loop.Journal.record(root, kind, data, opts)` wraps
`Gatehouse.Events.append/4` with `source: "loop"` and actor `loop`, and
prints a refusal to stderr instead of failing its caller: a record never
stops a claim, a hold or a park. Its callers:

- `Claims.claim/3` and `release/4` on `:ok`: `claim` and
  `claim_released`, `change` in the envelope, undo `release:<change>`
  and `none`.
- `Store.Hold` `place` and `lift`: an `after_action` change appends
  `hold` and `hold_lifted`, `data` `{"hold": id, "target": key, "by":
  key}` plus the cause fields of the target's prefix, undo
  `lift:<id>` and `none`.
- `Runner.park_kept/6`: `park`, the change and task in the envelope,
  the cause fields of the park's `cause` (`coding-loop/FR-442`; null
  until it lands), artifact the kept ref, undo `resume:<run>`.
- `VerdictReact`, for each `verdict` row with a status and each
  `classified` row: `host_verdict` with `gate`, `status` and, for a
  classified row, the cause fields of the class (`verdict` vocabulary);
  `sha` the row's commit, artifact `stream:<id>`, undo `rerun:<gate>` for
  a red and `none` otherwise.

### D6. A stop is open until its closing record

`Gatehouse.Cause.open/2` reads the journal of the last `window` (24 h by
default) and keeps each stop with no later closing record: a `hold`
until a `hold_lifted` of the same hold id; a `park` until a later
`loop_outcome` or `park` of the same change and task; a red
`host_verdict` until a later green `host_verdict` of the same gate. The
`Stops` block of `status` prints each open stop as
`CLASS CAUSE TARGET sha=SHORT log=ARTIFACT age=DURATION`, sorted by
class in the vocabulary's order, then oldest first, and `Stops: none`
when there is none.

### Enforcement

`Gatehouse.Events.append/4` refuses a malformed artifact or undo, as it
refuses text. `verification/FR-1377`'s property holds the class set
closed. The `Stops` block has one source, `Gatehouse.Cause.open/2`;
`coding-loop/FR-647/S2` fails a status that prints a hold outside it.

### Reuse record

- `Gatehouse.Events.append/4`, `read/2`, `key/1`, `id/1`: extended (D1)
  and adopted (D2, D3).
- `Gatehouse.Events.Import` (the one-time ledger import of
  `verification/FR-1129`): its once-per-row id rule adopted for D2.
- `Lagrange.Loop.Runner.envelope/4`: considered for D5 and not adopted;
  it maps Postgres events after the fact, while claims and holds have no
  Postgres event.
- `Lagrange.Loop.StateReporter`: kept; its once-a-minute hold state is a
  snapshot, not the placement and lift records D5 needs.
- `Lagrange.Loop.VerdictClass.classify/4`: adopted as the `verdict`
  vocabulary's source.
- `Lagrange.Loop.PriorityHold.lines/1` and `Status.holds/1`: kept for the
  hold detail; the `Stops` block is added before them.
- `lagrange_observability` events table: not adopted; it is the
  platform-side copy the observe agent forwards, and this change writes
  the file it forwards.

## Risks / Trade-offs

- Two envelope keys grow every row by about 30 bytes. Accepted: the
  `observability/FR-027` summary already folds green gate steps.
- A claim or hold written on a host whose checkout's common git
  directory is not writable is printed and lost. Accepted under D5's
  "never stops the caller"; the state subjects still show it.

## Migration Plan

Old rows read with null artifact and undo. The import is idempotent and
can run at any time; the steward's own decision events start with the
change.

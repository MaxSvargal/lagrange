## Context

`Lagrange.Loop.Steward` runs one pass per repository the policy names
(`coding-loop/FR-620`). A pass matches every trigger row to the entries
whose trigger it fits, in policy order, and considers each pair: done
earlier, hold, caps, thrash, backoff (`coding-loop/FR-1613`), deny list,
author, rule gate and the action's own check, then the verb with a start
and a result row (`Lagrange.Loop.Steward.Audit`). The state's `done` map is
keyed `ENTRY|TRIGGER`, so two entries on one trigger never see each other.
A failed verb counts a try for the pair and a failure for the entry's
streak. A shadow pass (`coding-loop/FR-497`) writes one decision-log row
per record and catches a log it cannot write per record.

## Evidence

- Reported in the brief of lane lgsteward1-1129 (2026-11-29, translated),
  from the live steward on 130, `/var/lib/lagrange/steward/decisions.tsv`
  and `mix lagrange.loop steward --dry-run` at 01:58Z: one ask matched the
  base-conflict entry (answer `merge main`) and the no-answer entry (close,
  task already ticked on main); the first decision won and the second
  logged `result close: failed: already decided by steward at ...`. The dry
  run as the loop owner printed `could not write to file
  "/var/lib/lagrange/steward/decisions.tsv": permission denied`.
- Read at `origin/main` `b0770b877`, cited at the lane tip:
  `packages/lagrange_loop/lib/lagrange/loop/steward.ex:291` (candidates as
  every trigger and matching entry),
  `packages/lagrange_loop/lib/lagrange/loop/steward.ex:416` (the pair key),
  `packages/lagrange_loop/lib/lagrange/loop/decide.ex:359` (the refusal
  text), `packages/lagrange_loop/lib/lagrange/loop/steward/budget.ex:133`
  (the failure streak), `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1185`
  (the dry run's error line).
- MEASURED on the base with the new test file (the plugin's scoped-test
  hook on 130): `coding-loop/FR-1881/S1` red, the second entry answered too;
  `coding-loop/FR-1882/S1` red, three `{:error, "already decided ..."}`
  results and the fourth trigger backed off; `coding-loop/FR-1883/S1` red,
  no note record.

## Decisions

### D1. The first entry that acted takes the trigger

Before the hold and the caps, a pair whose own key is not done looks up
the other entries of the policy, in order, for a `done` value on the same
trigger that is an action's result: not `escalated` and not `skipped: `.
The first such entry takes the trigger; the pair is skipped with
`taken by ENTRY`, silent in an act pass and a skip record in a shadow
pass. Because the candidates of one trigger come in policy order and the
state is threaded through the pass, the first entry whose action ran wins
in this pass and in later ones. Considered: taking the trigger when an
entry's checks hold, before its verb runs. Not adopted: a verb that fails
would then block an entry whose action could succeed, and the first entry
retries the trigger on a later pass, where D2 makes its loss harmless.

### D2. An already decided refusal is a skip

A verb result `{:error, "already decided by " <> _}` (the refusal of
`Lagrange.Loop.Decide`) writes the result row `skipped: REASON`, puts
`skipped: REASON` in `done` for the pair, and touches neither `tries` nor
`failing`. The pair is not retried, since the item is decided. Considered:
a new verb result tuple from `HostActions`. Not adopted: the text is
`Decide`'s fixed refusal, and every actions module that calls `Decide`
returns it unchanged.

### D3. A shadow's unwritable log is said once

`run/1` and `pass/1` in shadow mode check the decision log once with the
probe of `coding-loop/FR-1615` (append to an existing file, else a probe
file in the nearest existing directory). When it fails, the pass runs with
no log: `Audit.shadow/2` returns `:none` and writes nothing, and the first
record of the run is a `:note` naming the path, the reason and `--log
PATH`. The pass decides as before and the `steward` command prints the
note with the records; it no longer prints an error line. Considered: a
fallback log under the caller's home or `TMPDIR`. Not adopted: a second
decision log nobody reads splits the audit; `--log` already names one.

## Risks / Trade-offs

- [An entry's result text starts `skipped: `] No verb result does today;
  such a pair would leave the trigger open to the next entry, as before.
- [A first entry that keeps failing] The next entry is not blocked (D1),
  and the backoff of `coding-loop/FR-1613` still bounds the first.

## Migration Plan

No data migration. Old `done` values keep their meaning. Rollback: revert
the commit.

## Open Questions

None.

## Reuse record

- The writability probe of `coding-loop/FR-1615` (`writable/1`).
- `Lagrange.Loop.Steward.Shadow.record/5` for the note and the skips.

## Forward review

### Related changes

- `make-the-steward-act-or-say-why` (draft, built): D2 keeps refusals out
  of its backoff streak; its requirements are unchanged.
- `let-the-steward-answer-the-common-asks`: its rule entries are the
  entries that overlap on one ask; D1 orders them by the policy.
- `close-every-ask-its-run-can-no-longer-take`: independent; it adds
  close reasons, this orders entries.

### Options

None open. Two-way door.

### Load and time budget

One map lookup per policy entry per pair; one probe per shadow run.

### Complexity

O(entries) per pair, O(triggers x entries^2) per pass at worst; policies
hold under twenty entries.

### Resource bounds

No new state key.

### Recursion and re-entry

None.

### Failure and degraded mode

A shadow pass with no log prints its records only.

### Security and tenancy

n/a.

### Public interface

`Audit.shadow/2` may return `:none`. Compatible.

### Observability

`taken by ENTRY` skip records and `skipped: ...` result rows; the shadow
note `no decision log`.

### Second and third step

None.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/steward.ex:291`,
`packages/lagrange_loop/lib/lagrange/loop/steward.ex:416`,
`packages/lagrange_loop/lib/lagrange/loop/decide.ex:359`,
`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1185`.

## Context

See proposal.md, Why. `Lagrange.Loop.Watch` ends each tick with
`Lagrange.Loop.Health.stall/3`, which opens the `stall` item only when no
loop is live (`coding-loop/FR-272`). `Lagrange.Loop.Limits.limit/1` takes
the cores from `System.schedulers_online/0`. A run waiting on an answer
carries its ask and addressee (`Lagrange.Loop.Decide.addressee/2`), and the
ask groups and cause items of `keep-the-inbox-to-decisions`
(`coding-loop/FR-313`, `coding-loop/FR-423`) give each a stable 8-hex ID
and a recommended answer. `mix lagrange.loop react` runs
`VerdictReact.pass/1` and `IdleRedAlarm.check/1`; the alarm's send goes
through `LAGRANGE_REACT_ALERT`. `Status.health_metrics/3` builds the
`metrics` rows from `stall` items and events. The host policy file of
`steward-the-loop-host-by-a-written-policy` (its D1) is not read by any
code yet.

## Goals / Non-Goals

Goals: one visible item, one counted figure and one command for the case
the stall item and the idle-red alarm both miss. Non-Goals: see
proposal.md.

## Decisions

### D1. The item lives in `Health`, beside the stall item

`Health.host_idle/3` runs after `stall/3` on the same tick map, which gains
`:load` (`Limits.load/0`) and `:limit`. Parked changes are the tick's rows
with `priority` set, `status: approved`, and a waiting run; the oldest ask
gives the parked time. The top cause comes from `Inbox.entries/2`'s cause
and ask-group items, ordered by waiting asks then age. The item is written
through `Inbox.alert/3` with the key `host_idle:REPO` and revised with
`Inbox.revise/3`, so ticks keep one row; `Inbox.close/2` closes it.

Alternative: widen the stall item to cover live loops. Rejected: the stall
item lists every waiting change (the long text `keep-the-inbox-to-decisions`
removes) and its tests pin "no loop is live"; a second kind keeps both
readable and lets `metrics` count them apart.

Enforcement: `coding-loop/FR-431/S1` to `S5` over a fixture repository with
injected load and live counts.

### D2. The load reader

`Limits.load/0` reads the second field of `/proc/loadavg` (the 5-minute
average) on Linux and `sysctl -n vm.loadavg` on macOS, and returns `nil`
when neither reads. The tick takes `opts[:load]` for tests. Use is
`max(load / cores, live / limit)`; a `nil` load contributes 0. The 5-minute
average smooths a gate's burst; the 30-minute parked threshold already
requires the state to last.

### D3. `answer --cause`

`Decide.decide/4` gains `{:cause, ID}`: it rebuilds the entries, finds the
cause or ask group with ID, and calls the existing `{:run, RUN}` path for
each member run still waiting, collecting outcomes. The `intervention`
event is written once by `intervention/2` for `["answer"]` with `--cause`.
Each answered run's event data gains `"cause" => ID`.

### D4. `react` and the policy

`Lagrange.Loop.Policy.read/1` parses the file of the steward's D1 with
`Code.string_to_quoted/1` and evaluates only literal terms (no function
calls); a parse failure is an empty policy, as `coding-loop/FR-365` says.
`IdleRedAlarm.check/1` already lists open orchestrator items; it gains a
branch for `host_idle`: on a matching `{:answer_cause, ...}` entry it calls
D3 with `--by orchestrator` and writes the decision-log row; otherwise the
item is an alarm under its existing once-then-hourly rule. The acted key
`host_idle:REPO:OPENED_AT` in the reactor's state file keeps it to one
answer per opening.

Alternative: let the steward do it when it lands. Rejected as the only
path: the steward depends on four other changes, and the host idled for
hours today; the reader built here is the one the steward reuses.

### D5. The figure

`health_metrics/3` reads `host_idle` items as it reads `stall` items and
adds `idle_parked_minutes` with the same day split (`hours/3` in minutes).
`unattended` also needs it to be 0.

### D6. The brief and the skill

`Orchestrator.brief/2` sorts a `host_idle` row before the time-sorted rows
and prints the `answer --cause` command with it. The skill's "The cycle"
gains step 0, and its figure list gains `idle_parked_minutes`.

## Reuse record

- `Lagrange.Loop.Health` and `Inbox.alert/3`, `revise/3`, `close/2`: reused
  for the item's lifecycle.
- `Lagrange.Loop.Limits` (cores and limit): reused; only `load/0` is new.
- The cause and ask-group items and their IDs (`keep-the-inbox-to-decisions`
  D3 and D3a): reused, not rebuilt.
- `Decide.decide/4` `{:run, RUN}`: reused per member run.
- `IdleRedAlarm` (alert channel, once-then-hourly state): reused for the
  no-grant path.
- The steward's policy file format (`steward-the-loop-host-by-a-written-policy`
  D1): reused; this change builds its reader.

## Risks / Trade-offs

- [A grant answers 47 runs with one wrong answer] -> only an exact shape
  and an answer the asks list; every run's answer is logged and the cause
  ID makes the batch one revertable decision.
- [Load is a poor signal for model-bound turns] -> the live-loop share is
  the other half of the use; either one high keeps the item closed.
- [The item adds one more inbox line] -> one per repository, revised in
  place, and first in the brief because it is the costliest one.

## Migration Plan

No data migration. `idle_use` and `parked_minutes` take their defaults; a
host without a policy file gets the alarm path only.

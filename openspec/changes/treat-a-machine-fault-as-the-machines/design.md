## Context

The settle pass (`Lagrange.Loop.Settle`) answers the process asks of parked runs; the escalation list (`coding-loop/FR-10017`) and the harness holds (`coding-loop/FR-10018`, `coding-loop/FR-10182`) keep machine faults from a person on the coder's own route, but not on the settle route, and not once an item is escalated.

## Evidence

- `~/manual/rsunstick-1218-subagent.report` (orchestrator triage, 2026-12-18 17:12Z): answers to 63d6a7cc, 07ed68de, a2b53b4f and 17d4c800 refused "addressed to the person"; orphan alerts of 36 6.2, 190 1.2, 215 2.1, 210 1.1 and 22 3.2 all stale; stale limit-hold ask text on 153.
- `packages/lagrange_loop/lib/lagrange/loop/settle.ex:42`: `@needs_person` holds `owner`, which "not owner" matches.
- `packages/lagrange_loop/lib/lagrange/loop/settle.ex:83`: only asks addressed to the orchestrator are settled.
- `packages/lagrange_loop/lib/lagrange/loop/slot_deps.ex:64`: the refetch and local fetch write `deps/` with no share; `Slot.share/2` ran only when the slot was taken.
- `packages/lagrange_loop/lib/lagrange/loop/watch.ex:3547`: the orphan alert is opened and never closed.

## Goals / Non-Goals

Goals: no machine fault reaches the person; the four refused runs are retried by the platform; alerts close with their cause. Non-goals: a per-account `deps/`.

## Decisions

- **D1. One classifier.** `Blocked.env_fault/1` names the fault (`permission`, `disk`, `tool`, `template`); `Blocked.harness_cause/1` and the settle pass both read it, so the coder's route and the settle route agree.
- **D2. Retry, then alert.** The settle class `environment` withdraws the run so the watch starts the task again on a fresh slot, up to `Blocked.env_limit/0` (3) times per task, then opens one orchestrator alert, the shape of the harness class of `coding-loop/FR-1930`.
- **D3. A machine ask is never the person's alone.** `Settle.machine_ask?/1` (a limit refusal or a machine fault) lets the settle pass act on, and the orchestrator answer, an item escalated to the person. A person's real question stays refused to the orchestrator (`coding-loop/FR-054`).
- **D4. Share after the sync.** `SlotDeps.sync/2` calls `Slot.share/2` after it moved a dependency; a slot whose pool directory is not set-group-ID is left as is.
- **D5. Close by the alert set.** Each watch tick closes the open `harness:%:orphaned` alerts whose run is not among `Reap.orphan_asks/1`'s alerts, in one query.

## Risks / Trade-offs

- [A product question that names "permission denied" is retried as a machine fault] -> it is retried at most three times, then alerted to the orchestrator, who can answer it.
- [Group write does not lift "not owner": `File.cp!` keeps the mode, and only the owner may chmod. Seen in this lane on 2026-12-18: phoenix's compile alias copied `installer/templates/phx_web/components/core_components.ex.eex` onto a gate-owned `deps/phoenix/priv/templates/phx.gen.live/core_components.ex.eex`] -> such a fault is retried and alerted, never asked; compiling `deps/` only as the runner (or a per-account deps root) is the follow-up that removes it.

## Forward review

### Related changes

`heal-the-loops-own-stalls` (`coding-loop/FR-10182`) holds a coder's escalation naming a harness word on `env:CAUSE`; this change adds the OS faults to the same classifier and covers the settle route and escalated items. `requeue-a-gate-the-harness-failed` owns slot warm and seed permissions; this change only shares after the deps sync.

### Options

Two-way door: each edit reverts alone. Per-account `deps/` roots (rejected for now: a copy of every dependency per account, and `coding-loop/FR-1979` keeps one tree); widening `@needs_person` exclusions word by word (rejected: the classifier would stay split between two routes).

### Load and time budget

One regex scan per open ask per settle tick; one `find` over the slot after a deps sync that moved something; one query per watch tick for the orphan alerts.

### Complexity

Four small edits to existing passes; no new process, table or setting.

### Resource bounds

The orphan alert query reads only open items of one repository with keys under `harness:%:orphaned`; the retry count is bounded by `Blocked.env_limit/0` per task.

### Recursion and re-entry

A retried run re-enters the normal start; a fourth machine fault of a task alerts and stops retrying.

### Failure and degraded mode

A share that cannot change a mode leaves it as it was (`find` errors are ignored as before); a fault that remains is alerted to the orchestrator.

### Security and tenancy

The share touches only entries the runner's account owns, inside the pool's set-group-ID directory; a person's real question stays refused to the orchestrator.

### Public interface

`Blocked.env_fault/1`, `Settle.machine_ask?/1`, `Reap.close_alerts/2` and `Reap.alert_key/1`, all internal tier.

### Observability

Each retry and alert is a `settled` event of class `environment` with its log line; a closed orphan alert keeps its reason under `closed`.

### Second and third step

Compile `deps/` only as the runner during slot preparation, so a coder's compile never re-copies a dependency's files (the phoenix template copy seen in this lane).

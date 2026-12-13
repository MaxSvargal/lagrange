## Context

`Lagrange.Loop.Blocked` reads a closing note's `blocked` (`coding-loop/FR-778`), checks it (`coding-loop/FR-780`) and routes it (`coding-loop/FR-779`): the two waits hold the run, `needs_person` and `missing_machine` park it on an ask. Environment faults reach a person on three other paths: the orphan park of `Lagrange.Loop.Reap` (`coding-loop/FR-381`), answered by the watch one tick later and escalated to the person past `Reap.limit/0`; the slot-deps park of the runner (`coding-loop/FR-2241`); and a coder's own `missing_machine`. The steward's standing grants are specified but not yet read (`coding-loop/FR-904`, `coding-loop/FR-905`, approved change `read-the-stewards-standing-grants-from-one-table`).

## Evidence

- RESHER items table, 48 h to 2026-12-13, kinds `ask` and `crashed`: the counts in proposal.md, as the owner's brief of 2026-12-13 gives them.
- `packages/lagrange_loop/lib/lagrange/loop/reap.ex`: the orphan ask text "the loop's process (owner X) ended while N was open; the work so far is kept".
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex` `deps_park/4`: the ask "harness:slot-deps: ...; then answer with mix lagrange.loop answer".
- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`: `Reap.orphan_asks/1` read before `Reap.reap/1`, so a run reaped in a tick is answered on the next.

## Goals / Non-Goals

Goals: a person is asked only what the escalation list names; an environment fault is retried by the machine and reaches the orchestrator as an alert; one source of truth for grants; fail closed. Non-goals: proposal.md.

## Decisions

- **D1. The escalation list is a fixed list in `Blocked`**, not a setting: a kind is admitted only when it is on the list (fail closed). `needs_person` and `missing_machine` are removed from the kinds, not toggled off.
- **D2. A refused note is resumed once, then gated.** Parking the second refusal as an ask, as `coding-loop/FR-780` does for its rules, would turn the refusal back into the ask it removes; gating the tree lets the runner's check judge the work, and a red goes the usual red path.
- **D3. A coder's `missing_machine` is gated, not refused**: the runner's gate meets the same fault and owns its retries, seat wait and alert (`coding-loop/FR-1943`). The live-source rule of `coding-loop/FR-2636` keeps its own line.
- **D4. The environment hold is `env:CAUSE`, lifted on the next pass** (`Blocked.lifted?/4`), through the existing hold and lift of `coding-loop/FR-779`, so the change starts again from its branch with no answer. A slot-deps fault happens before any turn, so no work is lost.
- **D5. The orphan keeps its kept-tree resume** through the rule answer and delivery of `coding-loop/FR-381`, which resumes the same session from the kept ref; only the timing (same tick) and the escalation past the limit (orchestrator alert, not person) change.
- **D6. The alert threshold is `Blocked.env_limit/0` (3)**, the same count as `Reap.limit/0`; counted over the task's `verdict` events with `blocked_kind` `environment`.
- **D7. Grants are read only from the steward policy's `grants:` table** (`coding-loop/FR-904`); task 3.1 waits on that table.
- **D8. Provisional defaults and proposals ride the closing note** (`decisions`, `proposals`), recorded on the `closed` event; no new store.

## Risks / Trade-offs

- [A coder refused twice may commit a wrong guess] -> the gate judges it; an escalation kind still parks when the risk is real.
- [A slot whose deps never meet the lock retries each pass] -> no agent turn is spent before the sync; the orchestrator is alerted at the third hold.
- [The person-act kinds of `coding-loop/FR-10019` narrow `coding-loop/FR-905`] -> only a grant the owner writes in the host policy enables them; none is granted by default.

## Open Questions

None: the owner approved the direction on 2026-12-13.

## Forward review

### Related changes

- `tell-the-coder-what-is-not-a-blocker` (approved): its kinds and check order are superseded by `coding-loop/FR-10017`.
- `read-the-stewards-standing-grants-from-one-table` (approved): task 3.1 builds on its `grants:` table.
- `bring-a-slots-git-deps-to-its-lock-before-a-turn` (draft): its S3 park becomes the hold of `coding-loop/FR-10018/S2`.
- `retry-a-run-parked-on-a-machine-fault` (approved): the gate's machine park; task 2.3 here.

### Options

Two-way door: tasks 1 and 2 change the kinds list and two runner paths; reverting them restores the asks.

### Load and time budget

No new process: one count of a task's events on an environment hold.

### Complexity

Tasks 1 and 2: two lists and one check clause in `Lagrange.Loop.Blocked`, one resume and one hold in `Lagrange.Loop.Runner`, a reorder and an alert in `Lagrange.Loop.Watch`.

### Resource bounds

A refused note costs at most one extra turn of the same session; an environment hold costs no turn, and its alert opens once per task by key.

### Recursion and re-entry

A refused note is resumed once, then gated; a held run lifts on the next pass and its new loop may hold again, each hold counted toward `Blocked.env_limit/0`.

### Failure and degraded mode

A kind off the list never parks as an ask (fail closed); when the alert cannot announce, the item still opens in the inbox.

### Security and tenancy

The escalation list keeps `security`, `tenant_isolation`, `data_loss`, `money` and `irreversible` as person asks; no grant widens what a coder may do.

### Public interface

The closing note's `blocked.kind` enum; `Blocked.env_limit/0` and `Blocked.env_holds/3`; the hold form `env:CAUSE`; the alert keys `harness:CHANGE:TASK:slot-deps` and `harness:CHANGE:TASK:orphaned`.

### Observability

`block_refused` events, `verdict` events with `blocked_kind` `environment`, and the `blocked` per-kind figure of `metrics` (`coding-loop/FR-779`).

### Second and third step

Tasks 3.1 to 6.1: granted acts by the steward, questions ahead, decisions and proposals, the metric.

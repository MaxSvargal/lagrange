## Context

`verification/FR-1176` gives each warning step an owner change and an end
date (`warns:`), and `testing/FR-929` gives each debt row an owner and an
`until:` date. Both fail the push gate the day after their date. Neither is
named before then, so the first sign of an end is a red `main`.

## Evidence

- `ops/lib/gates.ex:157`: `"scr status" => [change: "queue-every-persons-decision-in-one-place", until: ~D[2026-12-07]]`; six more windows end 2026-12-07 and nine on 2026-12-31.
- `git show f1d9fe9fa`: "The row ended on 2026-12-07 and turned openspec.check red on main, which blocks the pin push".
- `packages/gatehouse/lib/gatehouse/bookkeeping/debt.ex:123`: a row is reported only when `Date.before?(date, today)`.
- `mix gatehouse.step bookkeeping.debt` on this branch, 2026-12-08: `25 debt rows of ops/baselines/unlinked_scenarios.baseline (coding-loop/FR-239/S1, ...): ends on 2026-12-11, in 3 days (owner stabilize-the-loop-and-main-gate)`.
- `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:102`: each finding is one `alert` item for the orchestrator, sent once and resolved when its check passes (`coding-loop/FR-1617`); `lagrange-health.service` runs it in the steward's Lagrange checkout (`main: cwd()`).

## Goals / Non-Goals

Goal: no end date passes unnoticed: it is named in `openspec.check` and the
loop's alerts N days ahead, a task to pay it is open, and a tree that will
be red tomorrow is red in today's train. Non-goals: see the proposal.

## Decisions

- **D1. One reader, `Gatehouse.Endings.near/3`.** It reads the windows from the steps of the gates the checkout configures (`precommit`, `prepush`, `openspec_check`, once by name) and the debt rows through `Gatehouse.Bookkeeping`, grouped by file, owner and date. The debt check and the health pass both call it, so they name the same items.
- **D2. Every window near its end is named, warned or not.** Whether a step has open findings is known only by running it; a window whose step is green is a stale entry the owner drops, which is the same task.
- **D3. The notice is a finding of `bookkeeping.debt`, not a new step.** The step freeze of `end-every-gate-warning` (`verification/FR-1175`) holds new steps. The step's warning becomes a standing report (`warns: :report`), as `deps.audit` and `complexity` are.
- **D4. The task is a direction (`coding-loop/FR-2053`).** It has a done criterion and is closed with evidence; an unanswered one is already a health finding. Its `source` is the alert key, so a later pass opens no second one.
- **D5. Ahead by an environment knob, set by the train.** A person's push judges at today; `GATEHOUSE_WARNS_AHEAD=1` in the train's local cheap check (`lagrange-trainq`, `cheap_run`) judges at tomorrow. The remote cheap check on 178 (`precommit-step:openspec.check` through `lagrange-lane-gate`) carries no environment; it is left to a follow-up (Risks).

## Risks / Trade-offs

- [The train's remote cheap check does not judge ahead] -> the alert and the direction still open 3 days ahead; carrying the knob through `lagrange-lane-gate` is a follow-up.
- [On a window's last day every train is red] -> intended: the red lands in the train, whose owner has had the notice and the direction for 3 days, not on `main` and a person's push.
- [The health pass reads the gates module of its own checkout] -> a checkout whose gates module is not loaded names no windows; its debt rows are still named.

## Forward review

### Related changes

- Builds on `end-every-gate-warning` (`verification/FR-1176`, the `warns:` windows) and `give-every-ratchet-an-owner-and-an-end` (`testing/FR-929`, the debt rows); uses `coding-loop/FR-1617` (alerts) and `coding-loop/FR-2053` (directions).
- Beside `schedule-the-debt-before-its-dates` (`testing/FR-1070`, a 30-day grouped warning) and `keep-a-debt-ledger-the-gates-fill`, both approved and unbuilt; neither names a `warns:` window or opens a task.

### Options

Two-way door: `notice_days: 0` keeps only the last day, `GATEHOUSE_WARNS_AHEAD` unset judges at today as before, and the health pass part is one entry of its findings list.

### Load and time budget

One read of each `debt: true` file and one build of the gates' step structs per debt check and per health pass: 0.2 s for `bookkeeping.debt` on this tree.

### Complexity

O(debt rows + steps) per read; the direction check is O(directions of the repository).

### Resource bounds

No new process or store; at most one alert and one direction per ending, keyed by item and date.

### Recursion and re-entry

None: the reader builds step structs and does not run them.

### Failure and degraded mode

A raise in the health pass part is one `ending:pass` finding naming the error; a gates module that is not loaded names no windows and still names the debt rows.

### Security and tenancy

None: it reads tracked files of the checkout and the loop's own store.

### Public interface

`Gatehouse.Endings.near/3` and `text/1`, `Gatehouse.Warns.today/1`, the `bookkeeping: [notice_days:]` setting and the `GATEHOUSE_WARNS_AHEAD` knob.

### Observability

The `bookkeeping.debt` line of `openspec.check`, the `ending:` alerts of `status`, and the directions of `mix lagrange.loop direction list`.

### Second and third step

Carry `GATEHOUSE_WARNS_AHEAD=1` through `lagrange-lane-gate` for the train's remote cheap check; then let the loop start the direction's lane by itself.

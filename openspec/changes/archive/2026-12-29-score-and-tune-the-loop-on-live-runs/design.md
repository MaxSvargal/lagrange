## Context

The scripted stand (`prove-no-run-stalls-on-the-simulation-stand`, `coding-loop/FR-2188`) runs catalog scenarios through `Lagrange.Loop.Agent`. `Lagrange.Loop.Agent.Cli` is the real adapter (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:40`). Settings live in `Lagrange.Loop.Store.Setting` (`packages/lagrange_loop/lib/lagrange/loop/store/setting.ex`), with key and value as strings. Prices per model come from `price-each-call-by-its-model` (`coding-loop/FR-2159`).

## Evidence

The manual tier run of 2026-12-09 on RESHER 231 and 08:
- sonnet passed task 1.1 with one design departure, caught by review;
- sonnet's fault plan for 08/8.5 targeted the test setup;
- reading the figures took the orchestrator about an hour.

None of those figures is stored as a score.

## Decisions

### D1. A live run is the scripted scenario with the real adapter

The same catalog entry, the same liveness check, the same expected end. Only the agent changes. A live failure is therefore either the model's or a gap that a scripted run would not show, and the report says which: a liveness failure or a quality figure.

### D2. Budget enforcement on each call

The run sums each call's price through `on_call` and halts the session at the call that crosses the budget. That is the same hook as the hard limit (`coding-loop/FR-053`). An unknown model price refuses the live run before it starts.

### D3. A score is derived, never stored twice

`Score.of(run)` reads `TaskRun`, `Event` and the price table. Stand runs and real runs differ only by a `source` field: `stand:<scenario>` or `host:<loop>`.

### D4. Tuning is a recorded experiment

A `tuning` event holds key, old value, new value, guard, `N` and the baseline score. The watch's health pass counts runs that started after the change. At `N` it compares the score with the baseline and either keeps the value (event `tuning_kept`) or restores the old one (event `tuning_reverted` and finding `tuning:<key>`). One open tuning per key.

## Risks / Trade-offs

- [Real money spent by mistake] -> two flags, no default budget, a per-call halt, and never a loop account.
- [Noise: N runs too few to judge] -> `N` defaults to 10. The report prints each group's size, and a group under 5 says `too few`.
- [A tuning hurts the loops before rollback] -> the guard is checked after each run, not only at `N`, so a breach reverts at once.

## Forward review

### Related changes

- Depends on `prove-no-run-stalls-on-the-simulation-stand` (the stand and catalog) and `price-each-call-by-its-model` (prices).
- Reads the evidence of `close-live-checks-from-production-evidence` and `record-each-escaped-defect-and-count-escapes-weekly`; it does not replace them.
- `read-newer-loop-settings-without-holding-the-watch` concerns `.gatehouse.exs` keys, not `Store.Setting`. No overlap.

### Options

Two-way door: live runs are opt-in flags and the tuner writes `Store.Setting` rows it can revert; dropping the change leaves no state behind.

- **Reuse: the drills and the canary.** Rejected: they prove a host stays healthy and score no quality or cost.
- **An external eval tool.** Wins for model research outside the loop, which is out of scope. Rejected: it would not see the loop's own records.
- **Settings by commit only.** Rejected: a commit plus landing per experiment is hours, and the owner asked for hot tuning. One-way door only for the budget rule, which stays strict.

### Load and time budget

`report` over 14 days of one host: under 5,000 task runs, one query each for runs, events and prices. Under 10 s.

### Complexity

Linear in runs scored.

### Resource bounds

A live run spends at most its budget. A tuning holds at most one open experiment per key.

### Recursion and re-entry

None: a tuning never starts a tuning.

### Failure and degraded mode

When pricing fails mid-run, the live run halts and reports `unpriced`. When the health pass is down, an open tuning waits and its guard is checked at the next pass. The old value is kept in the event, so a person can restore it with `tune KEY=OLD`.

### Security and tenancy

A live run reads `CLAUDE_CONFIG_DIR` from the environment and never puts a credential on argv or in a record. It runs against a scratch clone, never a product's main.

### Public interface

`mix lagrange.stand run --live --budget`, `report`, `tune`; events `tuning`, `tuning_kept`, `tuning_reverted`; finding `tuning:<key>`.

### Observability

`dollars_per_landed_task` from `report --window 14d`. Each tuning event carries its baseline and result.

### Second and third step

Second: the orchestrator proposes tunings from the report and runs them under the guard by itself (standing permission 7). Third: live scenario runs on a schedule, weekly, under a fixed budget, as a regression on model behaviour.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:40`,
`packages/lagrange_loop/lib/lagrange/loop/store/setting.ex`,
`packages/lagrange_loop/lib/lagrange/loop/agent.ex:56`.

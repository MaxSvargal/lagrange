## Why

Measured 2026-12-08T00:30Z: Lagrange `main` turned red on `openspec.check`
at the first push after 2026-12-07, and no landing was at fault. Two end
dates passed that day:

- the `scr status` window of `@warns` in `ops/lib/gates.ex:157` (written by
  82a0990a5, `verification/FR-1176`), whose step still had open findings
  (paid by c6379b180);
- the debt row `verification/FR-1069/S3` of
  `ops/baselines/unlinked_scenarios.baseline` (`testing/FR-929`; moved by
  f1d9fe9fa, paid by 49e828e16).

`verification/FR-1176` lets a check warn until a date and then fail, but
nothing tells anyone that the date is near, and the warnings it printed were
never paid. The red blocked the RESHER pin delivery for an hour. The debt
check (`packages/gatehouse/lib/gatehouse/bookkeeping/debt.ex:123`) reports a
row only once its date has passed; `testing/FR-1070` of
`schedule-the-debt-before-its-dates` would warn 30 days ahead but is not
built, and no check names a `warns:` window before it ends.

On this branch's base the new check already names the next one: 25 rows of
`ops/baselines/unlinked_scenarios.baseline` (owner
`stabilize-the-loop-and-main-gate`) end on 2026-12-11.

## What Changes

- **`verification/FR-9153`: the debt check names each `warns:` window and each group of debt rows that ends within `notice_days` (default 3), with the item, date, owner and days left.** `bookkeeping.debt` becomes a standing report, so `openspec.check` prints it and passes.
- **`verification/FR-9154`: a run judges end dates at today plus `GATEHOUSE_WARNS_AHEAD` days; the train's checks set 1**, so a tree whose warning or debt row ends today with open findings is red in the train before the date passes on `main`.
- **`coding-loop/FR-2240`: the health pass keeps each ending as an `ending:` alert and opens one direction to the orchestrator to pay it.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: verification/FR-9153 (added), verification/FR-9154 (added).
- `coding-loop`: coding-loop/FR-2240 (added).

## Non-Goals

- Paying the rows and windows that end now; each is its owner's work, which the alert and the direction start.
- The 30-day grouped warning and the cliff report of `schedule-the-debt-before-its-dates` (`testing/FR-1070`, `testing/FR-1071`) and the ledger of `keep-a-debt-ledger-the-gates-fill`; both stay approved and unbuilt.
- Failing a person's push before the date: only the train judges ahead.

## Metric

- Endings that passed with open findings and turned `main` red: 2 on 2026-12-07 (one push blocked for an hour); target 0, each named 3 days ahead and caught by the train on its last day.

## Consumers

- Products with a `bookkeeping:` ratchets table get the notice from their own debt check with no configuration; `bookkeeping: [notice_days: 0]` keeps only the last day. Cost: a non-blocking finding up to 3 days before a date.

## Impact

- `packages/gatehouse/lib/gatehouse/endings.ex` (new), `bookkeeping.ex` (`notice_days:`), `bookkeeping/debt.ex`, `warns.ex` (`today/1`), `config.ex` (the `GATEHOUSE_WARNS_AHEAD` knob).
- `ops/lib/gates.ex`: `bookkeeping.debt` declares `warns: :report`.
- `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`, `health_pass/endings.ex` (new).
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq`: the cheap check runs with `GATEHOUSE_WARNS_AHEAD=1`.
- Tests: `packages/gatehouse/test/gatehouse/endings_test.exs`, `packages/lagrange_loop/test/name_a_warning_before_its_end_test.exs`.

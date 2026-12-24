## 1. Holds expire (`coding-loop/FR-2023`)

- [ ] 1.1 Write `coding-loop/FR-2023/S1` to `S3` first in `packages/lagrange_host/test/loop_host_trainq_test.exs` with a fixture queue and a stub check; S1 is red on the base, where the hold stays. Then keep each hold as a row with its expiry in `lagrange-trainq`, drop it on the tick after expiry with `HOLD-EXPIRED`, and land entries that add no failing test over the base's (design D1). Oracle: an expiry that only logs and keeps the hold leaves `a` queued in S1; a comparison by step instead of test lands `b` in S2. {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_trainq_test.exs` green, S1 red on the base.

## 2. A red becomes a fix task (`coding-loop/FR-2024`)

- [ ] 2.1 After 1.1, write `coding-loop/FR-2024/S1` to `S3` first in `packages/lagrange_host/test/loop_host_trainq_test.exs`. Then map failing tests to entries by path in the trainq red handler, return the single candidate with a repair task, recheck the rest at once, open a base repair task for a base failure, and read a test-database line as no verdict before any test line (design D2, D3). Oracle: a halving split forms a 9-entry batch in S1; reading test lines first returns entries in S3. {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_trainq_test.exs` and `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/land_queue_test.exs` green.

## 3. Format before the check (`coding-loop/FR-2025`)

- [ ] 3.1 Write `coding-loop/FR-2025/S1` and `S2` first in `packages/lagrange_host/test/loop_host_trainq_test.exs` with a fixture product. Then run the formatter on the merge tree's changed files before the landing's check and commit its change on the batch branch (design D4). Oracle: formatting every file of the tree commits changes no entry made; skipping the commit leaves the check red in S1. {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_trainq_test.exs` green.

## 4. A baseline for a new strict gate (`testing/FR-1834`)

- [ ] 4.1 Write `testing/FR-1834/S1` to `S3` first in `packages/gatehouse/test/gatehouse/gate_baseline_test.exs` with a fixture step and rule. Then add the baseline store `.gatehouse/baselines/STEP.txt`, write it in the commit that adds a step or rule, fail only on keys not in it, let `--write` only remove keys, and register it as a debt ledger source (design D5). Oracle: a key without the line hash keeps a moved finding as old; a `--write` that rewrites the file adds the new finding in S3.
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/gate_baseline_test.exs` green.

## 5. Figures and gates

- [ ] 5.1 Before 1.1 lands, record over 7 days of the Lagrange train queue the hold minutes, ready-to-landed median, repeated failing modules and red mains on old findings, `MEASURED <date>`, beside the conveyor's figures in design.md Evidence. Verify: the figures are written here with the command used. {no-behavior: a measurement} {tier: standard}
- [ ] 5.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-checks-from-holding-anyone --strict`. Verify each exits 0. {no-behavior: gate runs} {tier: standard}

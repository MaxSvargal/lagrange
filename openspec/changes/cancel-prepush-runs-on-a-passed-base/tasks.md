## 1. Cancel what has no unit

- [ ] 1.1 Write `deployment/FR-403/S1` and `S2` first in a role test of `lagrange-prepush` with a stubbed `systemctl` and queue; S1 red on the base, which refuses. Then add the queue lookup of design D3. Verify S1 and S2 and the existing cancel tests. Oracle: removing the queue edit leaves the entry queued in S1.
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/prepush_cancel_queued_test.exs` green, placing `deployment/FR-403/S1` and `deployment/FR-403/S2`.

## 2. End stale runs

- [ ] 2.1 After 1.1, write `deployment/FR-402/S1` to `S3` first beside it. Then add the main-moved check of design D1, D2 and D4 to `lagrange-prepush` and the queue. Verify S1 to S3. Oracle: a check that compares branch names instead of ancestry cancels the contained run in S2, and a check without the merge try of D4 cancels the clean `lane2` in S2.
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/prepush_stale_base_test.exs` green, placing `deployment/FR-402/S1`, `deployment/FR-402/S2` and `deployment/FR-402/S3`.
- [ ] 2.2 After 2.1, make the batch builder of `land-a-batch-in-one-command` take only the current main as base. Verify its plan test names a stale lane and does not batch it. {depends on that change landing}

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate cancel-prepush-runs-on-a-passed-base --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}

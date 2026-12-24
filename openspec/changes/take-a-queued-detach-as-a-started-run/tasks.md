## 1. The queued line

- [ ] 1.1 Write `testing/FR-1750/S1` and `S2` first in `packages/gatehouse/test/mix/tasks/gatehouse_remote_test.exs` with the stub host that file uses; S1 is red on the base, which answers `refused the run (exit 0)`. Then read the queued line in `detached_id/1` of `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex` and print the position in `packages/gatehouse/lib/mix/tasks/gatehouse.remote.ex`. Verify the test file passes. Oracle: a client that accepts any exit 0 fails S2. {tokens: 25000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/remote.ex -- every exit 0 taken as detached
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_remote_test.exs -- "testing/FR-1750/S2 an exit 0 without an id stays refused"

## 2. Gates

- [ ] 2.1 Run the lane gate on the check host, `mix gatehouse.openspec.check` and `openspec validate take-a-queued-detach-as-a-started-run --strict`. Verify each exits 0. {after: 1.1} {no-behavior: gate runs; no logic} {tokens: 8000} {tier: standard}

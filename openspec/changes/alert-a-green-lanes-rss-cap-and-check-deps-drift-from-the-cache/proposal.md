## Why

The check-speed research of 2026-12-13 (owner: "we cannot pass the checks
in 4 hours") found whole runs lost to reds that come after the work is
done: a prepush whose every test passed went red on the lane RSS cap of
`testing/FR-904` (4 GB), and three prepush runs went red on `deps_drift`
after their load waits, each a network call to Hex.

`testing/FR-904` says a lane over the cap SHALL fail, so making the cap an
alert is a spec change, not a code change. The verdict is
`packages/gatehouse/lib/gatehouse/tests/lanes.ex:1696`; design.md, `## Evidence`,
cites the rest. No requirement says where
`deps_drift` reads Hex from; `coding-loop/FR-448` covers only `mix
deps.get` in a slot.

## What Changes

- **MODIFIED `testing/FR-904`.** A lane over the cap is still killed and
  named. When its test run had already printed a summary with 0 failures
  before the kill (the VM ended at or after the suite), the lane is not
  red: the run records an alert naming the lane, its peak and the cap, and
  the peak goes into the budget. A lane killed before its summary, or one
  with failures, fails as today.
- **A gap, no requirement yet: `deps_drift` from the cache.** The drift
  check should read the locked packages and Hex's registry from the local
  hex cache (`HEX_OFFLINE=1`), as `coding-loop/FR-448` does for `deps.get`,
  and run before compile and tests. Which gate carries the step (the
  product's `gates:` or Gatehouse's) is the person's call at approval; an
  id is allocated then.

## Impact

- gatehouse: `Gatehouse.Tests.Watch` and the lane runner's verdict.
- No change to the cap's value or to `GATEHOUSE_LANE_RSS_CAP`.
- Risk: an alert can hide a real leak in a green lane; the alert names it
  where the next stage reads alerts.

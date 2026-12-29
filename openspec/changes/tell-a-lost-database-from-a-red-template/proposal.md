## Why

On 2026-12-29 the finish gate of loop 974193bf on check host 178 was red with `the test template does not build: ** (MatchError)` and `the tree is red, not the seat: fix the migration`. No migration was wrong. The host was at load 79 on 64 cores and one statement of the build passed the connection's 15 s limit: the `MatchError` held `DBConnection.ConnectionError`. The coder was asked to fix code that had no fault.

`LagrangeTestKit.Database.mix_build/3` in `packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:218` raises that line for every failed build. `clone_with_retry/6` in the same file builds again after a lost connection, but only one of the run's own process: a build in a second `mix` ends in a `RuntimeError`, which it does not take.

## What Changes

- **`testing/FR-12200`: a template build that lost its database connection is the seat's fault.** The same run builds once more. A second loss ends the run with an error the loop reads as an environment fault, with no finding for the coder.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: testing/FR-12200 (added).

## Non-Goals

- A longer connection limit: a product's own release code sets it.
- A build the server refused (`Postgrex.Error`): it stays a red of the tree (`coding-loop/FR-10242`), also when a connection was lost beside it.
- More than one rebuild in a run.

## Metric

- Gate runs a day that name a red template whose error is a lost connection: 1 seen on 2026-12-29; target 0.

## Impact

- `lagrange_test_kit`: `lib/lagrange_test_kit/database.ex`.
- `lagrange_loop`: `verdict.ex`, `gate.ex`, `blocked.ex` in `lib/lagrange/loop/`.

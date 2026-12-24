## 1. A row that does not parse is reported

- [ ] 1.1 Test first: `verification/FR-1594/S1` and `S2` in `packages/gatehouse/test/gatehouse/dead_paths_test.exs`, with a baseline text carrying the `b95fb3eac` row. Then add `Memory.malformed/1` (rows `Bookkeeping.numbered/2` returns whose values are not one integer, with line numbers) and report them as `malformed_row` in `stale_memory/2` of `Gatehouse.DeadPaths`. Verify: `mix test test/gatehouse/dead_paths_test.exs` green on 178. {tier: standard}
  Fault-injection: `packages/gatehouse/lib/gatehouse/memory.ex` -- `malformed/1` returns `[]`; S1 sees no finding.
  Caught-by: `packages/gatehouse/test/gatehouse/dead_paths_test.exs` (`verification/FR-1594/S1`).
  Fault-injection: `packages/gatehouse/lib/gatehouse/memory.ex` -- treat a row with a comment as malformed; S2 sees a finding.
  Caught-by: `packages/gatehouse/test/gatehouse/dead_paths_test.exs` (`verification/FR-1594/S2`).

## 2. A step with no row is named

- [ ] 2.1 Test first: `verification/FR-1595/S1` and `S2` in `packages/gatehouse/test/gatehouse/memory_test.exs`. Then add `Memory.unrowed/2` (measured steps whose name is not in `accepted`) and append its lines to the summary in `Gatehouse.Gates.held/2`. Verify: `mix test test/gatehouse/memory_test.exs` green on 178. {tier: standard}
  Fault-injection: `packages/gatehouse/lib/gatehouse/memory.ex` -- `unrowed/2` returns `[]`; S1 sees no line.
  Caught-by: `packages/gatehouse/test/gatehouse/memory_test.exs` (`verification/FR-1595/S1`).
  Fault-injection: `packages/gatehouse/lib/gatehouse/memory.ex` -- name every step; S2 sees a line for a step with a row.
  Caught-by: `packages/gatehouse/test/gatehouse/memory_test.exs` (`verification/FR-1595/S2`).

## 3. Gates

- [ ] 3.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate report-a-baseline-row-that-does-not-parse --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}

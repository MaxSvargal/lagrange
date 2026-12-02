## 1. Keep going in the loop

- [x] 1.1 Write `coding-loop/FR-1980/S1` and `coding-loop/FR-1981/S1` first in a runner test with a stubbed prepush that reports two red lanes; both red on the base. Then pass `GATEHOUSE_KEEP_GOING=1` in the runner's prepush gate env and list every red lane in the repair text. Verify both. Oracle: dropping the env makes the stub stop after lane A. Verify line: `coding-loop/FR-1980/S1`, `coding-loop/FR-1981/S1` pass in `packages/lagrange_loop/test/lagrange/loop/finish_gate_keep_going_test.exs`. {after: none} {tokens: 60000}

## 2. Gates

- [x] 2.1 Run `mix precommit` and `openspec validate see-every-suite-red-in-a-loop-finish-gate --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {after: 1.1} {tokens: 10000}

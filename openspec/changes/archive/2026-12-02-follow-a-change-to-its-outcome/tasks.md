## 1. Follow

- [x] 1.1 Write `coding-loop/FR-1986/S1` and `S2` first in a task test over a recorded event stream; red on the base, which has no `follow`. Then add the subcommand. Verify both. Oracle: exiting 0 on `waiting` fails S2. Verify line: `coding-loop/FR-1986/S1`, `coding-loop/FR-1986/S2` pass in `packages/lagrange_loop/test/lagrange/loop/follow_test.exs`. {after: none} {tokens: 60000}

## 2. Gates

- [x] 2.1 Run `mix precommit` and `openspec validate follow-a-change-to-its-outcome --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {after: 1.1} {tokens: 10000}

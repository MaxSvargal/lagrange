## 1. Skip

- [x] 1.1 Write `coding-loop/FR-1987/S1` first in the staging test; red on the base. Then return `:off` from `Staging.tick/4` for a release setting on a machine without `lagrange-serve`. Verify S1. Verify line: `coding-loop/FR-1987/S1` pass in `packages/lagrange_loop/test/lagrange/loop/staging_test.exs`. {after: none} {tokens: 30000}

## 2. Gates

- [x] 2.1 Run `mix precommit` and `openspec validate skip-a-staging-release-where-the-host-serves-nothing --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {after: 1.1} {tokens: 10000}

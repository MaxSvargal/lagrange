## 1. No path lock on a union file (`coding-loop/FR-2050`)

- [ ] 1.1 Write `coding-loop/FR-2050/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/claim_derivation_test.exs` over a temporary git repository with `.gitattributes`; S1 and S2 are red on the base, where every named path is locked. Then filter union files in `claim/2` of `packages/lagrange_loop/lib/lagrange/loop/locks.ex` (design D1 to D3). Fault-injection plan: drop the union filter (caught by S1, S2); treat every set `merge` value as union (caught by S2's `merge=text` file); ask directories and missing files too (caught by S3). {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/claim_derivation_test.exs test/lagrange/loop/locks_test.exs test/lagrange/loop/claims_test.exs` green (2026-12-02: one run by the owner's speed rule, with `claim_check_test.exs` and `claim_branch_test.exs`, seed 101, 37 passed).
  Fault-injection: `claim/2` locked every named path (`for path <- named` without `-- union(root, named)`); `claim_derivation_test.exs` seed 101 gave 4/6 passed. Restored.
  Caught-by: `coding-loop/FR-2050/S1` (a file the repository merges by union takes no path lock) and `coding-loop/FR-2050/S2` (two changes naming one union log do not conflict). The other two fault-injection plans were not run.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix compile --warnings-as-errors` in `packages/lagrange_loop`, `mix format --check-formatted`, `mix openspec.check` and `openspec validate claim-no-path-lock-on-a-union-merge-file --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}

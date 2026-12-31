## 1. Package check in the commit gate (`testing/FR-1839`)

- [x] 1.1 {tier: standard} {tokens: 25000} Write `testing/FR-1839/S1` and `S2` first in `packages/gatehouse/test/gatehouse/commit_gate_packages_test.exs` over a temporary git checkout tracking `assets/package.json` with the judging step stubbed; then move `installed/1` and `package_dirs/1` out of `packages/gatehouse/lib/gatehouse/handback.ex` into one shared function, call it from `Gatehouse.CommitGate.run/3` in `packages/gatehouse/lib/gatehouse/commit_gate.ex` in the `nil` verdict branch before judging, and refuse with the missing directories and `npm ci --prefix <dir>`.
  Fault-injection: packages/gatehouse/lib/gatehouse/commit_gate.ex -- the check runs after judging.
  Caught-by: packages/gatehouse/test/gatehouse/commit_gate_packages_test.exs -- `testing/FR-1839/S1` (a row is recorded).
  Fault-injection: packages/gatehouse/lib/gatehouse/commit_gate.ex -- the check result ignored.
  Caught-by: packages/gatehouse/test/gatehouse/commit_gate_packages_test.exs -- `testing/FR-1839/S1` (the commit is accepted).
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/commit_gate_packages_test.exs test/gatehouse/handback_test.exs` green.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} {tier: gate} {tokens: 2000} Run the gates.
  Verify: `mix format --check-formatted`, `openspec validate check-node-modules-before-the-commit-gate --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `mix precommit` green.

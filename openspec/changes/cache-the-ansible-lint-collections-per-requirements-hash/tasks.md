## 1. Cache

- [ ] 1.1 Write `testing/FR-2049/S1` and `S2` in `ops/test/ansible_lint_script_test.exs` with a fake `ansible-galaxy` and `uv` on `PATH`, then move the install into one shell function beside `packages/lagrange_host/priv/bin/pins.sh` that installs into the hash-keyed cache and links it, and call it from `ops/scripts/ansible-lint.sh`. Verify line: both scenarios pass beside the existing script tests in that file. {after: none} {tokens: 50000} {tier: standard}
  Fault-injection: ops/scripts/ansible-lint.sh -- install into the tree's `.collections` again instead of the cache
  Caught-by: ops/test/ansible_lint_script_test.exs -- a second tree downloads nothing
- [ ] 1.2 After the pin bump, Axonn's `ops/scripts/ansible-lint.sh` sources the function and drops its own install lines. Verify line: Axonn's `ops/test/ansible_lint_script_test.exs` runs the S1 shape and passes. {after: 1.1} {tokens: 20000}

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate cache-the-ansible-lint-collections-per-requirements-hash --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {after: 1.1} {tokens: 10000} {tier: standard}

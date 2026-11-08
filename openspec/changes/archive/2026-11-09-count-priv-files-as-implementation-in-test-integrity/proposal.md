## Why

`Gatehouse.SourceRules.TestIntegrity` refuses an existing test edited while no file under `lib/` changes (`verification/FR-1002`). In `lagrange_host` the implementation is Ansible under `priv/ansible` (roles, templates, scripts), so a real role change with its updated tests is refused as a rewrite. This is a false positive: the diff does change the code the tests cover.

## What Changes

- **MODIFIED** `verification/FR-1002`: a changed file under a `priv/` directory counts as an implementation change, like one under `lib/`, unless it sits under a `test*` or `fixtures` entry.
- Every other denial stays: lost assertions, and an existing test edited with no implementation change anywhere.

## Non-Goals

- Loosening any other check or any `tests:` glob.
- Scoping the implementation file to the test's own package.

## Impact

- `gatehouse`: `Gatehouse.SourceRules.TestIntegrity`.
- Capability: `verification`.

## Consumers

- `packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex`, run by the `:test_integrity` step on every agent diff.
  Cost: none per run.
  Escape hatch: none needed; a person's diff only reports.
- `packages/lagrange_host/priv/ansible` roles, templates and scripts, edited with their tests in an agent's lane.
  Cost: none.
  Escape hatch: a person commits the diff, which only reports.

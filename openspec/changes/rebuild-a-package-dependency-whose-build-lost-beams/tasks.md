## 1. Torn builds (target: a dependency build that lost a beam heals on the next compile)

- [ ] 1.1 Write `testing/FR-1731/S1` in `packages/gatehouse/test/gatehouse/tests/dep_builds_test.exs` over a build made in a tmp dir, then add the torn check of design D1 to `Gatehouse.Tests.DepBuilds.mark_stale/2` as a seed of its dependents walk. {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/dep_builds_test.exs` green.
  Fault-injection: left the torn packages out of the seeds of `dependents/2` in `mark_lib/2`.
  Caught-by: packages/gatehouse/test/gatehouse/tests/dep_builds_test.exs -- "a build missing a beam its app file names marks it and its readers"

## 2. Gates

- [ ] 2.1 Run `mix format`, `mix openspec.check`, `openspec validate rebuild-a-package-dependency-whose-build-lost-beams --strict` and `mix compile --warnings-as-errors` at the root and in `packages/lagrange_engine` alone. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}

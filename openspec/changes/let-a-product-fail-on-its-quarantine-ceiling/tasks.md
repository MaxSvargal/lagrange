# Tasks

- [ ] 1.1 `tests: [quarantine_ceiling: :fail]` fails the `quarantine` step on a count over the row (`testing/FR-12289/S1` to `S3`; `packages/gatehouse/lib/gatehouse/tests/quarantine.ex`). Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/quarantine_test.exs` {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/quarantine.ex -- the setting is not read; packages/gatehouse/lib/gatehouse/tests/settings.ex -- the setting enters the key of every test
  Caught-by: packages/gatehouse/test/gatehouse/tests/quarantine_test.exs -- "`:fail` fails the step and names the test"; "another value is refused, and the setting changes no test's key"

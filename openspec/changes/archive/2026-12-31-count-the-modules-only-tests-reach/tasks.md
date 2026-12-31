# Tasks

- [x] 1.1 The check counts the modules only tests reach against a ceiling (`verification/FR-12281`; `Gatehouse.Unwired`). Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/unwired_test.exs` {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/unwired.ex -- a module of test support counts as a caller; `discovery:` is not read
  Caught-by: packages/gatehouse/test/gatehouse/unwired_test.exs -- "a module only a test calls is over the ceiling, and named"; "a module found another way counts until its place is named"

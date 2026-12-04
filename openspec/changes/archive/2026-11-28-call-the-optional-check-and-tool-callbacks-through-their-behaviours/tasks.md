## 1. Check and tool options

- [x] 1.1 Write a test first in `packages/lagrange_engine/test/lagrange/engine/optional_callbacks_test.exs`: a check defining `carried/1`, `recorded/1`, `failures/1` and `escalation/2` answers its own sentinel through `Check.carried/2`, `Check.recorded/2`, `Check.failures/2` and `Check.escalation/3`; a check defining only `judge/2` answers the defaults `Checks` passes today (the verdict's map form, `[]`, `[report]`, `nil`); a tool with and without `estimate/2` answers its estimate or `:unknown` through `Tool.estimate/3`. It is red because those functions do not exist. Then add them, move `Checks`, `Escalation` and the tool executor onto them, move `jsonable/1` to `Check`, and delete `Checks.optional/4`. Verify `cd packages/lagrange_engine && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/engine/optional_callbacks_test.exs` and the `lagrange_engine` suite. {tokens: 30000}
  Fault-injection: misspelt `:carried` inside `Check.carried/2` (`:carriedx`); the full-check case went red, answering the default map instead of its sentinel.
  Caught-by: `packages/lagrange_engine/test/lagrange/engine/optional_callbacks_test.exs` case "a check that defines the callbacks answers its own".

## 2. Gates

- [x] 2.1 Run `mix gatehouse.openspec.task_commit call-the-optional-check-and-tool-callbacks-through-their-behaviours --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}

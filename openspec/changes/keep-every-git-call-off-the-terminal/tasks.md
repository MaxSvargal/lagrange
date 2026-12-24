## 1. No prompt

- [ ] 1.1 Write a test first in `packages/gatehouse/test/gatehouse/git_test.exs`: `Gatehouse.Git.cmd/3` with a `git:` option naming a script that prints `$GIT_TERMINAL_PROMPT` and `$GCM_INTERACTIVE` prints `0` and `never`, and a caller's `env: [{"GIT_TERMINAL_PROMPT", "1"}]` prints `1`. It is red until `cmd/3` sets the two variables. Then set them. Verify the test and `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/git_test.exs`. {tokens: 25000}
  Fault-injection plan: let the default override the caller's `env:`; the caller case fails.
  Caught-by: the caller case in `packages/gatehouse/test/gatehouse/git_test.exs`.
- [ ] 1.2 Write a test first in `packages/lagrange_loop/test/lagrange/loop/git_prompt_test.exs`: `Lagrange.Loop.Git.run(dir, ["-c", "alias.p=!printenv GIT_TERMINAL_PROMPT", "p"])` in a fresh repository answers `{:ok, "0"}`. It is red while the loop calls `System.cmd` itself. Then make `run/3` call `Gatehouse.Git.cmd/3`, keeping its result shape. Verify the test and `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/git_prompt_test.exs test/lagrange/loop/answer_fault_test.exs`. {tokens: 20000}
  Fault-injection plan: keep the loop's own `System.cmd`; the loop case fails.
  Caught-by: the prompt case in the loop's git test.

## 2. Gates

- [ ] 2.1 Run `mix gatehouse.openspec.task_commit keep-every-git-call-off-the-terminal --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000} {tier: standard}

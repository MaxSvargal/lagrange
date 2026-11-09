## 1. The coder's tool list

- [x] 1.1 Write `coding-loop/FR-247/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/coder_tools_test.exs`; S1 is red on `main`. Then add `RolePrompt.tools/1`, pass it in the coder request and read the reviewer's list from it. Verify the file and `role_prompt_test.exs` pass.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the `tools:` line removed from the coder request
  Caught-by: packages/lagrange_loop/test/lagrange/loop/coder_tools_test.exs -- "the coder's CLI arguments carry the allow-list"

## 2. Gates

- [x] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate give-the-coder-only-the-tools-it-calls --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}

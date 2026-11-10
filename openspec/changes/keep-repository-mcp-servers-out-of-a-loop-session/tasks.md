## 1. The argv

- [ ] 1.1 Write `coding-loop/FR-259/S1` first in `packages/lagrange_loop/test/lagrange/loop/cli_tier_test.exs`; red while the argv lacks the flag. Then add `--strict-mcp-config` to `Lagrange.Loop.Agent.CLI.args/2`. Verify S1 and the file's other tests pass. Fault-injection plan: remove the flag from `args/2`; S1 fails. Oracle: adding `--mcp-config` with an empty object passes the presence assertion and fails the absence assertion.

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate keep-repository-mcp-servers-out-of-a-loop-session --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}

## 1. Mark a subagent's commands

- [x] 1.1 Write `verification/FR-1162/S1` to `S3` and `verification/FR-1163/S1` to `S2` first in `packages/gatehouse_openspec/test/claude_plugin_actor_env_test.exs`, red while the script is absent. Then add `priv/claude_plugin/scripts/actor-env.sh` by design D1 and D2 and its `PreToolUse` `Bash` entry in `priv/claude_plugin/hooks/hooks.json`. Oracle: a command run after the rewrite prints `agent` for `GATEHOUSE_ACTOR`; a main-session input yields no output; malformed input exits 0 with no output.

## 2. Gates

- [x] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}

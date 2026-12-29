## 1. Register and re-orient the client (`coding-loop/FR-10305`, `coding-loop/FR-10306`, `coding-loop/FR-198`)

- [x] 1.1 `orchestrator-handoff.sh` writes the client file on a Skill `PostToolUse` loading `lagrange-orchestrator` and on a `SessionStart` of the plugin's agent, and runs without the hand-off settings file. {tokens: 15000} {tier: standard}
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/orchestrator-handoff.sh -- the registration `case` matches nothing.
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_orchestrator_handoff_test.exs -- `coding-loop/FR-10305/S1` and `coding-loop/FR-10306/S1` fail.
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH=../../deps mix test test/claude_plugin_orchestrator_handoff_test.exs test/claude_plugin_orchestrator_stop_test.exs`.
- [x] 1.2 Each compaction of a client adds the re-orientation before the hand-off trigger; the tests of `coding-loop/FR-198/S8`, `S10` and `coding-loop/FR-753/S3` refute only the hand-off and window text. {tokens: 10000} {tier: deep}
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/orchestrator-handoff.sh -- drop the re-orientation line.
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_orchestrator_handoff_test.exs -- `coding-loop/FR-10306/S1` fails.
  Verify: as 1.1.

## 2. The operator install of a product (`coding-loop/FR-10307`)

- [x] 2.1 `SkillsInstall` writes `.claude/settings.local.json#enabledPlugins/gatehouse-openspec@gatehouse` for `claude` in the operator role at project scope; `Store` takes `<file>#<section>/<name>` keys besides `<file>#<server>`. {tokens: 15000} {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/skills_install.ex -- `targets/4` leaves out the plugin targets.
  Caught-by: packages/gatehouse_openspec/test/skills_install_test.exs -- `coding-loop/FR-10307/S1` fails.
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH=../../deps mix test test/skills_install_test.exs`.
- [x] 2.2 With a loop host (`SkillsInstall.loop_host/1` from `Gatehouse.Estate.locate/1`, none for the host copy) the `lagrange-loop` entry of each agent is the ssh command; `references/tools.md` says it. {tokens: 15000} {tier: mechanical}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/skills_install.ex -- `command(nil)` for every run; `loop_host/1` without the host copy guard.
  Caught-by: packages/gatehouse_openspec/test/skills_install_test.exs -- `coding-loop/FR-10307/S2` and `coding-loop/FR-10307/S3` fail.
  Verify: as 2.1.

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} `mix openspec.check`, `openspec validate re-orient-the-orchestrator-after-a-compaction --strict` and the lane's precommit of gatehouse_openspec. Verify each exits 0. {tokens: 5000} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.

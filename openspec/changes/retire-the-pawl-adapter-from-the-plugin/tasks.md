## 1. Test first

- [ ] 1.1 Write `platform/FR-218/S1` and `S2` in `packages/gatehouse_openspec/test/claude_plugin_test.exs`, reusing its listing of the shipped files (design D2). Verify both are red on `main`: S1 on `priv/claude_plugin/pawl/conf.sh` and the two descriptions, S2 on `usage-rules.md:6`. Oracle: a check that reads only `priv/claude_plugin/` passes after the files are deleted and misses the two descriptions, so S1's red run must name `plugin.json` and `marketplace.json`.

## 2. Retire the adapter

- [ ] 2.1 Delete `packages/gatehouse_openspec/priv/claude_plugin/pawl/`; drop "and a pawl loop template" from `packages/gatehouse_openspec/.claude-plugin/plugin.json` and `.claude-plugin/marketplace.json`; replace `usage-rules.md:6`'s copy instruction with "Run the coding loop with `mix lagrange.loop`." Verify S1 and S2 and the rest of `claude_plugin_test.exs`. Fault-injection plan: restore one line naming pawl in `usage-rules/skills/` and confirm S1 fails naming that file.
- [ ] 2.2 Add the removal and its migration to `packages/gatehouse_openspec/CHANGELOG.md` "Unreleased / Breaking" by design D3, and change `docs/commit-conventions.md:110` to say `loop/` branches are created by `mix lagrange.loop` as `loop/<change-id>/lane-<n>`, with the example renamed to match. Verify `mix gatehouse.step dead_paths` and `mix docs.rules` pass. Oracle: `git grep -n pawl -- docs/commit-conventions.md` finds nothing. {no-behavior: doc text; no logic to inject a fault into}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate retire-the-pawl-adapter-from-the-plugin --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}

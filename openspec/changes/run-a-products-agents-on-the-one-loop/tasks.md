## 1. Plugin guards

- [x] 1.1 Write `testing/FR-1205/S1` and `S2` in `packages/gatehouse_openspec/test/claude_plugin/derived_region_guard_test.exs`, piping hook inputs to the scripts. Verify both fail before 1.2. Oracle: S1 passes when an edit wholly outside the region is also refused.
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/claude_plugin/derived_region_guard_test.exs` green (5/5), placing `testing/FR-1205/S1` and `testing/FR-1205/S2`.
  Fault-injection: `packages/gatehouse_openspec/priv/claude_plugin/hooks/hooks.json` -- `derived-region-guard.sh` not registered in `hooks.json`.
  Caught-by: `packages/gatehouse_openspec/test/claude_plugin/derived_region_guard_test.exs` -- `testing/FR-1205/S1` (both refusal tests) and the registration test, red (2/5).
- [x] 1.2 Add `scripts/derived-region-guard.sh`, register it and `contract-guard.sh` in `hooks.json`, and drop the entry from Lagrange's `.claude/settings.json`. Add the registration test of design D4. Verify 1.1 and the plugin suite. Oracle: the registration test fails with `contract-guard.sh` removed from `hooks.json`.
  Verify: the plugin suite `mix test test/claude_plugin` green (97/97); `contract-guard.sh` was already registered and `.claude/settings.json` already held no entry (`testing/FR-1337/S4`).
  Fault-injection: `packages/gatehouse_openspec/priv/claude_plugin/hooks/hooks.json` -- `contract-guard.sh` removed from `hooks.json`.
  Caught-by: `packages/gatehouse_openspec/test/claude_plugin/derived_region_guard_test.exs` -- the registration test and `testing/FR-1205/S2`, red (3/5).

## 2. Loop guard

- [ ] 2.1 Write `coding-loop/FR-291/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/guard_test.exs`. Verify both fail first. Oracle: S1 passes when `mix ecto.drop --help` is refused but `mix ecto.drop` is not. {tier: standard}
- [ ] 2.2 Add `mix lagrange.loop guard` with the framework list from design's diff table, the `loop: [guard: [deny:]]` key in `Lagrange.Loop.Config`, and the hook in `Prompt.settings/0`. Verify 2.1 and the `lagrange_loop` suite; document the key in the README's adoption section. Oracle: the README key test of `coding-loop/FR-212` fails without the mention.

## 3. Products (after the pin)

- [ ] 3.1 Axonn: remove the `pawl hook` entries from `.claude/settings.json`; delete `.loop/`, `docker/compose.loop.yml`, `Dockerfile.loop`, `loop-provision.sh` and `.claude/hooks/guard-bash.sh` with its `test-hooks.sh` cases; set `loop: [gate_commands:, prepare:, landing: :branch]`; run `mix lagrange.loop setup` and one attended local run on a scratch change. Verify `mix precommit`, `test-hooks.sh`, and that the run ends on its branch with the guard refusing a scripted `mix ecto.drop`. Oracle: `git grep -n pawl -- .claude .gatehouse.exs` is empty.
- [ ] 3.2 Reelsberry: take the pin. Verify a session refuses an edit inside a derived region. {no-behavior: adoption check} {tier: standard}

## 4. Gates

- [ ] 4.1 `mix precommit`, the `gatehouse_openspec` and `lagrange_loop` suites and `mix openspec.check` are green. {no-behavior: gate runs} {tier: standard}

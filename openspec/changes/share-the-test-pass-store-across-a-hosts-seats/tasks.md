## 1. The store's place (target: a rerun on another seat of one host selects only unpassed files)

- [ ] 1.1 Write `testing/FR-1505/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tests/store_place_test.exs`, with two clones built with git in a temp dir and `HOME` set per test. S1 and S2 are red on the base, which nests the path under `.git`. Then make `Store.default/2` return `Path.expand/1` of a setting that starts with `/` or `~` (design D1). Fault-injection plan: expand only `~` and keep joining `/` paths; S1 finds the key under the first clone's `.git` and fails. Second: drop the relative branch; S3 finds the key outside `.git` and fails. {tokens: 20000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/store_place_test.exs test/gatehouse/tests/affected_test.exs` green.
- [ ] 1.2 Add `--store` to `mix gatehouse.durations`, printing `Store.default/2` (design D3); covered by S2. Fault-injection plan: print the setting unexpanded; S2 prints `~/passes` and fails. {tokens: 8000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/store_place_test.exs` green.
- [ ] 1.3 Document the absolute and `~` forms of `tests: [store:]` in `docs/agents/testing.md`. Verify: `mix gatehouse.step docs` green. {tokens: 4000} {no-behavior: documentation}

## 2. Gates

- [ ] 2.1 Run `mix precommit` (Bash timeout 600000), `mix openspec.check` and `openspec validate share-the-test-pass-store-across-a-hosts-seats --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}

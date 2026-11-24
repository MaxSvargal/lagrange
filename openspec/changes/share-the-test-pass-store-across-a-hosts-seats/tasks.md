## 1. The store's place (target: a rerun on another seat of one host selects only unpassed files)

- [x] 1.1 Write `testing/FR-1505/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tests/store_place_test.exs`, with two clones built with git in a temp dir and `HOME` set per test. S1 and S2 are red on the base, which nests the path under `.git`. Then make `Store.default/2` return `Path.expand/1` of a setting that starts with `/` or `~` (design D1). Fault-injection plan: expand only `~` and keep joining `/` paths; S1 finds the key under the first clone's `.git` and fails. Second: drop the relative branch; S3 finds the key outside `.git` and fails. {tokens: 20000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/store_place_test.exs test/gatehouse/tests/affected_test.exs` green, 13 passed.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/store.ex -- the `/` clause of `default/2` removed, so an absolute path is joined under the git directory; second, the relative clause made `Path.expand(store, root)`
  Caught-by: packages/gatehouse/test/gatehouse/tests/store_place_test.exs:56 -- "two clones share one store" (first fault); packages/gatehouse/test/gatehouse/tests/store_place_test.exs:92 -- "a relative name stays under the git directory" (second fault)
- [x] 1.2 Add `--store` to `mix gatehouse.durations`, printing `Store.default/2` (design D3); covered by S2. Fault-injection plan: print the setting unexpanded; S2 prints `~/passes` and fails. {tokens: 8000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/store_place_test.exs` green. `--store` with no path prints the store; `--store PATH` keeps naming the store as before.
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.durations.ex -- `--store` prints `Settings.get(root).store` unexpanded
  Caught-by: packages/gatehouse/test/gatehouse/tests/store_place_test.exs:79 -- "a home-relative store expands per user"
- [x] 1.3 Document the absolute and `~` forms of `tests: [store:]` in `docs/agents/testing.md`. Verify: `mix gatehouse.step docs` green. {tokens: 4000} {no-behavior: documentation}
  Verify: written in `docs/agents/testing-runs.md` "What reruns", where `testing.md` sends a reader for the store; no step is named `docs`; `mix gatehouse.step doc_links`, `docs.rules` and `ceilings` passed.

## 2. Gates

- [x] 2.1 Run `mix precommit` (Bash timeout 600000), `mix openspec.check` and `openspec validate share-the-test-pass-store-across-a-hosts-seats --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
  Verify: `precommit` through `lagrange-lane-gate lagrange precommit` on 178 at eb53ce65f, "precommit: green on base main at 8712d72ee", exit 0 (two earlier tries at 27bc1cf97 exited 75, host busy); `mix openspec.check` exit 0; `openspec validate --strict` valid.

## 1. The flag (target: a same-tree rerun selects only unpassed files)

- [x] 1.1 Write `testing/FR-1532/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tests/affected_unpassed_test.exs`, with the git checkout fixture of `affected_since_base_test.exs` and a store in a temp dir. S1 and S2 are red on the base, whose `OptionParser` refuses `--unpassed`. Then add `unpassed: :boolean` to `@switches` and filter the result of `since/2` and `since_base/1` in `choose/3` through `Closure.unpassed_in/3` and `Store.skipped?/2` (design D1, D2), and the explain lines and count (design D3). Fault-injection plan: filter only the `--since` branch and not `--since-base`; S1 selects A and B and fails. Second: drop the skip check; S3's skipped file reappears and fails. {tokens: 25000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/affected_unpassed_test.exs test/gatehouse/tests/affected_since_base_test.exs test/gatehouse/tests/affected_test.exs` green, 20 passed.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/affected.ex -- the `--since-base` branch of `choose/3` returned unfiltered; second, the `Store.skipped?/2` clause of `unpassed/4` dropped
  Caught-by: packages/gatehouse/test/gatehouse/tests/affected_unpassed_test.exs:83 -- "a rerun on the same tree selects only the failed file" (first fault); packages/gatehouse/test/gatehouse/tests/affected_unpassed_test.exs:109 -- "explain names the dropped files and the flag alone changes nothing" (second fault)
- [x] 1.2 Add the `--unpassed` line to the `mix gatehouse.affected` moduledoc and to `docs/agents/testing.md` where the affected modes are listed. Verify: `mix gatehouse.step docs` green. {tokens: 5000} {no-behavior: documentation}
  Verify: no step is named `docs`; `mix gatehouse.step doc_links`, `docs.rules`, `ceilings` and `format` passed.

## 2. Gates

- [x] 2.1 Run `mix precommit` (Bash timeout 600000), `mix openspec.check` and `openspec validate select-diff-tests-that-have-no-recorded-pass --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
  Verify: `precommit` through `lagrange-lane-gate lagrange precommit` on 178 at 7e55a90c3, "precommit: green on base main at 8712d72ee", exit 0; `mix openspec.check` exit 0; `openspec validate --strict` valid.

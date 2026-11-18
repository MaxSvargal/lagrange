## 1. The cut and the item verdict

- [x] 1.1 Write `testing/FR-1380/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/only_tags_test.exs` with fixture projects; S1 and S2 are red on the base, where the `--only storage` lane's items hold all seven files and the untagged item fails "no test was executed". Then add `Gatehouse.Tests.OnlyTags` and its calls in `Lanes.affected_lanes/4` and `run_lanes/3` (design D1 to D3). Verify S1 and S2. Oracle: reading only the test file's own tags drops the template file in S1; turning every exit 1 into 0 passes S2's green half and fails its red half only if the failure exits 1, so S2's red half fails a tagged test (exit 2).
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" MIX_ENV=test mix test test/gatehouse/tests/only_tags_test.exs` (5 tests; 3 red on the base, 5 green).
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/only_tags.ex -- `holds?/4` reads only the test file, not the case templates of its closure
  Caught-by: packages/gatehouse/test/gatehouse/tests/only_tags_test.exs:83 -- "a tag-filtered lane's items hold only files that can hold a tagged test"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/only_tags.ex -- `status/3` keeps exit 1 when the filter selected no test
  Caught-by: packages/gatehouse/test/gatehouse/tests/only_tags_test.exs:169 -- "an item whose filter selects no test passes with zero tests"

## 2. Gates

- [ ] 2.1 Run `mix precommit --base land/1118f` and `openspec validate cut-a-tag-filtered-lane-by-its-tagged-files --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}

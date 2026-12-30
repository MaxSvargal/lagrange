## 1. Shared scans survive other trees (`testing/FR-2050`)

- [ ] 1.1 Write `testing/FR-2050/S1` to `S3` first in `packages/gatehouse/test/gatehouse/source_cache_test.exs`, with {tier: standard}
  the cache directory under the test's tmp dir (the module's tests write into no real git common dir). S1 is red on
  the base, where the save on B replaces A's entries. Then merge on save with a last-read day per entry, prune at
  seven days, move the shared directory beside the pass store with a one-time read of the git common dir location,
  and keep `drop_superseded/1` from removing a file with an entry read within seven days. {tokens: 40000}
  Verify: `mix test packages/gatehouse/test/gatehouse/source_cache_test.exs packages/gatehouse/test/gatehouse/source_cache_object_id_test.exs` passes.
  Fault-injection: packages/gatehouse/lib/gatehouse/source_cache.ex -- `save_shared/3` writes only this run's entries
  Caught-by: packages/gatehouse/test/gatehouse/source_cache_test.exs -- "two trees keep each other's entries" (testing/FR-2050/S1)
  Fault-injection: packages/gatehouse/lib/gatehouse/source_cache.ex -- prune by this run's use instead of the entry's last-read day
  Caught-by: packages/gatehouse/test/gatehouse/source_cache_test.exs -- "an entry unread for a week goes" (testing/FR-2050/S2)
- [x] 1.2 Add `source_cache` to the stores `lagrange-pass-links` links, with a case in {tier: standard}
  `packages/lagrange_host/test/loop_host_pass_links_test.exs`. {tokens: 15000}
  Verify: that test file passes; `shellcheck -S warning` on the script.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-pass-links -- leave `source_cache` out of the store list
  Caught-by: packages/lagrange_host/test/loop_host_pass_links_test.exs -- "links the source cache with the other stores" (testing/FR-2050/S3)

## 2. Portable `text` and `package_surface` (`testing/FR-2051`)

- [ ] 2.1 Write `testing/FR-2051/S1` and `S2` first in `packages/gatehouse/test/gatehouse/text_test.exs` (S1 also {tier: standard}
  asserts `package_surface`'s scan count through `packages/gatehouse/test/gatehouse/package_surface_test.exs`). S1 is
  red on the base, where `text` reads every file. Then a portable per-blob scan of the Cyrillic lines in
  `Gatehouse.Text`, with the allowlist applied after; confirm `PackageSurface.scan/1` reads only its argument and
  fetch its facts with `portable: true`. {tokens: 35000}
  Verify: `mix test packages/gatehouse/test/gatehouse/text_test.exs packages/gatehouse/test/gatehouse/package_surface_test.exs` passes.
  Fault-injection: packages/gatehouse/lib/gatehouse/text.ex -- apply the allowlist inside the per-file scan
  Caught-by: packages/gatehouse/test/gatehouse/text_test.exs -- "an allow entry is judged over all files" (testing/FR-2051/S2)
  Fault-injection: packages/gatehouse/lib/gatehouse/text.ex -- read each file directly instead of through the scan
  Caught-by: packages/gatehouse/test/gatehouse/text_test.exs -- "one changed file is one scan" (testing/FR-2051/S1)

## 3. Reuse counts in the row (`testing/FR-2052`)

- [ ] 3.1 Write `testing/FR-2052/S1` first in `packages/gatehouse/test/gatehouse/report_test.exs`, then count hits and {tier: standard}
  misses per step in `SourceCache.fetch/5` and print them in the row and the `gate_step` event. {tokens: 20000}
  Verify: `mix test packages/gatehouse/test/gatehouse/report_test.exs` passes.
  Fault-injection: packages/gatehouse/lib/gatehouse/source_cache.ex -- count a computed entry as reused
  Caught-by: packages/gatehouse/test/gatehouse/report_test.exs -- "the row counts the reuse" (testing/FR-2052/S1)

## 4. Measure on 217

- [ ] 4.1 {no-behavior: a measurement} After tasks 1 to 3 reach 217, read the step rows and `scans R/N reused` of a {tier: standard}
  day's loop precommits and record, per slow step (`source_rules`, `registries`, `boundary.packages`,
  `package_surface`, `text`, `role_render`), its median seconds, its reuse and the largest remaining cost, with the
  next cut as a draft change or "none". Needs host 217 (read-only ssh). {tokens: 20000}
  Verify: the record is in this file under the task, with the log names it read.

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs} Run `mix precommit`, `mix openspec.check` and `openspec validate {tier: standard} {tier: gate}
  share-step-results-across-a-hosts-gate-trees --strict`. Verify each exits 0. {tokens: 10000}

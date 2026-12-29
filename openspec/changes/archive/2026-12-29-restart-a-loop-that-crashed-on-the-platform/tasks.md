## 1. Classify

- [x] 1.1 Write `coding-loop/FR-324/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/platform_crash_test.exs`; red while `crashed/2` records no class. Then classify in `Watch.guarded/5` and store `class` and the code identity on the `crashed` event and the loop. Verify the test file and `watch_test.exs`. {tokens: 35000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/crashes.ex -- the class is always `change`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/crashes.ex -- the class is `platform` for every exception.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/crashes.ex -- `KeyError` is left off the platform list.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/platform_crash_test.exs -- `platform_crash_test.exs`

## 2. Restart

- [x] 2.1 Write `coding-loop/FR-325/S1` and `S2` first in the same file; red while `ran/3` counts every `failed` loop as finished. Then skip a platform crash that may restart, with the identity and backoff rule and the limit of 3, and resume from its branch. Verify the test file, `watch_unit_test.exs` and the `coding-loop/FR-015` tests. {tokens: 50000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/crashes.ex -- the identity comparison is removed.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/crashes.ex -- the backoff doubles never.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/platform_crash_test.exs -- `platform_crash_test.exs`

## 3. Ask and show

- [x] 3.1 Write `coding-loop/FR-326/S1` first in the same file; red while the third crash is silent. Then open the one item in `exhausted/4` and print the class in `Status`. Verify the test file and `status_test.exs`. {tokens: 35000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the item is opened on every tick.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/status.ex -- `status` omits the class.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/platform_crash_test.exs -- `platform_crash_test.exs`

## 4. Resume or report an in-progress orphan

- [x] 4.1 Write `coding-loop/FR-346/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/orphaned_in_progress_test.exs`; red while the tick filters on `approved` (`watch.ex:159`) and dependants only read "dependency open". Then, in `Watch`, treat an `in-progress`, unarchived change with no live run as startable when all its finished code loops (refused ones aside) ended `orphaned` or in a `platform` crash, fewer than 3, start it from the newest surviving branch, and otherwise keep one orchestrator inbox item naming the change, its waiting dependants and the `run CHANGE --from RUN` command, closed once it runs or is archived; name the orphan in each dependant's wait line and in `status`. Verify the test file and the `coding-loop/FR-015` tests. {tokens: 50000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the status filter stays `approved` only.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the limit is compared with `>`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/orphaned_in_progress_test.exs -- `orphaned_in_progress_test.exs`

## 5. Gates

- [x] 5.1 Run `mix precommit` and `openspec validate restart-a-loop-that-crashed-on-the-platform --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
  Gate record (2026-12-12, lane lgretry-1212): `lagrange-lane-run lagrange precommit --wait 7000` exit 0, "precommit: green on base main at 9fad4ac14, tree f37943dddb87" on head 9e6b2b7c78; `openspec validate restart-a-loop-that-crashed-on-the-platform --strict` valid.

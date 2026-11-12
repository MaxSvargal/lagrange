## 1. Classify

- [ ] 1.1 Write `coding-loop/FR-324/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/platform_crash_test.exs`; red while `crashed/2` records no class. Then classify in `Watch.guarded/5` and store `class` and the code identity on the `crashed` event and the loop. Verify the test file and `watch_test.exs`. {tokens: 35000}
  Fault-injection: the class is always `change`, and then it is `platform` for every exception.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/platform_crash_test.exs`.

## 2. Restart

- [ ] 2.1 Write `coding-loop/FR-325/S1` and `S2` first in the same file; red while `ran/3` counts every `failed` loop as finished. Then skip a platform crash that may restart, with the identity and backoff rule and the limit of 3, and resume from its branch. Verify the test file, `watch_unit_test.exs` and the `coding-loop/FR-015` tests. {tokens: 50000}
  Fault-injection: the identity comparison is removed, and then the backoff doubles never.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/platform_crash_test.exs`.

## 3. Ask and show

- [ ] 3.1 Write `coding-loop/FR-326/S1` first in the same file; red while the third crash is silent. Then open the one item in `exhausted/4` and print the class in `Status`. Verify the test file and `status_test.exs`. {tokens: 35000}
  Fault-injection: the item is opened on every tick, and then `status` omits the class.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/platform_crash_test.exs`.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate restart-a-loop-that-crashed-on-the-platform --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}

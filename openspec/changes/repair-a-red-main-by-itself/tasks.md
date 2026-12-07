## 1. The repair item (`coding-loop/FR-2230`, `coding-loop/FR-2231`)

- [ ] 1.1 Write `coding-loop/FR-2230/S1` to `S4` and `coding-loop/FR-2231/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/main_repair_test.exs` on a fixture repository with a bare mirror and an injected start, red on the base, where no repair item exists. Then add `Lagrange.Loop.MainRepair` (design D1 to D4) and call it from the watch tick through the watch's start seam (D7). Fault-injection plan: dropping the close of the superseded item fails S3 (`main_repair_test.exs:87`); dropping the stop after two unlanded sessions fails `FR-2231/S2` (`main_repair_test.exs:114`). {tokens: 60000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/main_repair_test.exs` (8 tests green), and `test/lagrange/loop/loop_health_test.exs`, the `watch_*_test.exs` files and the health pass tests unchanged (205 tests green).

- [ ] 1.2 Write `coding-loop/FR-2231/S4` first in `packages/lagrange_loop/test/lagrange/loop/runner_from_test.exs`, red on the base, where the preflight validates the change in the tree of `start_at`. Then validate in the first change's `from:` branch (design D6). Fault-injection plan: the preflight's base back to `start_at` fails S4 (`runner_from_test.exs:65`). {tokens: 20000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/runner_from_test.exs test/lagrange/loop/preflight_test.exs` green.

## 2. The alert (`coding-loop/FR-2232`)

- [ ] 2.1 After 1.1, write `coding-loop/FR-2232/S1` first in `packages/lagrange_loop/test/lagrange/loop/main_repair_test.exs`, red on the base. Then add `Lagrange.Loop.HealthPass.MainRepair` to the health pass's findings (design D5). Fault-injection plan: dropping the `red_minutes` bound opens the alert at 09:59 and fails S1 (`main_repair_test.exs:164`). {tokens: 20000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/main_repair_test.exs test/lagrange/loop/health_pass_test.exs` green.

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate repair-a-red-main-by-itself --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 10000}

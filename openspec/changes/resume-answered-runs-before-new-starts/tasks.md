## 1. Count every delivery on the host

- [ ] 1.1 Write `coding-loop/FR-2149/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/delivery_host_count_test.exs` with two roots in one loop database and the service manager stub of `delivery_share_test.exs`, red on the base, which starts the change of S1. Then keep the `lagrange-answer-*` units in `Watch.in_flight/2` and subtract the root's own live deliveries (design D1). Fault-injection plan: keep the units without the subtraction; S2 counts 2 and starts nothing. Second: count only units with a `delivery_started` event of the root; S1 starts a loop. Oracle: dropping the units again fails S1. {tokens: 25000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/delivery_host_count_test.exs` green.

## 2. Answers before starts

- [ ] 2.1 Write `coding-loop/FR-2150/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/answers_first_test.exs` with two roots, decided `ask:` items and the same stub, red on the base, which starts the change in S1 and S2. Then add `Delivery.due_elsewhere/2`, cut the room `decide/2` hands to starts by the due count (design D2) and add the `answers_first` reason and its wait line (design D3). Fault-injection plan: start the due answers past the share instead of holding room; `delivery_share_test.exs` fails on `coding-loop/FR-733/S1`. Second: count an answer whose loop has a delivery live; S3 starts nothing. Oracle: reading only the own root fails S2. {tokens: 35000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/answers_first_test.exs test/lagrange/loop/delivery_share_test.exs` green.

## 3. Gates

- [ ] 3.1 Run `mix openspec.check` and `openspec validate resume-answered-runs-before-new-starts --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 6000} {tier: standard}

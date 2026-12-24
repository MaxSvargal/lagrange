## 1. The host declares its products

- [x] 1.1 Write `deployment/FR-413/S1` to `S3` first in `packages/lagrange_host/test/loop_host_prepush_test.exs`, red while no variable reaches the run. Then add `lagrange_loop_canary_products` to the defaults, `PREPUSH_CANARY_PRODUCTS` to `prepush.env.j2`, `LAGRANGE_CANARY_PRODUCTS` to `lagrange-prepush`'s unit, the `LoopRows` refusal and a CHANGELOG line. Verify S1 to S3; oracle: the stub `mix` logs the variable only when the list is declared. {tokens: 40000}
  Verify line: not run in this lane (operator no-check mode); the orchestrator runs `deployment/FR-413/S1` to `S3` in `packages/lagrange_host/test/loop_host_prepush_test.exs`.

## 2. The canary names what it does not build

- [x] 2.1 Write `testing/FR-1300/S1` to `S5` first in `ops/test/canary_test.exs`. Then read `LAGRANGE_CANARY_PRODUCTS` in `Ops.Canary`, filter git products once in `products/3`, add the `:elsewhere` result and its line, `elsewhere:` text, and the `unchecked, not on this host` line of `removed/2`; add `elsewhere:` to `axonn` in `ops/canary.exs` naming the operator's prepush canary and `mix lagrange.upgrade`. Verify S1 to S5; oracle: no `git` call for an undeclared product. {tokens: 60000}
  Verify line: not run in this lane (operator no-check mode); the orchestrator runs `testing/FR-1300/S1` to `S5` in `ops/test/canary_test.exs`. The push gate builds only blocking products since `deployment/FR-418`, so S2 is graded through `report_products/2`; S5 grades the refusal, not the env-read stamp and removed-package filter.
- [x] 2.2 Write `testing/FR-1301/S1` to `S3` first. Then make a failed fetch of a declared product `warned` with its source, git's tail and `declared on this host`, and warn on a name `ops/canary.exs` lacks. Verify S1 to S3; oracle: the same fixture is `skipped` without the variable. {tokens: 40000}
  Verify line: not run in this lane (operator no-check mode); the orchestrator runs `testing/FR-1301/S1` to `S3` in `ops/test/canary_test.exs`. The ledger row of S1 is not asserted.

## 3. dev1

- [ ] 3.1 {person: person/001-declare-the-canary-products-of-dev1.md} In `dev-server-host`'s `loop.yml` add `lagrange_loop_canary_products` for dev1, converge, and read one prepush: Axonn prints `not on this host`, no `Host key verification failed` appears, and each declared product prints its own line. Verify: the prepush log. {no-behavior: a recorded run on the real host; the logic is graded by 1.1 to 2.2} {tier: standard}

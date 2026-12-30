## 1. Keep skill copies with the pin and out of the way of a run

- [x] 1.1 Write `coding-loop/FR-12440/S1` first in `packages/lagrange_loop/test/role_skill_test.exs`, then let the `protocol` check warn of an old copy in `packages/lagrange_loop/lib/lagrange/loop/preflight.ex`. {tokens: 10000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/role_skill_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/preflight.ex:296 -- an old copy is a reason again
  Caught-by: packages/lagrange_loop/test/role_skill_test.exs:146 -- the check answers an error
- [x] 1.2 Write `platform/FR-381/S1` and `platform/FR-381/S2` first in `packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_test.exs`, then refresh the recorded copies in `packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex`. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_gen && mix test test/mix/tasks/lagrange_upgrade_test.exs` is green.
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex:557 -- the copies step is left out of the run and of the plan
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_test.exs:336 -- the step is missing

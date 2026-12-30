## 1. Land lanes by the command the repository has

- [x] 1.1 Write `coding-loop/FR-12438/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs`, then land all lanes of a pass as one batch in `packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex`. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_handback_land_test.exs test/lagrange/loop/steward_backlog_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex -- a pass lands one lane instead of four
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs -- "one landing takes the finished and the working lanes, and one of them may stay out"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex -- a busy host is not told from a refusal
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs -- "a busy host or another landing refuses no lane, and the next pass lands both"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex -- the product's command runs in the steward's checkout
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs -- "a product lands in a worktree of its own by the platform's command"
- [x] 1.2 Write `coding-loop/FR-12438/S4` first in `packages/lagrange_host/test/loop_host_mix_test.exs`, then let `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix` run the landing commands on the host. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_mix_test.exs` is green on Linux.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- the landing commands are left out of the list
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- "a landing runs here on a seat build and never on the seat"
- [x] 1.3 Write both tests first, then land under a git name the account of the steward lacks (`coding-loop/FR-12438/S3`, `packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex`) and report a merge git could not make as red with git's own word (`landing/FR-009/S1`, `packages/gatehouse/lib/gatehouse/hotfix_land.ex`). {tokens: 10000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_handback_land_test.exs` and `cd packages/gatehouse && mix test test/gatehouse/hotfix_land_batch_test.exs` are green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex -- the landing is run without the steward's git name
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs -- "an account without a git name lands under the steward's, and a name of its own stays"
  Fault-injection: packages/gatehouse/lib/gatehouse/hotfix_land.ex -- a merge that failed in no file is named a conflict
  Caught-by: packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs -- "a merge git could not make is red with git's word, never a conflict in no file"

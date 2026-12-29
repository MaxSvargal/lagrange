## 1. A check host converges its gate scripts (`deployment/FR-12260`, `deployment/FR-12261`, `deployment/FR-12270`)

- [x] 1.1 Make the tags a setting of the host, passed through the unit (`deployment/FR-12260/S7`, `deployment/FR-12261/S3`). {tokens: 10000} {tier: standard}
  Verify: `packages/lagrange_host/test/loop_host_self_converge_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-self-converge -- play `base,loop_host` whatever the unit says
  Caught-by: packages/lagrange_host/test/loop_host_self_converge_test.exs -- "a host that names other tags plays those alone"
- [x] 1.2 Hold that the role replaces a gate script by a rename (`deployment/FR-12270/S1`, `S2`). {tokens: 10000} {tier: standard}
  Verify: as 1.1; S1 is a local play and runs where the host is not converged.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/checkouts.yml -- `unsafe_writes: true` on the gate entry
  Caught-by: packages/lagrange_host/test/loop_host_self_converge_test.exs -- "every gate script is replaced by a rename"

## 2. One list of paths (`deployment/FR-12260`, `coding-loop/FR-12420`)

- [x] 2.1 Read `converge.paths` of the landed commit in the helper (`deployment/FR-12260/S8`). {tokens: 8000} {tier: standard}
  Verify: as 1.1.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-self-converge -- read the list of the converged commit
  Caught-by: packages/lagrange_host/test/loop_host_self_converge_test.exs -- "the landed converge.paths says what a converge writes"
- [x] 2.2 Read the same file in the stamp check (`coding-loop/FR-12420/S1`). {tokens: 6000} {tier: standard}
  Verify: `packages/lagrange_loop/test/lagrange/loop/health_pass_delivery_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/delivery.ex -- a literal first path in place of the file's
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_delivery_test.exs -- "the roles are those converge.paths of the checkout names"

## 3. The host

- [ ] 3.1 {needs: person} {no-behavior: a converge} Add `lagrange_loop_self_converge: lagrange` and `lagrange_loop_self_converge_tags: lane_gate` to host 130 and converge it once with the tag `loop_host`. Verify the next landing that changes a role ends in a green `converge` row there. {after: 1.1} {tokens: 3000} {tier: standard}

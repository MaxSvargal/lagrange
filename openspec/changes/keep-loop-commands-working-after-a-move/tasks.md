## 1. A checkout past its build

- [ ] 1.1 Run a loop command past Mix's dependency check when the checkout's build is of another commit or lock (`coding-loop/FR-12294`). Verify: `mix test test/loop_host_mix_test.exs` in `packages/lagrange_host`. {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:259 -- never take a checkout as past its build.
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs:552 -- "a loop command in a checkout past its build runs on that build, any other keeps the check of Mix" (`coding-loop/FR-12294/S1`).
- [ ] 1.2 Move the checkout for landed loop code only when the base does not wait for its build (`coding-loop/FR-12294`). Verify: `mix test test/lagrange/loop/deps_stamp_test.exs` in `packages/lagrange_loop`. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex:223 -- run the `code_follow` step also while the base waits for its build.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/deps_stamp_test.exs:224 -- "landed loop code with another lock moves no checkout before its build" (`coding-loop/FR-12294/S2`).
- [ ] 1.3 Name the reason of a run's last failed delivery when its answer is queued (`coding-loop/FR-12294`). Verify: `mix test test/lagrange/loop/hand_run_slot_test.exs` in `packages/lagrange_loop`. {tier: mechanical}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/delivery.ex:262 -- name only a wait for a slot as the failure.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/hand_run_slot_test.exs:155 -- "a queued answer names why the last delivery of its run failed" (`coding-loop/FR-12294/S3`).

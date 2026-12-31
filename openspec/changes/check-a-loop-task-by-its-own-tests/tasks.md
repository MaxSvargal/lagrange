# Tasks

- [x] 1.1 A host profile's `task_gate: :end` stands where the repository keeps the default (`coding-loop/FR-12494`; `Lagrange.Loop.HostProfile`, `Lagrange.Loop.Config`, the `loop_host` role). Verify: `mix test packages/lagrange_loop/test/lagrange/loop/task_own_tests_test.exs packages/lagrange_host/test/loop_host_profile_render_test.exs` {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/config.ex:866 -- the profile's mode is never taken
  Caught-by: packages/lagrange_loop/test/lagrange/loop/task_own_tests_test.exs:40 -- the config keeps the async gate
- [x] 1.2 A task without a Verify command is checked by its named and changed test files (`coding-loop/FR-12495`; `Lagrange.Loop.TaskVerify`). Verify: `mix test packages/lagrange_loop/test/lagrange/loop/task_own_tests_test.exs` {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/task_verify.ex:82 -- the files a task names are not read
  Caught-by: packages/lagrange_loop/test/lagrange/loop/task_own_tests_test.exs:63 -- no focused run is made

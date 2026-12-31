# Tasks

- [ ] 1.1 A host profile's `task_gate: :end` stands where the repository keeps the default (`coding-loop/FR-12494`; `Lagrange.Loop.HostProfile`, `Lagrange.Loop.Config`, the `loop_host` role). Verify: `mix test packages/lagrange_loop/test/lagrange/loop/task_own_tests_test.exs packages/lagrange_host/test/loop_host_profile_render_test.exs` {tier: standard}
- [ ] 1.2 A task without a Verify command is checked by its named and changed test files (`coding-loop/FR-12495`; `Lagrange.Loop.TaskVerify`). Verify: `mix test packages/lagrange_loop/test/lagrange/loop/task_own_tests_test.exs` {tier: standard}

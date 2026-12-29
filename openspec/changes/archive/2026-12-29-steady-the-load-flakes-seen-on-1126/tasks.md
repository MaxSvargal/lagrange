## 1. The load flakes of 1126h

- [x] 1.1 Fix the five causes of the proposal. Verify each file passes alone: `gates_budget_test.exs` (3), `preflight_test.exs` (12), `cold_start_hold_test.exs` (3), `diff_scope_test.exs` with `read_only_beside_test.exs` and `prompt_names_step_test.exs` (14). {no-behavior: repairs of tests only}
  Verified: all pass from their packages on the orchestrator's Mac, 2026-11-26.
- [x] 1.2 {no-behavior: measurement} After landing, read the next two full Lagrange prepush logs on 217 for alone reruns of these files. Verify none of the five reruns alone; record a `prompt_names_step_test.exs` failure text if one appears. {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 1. A loop on main starts from main (`coding-loop/FR-261`)

- [ ] 1.1 `Lagrange.Loop.Git.start_point/2` returns the base, or its upstream when the two diverged; the runner, the plan run and the stand's topology invariant follow. {tokens: 20000}
  Verify: `mix test` of `green_start_test.exs`, `green_start_dependency_test.exs`, `topology_test.exs`, `pinned_inputs_test.exs` green.
  Fault-injection: `start_point/2` in `git.ex` answered `origin/green` whenever that ref exists.
  Caught-by: `green_start_test.exs`, "a loop on main starts from main past a stale green and proves nothing" and "a loop brings main before a turn while green stays behind" (0 of 6 passed with `prompt_bound_test.exs`).
  Red on main at 8790a10414 too: three tests of `topology_test.exs`.

## 2. Every part of a prompt is bounded (`coding-loop/FR-279`, `coding-loop/FR-033`)

- [ ] 2.1 Bound each list, log, diff, note, output and text where it is built, naming where the rest is read. {tokens: 40000}
  Verify: `mix test` of `prompt_bound_test.exs`, `prompt_budget_test.exs`, `handoff_test.exs`, `turn_requests_test.exs`, `review_fault_test.exs` green.
  Fault-injection: `git log` in `handoff.ex` without its `-n`; in a second run `Prompt.note/1` that never cuts and a review diff limit of 24000000 bytes in `finish.ex`.
  Caught-by: `prompt_bound_test.exs`, "the handoff lists the branch's newest 20 commits and names the command for the rest" (4002 lines, not 21) and "every prompt kind stays in its bound on a grown repository" (up to 949399 bytes, bound 40000).
  Red on main at 8790a10414 too: the recorded requests of `turn_requests_test.exs` except `review`, one test each of `handoff_test.exs` and `prompt_budget_test.exs`. The compared requests equal main's.

## 3. The repair task names the repository's files (`coding-loop/FR-10471`)

- [ ] 3.1 Strip colour codes, turn the proving checkout's paths into repository paths and name each failing file once. {tokens: 15000}
  Verify: `mix test` of `prompt_bound_test.exs`, `main_repair_test.exs` green.
  Fault-injection: `main_repair.ex` kept the colour codes and the proving checkout's paths.
  Caught-by: `prompt_bound_test.exs`, "a repair's check command names each failing file once, as a file of the tree" (`31m/home/gate/prepush/...`).

## 1. The lane gate

- [ ] 1.1 Write `deployment/FR-1623/S1` to `S3` first in `packages/lagrange_host/test/loop_host_lane_gate_files_test.exs` (stub `mix`, `git` and seat of the lane gate tests); all red on the base, which refuses `files:`. Then add the files gate to `lagrange-lane-gate` (design D1 to D3). Verify the file passes and `mix gatehouse.step shellcheck` is clean. Oracle: a gate that runs every file in the tree's root fails S1. {tokens: 30000} {tier: standard}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the `:LINE` dropped: S1; the filter printing every line: S2; the path check left out: S3

## 2. The coder's command

- [x] 2.1 Write `coding-loop/FR-1660/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/focused_tests_test.exs` with stub route, send and local functions; all red on the base, which has no `Lagrange.Loop.FocusedTests`. Then add it and `mix lagrange.focus` (design D4). Verify the file passes. Oracle: a run that stays here on a remote decision fails S1. {tokens: 25000} {tier: standard}
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/focused_tests.ex -- a refused seat not run here: S3; a raising route not local: S2; the deps env set for a package with its own deps: S4
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/focused_tests.ex -- a seat that refuses the run returns its status instead of running here
  Caught-by: packages/lagrange_loop/test/lagrange/loop/focused_tests_test.exs -- "a seat that refuses, cannot be sent to or loses the run leaves it to run here"
- [x] 2.2 Write `coding-loop/FR-1661/S1` first in `packages/lagrange_loop/test/lagrange/loop/coder_prompt_test.exs`; red on the base prompt. Then name `mix lagrange.focus` in `<long_jobs>` of `packages/lagrange_loop/lib/lagrange/loop/prompt.ex` and its fixture. Verify the file passes. {after: 2.1} {tokens: 6000} {tier: standard}
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/prompt.ex -- the bare `mix test` Good line kept: S1
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prompt.ex -- the `long_jobs` Good line is a bare `mix test`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/coder_prompt_test.exs -- "long_jobs names the one focused test command"

## 3. Gates and the hosts

- [ ] 3.1 Run `MIX_ENV=test mix compile --warnings-as-errors`, `mix openspec.check` and the lane gate's precommit on the check host. Verify each exits 0. {after: 2.2} {no-behavior: gate runs; no logic} {tokens: 8000} {tier: standard}
- [ ] 3.2 After the operator converges `loop_host` on both hosts, count the `mix test` runs coders start on 130 in the next 40 transcripts and record them in `docs/agents/measurements.md` as MEASURED. {after: 3.1} {no-behavior: a measurement} {tokens: 5000} {tier: standard}

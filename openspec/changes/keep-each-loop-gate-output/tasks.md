## 1. The log file and the check

- [x] 1.1 Write `coding-loop/FR-263/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/gate_test.exs` with a script as `:command`; red with no `log` in the check. Then add `HostProfile.gates_dir/1` and make `Gate.check/4` take `run:` and `log_dir:`, write the whole output after the command ends, never overwrite a repeat name, and carry `log:`. Verify S1 and S2 and the existing gate tests. Fault-injection plan: write only the parsed findings to the file; S1's `boom` assertion fails. Oracle: writing into the worktree passes the content assertion and fails S1's survives-removal assertion. Verified: `gate_log_test.exs` S1 and S2 pass with the gate, check and environment tests.
  Fault-injection: write an empty file instead of the output; Caught-by: `coding-loop/FR-263/S1`.

## 2. Messages and the tail

- [x] 2.1 Write `coding-loop/FR-264/S1` and `S2` first in the gate and runner tests; red with the bare "named no finding" message and no log in a park. Then put the last 20 lines in the no-finding message, and name the log in the park, fix and preflight-refusal text the runner, `PlanRun` and `Preflight` build (a line or two each, no restructuring). Verify S1, S2 and the existing runner, plan run and preflight tests. Fault-injection plan: take the first 20 lines; S1 fails on the last-line assertion. Oracle: appending the whole output passes the tail assertion and fails S1's not-the-first-10 assertion. Verified: `gate_log_test.exs` FR-264 S1 and S2 pass with the whole loop suite (273).
  Fault-injection: take the first 20 lines of the output; Caught-by: `coding-loop/FR-264/S1`.

## 3. The event

- [x] 3.1 Write `coding-loop/FR-265/S1` first in the runner test over `Log.text/2`; red with no `gate_run` line. Then record `gate_run` (gate, exit, duration_ms, log) around each gate call of the runner, the plan run and the preflight, passing `run:` and the profile's `gates_dir` to the check. Verify S1 and the existing log tests. Fault-injection plan: record the event only for a failed gate; S1's `exit=0` line is missing. Oracle: recording once per loop passes a one-run test and fails S1's two lines. Verified: `gate_log_test.exs` FR-265 S1 passes with the whole loop suite (274).
  Fault-injection: record the event only for a failed gate; Caught-by: `coding-loop/FR-265/S1`.
  The plan run's land grade records `gate_run` too; the preflight runs no gate on this tree, so it records none.

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-each-loop-gate-output --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}

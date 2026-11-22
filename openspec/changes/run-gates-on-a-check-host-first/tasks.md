## 1. Submit

- [x] 1.1 Write `testing/FR-1455/S1` to `S3` first in `packages/gatehouse/test/gatehouse/heavy_run/remote_submit_test.exs`, with a stub `ssh` on the scoped `PATH` that counts its calls and answers from a script per call; red on the base, where `Remote.submit/4` does not exist. Then add `busy: true` to `Remote.start/4`, which returns `{:busy, reason}` for an exit 75 before the seat line, `Remote.submit/4`, `Remote.ci_seats/1` and the `ci:` key in `Gatehouse.Config`. Oracle: treating busy as refused passes over the only seat in S1 and gives unavailable. {tokens: 60000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/heavy_run/remote_submit_test.exs test/mix/tasks/gatehouse_remote_test.exs` green.
  Fault-injection: `submit/4` calling `start/4` with `busy: false`, so a busy seat reads as refused, ends S1 with unavailable after one ask.
  Caught-by: `testing/FR-1455/S1`.

## 2. Commit gate

- [x] 2.1 After 1.1, write `testing/FR-1456/S1` to `S3` first in `packages/gatehouse/test/gatehouse/commit_gate_ci_test.exs`, with a temp repository, a bare mirror as the seat's remote, a stub `ssh` and a precommit step that writes a marker file; red on the base, where the gate never submits. Then add the check-host branch to `Gatehouse.CommitGate.run/3`. Oracle: recording the host's red as green passes the commit in S2. {tokens: 60000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/commit_gate_ci_test.exs test/gatehouse/githooks_commit_gate_test.exs` green.
  Fault-injection: the host branch matching every started run as green (`{:ran, _green, seat}`) passes the commit in S2.
  Caught-by: `testing/FR-1456/S2`.

## 3. Command

- [x] 3.1 After 1.1, write `testing/FR-1457/S1` first in `packages/gatehouse/test/mix/tasks/gatehouse_remote_test.exs`; red on the base, where `--wait` is not an option. Then add `--wait` to `mix gatehouse.remote`. Oracle: exiting 1 when no seat took the run fails S1's sibling that expects 75. {tokens: 30000}
  Verify: `cd packages/gatehouse && mix test test/mix/tasks/gatehouse_remote_test.exs` green.
  Fault-injection: `--wait` exiting 1 instead of 75 when no seat started the run fails the busy-past-the-bound test.
  Caught-by: `testing/FR-1457/S1`.
- [x] 3.2 After 3.1, write `testing/FR-1457/S2` and `S3` first in `packages/gatehouse/test/gatehouse/lagrange_ci_test.exs`; red on the base, where neither the script nor `mix gatehouse.ci.install` exists. Then add `packages/gatehouse/priv/bin/lagrange-ci` and the install task. Oracle: a gate check that accepts any word lets `deploy` reach the stub `ssh` in S2. {tokens: 40000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/lagrange_ci_test.exs` green.
  Fault-injection: the script's gate check accepting any word (`*) ;;`) lets `deploy` reach the stub `mix`, and S2 records a call.
  Caught-by: `testing/FR-1457/S2`.

## 4. Lagrange

- [x] 4.1 After 2.1, add `ci: [first: true, seats: [check: [host: "loop@217.194.148.240"]]]` to `./.gatehouse.exs`. {tokens: 5000}
  Verify: `mix run -e 'IO.inspect(Gatehouse.HeavyRun.Remote.ci_seats(File.cwd!()))'` prints the `check` seat; `GATEHOUSE_LOCAL_ONLY=1` prints `[]`.

## 5. Close

- [x] 5.1 Run `openspec validate run-gates-on-a-check-host-first --strict` and `mix gatehouse.openspec.check`. {tokens: 5000}
  Verify: both green.

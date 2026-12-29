## 1. Doctor

- [x] 1.1 Write `coding-loop/FR-148/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/doctor_test.exs` with the scripted agent answering `auth_status/1`; red with no `doctor` subcommand. Then split `Lagrange.Loop.Preflight` by design D1, add the optional `auth_status/1` callback and its `Agent.Cli` implementation by D2, and add `doctor` to `Mix.Tasks.Lagrange.Loop`. Verify S1, S2 and `preflight_test.exs`. Fault-injection plan: make `doctor` print the sign-in line and exit 0 on `{:error, _}`; S1's exit assertion fails. Oracle: treating `:unknown` as signed out passes S1 and fails S2.
  Fault-injection: packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:3129 -- `doctor` exited 1 on `:unknown` as on `{:error, _}` (2026-12-29)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/doctor_test.exs:65 -- "unknown sign-in does not block" (coding-loop/FR-148/S2), exit 1 for 0
- [x] 1.2 Write `coding-loop/FR-148/S3` first in the same file; red while `run` reaches the worktree. Then refuse by design D3, reading machine tasks with the classifier of task 2.1. Verify S3 and the existing `run` tests in `packages/lagrange_loop/test`. Fault-injection plan: refuse on sign-in for every change; a fixture change with no machine task then fails to start in S3's companion assertion. Oracle: a refusal after the worktree is built passes the message assertion, so S3 asserts no worktree directory exists.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/preflight.ex:161 -- `needs_cli/2` refused every change, one with no machine task too (2026-12-29)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/doctor_test.exs:75 -- "run refuses a change that needs the CLI" (coding-loop/FR-148/S3), the plain change was refused
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/preflight.ex:67 -- the preflight gave `needs_cli/2` a signed-in state, so it refused nothing (2026-12-29)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/doctor_test.exs:75 -- "run refuses a change that needs the CLI" (coding-loop/FR-148/S3), no reason named the signed-in CLI
- [x] 1.3 {person: person/001-on-a-machine-with-the-cli.md} On a machine with the CLI signed out and then signed in, run `mix lagrange.loop doctor` and record both outputs and their wall time as `MEASURED` in the design. Verify the signed-out run exits non-zero and the signed-in run exits 0. {no-behavior: a recorded run on a real machine; the logic is graded by 1.1} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 2. Queue

- [x] 2.1 Write `verification/FR-1110/S1` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_test.exs`; red while all three tasks are `external-action`. Then add the `machine` type and its classifier to `Gatehouse.OpenSpec.PersonQueue` by design D4. Verify S1 and the existing queue tests. Fault-injection plan: match only ``; the `mix test.live` task stays `external-action` and S1 fails. Oracle: a classifier that marks every attended task as `machine` passes the first two assertions and fails the third.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/person_queue.ex:30 -- the machine texts without `mix test.live` (2026-12-29)
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_test.exs:213 -- "tasks that need the signed-in CLI are machine items listed together" (verification/FR-1110/S1), 12 of 13 passed, 13 without the fault

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate batch-the-tasks-that-need-a-signed-in-cli --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.

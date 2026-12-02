## 1. Doctor

- [x] 1.1 Write `coding-loop/FR-148/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/doctor_test.exs` with the scripted agent answering `auth_status/1`; red with no `doctor` subcommand. Then split `Lagrange.Loop.Preflight` by design D1, add the optional `auth_status/1` callback and its `Agent.Cli` implementation by D2, and add `doctor` to `Mix.Tasks.Lagrange.Loop`. Verify S1, S2 and `preflight_test.exs`. Fault-injection plan: make `doctor` print the sign-in line and exit 0 on `{:error, _}`; S1's exit assertion fails. Oracle: treating `:unknown` as signed out passes S1 and fails S2.
- [x] 1.2 Write `coding-loop/FR-148/S3` first in the same file; red while `run` reaches the worktree. Then refuse by design D3, reading machine tasks with the classifier of task 2.1. Verify S3 and the existing `run` tests in `packages/lagrange_loop/test`. Fault-injection plan: refuse on sign-in for every change; a fixture change with no machine task then fails to start in S3's companion assertion. Oracle: a refusal after the worktree is built passes the message assertion, so S3 asserts no worktree directory exists.
- [ ] 1.3 {person: person/001-on-a-machine-with-the-cli.md} On a machine with the CLI signed out and then signed in, run `mix lagrange.loop doctor` and record both outputs and their wall time as `MEASURED` in the design. Verify the signed-out run exits non-zero and the signed-in run exits 0. {no-behavior: a recorded run on a real machine; the logic is graded by 1.1}

## 2. Queue

- [ ] 2.1 {person: person/002-write-verification-fr-1110-s1-first.md} Write `verification/FR-1110/S1` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_test.exs`; red while all three tasks are `external-action`. Then add the `machine` type and its classifier to `Gatehouse.OpenSpec.PersonQueue` by design D4. Verify S1 and the existing queue tests. Fault-injection plan: match only ``; the `mix test.live` task stays `external-action` and S1 fails. Oracle: a classifier that marks every attended task as `machine` passes the first two assertions and fails the third.

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate batch-the-tasks-that-need-a-signed-in-cli --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}

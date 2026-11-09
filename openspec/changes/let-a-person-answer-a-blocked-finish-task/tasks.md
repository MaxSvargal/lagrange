## 1. Answer a finish repair task

- [x] 1.1 Answer a finish task. Write `coding-loop/FR-005/S3` first in `packages/lagrange_loop/test/lagrange/loop/finish_test.exs`, red against the current runner. Then record the repair text on `finish_repair`, find the task before the resume in `Runner.answer/4`, and send both park helpers through one transition. Verify the finish, change_request, handoff, soft_limit and stopped_short tests. Oracle: the parked finish run is `waiting`, the answer resumes its session and converges it.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the `finish_repair` event's `"text"` key renamed to `"text_off"`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/finish_test.exs -- "coding-loop/FR-005/S3 a blocked finish repair waits on a person and takes the answer"

## 2. Gates

- [ ] 2.1 Run the gates. Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}

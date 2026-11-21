## 1. The runner

- [x] 1.1 Write `coding-loop/FR-472/S1` to `S3` first in `packages/gatehouse/test/gatehouse/person_runbook_test.exs` with a temporary repository and a bare remote; all red on the base, which has no command. Then add `mix gatehouse.person` and its reader (design D1 to D4). Verify S1 to S3. Oracle: a runner that ignores a failed `check` pushes in S1; a commit message built without the blank-line grouping fails S3.
  Verify: `cd packages/gatehouse && mix test test/gatehouse/person_runbook_test.exs` green.
  Fault-injection: the run going on after a non-zero step (`if status == 0 or true`) pushes in S1; the message paragraphs joined by one newline put the trailers in the body in S3.
  Caught-by: `coding-loop/FR-472/S1`, `coding-loop/FR-472/S3`.

## 2. The queue

- [x] 2.1 After 1.1, write `coding-loop/FR-686/S1` and `S2` first in `packages/gatehouse/test/gatehouse/person_queue_test.exs` with `LAGRANGE_PERSON_QUEUE` on a temporary directory; red on the base, where `queue` is not a command. Then add `Gatehouse.Person.Queue` with `add`, `approve` and `status` (design D5, D6). Oracle: an approve that does not read the actor moves the runbook in S1. {tokens: 40000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/person_queue_test.exs` green.
  Fault-injection: `approve` not reading the actor (its refusal clause `false`) moves the runbook to `approved/` under `agent` in S1.
  Caught-by: `coding-loop/FR-686/S1`.
- [x] 2.2 After 2.1, write `coding-loop/FR-687/S1` to `S3` first in the same file, with a lock port of the test's own; red on the base, where `queue run` does not exist. Then add `queue run` (design D7). Oracle: a runner that checks only the marker's presence runs the edited runbook in S1; one that runs before moving to `done/` runs an item twice when the second run starts during it. {tokens: 50000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/person_queue_test.exs` green.
  Fault-injection: the digest check passing any marker (`if true,`) runs the edited runbook in S1; the lock bound to port 0, so it never conflicts, runs the item under a held lock in S3.
  Caught-by: `coding-loop/FR-687/S1`, `coding-loop/FR-687/S3`.
- [x] 2.3 After 2.2, write a test first that `queue install --print` prints a plist with `WatchPaths` on `approved/`, `StartInterval` 60 and the checkout's `mix gatehouse.person queue run`, and that `queue install` with `Config.override(:seat)` loads it through the stubbed `launchctl`; red on the base. Then add it (design D8). Oracle: a plist that watches the queue root instead of `approved/` fails the test. {tokens: 25000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/person_queue_test.exs` green.
  Fault-injection: the plist's `WatchPaths` on the queue root instead of `approved/` fails the `--print` test.
  Caught-by: `test/gatehouse/person_queue_test.exs` "queue install --print prints the agent that runs the queue on a change of approved/".

## 3. The skill

- [x] 3.1 After 1.1, change the orchestrator skill to name `mix gatehouse.person` for person steps. Verify `mix gatehouse.openspec.check` passes its prompt-names check. {no-behavior: text only}

## 4. Gates

- [x] 4.1 Run `mix precommit` and `openspec validate run-person-steps-from-a-runbook --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}

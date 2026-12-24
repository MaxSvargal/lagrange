## 1. The heavy queue routes a ticket by its commit (target: a `prepush` ticket naming a sha reaches a remote seat)

- [x] 1.1 Write `testing/FR-1524/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_queue_test.exs`, with a fixture repository, a fake seat in the way of the file's existing routed tickets that records the tree and argv it receives, and an end hook script that appends its arguments to a file. Both are red on the base: S1 receives the working tree's edit, S2 creates a bundle and runs no hook. Then add `--kind` to `mix gatehouse.heavy enqueue`, pack a ticket with `sha` and `repo` at that commit in `Gatehouse.HeavyRun.Remote.run/2`, send a held commit by name (reuse the rule of `coding-loop/FR-770` if it has landed, else add it here), and run the end hook in the queue's routed end (design D1, D2). {tokens: 35000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/heavy_queue_test.exs test/gatehouse/heavy_route_test.exs` green.
  Fault-injection plan: (a) pack from `root`'s working tree: S1 finds the edit in the received tree; (b) bundle a held commit: S2 finds a bundle file; (c) skip the hook on a non-zero exit: a case in S2 with exit 1 finds an empty hook file; (d) `--kind` ignored: the ticket's kind is the command's and the router does not route it.
  Fault-injection: the routed ticket packed from its root's working tree instead of its commit
  Caught-by: `testing/FR-1524/S1`

## 2. The host prepush helper asks the gate host first (target: every host prepush unit has a route line)

- [x] 2.1 After 1.1, write `deployment/FR-580/S1` to `S3` first in `packages/lagrange_host/test/loop_host_prepush_route_test.exs` (new), from the fixture of `loop_host_prepush_queue_test.exs`, with a fake queue that routes, keeps or refuses a `prepush` ticket by a file the test writes, and calls the ticket's end hook. All three are red on the base, which with `PREPUSH_QUEUE` empty runs `mix gatehouse.run prepush` at once. Then make `lagrange-prepush` enqueue every run with `--kind prepush`, the sha, the mirror and the end hook `--routed SHORTSHA`, add the `--routed` entry that writes the log, exit and verdict row, and keep a branch behind `main` here with its reason (design D1, D2). {after: 1.1} {tokens: 40000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_prepush_route_test.exs test/loop_host_prepush_queue_test.exs test/loop_host_prepush_test.exs test/loop_host_prepush_branch_test.exs` green; `deployment/FR-361` and `deployment/FR-386` scenarios stay green.
  Fault-injection plan: (a) enqueue only when `PREPUSH_QUEUE` is set: S1 finds `mix gatehouse.run prepush` on the host; (b) the verdict row without `seat:`: S1 fails on the row; (c) route a branch behind `main`: S2 finds the ticket routed; (d) drop the refusal's reason from the log: S3 fails on the first line.
  Fault-injection: the helper enqueues only when `PREPUSH_QUEUE` is set, so the main unit on 130 never asks 178
  Caught-by: `deployment/FR-580/S1`

## 3. A loop gate names a refusal of its own host and records its route (target: 0 fallbacks blamed on a seat that was never reached)

- [x] 3.1 Write `coding-loop/FR-824/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/gate_route_test.exs`, with `:remote_command` a script that answers per call from a counter file, `:command` a fake gate, and `route: true`. All three are red on the base: S1 runs here after one call, S2 logs `check-178 refused the run`, S3 finds no `route` in the check. Then add the local refusal, the one ready check with `mix deps.compile` and retry, and the `route` map in `Lagrange.Loop.Gate.check/4`, and copy it into the `gate_run` event in `Lagrange.Loop.Runner` (design D3, D4). {tokens: 35000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_route_test.exs test/lagrange/loop/gate_remote_test.exs test/lagrange/loop/gate_check_test.exs` green.
  Fault-injection plan: (a) treat every exit without the seat line as the seat's: S2 finds `check-178 refused the run`; (b) retry without the ready check: S1's counter shows no `deps.compile`; (c) retry a seat's refusal too: S3 counts two remote calls; (d) `route` set on remote runs only: S3 finds no `route` on the local events.
  Fault-injection: a local refusal retried without making the worktree ready, so it fails the same way twice
  Caught-by: `coding-loop/FR-824/S1`

## 4. Measure on the hosts (target: at most 30% of loop gate wall time on 130 while 178 is under its floor)

- [ ] 4.1 {person: person/001-converge-the-loop-host-and-raise-the-resher-pin.md} After 2.1 and 3.1 land, a person converges the loop host and raises RESHER's pin (`a654218c0` or later already brings `coding-loop/FR-691` and `FR-729`). Verify the next host prepush unit's log begins with a route line. {after: 2.1, 3.1} {tokens: 2000}
- [ ] 4.2 {no-behavior: a measurement; its result edits docs/agents/measurements.md} After 4.1 and 24 h of loop work, read the `gate_run` events of that day by their `route` map and record MEASURED in `docs/agents/measurements.md`: runs and seconds by place, fallbacks by reason, and the wall time of each host prepush unit by seat. {after: 4.1} {tokens: 8000} {tier: standard}

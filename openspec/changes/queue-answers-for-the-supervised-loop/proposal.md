## Why

`mix lagrange.loop answer` runs the answered turn inside the person's
command: it reloads the config, merges the base, resumes the coder
session and runs the checks, all in the CLI process. When that process
dies (a closed terminal, an SSH drop, a deploy restarting the host), the
turn dies half done. The run is left `running` with no owner, its loop
holds its change, and the answer is in no queue. `run` and `plan` start
their loops in the person's shell too, so the watch and a person are two
writers racing to start loops. No agent turn has a time limit:
`Agent.Cli` waits on the agent's port with no timeout, so a hung agent
holds its run, its slot and its change until a person kills it. The
spend breaker of `bound-every-loop-spend` also has two holes here: a
resumed session counts its peak and spend from 0, and a same-ask hold,
once lifted, is never placed again while its alert stays open.

## What Changes

- **`answer` only enqueues** (`coding-loop/FR-295`). It stores the
  answer on the `Lagrange.Loop.Store.TaskRun`, moves the run to a new
  state `answered`, prints "queued" and exits 0. The watch resumes the
  answered run's waiting loop in a supervised unit under the change's
  lease, and that unit delivers. A harness fault puts it back in the
  queue after a doubling wait; after three, the run waits again with an
  inbox item.
- **`run` and `plan` enqueue too** (`coding-loop/FR-303`). They record a
  request; the watch's dispatch is the only code that starts loops, and
  the command runs one dispatch itself when no watch holds the claim. The
  command follows its loop as before, or exits at once with `--detach`.
- **Every turn has a silence limit and a lifetime** (`coding-loop/FR-296`):
  5 minutes without agent output, or an hour in all, ends the turn as a
  harness fault naming the limit, after `lagrange_engine`'s stage clock.
- **A reaped delivery is requeued once**: when the lease lapse of
  `coding-loop/FR-301` reaps a loop, the answer it was delivering goes
  back to `answered`. The heartbeat this change first put on `Loop` is
  that lease now.
- **Spend survives a resume** (`coding-loop/FR-296/S3`): a resumed
  session starts from its last recorded peak and spend.
- **A lifted same-ask hold comes back** (`coding-loop/FR-297`) when the
  ask recurs, whatever the state of the alert's inbox item.
- `coding-loop/FR-005` and `coding-loop/FR-250` are modified: the
  answer is decided by `answer` and delivered by the loop, and an
  undelivered answer stays `answered`, not an error of the command.
- The suite of `coding-loop/FR-307` gets the "answer killed mid-turn"
  scenario and the `kill_unit` fault kind.

## Non-Goals

- Oban for these queues: considered on the merits and deferred to the
  loop's move onto `lagrange_engine` (design D1).
- The process-group reaping of `reap-a-cancelled-runs-process-group`
  (agent subprocesses) and the sandbox room leases of
  `release-room-a-dead-run-holds`. Both stay as they are.
- Moving loop state out of the loop store
  (`keep-orchestration-state-in-one-store` keeps run state there).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-295`, `coding-loop/FR-296`,
  `coding-loop/FR-297` and `coding-loop/FR-303`; modifies
  `coding-loop/FR-005` and `coding-loop/FR-250`.

## Impact

- `lagrange_loop`:
  - store: `store/task_run.ex` (state `answered`, `answer`, `deliveries`,
    `deliver_after`, four transitions), new `store/request.ex`, one
    migration;
  - a new `dispatch.ex`, called by `watch.ex` and by the mix task;
  - `agent/cli.ex`: the silence limit and lifetime in `collect/5`;
  - runner: `runner/answer.ex` and `runner/transition.ex` (from
    `split-the-runner-by-responsibility`);
  - `watch.ex`: the requeue in the lapse sweep of `coding-loop/FR-301`;
  - `spend.ex`: the re-placed hold;
  - `status.ex`: the `answered` line and queued requests;
  - `mix/tasks/lagrange.loop.ex`: `answer`, `run` and `plan` enqueue.
- Tests: new `answer_queue_test.exs`, `turn_limit_test.exs` and
  `request_test.exs`; `answer_fault_test.exs` follows the modified
  `coding-loop/FR-250`; `same_ask_test.exs` and `simulation_test.exs`
  gain a scenario each; `test/support/world.ex` gains `kill_unit`.
- `Lagrange.Loop.Spend` and `same_ask_test.exs` come from
  `bound-every-loop-spend`, which lands first.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`, run by the Lagrange server loop: answers survive a killed unit, and a hung agent ends in five minutes.
  Cost: one request row per `run` or `plan`.
  Escape hatch: `turn_silence` and `turn_lifetime` in the loop's settings.
- The RESHER loop and its chat `answer`.
  Cost: an answer resumes at the next tick, not at once.
  Escape hatch: `status` names an undelivered answer, and a person answers again.
